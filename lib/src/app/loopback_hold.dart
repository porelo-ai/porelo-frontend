import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Being the one window in charge, over a port on the loopback address that a file names.
///
/// **A lock on a file beside the port file says who that is**: the system gives it to one process and lets it go when
/// that one ends, however it ends. The lock's file itself stays, since a start may wait for it. It needs `dart:io`
/// alone, so a test runs it in processes of its own.
class LoopbackHold {
  LoopbackHold._(this._lock, this._listening, this._portFile);

  // Held here for as long as the process runs: a file nobody refers to any more is closed, and its lock goes with it.
  static final _locks = <RandomAccessFile>{};

  final RandomAccessFile _lock;

  final ServerSocket _listening;
  final String _portFile;

  /// What the running interface says to whoever connects.
  static const String _greeting = 'porelo-frontend\n';

  /// Takes charge at [portFile], or asks whoever already has it to come forward, where `held` is null.
  ///
  /// One that listens is given [answersIn] to say so, and one that holds the lock [patience] to listen: after that it is
  /// `unsure` whether another window is there. Where [run] is given, the file is made by `mktemp` through it,
  /// readable by its owner alone.
  static Future<({LoopbackHold? held, String? unsure})> take(
    void Function() comeForward,
    String portFile, {
    required Duration answersIn,
    required Duration patience,
    Future<ProcessResult> Function(String executable, List<String> arguments)? run,
  }) async {
    final file = File(portFile);
    await file.parent.create(recursive: true);
    final waited = Stopwatch()..start();
    while (true) {
      if (await _answered(portFile, answersIn)) return (held: null, unsure: null);
      final (:lock, :why) = await _locked(File('$portFile.lock'));
      if (lock != null) {
        try {
          return (held: await _listen(lock, comeForward, file, run), unsure: null);
        } on Object {
          await _letGo(lock);
          rethrow;
        }
      }
      if (waited.elapsed >= patience) {
        return (held: null, unsure: 'no other window answered, and $portFile.lock could not be locked: $why');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  static Future<LoopbackHold> _listen(
    RandomAccessFile lock,
    void Function() comeForward,
    File file,
    Future<ProcessResult> Function(String executable, List<String> arguments)? run,
  ) async {
    final listening = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    listening.listen((from) {
      from.write(_greeting);
      unawaited(from.flush().whenComplete(from.destroy).catchError((Object _) {}));
      comeForward();
    });
    try {
      if (run != null) {
        await _writePrivately(file, '${listening.port}', run);
      } else {
        await file.writeAsString('${listening.port}', flush: true);
      }
    } on Object {
      await listening.close();
      rethrow;
    }
    return LoopbackHold._(lock, listening, file.path);
  }

  /// The lock on [file], or why it could not be had.
  static Future<({RandomAccessFile? lock, String? why})> _locked(File file) async {
    RandomAccessFile? opened;
    try {
      opened = await file.open(mode: FileMode.append);
      await opened.lock();
      _locks.add(opened);
      return (lock: opened, why: null);
    } on FileSystemException catch (refused) {
      await opened?.close();
      return (lock: null, why: refused.osError?.message ?? refused.message);
    }
  }

  static Future<void> _letGo(RandomAccessFile lock) async {
    await lock.close();
    _locks.remove(lock);
  }

  /// Stops listening, removes the file that names the port while it is this run's own, and lets go of the lock last.
  Future<void> release() async {
    final port = _listening.port;
    await _listening.close();
    try {
      final file = File(_portFile);
      if (file.readAsStringSync().trim() == '$port') file.deleteSync();
    } on FileSystemException {
      // Something else removed it. Nothing to do and nothing worth saying.
    }
    await _letGo(_lock);
  }

  /// Puts [text] at [file], readable by its owner alone from its creation on: `mktemp` makes a file with those rights,
  /// where `dart:io` could only narrow them afterwards, and it is renamed into place once written.
  static Future<void> _writePrivately(
    File file,
    String text,
    Future<ProcessResult> Function(String executable, List<String> arguments) run,
  ) async {
    final template = '${file.path}.XXXXXX';
    final made = await run('mktemp', <String>[template]);
    if (made.exitCode != 0) {
      throw ProcessException('mktemp', <String>[template], '${made.stderr}'.trim(), made.exitCode);
    }
    final own = File('${made.stdout}'.trim());
    try {
      await own.writeAsString(text, flush: true);
      await own.rename(file.path);
    } on FileSystemException {
      if (await own.exists()) await own.delete();
      rethrow;
    }
  }

  /// Whether this interface answers on the port [portFile] names. A missing file, a port nobody
  /// listens on, or one where something else answers, is a leftover.
  static Future<bool> _answered(String portFile, Duration within) async {
    final int? port;
    try {
      port = int.tryParse(File(portFile).readAsStringSync().trim());
    } on FileSystemException {
      return false;
    }
    if (port == null) return false;
    try {
      final socket = await Socket.connect(InternetAddress.loopbackIPv4, port, timeout: within);
      final said = await socket.cast<List<int>>().transform(utf8.decoder).join().timeout(within, onTimeout: () => '');
      socket.destroy();
      return said == _greeting;
    } on SocketException {
      return false;
    }
  }
}
