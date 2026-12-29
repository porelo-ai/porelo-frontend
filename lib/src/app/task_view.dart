import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:porelo_host/porelo_host.dart' show inTheLoginShell, quoteForAShell;

import '../wire/backend.dart';
import '../wire/daemon_exception.dart';
import '../wire/limit_factors.dart';
import 'desk.dart';
import 'machines.dart';
import 'owned_process.dart';
import 'ready_relays.dart';
import 'viewer_systems.dart';
import 'wsl.dart';

/// The command that carries the screen of [task] on [machine] over its input and output, or null where nothing here
/// reaches that machine: one run here would show a task of the same name on this computer. Over ssh it writes [marker]
/// as a line of its own on both outputs right before, since a login prints what it likes.
List<String>? viewCommand(Machine machine, String task, String marker) {
  if (machine.host.startsWith('-')) return null;
  final command = ['porelo', 'task', 'view', task, '--stdio'];
  if (machine.relay?.kind == 'wsl') return Wsl.runIn(machine.distribution, command);
  if (machine.needsATunnel) {
    // A machine of a host card and a Lima VM are reached over the connection the window keeps for them, never another.
    final kept = machine.isLima || (machine.hostCard != null && !desk.isWindows);
    return [
      openSsh('ssh'),
      ...machine.loginSshOptions,
      '-T',
      for (final option in [
        'BatchMode=yes',
        'ControlMaster=no',
        if (!kept) 'ControlPath=none',
        'ServerAliveInterval=${machineSeconds(15, machine: machine.name)}',
      ]) ...['-o', option],
      '--',
      machine.host,
      inTheLoginShell('echo $marker; echo $marker >&2; ${command.map(quoteForAShell).join(' ')}'),
    ];
  }
  return machine.host.isEmpty && machine.socketPath == Backend.local().socketPath ? command : null;
}

/// Why a view did not open: which part ended at once, and what it said.
@immutable
class ViewNotOpened {
  /// Takes the sentence that says which part ended, and the last of what it said.
  const ViewNotOpened(this.sentence, [this.said = '']);

  /// The most lines and characters of [said] that are kept, so that its dialog never scrolls.
  static const int mostLines = 8, mostCharacters = 400;

  /// What ended.
  final String sentence;

  /// What it said last, plain and bounded; empty where it said nothing.
  final String said;

  /// The end of [text] as it may be shown: without colors and other control characters, and bounded.
  static String shownOf(String text) {
    final plain = text
        .replaceAll(RegExp(r'\x1b(\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(\x07|\x1b\\)?)'), '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\t', ' ')
        .replaceAll(RegExp(r'[^\P{C}\n]|[\u2028\u2029]', unicode: true), '');
    final lines = [
      for (final line in plain.split('\n'))
        if (line.trim().isNotEmpty) line.trimRight(),
    ];
    final last = lines.skip(max(0, lines.length - mostLines)).join('\n');
    final runes = last.runes;
    return runes.length <= mostCharacters
        ? last
        : '…${String.fromCharCodes(runes.skip(runes.length - mostCharacters + 1))}';
  }
}

/// The views this window opened, one for each task, held from the press on View until all of it ended.
class TaskViews extends ChangeNotifier {
  /// Takes, for a test, the system's part, made anew for each view.
  TaskViews({ViewerSystem Function()? system}) : _system = system ?? ViewerSystem.here;

  final ViewerSystem Function() _system;
  final _open = <(String, String), TaskView>{};
  bool _over = false;

  /// Whether this window holds a view of [task] on [machine], one still starting included.
  bool holds(Machine machine, String task) => _open.containsKey((machine.name, task));

  /// How the viewer is installed here, or null where it is there.
  ViewerInstall? get missing {
    final system = _system();
    return system.find() == null ? system.install : null;
  }

  /// Opens a view of [task] on [machine] and completes once it ended: with why, where it ended at once. Nothing where
  /// one is held already, or the window is being left.
  Future<ViewNotOpened?> open(Machine machine, String task) async {
    if (_over || holds(machine, task)) return null;
    final view = TaskView(_system(), (marker) => viewCommand(machine, task, marker), machine: machine.name);
    _open[(machine.name, task)] = view;
    notifyListeners();
    try {
      return await view.run();
    } finally {
      _open.remove((machine.name, task));
      if (!_over) notifyListeners();
    }
  }

  /// Ends the view this window holds of [task] on [machine], where it does.
  Future<void> close(Machine machine, String task) async => _open[(machine.name, task)]?.end();

  /// Ends every view and opens none any more; completes once their processes and folders are gone.
  Future<void> letGo() async {
    _over = true;
    await Future.wait<void>([for (final view in _open.values.toList()) view.end()]);
  }
}

/// One view: a private way in, the viewer reached over it, and the command that carries the screen. When any one of
/// them ends, all of them do.
class TaskView {
  /// Takes the system's part, how the command is made for its marker, null where the machine is not reached, and the
  /// machine whose limits hold.
  TaskView(this._system, this._command, {this._machine});

  final ViewerSystem _system;
  final List<String>? Function(String marker) _command;
  final String? _machine;

  final _ending = Completer<void>();
  final _ended = Completer<void>();
  bool _begun = false;

  /// Ends it, and completes once nothing of it is left.
  Future<void> end() {
    if (!_ending.isCompleted) _ending.complete();
    return _begun ? _ended.future : Future.value();
  }

