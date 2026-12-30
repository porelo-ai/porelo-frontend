import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../client/environment.dart';
import 'limit_factors.dart';
import 'daemon_connection.dart';
import 'daemon_exception.dart';

/// A relay ended before the daemon answered, retaining the transport's own verdict.
class RelayDisconnected extends Disconnected {
  /// Constructor taking the bounded diagnostic and exit status, if it arrived in time.
  const RelayDisconnected(super.message, this.exitCode);

  /// The relay's exit status, or null when it did not exit within the diagnostic deadline.
  final int? exitCode;
}

/// The relay was not started, because what it reaches is not to be called into now.
class NotNow extends Disconnected {
  /// Constructor taking why not, in words, and whether it is because what it reaches is [stopped], shows
  /// [anotherKey], was [neverSetUp] or needs [otherAccount].
  const NotNow(
    super.message, {
    this.stopped = false,
    this.anotherKey = false,
    this.neverSetUp = false,
    this.otherAccount = false,
  }) : super(reason: DisconnectionReason.setupRefused);

  /// Whether it is stopped, and a person can start it.
  final bool stopped;

  /// Whether no Porelo was ever set up there, which a person can do from the window.
  final bool neverSetUp;

  /// Whether the account a person chose there lets this window in no more, or has no Porelo any more: they may choose
  /// another one.
  final bool otherAccount;

  /// Whether it answers with another host key than the one kept for it, which a person may look at.
  final bool anotherKey;
}

/// What a connection through a relay is for, which decides the place it waits for.
class RelayUse {
  /// A single call, answered within its deadline.
  const RelayUse.call() : watch = null, long = false, follows = false;

  /// A stream, or a call that may wait long: it has no deadline to free its place by.
  const RelayUse.stream() : watch = null, long = true, follows = false;

  /// The watch [method], which holds a place of its own for as long as it runs.
  const RelayUse.watch(String method) : watch = method, long = true, follows = false;

  /// A stream without end that follows one thing among many, such as a log or a project's pull requests: it holds a
  /// place of its own while it runs, so a call never waits behind it.
  const RelayUse.follow() : watch = null, long = true, follows = true;

  /// The watch's method, or null for any other connection.
  final String? watch;

  /// Whether it follows one thing among many, without end.
  final bool follows;

  /// Whether it may hold its place without end.
  final bool long;
}

/// A place a relay's process holds while it runs.
abstract interface class RelayPlace {
  /// Gives the place back; only the first call counts.
  void leave();
}

/// Admits the processes of one relay, each to a place of its own, in turn.
abstract interface class RelayAdmission {
  /// Waits for a place for [use], or answers null once [abandoned] completed before one was given.
  Future<RelayPlace?> enter(RelayUse use, {Future<void>? abandoned});
}

/// Starts a relay's process, for a test to stand in.
typedef StartRelay = Future<Process> Function(String executable, List<String> arguments);

/// Hands out a relay's process for one use, its way in made already, or throws a [Disconnected] saying why it was not.
/// Once `abandoned` completes nobody waits for it any more.
typedef OpenRelay = Future<Process> Function(RelayUse use, Future<void>? abandoned);

/// Where a backend is.
///
/// Local and remote differ by one string - the socket path - because a remote daemon is reached
/// by forwarding its socket over SSH. **There is no second protocol, and there must never be
/// one**: where no socket can be opened, as from Windows into a WSL distribution, the same HTTP
/// runs over the standard input and output of [relay], `porelo daemon connect` on the far side,
/// which joins them to the daemon's socket.
class Backend {
  /// Path to the daemon's unix socket.
  final String socketPath;

  /// What to call this backend in the interface. Several may be reachable at once, and an action
  /// must never be ambiguous about which machine it acts on.
  final String label;

  /// Why this backend cannot be reached from here, or null. When set, nothing is opened: every
  /// call ends at once as a lost connection with these words.
  final String? notReachable;

  /// The program, and its arguments, whose standard input and output are the daemon, or null for a
  /// socket. Started as a process of its own for each connection, never through a shell.
  final List<String>? relay;

  /// Asked before each connection through [relay]: why not now, or null. A relay can start what it
  /// reaches, and this is where a WSL distribution that is stopped stays stopped.
  final Future<NotNow?> Function()? whyNotNow;

  /// Asked once a process of [relay] ended with an exit code other than 0: why nothing can answer there, where that can
  /// be told, or null, which leaves the relay's own words.
  final Future<NotNow?> Function()? whyEnded;

  /// Admits each process of [relay] to a place, or null where they are not bounded here.
  final RelayAdmission? admission;

  /// How a process of [relay] is started.
  final StartRelay startRelay;

  /// Hands out the process of [relay] in place of [startRelay] where its way in is a login, or null.
  final OpenRelay? openRelay;

  /// Constructor with the socket and how to name it.
  const Backend({
    required this.socketPath,
    required this.label,
    this.notReachable,
    this.relay,
    this.whyNotNow,
    this.whyEnded,
    this.admission,
    this.startRelay = Process.start,
    this.openRelay,
  });

