import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:porelo_host/porelo_host.dart' show unixSocketPathLimitOnMac;

import 'desk.dart';
import 'forward_records.dart' show accountUid, isOwnDirectory;
import 'mac_sockets.dart' show chmodOwnOnly, makeOwnFolder;
import 'machines.dart';
import 'owned_process.dart';
import 'window.dart';
import 'windows_viewer.dart';

/// How the viewer is installed on this computer, where it is not: the command, and what to do without it.
typedef ViewerInstall = ({String command, String without});

/// The viewer of a view as it runs, whatever system started it.
abstract interface class RunningViewer {
  /// Its process.
  int get pid;

  /// Ends with it.
  Future<void> get ended;

  /// The last of what it said on its outputs, once it ended.
  Future<String> get lastWords;

  /// Ends it, by force where it does not end when asked, and waits for that.
  Future<void> stop();
}

/// Where the viewer reaches this window: listening from its making on, for one connection.
abstract interface class ViewDoor {
  /// How the viewer is told of it.
  String get address;

  /// Who connects.
  Stream<Socket> get arrivals;

  /// Whether [socket] is the connection of the viewer [pid]; one that cannot be told is not.
  bool isOf(Socket socket, int? pid);

  /// Listens no more and leaves nothing of it behind.
  Future<void> close();
}

/// What one view differs in between the systems this window runs on.
abstract class ViewerSystem {
  /// This computer's.
  factory ViewerSystem.here() => desk.isWindows
      ? WindowsViewer()
      : desk.isMac
      ? MacViewer()
      : LinuxViewer();

  /// For the systems here.
  ViewerSystem.base();

  /// The absolute path of the viewer, or null where it is not installed.
  String? find();

  /// How it is installed.
  ViewerInstall get install;

  /// What it is started with before its address. The clipboard stays apart, and it ends with its connection rather than
  /// asking whether to connect again: nobody is left to end it where this window was killed.
  List<String> get options => const [
    '-SecurityTypes=None',
    '-AcceptClipboard=0',
    '-SendClipboard=0',
    '-ReconnectOnError=0',
    '-AlertOnFatalError=0',
  ];

  /// Makes the way in for one view.
  Future<ViewDoor> open();

  /// Starts the viewer at [path].
  Future<RunningViewer> startViewer(String path, List<String> arguments);

  /// Starts the command that carries the screen; it ends with this window, as its input does.
  Future<Process> startCommand(List<String> line) => Process.start(line.first, line.sublist(1));

  /// Shows the viewer [pid] in front, where the system does not by itself.
  Future<void> bringToFront(int pid) async {}

  /// Lets go of what one view held of the system, once all of it was told to end.
  void release() {}
}

/// Linux: a Unix socket in the account's runtime directory.
class LinuxViewer extends ViewerSystem {
  /// Takes, for a test, the environment and what `/etc/os-release` says.
  LinuxViewer({Map<String, String>? environment, String Function()? osRelease})
    : _environment = environment ?? Platform.environment,
      _osRelease = osRelease ?? (() => File('/etc/os-release').readAsStringSync()),
      super.base();

  final Map<String, String> _environment;
  final String Function() _osRelease;

  @override
  String? find() {
    for (final folder in (_environment['PATH'] ?? '').split(':')) {
      if (!folder.startsWith('/')) continue;
      final path = '$folder/vncviewer';
      final facts = FileStat.statSync(path);
      if (facts.type == FileSystemEntityType.file && facts.mode & 0x49 != 0) return path;
    }
    return null;
  }

  @override
  ViewerInstall get install {
    String said;
    try {
      said = _osRelease();
    } on FileSystemException {
      said = '';
    }
    final names = RegExp(r'^(?:ID|ID_LIKE)="?([^"\n]*)', multiLine: true).allMatches(said).map((each) => each[1]!);
    final dnf = names.expand((each) => each.split(' ')).any(const {'fedora', 'rhel', 'centos'}.contains);
    return (command: dnf ? 'sudo dnf install tigervnc' : 'sudo apt install tigervnc-viewer', without: '');
  }

  @override
  List<String> get options => [...super.options, '-SetPrimary=0', '-SendPrimary=0'];

