import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'daemon_exception.dart';

/// What the daemon answered to one request, its body still arriving.
class DaemonAnswer {
  /// Constructor taking the status, the content type without its parameters, and the body.
  const DaemonAnswer(this.status, this.contentType, this.body);

  /// The HTTP status.
  final int status;

  /// The type of the body, such as `application/json`, or null where none was said.
  final String? contentType;

  /// The body as it arrives. It fails with a [Disconnected] when the connection is lost before its end; leaving it
  /// closes the connection.
  final Stream<List<int>> body;
}

/// One connection to a daemon, for one request: over a Unix socket, or over any byte stream, such as a relay's standard
/// input and output.
///
/// **Nothing is ever sent twice, and the connection is not used again**: a call that was broken off may have run.
/// Every failure of it is a [Disconnected], never an error of the HTTP client.
class DaemonConnection {
  /// Speaks over [socket]; [whyEnded] gives the words of what carried it, asked only once it is lost.
  DaemonConnection(Socket socket, {Future<Disconnected> Function()? whyEnded, int atMost = mostBytes})
    : this._(_Watched(socket, atMost), whyEnded, atMost);

  DaemonConnection._(this._socket, this._whyEnded, this._atMost) {
    _socket.tooLong = () => _breakOff(Disconnected('an answer passed $_atMost bytes before it began'));
    // What nobody waits for any more is no unhandled error.
    _lost.future.ignore();
  }

  /// Speaks over [incoming] and [outgoing], ending both with [destroy].
  DaemonConnection.over({
    required Stream<List<int>> incoming,
    required IOSink outgoing,
    required void Function() destroy,
    Future<Disconnected> Function()? whyEnded,
    int atMost = mostBytes,
  }) : this(_PipeSocket(incoming, outgoing, destroy), whyEnded: whyEnded, atMost: atMost);

  /// Opens a connection to the daemon listening on [socketPath].
  static Future<DaemonConnection> open(String socketPath) async {
    try {
      return DaemonConnection(await Socket.connect(InternetAddress(socketPath, type: InternetAddressType.unix), 0));
    } on SocketException catch (ex) {
      throw Disconnected('cannot reach $socketPath: ${ex.message}', reason: DisconnectionReason.socketUnavailable);
    } on OSError catch (ex) {
      // What Dart gives, unwrapped, for a connection the far end reset while it was being made.
      throw Disconnected('cannot reach $socketPath: ${ex.message}', reason: DisconnectionReason.socketUnavailable);
    }
  }

  /// The most an answer may weigh unless a connection is made with less, and the most that may arrive before one begins: a peer that never ends would
  /// otherwise be answered with all the memory there is.
  static const int mostBytes = 8 * 1024 * 1024;

  final _Watched _socket;
  final Future<Disconnected> Function()? _whyEnded;
  final int _atMost;
  final _lost = Completer<Never>();
  HttpClient? _client;
  Timer? _deadline;
  bool _over = false;

  // Why it was ended from here, which the HTTP client's own error may overtake.
  Disconnected? _endedHere;

  /// Sends one request and answers once its status and headers are there.
  ///
  /// [within] bounds the whole answer, its body included; null for a stream, whose headers come only with its first
  /// event. The body is held to [mostBytes], but for an event stream where [bounded] is false: its reader bounds each
  /// event itself.
  Future<DaemonAnswer> send(
    String method,
    String target, {
    Map<String, String> headers = const {},
    List<int> body = const [],
    Duration? within,
    bool bounded = true,
  }) async {
    if (_client != null) throw StateError('a connection carries one request');
    if (_endedHere case final why?) throw why;
    // Never a client a test or a program put in its place, and never the environment's proxy.
    final client = HttpOverrides.runWithHttpOverrides<HttpClient>(HttpClient.new, _NoOverrides())
      ..findProxy = ((_) => 'DIRECT')
      ..autoUncompress = false
      ..userAgent = null
      ..connectionFactory = (_, _, _) async =>
          ConnectionTask.fromSocket(Future<Socket>.value(_socket), _socket.destroy);
    _client = client;
    if (within != null) {
      _deadline = Timer(
        within,
        () => _breakOff(
          Disconnected(
            '$target was not answered within ${within.inSeconds} seconds',
            reason: DisconnectionReason.timedOut,
          ),
        ),
      );
    }
    final asked = () async {
      final request = await client.openUrl(method, Uri.parse('http://localhost$target'));
      request
        ..followRedirects = false
        ..persistentConnection = false
        ..contentLength = body.length;
      request.headers.removeAll(HttpHeaders.acceptEncodingHeader);
      headers.forEach(request.headers.set);
      request.add(body);
      return request.close();
    }();
    final HttpClientResponse response;
    try {
      response = await Future.any(<Future<HttpClientResponse>>[asked, _lost.future]);
    } on Object catch (error) {
      asked.ignore();
      final why = await _why(error);
      close();
      throw why;
    }
    _socket.tooLong = null;
    final type = response.headers.contentType?.mimeType;
    return DaemonAnswer(
      response.statusCode,
      type,
      _bodyOf(response, bounded || response.statusCode != 200 || type != 'text/event-stream'),
    );
  }

