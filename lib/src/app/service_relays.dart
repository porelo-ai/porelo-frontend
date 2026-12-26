import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:porelo_block/porelo_block.dart';

import '../wire/limit_factors.dart';
import 'ready_relays.dart';

/// Refuses a way as not reached, in [words].
BlockConnectRefused unreachableService(String words) =>
    BlockConnectRefused(BlockConnectFailure.unreachable, 'unreachable', words);

/// The path of [service]'s socket in the runtime directory of the account [uid], once [printed], which is what
/// `stat -c '%f %u %n'` said of each step of the way to it, proves every step the account's own; throws a
/// [BlockConnectRefused] telling what failed otherwise. [on] is what the far side is called, [at] where that is, such
/// as `in Ubuntu`.
String provenSocket(String printed, BlockService service, {required int uid, required String on, required String at}) {
  final folders = <String>['/run/user/$uid'];
  for (final segment in service.socket.split('/')) {
    folders.add('${folders.last}/$segment');
  }
  final path = folders.removeLast();
  final facts = <String, ({int type, int mode, int uid})>{};
  for (final line in const LineSplitter().convert(printed)) {
    // The raw mode, which no language changes; a link is told as the link it is.
    final read = RegExp(r'^([0-9a-f]+) (\d+) (/.*)$').firstMatch(line);
    if (read == null) continue;
    final raw = int.parse(read[1]!, radix: 16);
    facts[read[3]!] = (type: raw & 0xf000, mode: raw & 0xfff, uid: int.parse(read[2]!));
  }
  // Without it nothing there can be told from an account's service that is not installed.
  if (!facts.containsKey(folders.first)) {
    throw unreachableService('$on has no runtime directory ${folders.first}, so $path cannot be reached.');
  }
  for (final each in [...folders, path]) {
    final found = facts[each];
    if (found == null) {
      throw BlockConnectRefused(
        BlockConnectFailure.absent,
        'absent',
        'There is no service at $path $at: $each is not there.',
      );
    }
    final type = each == path ? 0xc000 : 0x4000;
    final permissions = found.mode.toRadixString(8);
    final failed = switch (found) {
      (type: 0xa000, mode: _, uid: _) => 'is a symbolic link',
      _ when found.type != type => each == path ? 'is not a socket' : 'is not a folder',
      _ when found.uid != uid => 'belongs to the account ${found.uid}, not to the account $uid',
      _ when each == path && found.mode != 0x180 => 'has the permissions $permissions, not 600',
      _ when each == folders.last && found.mode != 0x1c0 => 'has the permissions $permissions, not 700',
      _ when found.mode & 0x12 != 0 => 'can be written by other accounts',
      _ => null,
    };
    if (failed != null) {
      throw BlockConnectRefused(
        BlockConnectFailure.notProven,
        'notProven',
        "The way to the service at $path $at is not proven to be the account's own: $each $failed.",
      );
    }
  }
  return path;
}

/// How relays reach the services of one far side.
abstract class RelayWay {
  /// The path of [service]'s socket there, once the way to it is proven the account's own.
  Future<String> prove(BlockService service, Future<void> abandoned);

  /// Whether a relay may start now to [path], which was proven before; false where it is to be proven anew, and a
  /// [BlockConnectRefused] where the far side is not to be called.
  Future<bool> stillHolds(String path);

  /// Starts a relay to [path].
  Future<PlacedRelay> start(String path, Future<void> abandoned);

  /// Starts one to [path] that waits ready.
  Future<PlacedRelay> startReady(String path, Future<void> abandoned);

  /// What a relay said on its error output.
  String wordsOf(List<int> said);
}

/// A block's way to one service over relays, one for each [open]: one of those that wait ready while it is held, or one
/// started for it.
///
/// The socket is proven once and again after a relay that brought nothing: only the account itself can change what
/// lies in a folder proven its own. It is [done] once the service is found to have left.
class RelayConnection implements BlockConnection {
  /// The connection of [machine] to [service] by the way there; `ready` is how many relays wait.
  RelayConnection(this.machine, this.service, this._way, {required ValueListenable<int> ready})
    : _ready = ReadyRelays(ready, renewAfter: _renewAfter);

  // A service may close a connection that asked nothing after 60 s.
  static const _renewAfter = Duration(seconds: 45);

  @override
  final String machine;

  @override
  final BlockService service;

  final RelayWay _way;
  final ReadyRelays _ready;
  final _done = Completer<void>();
  final _open = <RelaySocket>{};
  final _waiting = <Completer<void>>{};
  Future<String>? _proven;
  bool _ended = false;