  @override
  Future<ViewDoor> open() async {
    final runtime = _environment['XDG_RUNTIME_DIR'] ?? '';
    return SocketDoor.under(runtime.isEmpty ? '/run/user/${accountUid()}' : runtime);
  }

  @override
  Future<RunningViewer> startViewer(String path, List<String> arguments) async =>
      ViewerProcess(await Process.start(path, arguments, environment: _environment));
}

/// macOS: a Unix socket in the folder of this window's sockets.
class MacViewer extends ViewerSystem {
  /// Takes, for a test, where the viewer is.
  MacViewer({this._viewer = '/Applications/TigerVNC.app/Contents/MacOS/vncviewer'}) : super.base();

  final String _viewer;

  @override
  String? find() => FileSystemEntity.isFileSync(_viewer) ? _viewer : null;

  @override
  ViewerInstall get install => (
    command: 'brew install --cask tigervnc',
    without: 'Without Homebrew, get it from the download page of TigerVNC, https://tigervnc.org.',
  );

  @override
  Future<ViewDoor> open() async {
    makeOwnFolder(Machine.socketFolderOnMac);
    return SocketDoor.under(Machine.socketFolderOnMac);
  }

  @override
  Future<RunningViewer> startViewer(String path, List<String> arguments) async =>
      ViewerProcess(await Process.start(path, arguments));

  // The program that starts another stays the active one there.
  @override
  Future<void> bringToFront(int pid) => Window.handFrontTo(pid);
}

/// A viewer that is a child of this window.
class ViewerProcess implements RunningViewer {
  /// Reads what [_process] says, so that it is never held up; only the last of it is kept.
  ViewerProcess(this._process) {
    void keep(List<int> bytes) {
      _said.addAll(bytes);
      if (_said.length > 8192) _said.removeRange(0, _said.length - 8192);
    }

    _read = Future.wait<void>([_process.stdout.forEach(keep), _process.stderr.forEach(keep)]).then<void>((_) {})
      ..ignore();
    unawaited(_process.stdin.close().then<void>((_) {}, onError: (Object _) {}));
  }

  final Process _process;
  final _said = <int>[];
  late final Future<void> _read;

  @override
  int get pid => _process.pid;

  @override
  Future<void> get ended => _process.exitCode;

  @override
  Future<String> get lastWords async {
    await _read.timeout(const Duration(seconds: 1), onTimeout: () {}).catchError((Object _) {});
    return utf8.decode(_said, allowMalformed: true);
  }

  @override
  Future<void> stop() => stopOwnedProcess(_process, grace: const Duration(seconds: 1));
}

/// A Unix socket alone in a folder of its own that only this account can enter.
class SocketDoor implements ViewDoor {
  SocketDoor._(this._folder, this.address, this._server);

  /// Makes one below [parent], which must be this account's alone.
  static Future<SocketDoor> under(String parent) async {
    if (!isOwnDirectory(parent)) throw FileSystemException('The folder is not yours alone', parent);
    final random = Random.secure();
    final name = [for (var i = 0; i < 6; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    final folder = Directory('$parent/porelo-view-$name');
    final path = '${folder.path}/s';
    if (utf8.encode(path).length > unixSocketPathLimitOnMac) {
      throw FileSystemException('The path is too long for a socket', path);
    }
    makeOwnFolder(folder.path);
    try {
      if (!isOwnDirectory(folder.path)) throw FileSystemException('The folder is not yours alone', folder.path);
      final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0, backlog: 1);
      if (!chmodOwnOnly(path)) {
        await server.close();
        throw FileSystemException('The socket could not be made yours alone', path);
      }
      return SocketDoor._(folder, path, server);
    } on Object {
      if (folder.existsSync()) folder.deleteSync(recursive: true);
      rethrow;
    }
  }

  final Directory _folder;
  final ServerSocket _server;

  @override
  final String address;

  @override
  Stream<Socket> get arrivals => _server;

  // Only this account can reach it.
  @override
  bool isOf(Socket socket, int? pid) => true;

  Future<void>? _closing;

  @override
  Future<void> close() => _closing ??= () async {
    try {
      await _server.close();
    } finally {
      if (_folder.existsSync()) _folder.deleteSync(recursive: true);
    }
  }();
}
