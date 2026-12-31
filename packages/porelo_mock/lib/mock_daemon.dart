import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:porelo_contracts_daemon/task_control.dart'
    show CanStartRequest, ContractVersion, DescribeAnswer, InfoAnswer, Protection, StartRequest;

import 'mock_contracts.dart';

/// Thrown from a handler to refuse the call, the way the daemon refuses one.
///
/// A method that refuses depending on *what it was asked* is a real thing — `NoSuchLog` is
/// exactly that — and a stand-in that could only refuse a whole method could not produce it.
class MockRefusal implements Exception {
  /// Constructor taking the error's name and whatever goes with it.
  const MockRefusal(this.error, [this.parameters = const <String, dynamic>{}]);

  /// The error's name.
  final String error;

  /// Whatever the error carries.
  final Map<String, dynamic> parameters;
}

/// A conversation's room, as a stand-in keeps it.
class MockRoom {
  /// Constructor taking its address and who is in it.
  MockRoom(this.alias, [List<Map<String, dynamic>>? members]) : members = members ?? <Map<String, dynamic>>[];

  /// The room's address.
  final String alias;

  /// Everybody in it or invited, as the wire says them.
  final List<Map<String, dynamic>> members;

  /// The account of each person a join recorded, by name.
  final Map<String, String> joined = <String, String>{};
}

/// A stand-in for `porelod`, speaking its contracts' real HTTP over a real unix socket.
///
/// **Not scaffolding until the backend is ready.** It is permanent, because it produces states a
/// real daemon cannot be made to produce on demand, and those are the hard ones: a method missing
/// because the backend is older, an outcome this build has never heard of, a stream cut
/// mid-flight, a task refusing to be removed because it holds work. A real daemon always has all
/// its methods and only ever sends values it knows, so those rules are otherwise unenforceable.
///
/// It also means the suite needs no podman, no containers and no runtime - so it runs anywhere.
class MockDaemon {
  /// Registers a project's conversations, with the state a join leaves; tests may replace or remove them.
  MockDaemon() {
    method('Describe', (_) => DescribeAnswer(functions: [...offered], protections: [...protections]).toJson());
    method('RoomMembers', (parameters) {
      final room = _roomOf(parameters);
      final members = room.members;
      final first = membersInOneReply;
      final reading = '${_readings.length}'.padLeft(32, '0');
      if (members.length > first) _readings[reading] = room;
      return <String, dynamic>{
        'room': room.alias,
        'members': members.take(first).toList(),
        if (members.length > first)
          'paged': <String, dynamic>{'reading': reading, 'members': members.length, 'next': first},
      };
    });
    method('RoomMembersPage', (parameters) {
      final members = _readings[parameters['reading']]?.members ?? (throw MockRefusal('RoomMembersReadingGone'));
      final from = parameters['from'] as int;
      final after = from + membersInOneReply;
      return <String, dynamic>{
        'members': members.skip(from).take(membersInOneReply).toList(),
        if (after < members.length) 'next': after,
      };
    });
    method(
      'MessageMembers',
      (parameters) => <String, dynamic>{
        'members': <Map<String, dynamic>>[
          for (final MapEntry(key: person, value: user) in _roomOf(parameters).joined.entries)
            <String, dynamic>{'person': person, 'user': user},
        ],
      },
    );
    method('JoinMessages', (parameters) {
      final room = _roomOf(parameters);
      final person = '${parameters['person']}';
      final user = '@$person:localhost';
      if (room.joined.containsKey(person)) {
        throw MockRefusal('MemberExists', <String, dynamic>{'person': person, 'user': user});
      }
      room.joined[person] = user;
      if (!room.members.any((member) => member['id'] == user)) {
        room.members.add(<String, dynamic>{'id': user, 'shown': person, 'state': 'invite', 'kind': 'person'});
      }
      return <String, dynamic>{
        'transport': 'matrix',
        'login': <String, String>{
          'homeserver': 'http://127.0.0.1:8008',
          'user': user,
          'room': room.alias,
          'port': '8008',
        },
        'shown': '',
      };
    });
  }

  // The room each reading that goes on in pages is of.
  final Map<String, MockRoom> _readings = <String, MockRoom>{};

  /// How many of a room's members one reply carries; the rest comes in pages.
  int membersInOneReply = 200;

  /// The rooms of its conversations, by `project/conversation`; one not here has no room.
  final Map<String, MockRoom> rooms = <String, MockRoom>{};

  MockRoom _roomOf(Map<String, dynamic> parameters) =>
      rooms['${parameters['project']}/${parameters['conversation']}'] ??
      (throw MockRefusal('NoRoom', <String, dynamic>{'project': parameters['project']}));