  /// Opens it and completes once all of it ended: with why, where it ended before the screen was seen.
  Future<ViewNotOpened?> run() async {
    _begun = true;
    final held = _Held();
    try {
      return await _run(held);
    } on ProcessException catch (failed) {
      return ViewNotOpened('`${failed.executable}` could not be started:', ViewNotOpened.shownOf(failed.message));
    } on OSError catch (failed) {
      return ViewNotOpened('This computer made no way to the viewer:', ViewNotOpened.shownOf('$failed'));
    } on IOException catch (failed) {
      return ViewNotOpened('This computer made no way to the viewer:', ViewNotOpened.shownOf('$failed'));
    } finally {
      await held.letGo();
      _system.release();
      _ended.complete();
    }
  }

  Future<ViewNotOpened?> _run(_Held held) async {
    final random = Random.secure();
    final marker =
        'porelo-${[for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join()}';
    final line = _command(marker);
    final path = _system.find();
    if (line == null || path == null) return null;
    final door = held.door = await _system.open();
    if (_ending.isCompleted) return null;

    final arrived = Completer<Socket>();
    int? viewerPid;
    held.arriving = door.arrivals.listen((socket) {
      if (arrived.isCompleted || _ending.isCompleted || !door.isOf(socket, viewerPid)) return socket.destroy();
      held.connection = socket;
      arrived.complete(socket);
      // One connection alone: from here on nothing listens.
      unawaited(door.close().catchError((Object _) {}));
    });
    final viewer = held.viewer = await _system.startViewer(path, [..._system.options, door.address]);
    viewerPid = viewer.pid;
    await Future.any([
      arrived.future,
      viewer.ended,
      _ending.future,
      Future<void>.delayed(machineWait(const Duration(seconds: 30))),
    ]);
    if (_ending.isCompleted) return null;
    if (!arrived.isCompleted) {
      // Asked to end first, so that one that hangs says what it has to say too.
      await viewer.stop();
      return _notOpened('The viewer ended before it was connected', await viewer.lastWords);
    }
    final connection = await arrived.future;
    await door.close();
    unawaited(_system.bringToFront(viewer.pid));

    final overSsh = line.last.contains(marker);
    final relay = held.relay = WatchedRelay(await _system.startCommand(line), marker: overSsh ? marker : null);
    if (_ending.isCompleted) return null;
    var seen = false;
    String? refused;
    final login = Timer(machineWait(const Duration(seconds: 30), machine: _machine), () {
      relay.refuse(const Disconnected('The login did not finish in time.', reason: DisconnectionReason.timedOut));
    });
    try {
      final relayOver = Completer<void>();
      relay
        ..whenOver(relayOver.complete)
        ..login
            .then<void>((_) {}, onError: (Object why) => refused = why is Disconnected ? why.message : '$why')
            .whenComplete(login.cancel)
            .ignore();
      final fromTheScreen = connection
          .addStream(
            relay.stdout.map((bytes) {
              seen = true;
              return bytes;
            }),
          )
          .then<void>((_) {});
      final toTheCommand = held.toTheCommand = relay.stdin.addStream(connection);
      final first = await Future.any([
        relayOver.future.then((_) => _Part.command),
        fromTheScreen.then((_) => _Part.command, onError: (Object _) => _Part.viewer),
        toTheCommand.then((_) => _Part.viewer, onError: (Object _) => _Part.command),
        viewer.ended.then((_) => _Part.viewer),
        _ending.future.then((_) => _Part.window),
      ]);
      if (first != _Part.command) return null;
      // Its end may be known before the last of what it wrote was read.
      await fromTheScreen.timeout(const Duration(seconds: 1), onTimeout: () {}).catchError((Object _) {});
      if (seen) return null;
    } finally {
      login.cancel();
    }
    final all = await relay.lastWords;
    final code = await relay.exitCode.timeout(
      machineWait(const Duration(seconds: 2)),
      onTimeout: () {
        relay.kill();
        return relay.exitCode;
      },
    );
    final at = overSsh ? all.lastIndexOf(marker) : -1;
    // What a login printed is not the command's. Without the marker the command never ran: then ssh's own words are
    // shown where ssh failed, which its code says, and else only why the login was not waited for.
    final said = switch (at) {
      _ when !overSsh => all,
      >= 0 => all.substring(at + marker.length),
      _ => refused ?? (code == 255 ? all : ''),
    };
    return _notOpened('The command that opens it ended at once', said, code);
  }

  static ViewNotOpened _notOpened(String what, String said, [int? code]) {
    final shown = ViewNotOpened.shownOf(said);
    if (shown.isNotEmpty) return ViewNotOpened('$what and said:', shown);
    return ViewNotOpened('$what and said nothing${code == null ? '' : ' (exit code $code)'}.');
  }
}

enum _Part { viewer, command, window }

/// What one view holds, let go of together.
class _Held {
  ViewDoor? door;
  StreamSubscription<Socket>? arriving;
  RunningViewer? viewer;
  Socket? connection;
  WatchedRelay? relay;

  /// What the viewer sends, on its way to the command: its input is closed only after it.
  Future<void>? toTheCommand;

  Future<void> letGo() async {
    connection?.destroy();
    await Future.wait<void>([
      for (final step in <Future<void>? Function()>[() => door?.close(), () => viewer?.stop(), _stop])
        Future<void>.sync(() => step()).catchError((Object _) {}),
    ]);
    unawaited(arriving?.cancel());
  }

  /// The command ends with its input, and so does what it reached in the task; only one that does not is told to.
  Future<void> _stop() async {
    final relay = this.relay;
    if (relay == null) return;
    Future<void> close([Object? _]) => relay.stdin.close();
    (toTheCommand ?? Future<void>.value()).then<void>(close, onError: close).ignore();
    try {
      await relay.exitCode.timeout(machineWait(const Duration(seconds: 1)));
    } on TimeoutException {
      await stopOwnedProcess(relay, grace: const Duration(seconds: 1));
    }
  }
}
