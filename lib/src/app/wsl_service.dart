import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:porelo_block/porelo_block.dart';

import '../wire/limit_factors.dart';
import 'wsl.dart';

/// Starts a relay; stood in for in tests.
typedef StartWslRelay = Future<Process> Function(String program, List<String> arguments);

/// The way from a block to a service in this computer's WSL distribution, on Windows: `porelo daemon connect` there,
/// joined to the service's socket, which is first proven the account's own. The relay checks nothing of the socket it
/// is given, so this proof is the only one.
class WslServiceWay {
  /// Takes the distribution.
  WslServiceWay(this.distribution, {Wsl? wsl, this._start = Process.start}) : _wsl = wsl ?? Wsl();

  /// The distribution's name, or empty where Windows has none.
  final String distribution;

  final Wsl _wsl;
  final StartWslRelay _start;
  int? _uid;

  /// The connection of [machine] to [service] in the distribution.
  WslConnection connection(String machine, BlockService service) => WslConnection._(machine, service, this);

  /// The uid of the account `wsl.exe` runs a program as. **Nothing is called in a distribution that does not run**,
  /// which would start it: that is refused as unreachable, in words saying why.
  Future<int> account() async {
    if (distribution.isEmpty) throw _unreachable('No WSL distribution was found on this computer.');
    if (_uid == null || !await _wsl.runs(distribution)) {
      // What was read before a stop may be another account's after it.
      _uid = null;
      if (await _wsl.whyNotNow(distribution) case final why?) throw _unreachable(why);
    }
    if (_uid case final known?) return known;
    final said = await _wsl.inside(distribution, const ['id', '-u']);
    final first = const LineSplitter().convert(said.printed).firstOrNull?.trim() ?? '';
    final uid = said.code == 0 && RegExp(r'^\d+$').hasMatch(first) ? int.tryParse(first) : null;
    if (uid == null) {
      throw _unreachable('$distribution did not say which account this window reaches there.');
    }
    return _uid = uid;
  }

  /// What runs [argv] in the distribution, as [account], with that account's runtime directory.
  Future<List<String>> commandFor(List<String> argv) async {
    // `env` would read such a first word as an option or a variable of its own.
    if (argv.first.isEmpty || argv.first.startsWith('-') || argv.first.contains('=')) {
      throw BlockRefusal('NoProgram', '"${argv.first}" names no program, so none was run.');
    }
    return Wsl.runIn(distribution, ['env', 'XDG_RUNTIME_DIR=/run/user/${await account()}', ...argv]);
  }

  /// The path of [service]'s socket, once every step of the way to it is proven the account's own; throws a
  /// [BlockConnectRefused] telling what failed otherwise.
  Future<String> prove(BlockService service) async {
    final uid = await account();
    final folders = <String>['/run/user/$uid'];
    for (final segment in service.socket.split('/')) {
      folders.add('${folders.last}/$segment');
    }
    final path = folders.removeLast();
    // `%f` is the raw mode, which no language changes; a link is told as the link it is.
    final said = await _wsl.inside(distribution, ['stat', '-c', '%f %u %n', '--', ...folders, path]);
    final facts = <String, ({int type, int mode, int uid})>{};
    for (final line in const LineSplitter().convert(said.printed)) {
      final read = RegExp(r'^([0-9a-f]+) (\d+) (/.*)$').firstMatch(line);
      if (read == null) continue;
      final raw = int.parse(read[1]!, radix: 16);
      facts[read[3]!] = (type: raw & 0xf000, mode: raw & 0xfff, uid: int.parse(read[2]!));
    }
    // Without it nothing there can be told from an account's service that is not installed.
    if (!facts.containsKey(folders.first)) {
      throw _unreachable('$distribution has no runtime directory ${folders.first}, so $path cannot be reached.');
    }
    for (final each in [...folders, path]) {
      final found = facts[each];
      if (found == null) {
        throw BlockConnectRefused(
          BlockConnectFailure.absent,
          'absent',
          'There is no service at $path in $distribution: $each is not there.',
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
          "The way to the service at $path in $distribution is not proven to be the account's own: $each $failed.",
        );
      }
    }
    return path;
  }