  /// The contracts `Info` names, each with its version; a test takes one out to be a daemon that is no Porelo.
  Map<String, String> contracts = {...contractsServed};

  /// The functions it offers, most by their contracts' names, all of them unless a test takes some out: a call of any other
  /// is answered `MethodNotFound`, whatever is registered for it.
  Set<String> offered = {...functionsOffered};

  /// The protections `Describe` names, all of them unless a test takes some out.
  List<String> protections = [...Protection.values];

  /// How often each call was asked, by its path as `TaskControl/List`, one answered `MethodNotFound` too.
  final Map<String, int> asked = {};

  /// The headers each call came with, by its path as `TaskControl/List`, the newest last.
  final Map<String, List<Map<String, String>>> headersReceived = {};

  /// The version `Info` reports.
  String version = '0.1.0-mock';

  /// Cuts every open connection the moment the next reply would be sent.
  ///
  /// For the requirement that a lost tunnel reads as a disconnection and never as a machine with
  /// nothing running on it.
  bool severed = false;

  final Map<String, _Handler> _methods = {};
  final Set<Socket> _sockets = {};
  HttpServer? _server;
  ServerSocket? _listening;
  Directory? _directory;

  /// How many connections are open now: what a test reads to see that a call it left closed its own.
  int get openConnections => _sockets.length;

  /// Where this is listening. Valid once [start] has completed.
  String get socketPath => _path;
  late String _path;

  /// Registers a method that answers once.
  ///
  /// The name is the call's alone - `List` - and is served under the contract that has it, never under another.
  void method(String name, FutureOr<Map<String, dynamic>> Function(Map<String, dynamic>) answer) {
    _methods[name] = _Handler.single(answer);
  }

  /// Registers a method that streams.
  ///
  /// The test drives the events; nothing here is on a timer. A mock that emitted on wall clock
  /// makes stream tests flaky, and flaky tests get deleted rather than fixed.
  ///
  /// [isFinal] lets a controlled finite stream send progress without holding one reply back.
  void stream(
    String name,
    Stream<Map<String, dynamic>> Function(Map<String, dynamic>) events, {
    bool Function(Map<String, dynamic>)? isFinal,
  }) {
    _methods[name] = _Handler.streaming(events, isFinal);
  }

  /// Registers a method that refuses.
  void fails(String name, String error, [Map<String, dynamic> parameters = const {}]) {
    _methods[name] = _Handler.failing(error, parameters);
  }

  /// Registers a method that streams endlessly, sending each event as it happens.
  ///
  /// Different from [stream] and the difference matters. [stream] holds each event back until the
  /// next one arrives, because a *finite* stream has to know which reply is its last. `Watch` and
  /// `Prompts` are not finite - a real daemon keeps them open for as long as the connection lives
  /// - and against a held-back stream every change reaches the interface one change late, which
  /// looks exactly like an interface that ignores its own events.
  void pushes(String name, Stream<Map<String, dynamic>> Function(Map<String, dynamic>) events) {
    _methods[name] = _Handler.pushing(events);
  }

  /// Registers a method that accepts the call and never answers it.
  ///
  /// A wedged backend, which is a real state rather than a contrived one: a daemon whose event
  /// loop is blocked accepts connections and then says nothing, so the socket looks healthy and
  /// every call hangs. Met for real while building the frame.
  void neverAnswers(String name) {
    _methods[name] = _Handler.streaming((_) => StreamController<Map<String, dynamic>>().stream, null);
  }

  /// Removes a method, so calling it answers `MethodNotFound`.
  ///
  /// This is how a backend older than the interface is simulated, and it is the only way to prove
  /// that a feature degrades instead of the whole client failing.
  void remove(String name) => _methods.remove(name);

  /// Binds the socket and starts answering.
  ///
  /// The directory is short on purpose: a unix socket path is limited to about 108 bytes on
  /// Linux, and a test harness's temporary directory can reach that on its own.
  Future<void> start() async {
    _directory = await Directory.systemTemp.createTemp('skm');
    _path = '${_directory!.path}/d.sock';
    final listening = _listening = await ServerSocket.bind(InternetAddress(_path, type: InternetAddressType.unix), 0);
    _server = HttpServer.listenOn(_Tracked(listening, _sockets))..listen((request) => unawaited(_serve(request)));
  }

  /// Stops answering and removes the socket.
  Future<void> stop() async {
    await _server?.close(force: true);
    // The server only lets go of a socket it was given; left open, that one keeps the process alive.
    await _listening?.close();
    _destroyAll();
    await _directory?.delete(recursive: true);
  }