  /// Opens a connection to it for [use], or says in [notReachable]'s words why there is none.
  ///
  /// Through a relay with an [admission], it first waits for a place, which is given back once the relay's process
  /// exited; once [abandoned] completes, a wait still under way ends, and nothing is started.
  Future<DaemonConnection> open({RelayUse use = const RelayUse.call(), Future<void>? abandoned}) async {
    final why = notReachable;
    if (why != null) throw Disconnected(why, reason: DisconnectionReason.setupRefused);
    final through = relay;
    if (through == null) return DaemonConnection.open(socketPath);
    final notNow = await whyNotNow?.call();
    if (notNow != null) throw notNow;
    final RelayPlace? place;
    if (admission case final admission?) {
      var gone = false;
      unawaited(abandoned?.then<void>((_) => gone = true, onError: (Object _) => gone = true));
      place = await admission.enter(use, abandoned: abandoned);
      if (place == null) {
        throw Disconnected(
          'The connection to $label was no longer wanted.',
          reason: DisconnectionReason.noLongerWanted,
        );
      }
      // Left before its place came: nothing is started for it.
      if (gone) {
        place.leave();
        throw Disconnected(
          'The connection to $label was no longer wanted.',
          reason: DisconnectionReason.noLongerWanted,
        );
      }
    } else {
      place = null;
    }
    final Process process;
    try {
      process = await (openRelay?.call(use, abandoned) ?? startRelay(through.first, through.sublist(1)));
    } on ProcessException catch (failed) {
      place?.leave();
      throw Disconnected(
        '`${through.first}` could not be started: ${failed.message}',
        reason: DisconnectionReason.relayNotStarted,
      );
    } on Object {
      place?.leave();
      rethrow;
    }
    var exited = false;
    // Its place is free only once it exited.
    unawaited(
      process.exitCode.then<void>(
        (_) {
          exited = true;
          place?.leave();
        },
        onError: (Object _) {
          exited = true;
          place?.leave();
        },
      ),
    );
    void end() {
      process.kill();
      // One that does not end when asked would keep its place for good.
      if (place != null) {
        Timer(machineWait(const Duration(seconds: 2)), () => exited || process.kill(ProcessSignal.sigkill));
      }
    }

    final lastBytes = <int>[];
    // Bound diagnostics even when a relay prints endlessly without a newline.
    final diagnostics = process.stderr.forEach((bytes) {
      lastBytes.addAll(bytes);
      if (lastBytes.length > 8192) lastBytes.removeRange(0, lastBytes.length - 8192);
    });
    Future<Disconnected>? ending;
    Future<Disconnected> ended() => ending ??= () async {
      final status = process.exitCode
          .then<int?>((code) => code)
          .timeout(const Duration(seconds: 1), onTimeout: () => null);
      await diagnostics.timeout(const Duration(seconds: 1), onTimeout: () {});
      final code = await status;
      if (code != null && code != 0 && whyEnded != null) {
        try {
          if (await whyEnded!() case final told?) return told;
        } on Object {
          // Not told, so the relay's own words stand.
        }
      }
      final words = utf8.decode(lastBytes, allowMalformed: true).trim();
      return RelayDisconnected(words.isEmpty ? 'The relay closed the connection.' : words, code);
    }();
    Stream<List<int>> incoming() async* {
      yield* process.stdout;
      throw await ended();
    }

    return DaemonConnection.over(incoming: incoming(), outgoing: process.stdin, destroy: end, whyEnded: ended);
  }

  /// The daemon on this machine.
  factory Backend.local() => Backend(socketPath: _localSocket, label: 'this machine');

  /// On Windows there is no local daemon: Porelo runs in a WSL distribution, a machine of its own. Nor is there one on
  /// macOS.
  static String get _localSocket => runtimeDirectory == null ? '' : '$runtimeDirectory/porelo/porelod.sock';

  /// This account's runtime directory, its own one under `/run/user` where none is set; null on Windows and
  /// macOS, which have none.
  ///
  /// Worked out once: the local socket is compared against every machine, and asking `id` each time ran a
  /// process on the interface's own thread. Where there is none, `id` is not asked. Only the tests set it, as they set the desk.
  static String? runtimeDirectory = runtimeDirectoryIn(Platform.environment, Platform.operatingSystem);

  /// [runtimeDirectory] on [operatingSystem], as [environment] names it, [uid] asked only where it names none.
  static String? runtimeDirectoryIn(
    Map<String, String> environment,
    String operatingSystem, {
    String Function() uid = _uid,
  }) => operatingSystem == 'windows' || operatingSystem == 'macos'
      ? null
      : setIn('XDG_RUNTIME_DIR', environment) ?? '/run/user/${uid()}';

  static String _uid() => Process.runSync('id', const ['-u']).stdout.toString().trim();
}