  static BlockConnectRefused _unreachable(String words) =>
      BlockConnectRefused(BlockConnectFailure.unreachable, 'unreachable', words);
}

/// A block's way to one service of the WSL distribution: each [open] starts a relay of its own.
///
/// The socket is proven once and again after a relay that brought nothing: only the account itself can change what
/// lies in a folder proven its own. It is [done] once the service is found to have left.
class WslConnection implements BlockConnection {
  WslConnection._(this.machine, this.service, this._way);

  @override
  final String machine;

  @override
  final BlockService service;

  final WslServiceWay _way;
  final _done = Completer<void>();
  final _open = <RelaySocket>{};
  Future<String>? _proven;

  Future<String> _prove() {
    final proving = _proven ??= _way.prove(service);
    return proving.onError<Object>((error, stack) {
      if (identical(_proven, proving)) _proven = null;
      Error.throwWithStackTrace(error, stack);
    });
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
    if (!_done.isCompleted) return;
    throw WslServiceWay._unreachable('The way to ${service.socket} on $machine was let go.');
  }

  @override
  Future<Socket> open() async {
    _refuseLetGo();
    var path = await _proveOrLetGo();
    // Asked before each relay, the first one after a proof too: the relay's start would start a stopped distribution.
    // One started again may run programs as another account, which the proof was not made for.
    if (!path.startsWith('/run/user/${await _way.account()}/')) {
      _proven = null;
      path = await _proveOrLetGo();
    }
    // Let go meanwhile: nothing is started for nobody.
    _refuseLetGo();
    final command = Wsl.relayTo(_way.distribution, socket: path);
    final Process process;
    try {
      process = await _way._start(command.first, command.sublist(1));
    } on ProcessException catch (failed) {
      throw WslServiceWay._unreachable('`${command.first}` could not be started: ${failed.message}');
    }
    late final RelaySocket socket;
    socket = RelaySocket(
      process,
      path,
      onEnd: ({required bool silent}) {
        _open.remove(socket);
        if (!silent || _done.isCompleted) return;
        _proven = null;
        unawaited(_proveOrLetGo().then<void>((_) {}, onError: (Object _) {}));
      },
    );
    _open.add(socket);
    if (_done.isCompleted && _ended) socket.destroy();
    return socket;
  }

  @override
  Future<void> get done => _done.future;

  @override
  void close() {
    if (!_done.isCompleted) _done.complete();
  }

  bool _ended = false;

  /// Whether it was let go and no relay of it is open any more.
  bool get isOver => _done.isCompleted && _open.isEmpty;

  /// Lets the way go and ends every relay still open, as when the window closes.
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
  /// Takes the relay's process and the path it is joined to; `onEnd` is told once it ended, and whether that was
  /// without a byte and not by [destroy].
  RelaySocket(this._process, this._path, {this._onEnd}) {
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
  final void Function({required bool silent})? _onEnd;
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
      final words = decodeWsl(_said).trim();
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

  @override
  Encoding get encoding => _process.stdin.encoding;

  @override
  set encoding(Encoding value) => _process.stdin.encoding = value;

  @override
  void add(List<int> data) => _send((relay) => relay.add(data));

  @override
  void addError(Object error, [StackTrace? stackTrace]) => _send((relay) => relay.addError(error, stackTrace));

  @override
  Future<void> addStream(Stream<List<int>> stream) => _process.stdin.addStream(stream);

  @override
  Future<void> flush() => _process.stdin.flush();

  @override
  void write(Object? object) => _send((relay) => relay.write(object));

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _send((relay) => relay.writeAll(objects, separator));

  @override
  void writeCharCode(int charCode) => _send((relay) => relay.writeCharCode(charCode));

  @override
  void writeln([Object? object = '']) => _send((relay) => relay.writeln(object));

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