  /// Does [work], which is told once this way is let go meanwhile.
  Future<T> _whileHeld<T>(Future<T> Function(Future<void> abandoned) work) async {
    final abandoned = Completer<void>();
    if (_done.isCompleted) {
      abandoned.complete();
    } else {
      _waiting.add(abandoned);
    }
    try {
      return await work(abandoned.future);
    } finally {
      _waiting.remove(abandoned);
    }
  }

  Future<String> _prove() {
    final proving = _proven ??= _whileHeld((abandoned) => _way.prove(service, abandoned));
    return proving.then(
      (path) {
        if (!_done.isCompleted && identical(_proven, proving)) {
          _ready.hold((abandoned) => _way.startReady(path, abandoned));
        }
        return path;
      },
      onError: (Object error, StackTrace stack) {
        if (identical(_proven, proving)) _proven = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  void _proveAnew() {
    _proven = null;
    _ready.letGo();
  }

  /// Refuses a service whose way is not proven, letting it go.
  Future<void> refuseUnproven() async {
    try {
      await _prove();
    } on Object {
      close();
      rethrow;
    }
  }

  /// Refuses a service that is not there, letting the way go. Only that: any other fault is told by the open it meets.
  Future<void> refuseAbsent() async {
    try {
      await _proveOrLetGo();
    } on BlockConnectRefused catch (refused) {
      if (refused.failure == BlockConnectFailure.absent) rethrow;
    }
  }

  Future<String> _proveOrLetGo() async {
    try {
      return await _prove();
    } on BlockConnectRefused catch (refused) {
      if (refused.failure == BlockConnectFailure.absent) close();
      rethrow;
    }
  }

  void _refuseLetGo() {
    if (_done.isCompleted) throw unreachableService('The way to ${service.socket} on $machine was let go.');
  }

  @override
  Future<Socket> open() async {
    _refuseLetGo();
    var path = await _proveOrLetGo();
    _refuseLetGo();
    // Taken and handed out in one step, so its end is never missed between the two.
    if (_ready.take() case final waited?) return _socketOf(waited, path);
    // Asked before each relay, the first one after a proof too.
    if (!await _way.stillHolds(path)) {
      _proveAnew();
      path = await _proveOrLetGo();
    }
    // Let go meanwhile: nothing is started for nobody.
    _refuseLetGo();
    final placed = await _whileHeld((abandoned) => _way.start(path, abandoned));
    // Let go just as it came: nobody would end it any more.
    if (_done.isCompleted) placed.relay.kill();
    _refuseLetGo();
    return _socketOf(placed, path);
  }

  RelaySocket _socketOf(PlacedRelay placed, String path) {
    late final RelaySocket socket;
    socket = RelaySocket(
      placed.relay,
      path,
      decode: _way.wordsOf,
      staysOpen: placed.place?.staysOpen,
      onEnd: ({required bool silent}) {
        _open.remove(socket);
        if (!silent || _done.isCompleted) return;
        _proveAnew();
        unawaited(_proveOrLetGo().then<void>((_) {}, onError: (Object _) {}));
      },
    );
    _open.add(socket);
    if (_ended) socket.destroy();
    return socket;
  }

  @override
  Future<void> get done => _done.future;

  /// Lets the way go: every relay that waits ready ends at once and nothing is started any more; one handed out ends
  /// with its socket, or with [end].
  @override
  void close() {
    if (_done.isCompleted) return;
    _done.complete();
    _ready.letGo();
    for (final each in _waiting) {
      each.complete();
    }
    _waiting.clear();
  }

  /// Whether it was let go and no relay of it is open any more.
  bool get isOver => _done.isCompleted && _open.isEmpty;

  /// Lets the way go and ends every relay still open, as when the window closes or the machine is let go.
  void end() {
    _ended = true;
    close();
    for (final each in _open.toList()) {
      each.destroy();
    }
  }
}

/// A relay's standard input and output as one socket, for a client that takes nothing else.
class RelaySocket extends Stream<Uint8List> implements Socket {
  /// Takes the relay's process, the path it is joined to and how its error output is read; `onEnd` is told once it
  /// ended, and whether that was without a byte and not by [destroy]. `staysOpen` is asked once a request for a stream
  /// is sent, and answers whether one more may stay open.
  RelaySocket(this._process, this._path, {required this._decode, this._onEnd, this._staysOpen}) {
    // A write to a relay that has gone fails here; its end is told by what it answers.
    unawaited(_process.stdin.done.then<void>((_) {}, onError: (Object _) {}));
    // Read to its end, so that a relay that says much is never held up; only the last of it is kept.
    _diagnostics = _process.stderr.forEach((bytes) {
      _said.addAll(bytes);
      if (_said.length > 8192) _said.removeRange(0, _said.length - 8192);
    })..ignore();
    unawaited(_process.exitCode.then<void>((_) => _exited = true));
  }

  final Process _process;
  final String _path;
  final String Function(List<int> said) _decode;
  final void Function({required bool silent})? _onEnd;
  final bool Function()? _staysOpen;
  final _said = <int>[];
  late final Future<void> _diagnostics;
  final _done = Completer<void>();
  StreamSubscription<List<int>>? _reading;
  bool _any = false;
  bool _exited = false;
  bool _destroyed = false;

  late final StreamController<Uint8List> _incoming = StreamController<Uint8List>(
    onListen: () {
      if (_destroyed) return;
      _reading = _process.stdout.listen(
        (bytes) {
          _any = true;
          _incoming.add(bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
        },
        onError: _incoming.addError,
        onDone: () => unawaited(_relayEnded()),
      );
    },
    onPause: () => _reading?.pause(),
    onResume: () => _reading?.resume(),
    onCancel: destroy,
  );

  Future<void> _relayEnded() async {
    if (_destroyed) return;
    if (!_any) {
      await _diagnostics.timeout(const Duration(seconds: 1), onTimeout: () {});
      if (_destroyed) return;
      final words = _decode(_said).trim();
      _incoming.addError(SocketException(words.isEmpty ? 'The relay to $_path ended without an answer.' : words));
    }
    _end(silent: !_any);
  }

  void _end({required bool silent}) {
    if (_destroyed) return;
    _destroyed = true;
    unawaited(_reading?.cancel());
    unawaited(_process.stdin.close().then<void>((_) {}, onError: (Object _) {}));
    if (!_exited) {
      _process.kill();
      // One that does not end when asked would stay behind the window.
      Timer(machineWait(const Duration(seconds: 2)), () => _exited || _process.kill(ProcessSignal.sigkill));
    }
    unawaited(_incoming.close());
    _done.complete();
    _onEnd?.call(silent: silent);
  }

  @override
  void destroy() => _end(silent: false);

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _incoming.stream.listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  Future<void> get done => _done.future;

  /// Ends what is sent; what the service still answers is read on.
  @override
  Future<void> close() => _process.stdin.close().then<void>((_) {}, onError: (Object _) {});

  // What is written once the relay ended is dropped, as a socket does.
  void _send(void Function(IOSink relay) write) {
    if (!_destroyed) write(_process.stdin);
  }

  // The head of the request sent, until it is whole; null once it was looked at.
  StringBuffer? _head = StringBuffer();

  /// Whether [data] may be sent. A block opens every socket alike, so a stream, which holds its place without end, is
  /// known only by what it asks for; one more than may stay open ends here, before the service hears of it.
  bool _maySend(List<int> data) {
    final head = _staysOpen == null ? null : _head;
    if (head == null || data.isEmpty) return !_destroyed;
    head.write(latin1.decode(data));
    final sent = head.toString();
    final end = sent.indexOf('\r\n\r\n');
    if (end < 0 && sent.length < 16 * 1024) return !_destroyed;
    _head = null;
    final asks = RegExp(r'^accept:.*text/event-stream', multiLine: true, caseSensitive: false);
    if (!asks.hasMatch(end < 0 ? sent : sent.substring(0, end)) || _staysOpen!()) return !_destroyed;
    _incoming.addError(
      SocketException('This window already keeps as many streams open there as it may, so $_path was not asked.'),
    );
    destroy();
    return false;
  }

  @override
  Encoding get encoding => _process.stdin.encoding;

  @override
  set encoding(Encoding value) => _process.stdin.encoding = value;

  @override
  void add(List<int> data) {
    if (_maySend(data)) _send((relay) => relay.add(data));
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) => _send((relay) => relay.addError(error, stackTrace));

  @override
  Future<void> addStream(Stream<List<int>> stream) => _process.stdin.addStream(stream.where(_maySend));

  @override
  Future<void> flush() => _process.stdin.flush();

  @override
  void write(Object? object) => add(encoding.encode('$object'));

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) => write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void writeln([Object? object = '']) => write('$object\n');

  @override
  InternetAddress get address => InternetAddress(_path, type: InternetAddressType.unix);

  @override
  InternetAddress get remoteAddress => address;

  @override
  int get port => 0;

  @override
  int get remotePort => 0;

  /// A pipe has none of a socket's options, so none is set.
  @override
  bool setOption(SocketOption option, bool enabled) => false;

  @override
  Uint8List getRawOption(RawSocketOption option) => throw const SocketException('A relay has no socket options.');

  @override
  void setRawOption(RawSocketOption option) => throw const SocketException('A relay has no socket options.');
}
