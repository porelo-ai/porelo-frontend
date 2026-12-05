import 'package:flutter/foundation.dart' show immutable;

import '../machines.dart';
import '../connections.dart' show inTheLoginShell;
import '../../wire/limit_factors.dart';

/// What an attempt to start a daemon came back with.
@immutable
class Started {
  /// Constructor taking whether it ran and what it said.
  const Started({required this.went, required this.words});

  /// Whether ssh ran the line and it came back without complaint.
  ///
  /// **Not whether a daemon is now serving.** Only connecting says that, which is why a start is
  /// always followed by a trial: a line that ran cleanly and left nothing listening is exactly
  /// what a missing binary or a socket already taken looks like from here.
  final bool went;

  /// What came back, as it came.
  final String words;
}

/// The line that would start a daemon on [machine].
///
/// Shown to somebody before they agree to it and run unchanged afterwards, so that what was
/// agreed to is what happens.
///
/// **A unit first, the binary only if there is none.** Socket activation is supervised, comes
/// back after a reboot and owns its socket; `setsid` is none of those and is here because the
/// package ships no unit yet. The fallback is deliberately loud about which one ran.
List<String> startCommand(Machine machine) => machine.host.startsWith('-')
    ? throw ArgumentError('A machine’s ssh address must not start with a dash.')
    : machine.isThisComputer
    // This computer's own daemon: the same lines, in this user's login shell, with no login.
    ? <String>['sh', '-c', inTheLoginShell(startScript)]
    : <String>[
        openSsh('ssh'),
        ...machine.loginSshOptions,
        '-n',
        if (machine.kind != 'host') ...<String>['-o', 'BatchMode=yes'],
        '-o',
        'ConnectTimeout=${machineSeconds(10, machine: machine.name)}',
        machine.host,
        inTheLoginShell(startScript),
      ];

/// What is run at the far end. Held apart so a scenario can say what was asked of the machine.
///
/// `porelod.service` is a user unit the package installs and does not enable, so starting it is
/// one call and a daemon that is restarted on failure. **Not `porelod.socket`**: there is none,
/// and there will not be one — the JDK offers no way to adopt a listening descriptor systemd
/// bound, which is Porelo's own note rather than a guess from here.
///
/// The last line says nothing and changes nothing; it reports. A user service lives as long as
/// that user has a session on the machine, and with no lingering the daemon goes when the last
/// one ends. The forward this interface holds *is* such a session, so a machine being watched
/// keeps it alive — but only for as long as it is watched, which is worth saying rather than
/// finding out.
///
/// **A unit that refuses is a failure, never a reason to run the binary behind systemd's back**,
/// and what systemd said is what the person reads. Only with no unit loaded does it start the
/// binary itself, and then it looks two seconds later: a daemon that ended at once is reported with
/// its exit code and the last it wrote, rather than as started. Two seconds is enough for one that
/// cannot read its configuration and short enough not to hold every start.
const String startScript =
    'command -v porelod >/dev/null 2>&1 || { echo "no porelod is installed there" >&2; exit 127; }; '
    r'if [ "$(systemctl --user show porelod -p LoadState --value 2>/dev/null)" = loaded ]; then '
    r'said=$(systemctl --user start porelod 2>&1) || { rc=$?; '
    r'echo "systemd refused to start porelod (exit $rc): $said" >&2; exit $rc; }; '
    'echo "started by systemd"; '
    r'else out=$(mktemp) || exit 1; setsid porelod >"$out" 2>&1 </dev/null & pid=$!; sleep 2; '
    r'if kill -0 "$pid" 2>/dev/null; then rm -f "$out"; '
    'echo "started porelod itself: there is no systemd unit for it"; '
    r'else wait "$pid"; rc=$?; '
    r'echo "porelod ended as soon as it started (exit $rc): $(tail -n 5 "$out")" >&2; '
    r'rm -f "$out"; exit 1; fi; fi; '
    r'loginctl show-user "$(id -un)" -p Linger --value 2>/dev/null | grep -qx yes || '
    r'echo "(it stops when the last session there ends: loginctl enable-linger $(id -un))"';

/// The line that would stop the daemon on [machine]: shown before anybody agrees, run unchanged
/// after, like the start.
List<String> stopCommand(Machine machine) => machine.host.startsWith('-')
    ? throw ArgumentError('A machine’s ssh address must not start with a dash.')
    : <String>[
        openSsh('ssh'),
        ...machine.loginSshOptions,
        '-n',
        if (machine.kind != 'host') ...<String>['-o', 'BatchMode=yes'],
        '-o',
        'ConnectTimeout=${machineSeconds(10, machine: machine.name)}',
        machine.host,
        inTheLoginShell(stopScript),
      ];

/// What is run at the far end to stop it: the mirror of [startScript].
///
/// **The unit first**, stopped through systemd, which is what started it. A daemon started
/// without a unit is stopped by its own pid, and only one of this account's. A machine where none
/// runs says so, and that is not a failure: what was asked for is true.
const String stopScript =
    r'if systemctl --user is-active --quiet porelod 2>/dev/null; then '
    r'said=$(systemctl --user stop porelod 2>&1) || { rc=$?; '
    r'echo "systemd refused to stop porelod (exit $rc): $said" >&2; exit $rc; }; '
    'echo "stopped by systemd"; '
    r'elif pids=$(pgrep -u "$(id -u)" -x porelod); then kill $pids && '
    'echo "stopped porelod itself: no systemd unit was running it"; '
    'else echo "no porelod was running there"; fi';

/// The line that asks a machine which uid its login account has.
///
/// A constant, like the start line: the host travels as its own argument and nothing of the
/// machine reaches the command run there.
List<String> loginUidCommand(Machine machine) => loginUidCommandAtHost(machine.host, options: machine.loginSshOptions);

/// The same line for a login known only by where it is, before there is a machine to describe.
List<String> loginUidCommandAtHost(String host, {List<String> options = const <String>[]}) => host.startsWith('-')
    ? throw ArgumentError('A machine’s ssh address must not start with a dash.')
    : <String>[
        openSsh('ssh'),
        ...options,
        '-n',
        if (options.isEmpty) ...<String>['-o', 'BatchMode=yes'],
        '-o',
        'ConnectTimeout=${machineSeconds(10)}',
        host,
        'id -u',
      ];