  /// Methods that close the connection politely instead of answering.
  ///
  /// Different from [severConnections] and the difference matters: a destroyed socket surfaces as
  /// a socket error, while a *graceful* close mid-call surfaces as a stream simply ending. The
  /// second is the dangerous one - it looks like "nothing more to say" and would render as a
  /// machine with no tasks on it.
  final Set<String> hangUpOn = <String>{};

  /// Drops every open connection now, as a tunnel does.
  void severConnections() {
    severed = true;
    _destroyAll();
  }

  void _destroyAll() {
    for (final socket in List<Socket>.of(_sockets)) {
      socket.destroy();
    }
    _sockets.clear();
  }

  /// The input of a start that asks for a function not in [offered], or `noGate` where a start without a gate has to say
  /// so; null where nothing is in the way. Left out, null and false ask for nothing.
  String? _notOffered(String call, Map<String, dynamic> sent) {
    final functions = switch (call) {
      'Start' => StartRequest.functions,
      'CanStart' => CanStartRequest.functions,
      _ => null,
    };
    if (functions == null) return null;
    bool given(String input) => sent[input] != null && sent[input] != false;
    for (final MapEntry(key: input, value: function) in functions.entries) {
      if (given(input) && !offered.contains(function)) return input;
    }
    final needsNoGate = !offered.contains('Gate') && !given('readOnly') && !given('allRepositories');
    return needsNoGate && !given('noGate') ? 'noGate' : null;
  }

  Future<void> _serve(HttpRequest request) async {
    final answer = _Answer(this, request);
    try {
      final Object? sent;
      try {
        sent = jsonDecode(await utf8.decodeStream(request));
      } on FormatException {
        return await answer.refuse('InvalidParameter', const {'parameter': ''});
      }
      if (sent is! Map<String, dynamic>) return await answer.refuse('InvalidParameter', const {'parameter': ''});
      final path = request.uri.pathSegments;
      asked.update(path.join('/'), (times) => times + 1, ifAbsent: () => 1);
      final headers = <String, String>{};
      request.headers.forEach((name, values) => headers[name] = values.join(','));
      (headersReceived[path.join('/')] ??= []).add(headers);
      final call = path.length == 2 ? callNamed(path.last) : null;
      if (request.method != 'POST' ||
          call == null ||
          call.contract != path.first ||
          !offered.contains(functionOf(call.contract, path.last))) {
        return await answer.refuse('MethodNotFound', {'method': path.join('/')});
      }
      final name = path.last;
      if (hangUpOn.contains(name)) {
        final socket = await request.response.detachSocket(writeHeaders: false);
        await socket.close();
        return;
      }
      if (name == 'Info' && !_methods.containsKey(name)) {
        return await answer.once(
          InfoAnswer(
            vendor: 'fuin.org',
            product: 'Porelo',
            version: version,
            url: 'https://porelo.ai',
            contracts: [
              for (final MapEntry(key: contract, value: served) in contracts.entries)
                if (offered.contains(contract) || !contractsServed.containsKey(contract))
                  ContractVersion(contract: contract, version: served),
            ],
          ).toJson(),
        );
      }
      final handler = _methods[name];
      if (handler == null) return await answer.refuse('MethodNotFound', {'method': path.join('/')});
      if (call.streamsOnly && !answer.streaming) {
        return await answer.refuse('StreamRequired', {'method': path.join('/')});
      }
      if (_notOffered(name, sent) case final input?) {
        return await answer.refuse('InvalidParameter', {'parameter': input});
      }
      await handler.run(sent, answer);
    } on SocketException {
      // The client left, which is how a stream that is no longer read looks from here.
    } on HttpException {
      // The same thing, seen by the HTTP server.
    } on StateError {
      // The same thing, seen after its connection was closed.
    }
  }
}

/// The listening socket, which remembers each connection until either end closed it.
class _Tracked extends StreamView<Socket> implements ServerSocket {
  _Tracked(this._to, Set<Socket> open) : super(_to.map((socket) => _Watched(socket, open)));

  final ServerSocket _to;

  @override
  InternetAddress get address => _to.address;
  @override
  int get port => _to.port;
  @override
  Future<ServerSocket> close() => _to.close();
}

/// A connection read all the time: the HTTP server stops reading while it answers, and would not see a client leave.
class _Watched extends StreamView<Uint8List> implements Socket {
  _Watched(Socket to, Set<Socket> open) : this._(to, open, StreamController<Uint8List>());

  _Watched._(this._to, this._open, StreamController<Uint8List> read) : super(read.stream) {
    _open.add(this);
    _to.done.ignore();
    _to.listen(
      read.add,
      onError: (Object _) {},
      onDone: () {
        destroy();
        unawaited(read.close());
      },
    );
  }