  Stream<List<int>> _bodyOf(HttpClientResponse response, bool bounded) {
    final body = StreamController<List<int>>();
    StreamSubscription<List<int>>? reading;
    var bytes = 0;
    var ended = false;
    Future<void> fail(Object error) async {
      if (ended) return;
      ended = true;
      unawaited(reading?.cancel());
      final why = await _why(error);
      close();
      if (body.isClosed) return;
      body.addError(why);
      unawaited(body.close());
    }

    body
      ..onListen = () {
        unawaited(_lost.future.then<void>((_) {}, onError: fail));
        reading = response.listen(
          (chunk) {
            if (ended) return;
            bytes += chunk.length;
            if (bounded && bytes > _atMost) {
              _breakOff(Disconnected('an answer passed $_atMost bytes without ending'));
              return;
            }
            body.add(chunk);
          },
          onError: fail,
          onDone: () {
            if (ended) return;
            ended = true;
            close();
            unawaited(body.close());
          },
          cancelOnError: true,
        );
      }
      ..onPause = (() => reading?.pause())
      ..onResume = (() => reading?.resume())
      ..onCancel = () {
        ended = true;
        unawaited(reading?.cancel());
        close();
      };
    return body.stream;
  }

  /// Why it was lost: what was found here, else what carried it says, else the HTTP client's words.
  Future<Disconnected> _why(Object error) async {
    if (_endedHere ?? error case final Disconnected why) return why;
    return await _whyEnded?.call() ??
        Disconnected(switch (error) {
          HttpException(:final message) => message,
          SocketException(:final message) => message,
          _ => 'the connection could not be read',
        });
  }

  void _breakOff(Disconnected why) {
    if (_over) return;
    _endedHere = why;
    close();
  }

  /// Closes the connection, also while a request waits on it, which then fails as no longer wanted.
  ///
  /// Destroys it rather than waiting for the far end, which has no reason to close while it holds a stream open.
  void close() {
    if (_over) return;
    _over = true;
    _deadline?.cancel();
    _lost.completeError(
      _endedHere ??= const Disconnected('the connection was closed here', reason: DisconnectionReason.noLongerWanted),
    );
    _client?.close(force: true);
    _socket.destroy();
  }
}

class _NoOverrides extends HttpOverrides {}

/// A socket whose arriving bytes are counted until its answer began, and whose failures are of the one kind the HTTP
/// client carries to its caller: any other error would escape every future.
class _Watched extends StreamView<Uint8List> implements Socket {
  _Watched(Socket socket, int atMost) : this._(socket, _Count(), atMost);

  _Watched._(this._to, this._count, int atMost)
    : super(
        _to.transform(
          StreamTransformer<Uint8List, Uint8List>.fromHandlers(
            handleData: (chunk, sink) {
              final tooLong = _count.tooLong;
              if (tooLong != null && (_count.bytes += chunk.length) > atMost) return tooLong();
              sink.add(chunk);
            },
            handleError: (error, _, sink) =>
                sink.addError(error is SocketException ? error : const SocketException('the connection was lost')),
          ),
        ),
      ) {
    // A write to a peer that has gone fails here, and nobody waits for it: the reading says it too.
    _to.done.ignore();
  }

  final Socket _to;
  final _Count _count;

  set tooLong(void Function()? told) => _count.tooLong = told;

  @override
  Encoding get encoding => _to.encoding;
  @override
  set encoding(Encoding value) => _to.encoding = value;
  @override
  void add(List<int> data) => _to.add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) => _to.addError(error, stackTrace);
  @override
  Future<void> addStream(Stream<List<int>> stream) => _to.addStream(stream);
  @override
  void write(Object? object) => _to.write(object);
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) => _to.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _to.writeCharCode(charCode);
  @override
  void writeln([Object? object = '']) => _to.writeln(object);
  @override
  Future<void> flush() => _to.flush();
  @override
  Future<void> close() => _to.close();
  @override
  Future<void> get done => _to.done;
  @override
  void destroy() => _to.destroy();
  @override
  bool setOption(SocketOption option, bool enabled) => _to.setOption(option, enabled);
  @override
  Uint8List getRawOption(RawSocketOption option) => _to.getRawOption(option);
  @override
  void setRawOption(RawSocketOption option) => _to.setRawOption(option);
  @override
  InternetAddress get address => _to.address;
  @override
  InternetAddress get remoteAddress => _to.remoteAddress;
  @override
  int get port => _to.port;
  @override
  int get remotePort => _to.remotePort;
}

class _Count {
  int bytes = 0;
  void Function()? tooLong;
}

/// A pair of byte streams as a socket, for the HTTP client to run over.
class _PipeSocket extends StreamView<Uint8List> implements Socket {
  _PipeSocket(Stream<List<int>> incoming, this._out, this._end)
    : super(incoming.map((bytes) => bytes is Uint8List ? bytes : Uint8List.fromList(bytes)));

  final IOSink _out;
  final void Function() _end;
  bool _ended = false;

  @override
  Encoding get encoding => _out.encoding;
  @override
  set encoding(Encoding value) => _out.encoding = value;
  @override
  void add(List<int> data) => _out.add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) => _out.addError(error, stackTrace);
  @override
  Future<void> addStream(Stream<List<int>> stream) => _out.addStream(stream);
  @override
  void write(Object? object) => _out.write(object);
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) => _out.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _out.writeCharCode(charCode);
  @override
  void writeln([Object? object = '']) => _out.writeln(object);
  @override
  Future<void> flush() => _out.flush();

  /// Leaves the way out open: a relay whose standard input ends may stop before the answer came back through it.
  @override
  Future<void> close() async {}
  @override
  Future<void> get done => _out.done;
  @override
  void destroy() {
    if (_ended) return;
    _ended = true;
    _end();
  }

  // What a pipe has none of.
  @override
  bool setOption(SocketOption option, bool enabled) => false;
  @override
  Uint8List getRawOption(RawSocketOption option) => option.value;
  @override
  void setRawOption(RawSocketOption option) {}
  @override
  InternetAddress get address => InternetAddress.loopbackIPv4;
  @override
  InternetAddress get remoteAddress => InternetAddress.loopbackIPv4;
  @override
  int get port => 0;
  @override
  int get remotePort => 0;
}