  final Socket _to;
  final Set<Socket> _open;

  @override
  void destroy() {
    _open.remove(this);
    _to.destroy();
  }

  @override
  Future<void> close() {
    _open.remove(this);
    return _to.close();
  }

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
  Future<void> get done => _to.done;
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

/// One call's answer: a document, or the events of a stream.
class _Answer {
  _Answer(this._daemon, HttpRequest request)
    : _response = request.response,
      streaming = '${request.headers.value(HttpHeaders.acceptHeader)}'.contains('text/event-stream') {
    // Each event leaves at once, never with the next one.
    _response.bufferOutput = false;
    _response.done.ignore();
  }

  final MockDaemon _daemon;
  final HttpResponse _response;

  /// Whether the caller asked for a stream.
  final bool streaming;

  bool _begun = false;

  /// Answers [document] and ends.
  Future<void> once(Map<String, dynamic> document) =>
      streaming ? _event('last', document, end: true) : _document(200, document);

  /// Sends one event of a stream that goes on. A caller that asked for one answer gets the last one alone.
  Future<void> more(Map<String, dynamic> document) async {
    if (streaming) await _event('more', document);
  }

  /// Refuses: as an answer of its own before the first event, as the stream's end after it.
  Future<void> refuse(String error, [Map<String, dynamic> parameters = const {}]) {
    final document = {'error': error, 'parameters': parameters};
    return _begun ? _event('error', document, end: true) : _document(statusOf(error), document);
  }

  Future<void> _document(int status, Map<String, dynamic> document) async {
    if (_daemon.severed) return;
    final bytes = utf8.encode(jsonEncode(document));
    _response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..contentLength = bytes.length
      ..add(bytes);
    await _response.close();
  }

  Future<void> _event(String name, Map<String, dynamic> document, {bool end = false}) async {
    if (_daemon.severed) return;
    if (!_begun) {
      _begun = true;
      _response.headers.set(HttpHeaders.contentTypeHeader, 'text/event-stream');
    }
    _response.add(utf8.encode('event: $name\ndata: ${jsonEncode(document)}\n\n'));
    await (end ? _response.close() : _response.flush());
  }
}

class _Handler {
  final FutureOr<Map<String, dynamic>> Function(Map<String, dynamic>)? _single;
  final Stream<Map<String, dynamic>> Function(Map<String, dynamic>)? _events;
  final String? _error;
  final Map<String, dynamic> _errorParameters;
  final bool _immediate;
  final bool Function(Map<String, dynamic>)? _isFinal;

  _Handler.single(this._single)
    : _events = null,
      _error = null,
      _errorParameters = const {},
      _immediate = false,
      _isFinal = null;

  _Handler.streaming(this._events, this._isFinal)
    : _single = null,
      _error = null,
      _errorParameters = const {},
      _immediate = false;

  _Handler.pushing(this._events)
    : _single = null,
      _error = null,
      _errorParameters = const {},
      _immediate = true,
      _isFinal = null;

  _Handler.failing(this._error, this._errorParameters)
    : _single = null,
      _events = null,
      _immediate = false,
      _isFinal = null;

  Future<void> run(Map<String, dynamic> parameters, _Answer answer) async {
    try {
      await _answer(parameters, answer);
    } on MockRefusal catch (refusal) {
      await answer.refuse(refusal.error, refusal.parameters);
    } on TypeError {
      // A parameter of the wrong type, as the daemon refuses it: unanswered, it read as a wedged daemon.
      await answer.refuse('InvalidParameter', const {'parameter': ''});
    }
  }

  Future<void> _answer(Map<String, dynamic> parameters, _Answer answer) async {
    if (_error case final error?) return answer.refuse(error, _errorParameters);
    if (_single case final single?) return answer.once(await single(parameters));
    if (_isFinal case final isFinal?) {
      await for (final event in _events!(parameters)) {
        if (isFinal(event)) return answer.once(event);
        await answer.more(event);
      }
      throw StateError('The mock stream ended without its final reply');
    }
    Map<String, dynamic>? previous;
    await for (final event in _events!(parameters)) {
      if (_immediate) {
        await answer.more(event);
      } else if (previous != null) {
        await answer.more(previous);
      }
      previous = event;
    }
    // The last event is what ends the stream. Holding one back is the only way to know which one that is; a stream
    // that held none back repeats its last state, since an empty one would reach a client as a machine with nothing
    // on it, which is the reading a stream must never produce.
    await answer.once(previous ?? const <String, dynamic>{});
  }
}
