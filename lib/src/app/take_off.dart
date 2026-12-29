import 'dart:async';
import 'dart:convert' show jsonDecode;
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:porelo_contracts_daemon/setup.dart' show Undoable;

import '../wire/limit_factors.dart';
import 'connections.dart' show quoteForAShell;
import 'host_runs.dart';
import 'installation_run.dart' show StartEntry;
import 'machines.dart';
import 'root_way.dart';
import 'settings.dart';
import 'take_off_answer.dart';

/// Where taking Porelo off a machine has got to.
enum TakeOffStep {
  /// The machine is asked what it would lose, what goes and what stays.
  asking,

  /// The login used may not become root there, so another one is needed first.
  login,

  /// sudo wants the password there first.
  password,

  /// The answer is shown, and the person decides.
  shown,

  /// It is being taken off.
  running,

  /// Porelo is off.
  off,

  /// The machine could not be asked, or the run did not end well; the machine stays on the list.
  stopped,
}

/// Takes Porelo off one machine: asks what that means, shows it, and runs exactly what was shown.
class TakeOff extends ChangeNotifier {
  /// Takes the way to root there, and what is done once Porelo is off: [forget] gets the rows of the one account it was
  /// taken off, null for the whole machine, and answers what could not be forgotten, or null.
  /// [forgetOnly] takes it off the lists alone, where the machine may be out of reach for good; null offers no such way.
  TakeOff({
    required this.way,
    required this.forget,
    required this.rowsOf,
    this.forgetOnly,
    this.keepsIdentity,
    this.wayAs,
    this.whileItRuns,
    this.start,
  });

  /// How a program is run as root there; with [wayAs], as another login once the person named one.
  RootWay way;

  /// The way as another login; null where none can be named.
  final RootWay? Function(String login)? wayAs;

  /// The login the person named that became root there, for the machine to keep; null where none did.
  String? loginFound;

  /// Takes the machine off the lists.
  final Future<String?> Function(List<Machine>? rows) forget;

  /// The machines this window watches as one account there; asked while the account can still say so.
  final Future<List<Machine>> Function(String account) rowsOf;

  /// Takes the machine off the lists while Porelo stays on it; answers whether that was done, and what is left.
  final Future<({bool done, String? problem})> Function()? forgetOnly;

  /// Whether this computer's vault keeps the server's identity, null where that is not known; null itself for a machine
  /// porelo-host did not set up, which has none.
  final Future<bool?> Function()? keepsIdentity;

  /// Runs the taking off it is given while the window lets go of the machine; gets the rows of the one account it is for,
  /// null for the whole machine. Null runs it as it is.
  final Future<void> Function(List<Machine>? rows, Future<void> Function() run)? whileItRuns;

  /// Starts a program; null for a real one.
  final StartEntry? start;

  /// Where it has got to.
  TakeOffStep step = TakeOffStep.asking;

  /// What the machine answered last, and what the taking off is asked with; null while there is nothing to decide on.
  TakeOffShown? shown;

  /// Whether [shown] took the place of the answer the person had said yes to, so nothing was taken off.
  bool answerIsNew = false;

  /// The one account it is asked for, or null for the whole machine.
  String? onlyAccount;

  /// The machines watched as [onlyAccount].
  List<Machine> rows = const [];

  /// Whether what the answer's `undo` names is undone too.
  bool undoes = false;

  /// Whether the server's identity is kept, as [keepsIdentity] answered with the last look; null where it is not known.
  bool? identityKept;

  /// Whether the server's identity is a matter of this: only with the whole of a server.
  bool get takesIdentity => keepsIdentity != null && onlyAccount == null;

  /// What went wrong or is left, in words; null where nothing did.
  String? problem;

  /// What the machine said while it was taken off, a line each.
  final List<String> said = [];

  /// Whether only the lists forgot the machine, and Porelo is still on it.
  bool listsOnly = false;

  String? _login;
  String? _password;
  Completer<void>? _asking;
  bool _disposed = false;

  /// Whether the person may say yes now: an answer is shown that nothing blocks.
  bool get mayGo => step == TakeOffStep.shown && shown != null && shown!.answer.blocks.isEmpty;

  /// Whether the lists alone may forget it now: only where Porelo could not be taken off.
  bool get mayForgetOnly =>
      forgetOnly != null &&
      (step == TakeOffStep.stopped || step == TakeOffStep.shown && (shown?.answer.blocks.isNotEmpty ?? false));

  /// Whether undoing the firewall and the SSH settings can be chosen: they hold for every account, so never where one
  /// account alone is taken off.
  bool get mayUndo => onlyAccount == null && (shown?.answer.undo.isNotEmpty ?? false);

  List<String> get _forWhom => [
    if (onlyAccount case final account?) ...['--only-account', account],
  ];

  /// What takes Porelo off as it is shown now; null while nothing is shown.
  List<String>? get _program => switch (shown) {
    null => null,
    final shown => [
      ...['/bin/sh', packagedSetupScript, '--take-off', '--shown', shown.digest],
      ..._forWhom,
      // Only the words the script takes, never one read from the answer.
      if (undoes && mayUndo)
        for (final part in Undoable.values)
          if (shown.answer.undo.contains(part)) ...['--undo', part],
    ],
  };

  /// The command that runs on the machine as root, as a person would type it; null while no answer is shown.
  String? get line => _program?.map(quoteForAShell).join(' ');

  /// Chooses whether what can be undone is undone [too].
  void undo({required bool too}) {
    if (step != TakeOffStep.shown || !mayUndo) return;
    undoes = too;
    _changed();
  }

  /// Asks for [account] alone from here on, or for the whole machine where it is null: also once one account is done.
  Future<void> choose(String? account) async {
    if (_asking != null || step == TakeOffStep.running || step == TakeOffStep.off && onlyAccount == null) return;
    if (account != null && !Settings.isUserName(account)) {
      return _stop('"$account" cannot be the name of an account.');
    }
    onlyAccount = account;
    rows = const [];
    step = TakeOffStep.asking;
    await look();
  }

  /// Asks the machine again as [login], which is root there or may use sudo.
  Future<void> lookAs(String login) async {
    if (step != TakeOffStep.login) return;
    final as = Settings.isUserName(login) ? wayAs?.call(login) : null;
    if (as == null) {
      problem = '"$login" cannot be a login.';
      return _changed();
    }
    way = as;
    _login = login;
    await look();
  }

  /// Asks the machine what taking Porelo off means, with sudo's [password] where it wanted one.
  Future<void> look({String? password}) async {
    if (_asking != null || step == TakeOffStep.running || step == TakeOffStep.off || _disposed) return;
    if (password != null) _password = password;
    final asking = _asking = Completer<void>();
    shown = null;
    answerIsNew = false;
    undoes = false;
    problem = null;
    said.clear();
    step = TakeOffStep.asking;
    _changed();
    final account = onlyAccount;
    if (account != null) rows = await rowsOf(account);
    final kept = takesIdentity ? keepsIdentity!() : null;
    final ended = await way.run(
      ['/bin/sh', packagedSetupScript, '--take-off', '--show', ..._forWhom],
      most: mostOfATakeOffAnswer,
      password: _password,
      cancelled: asking.future,
      start: start,
    );
    identityKept = await kept;
    _asking = null;
    if (_disposed || _wantsALogin(ended) || _wantsPassword(ended)) return;
    if (ended.code == 0) loginFound = _login;
    if (isOlderPorelo(ended)) return _stop(olderPorelo('to be taken off from here'));
    if (ended.code != 0) return _stop('The machine did not say what taking Porelo off means${_why(ended)}');
    _show(ended.printed);
  }

  /// Takes Porelo off as it is shown, and off the lists once it is. The machine makes its answer again first: where it
  /// is another one than the one shown, nothing runs, and the new one is shown.
  Future<void> go() async {
    final program = _program;
    if (!mayGo || program == null) return;
    problem = null;
    answerIsNew = false;
    said.clear();
    step = TakeOffStep.running;
    _changed();
    Future<void> run() => _run(program);
    try {
      await (whileItRuns?.call(onlyAccount == null ? null : rows, run) ?? run());
    } on Exception catch (error) {
      if (step == TakeOffStep.running) _stop('Porelo was not taken off: $error');
    }
  }

  Future<void> _run(List<String> program) async {
    final ended = await way.run(
      program,
      most: mostOfATakeOffAnswer,
      password: _password,
      onSaid: (line) {
        // After it the machine names no step for most of the run.
        said.add(_isAnAnswer(line) ? 'Removing Porelo’s services and packages' : line);
        if (said.length > 400) said.removeAt(0);
        _changed();
      },
      start: start,
    );
    switch (ended.code) {
      case 0:
        // The other accounts are taken off after this one, with the same password.
        if (onlyAccount == null) _password = null;
        try {
          problem = await forget(onlyAccount == null ? null : rows);
        } on Exception catch (error) {
          problem = 'Porelo is off, but the lists could not be changed: $error';
        }
        step = TakeOffStep.off;
        _changed();
      case 7:
        undoes = false;
        _show(ended.printed, problem: 'Something stands in the way now, so nothing was taken off.');
      case 8:
        undoes = false;
        answerIsNew = true;
        _show(ended.printed);
      case 75:
        // Nothing was changed, so what is shown is still to decide on: the digest guards it as before.
        problem = 'Another run is changing the machine, so nothing was changed. Try again later.';
        step = TakeOffStep.shown;
        _changed();
      default:
        if (_wantsPassword(ended)) return;
        _stop('Porelo was not taken off to the end${_why(ended)}\nThe machine stays on your list.');
    }
  }

  /// Takes the machine off the lists alone; nothing changes on it.
  Future<void> leaveTheLists() async {
    final forgetOnly = this.forgetOnly;
    if (forgetOnly == null || !mayForgetOnly) return;
    final before = step;
    step = TakeOffStep.running;
    problem = null;
    said.clear();
    listsOnly = true;
    _changed();
    ({bool done, String? problem}) left;
    try {
      left = await forgetOnly();
    } on Exception catch (error) {
      left = (done: false, problem: 'The lists could not be changed: $error');
    }
    listsOnly = left.done;
    problem = left.problem;
    step = left.done ? TakeOffStep.off : before;
    _changed();
  }

  bool _wantsALogin(RootEnded ended) {
    if (wayAs == null || !way.asksForALogin(ended)) return false;
    _password = null;
    shown = null;
    problem = _login == null ? null : 'The machine did not let $_login in.';
    step = TakeOffStep.login;
    _changed();
    return true;
  }

  bool _wantsPassword(RootEnded ended) {
    final refused = _password != null;
    if (!way.asksForPassword(ended, given: refused)) return false;
    _password = null;
    shown = null;
    problem = refused ? ended.said.split('\n').last : null;
    step = TakeOffStep.password;
    _changed();
    return true;
  }

  void _show(List<int> printed, {String? problem}) {
    try {
      shown = TakeOffShown.read(printed);
      this.problem = problem;
      step = TakeOffStep.shown;
      _changed();
    } on TakeOffUnreadable catch (unreadable) {
      _stop('${unreadable.words} Nothing was taken off.');
    }
  }

  /// Why the script [ended] as it did, to follow what did not come about: its own last word where it said one, and the
  /// last lines of the step it was at. All it printed stands under what the machine said.
  static String _why(RootEnded ended) {
    final lines = ended.said.split('\n').where((line) => line.trim().isNotEmpty && !_isAnAnswer(line)).toList();
    final own = lines.lastIndexWhere((line) => line.startsWith(_ownWords));
    if (own >= 0) lines.removeRange(own + 1, lines.length);
    final reason = own < 0
        ? null
        : lines.removeLast().substring(_ownWords.length).split('; what is wrong').first.trim();
    final step = lines.lastIndexWhere((line) => line.startsWith(RegExp(r'== | +\$ ')));
    final last = lines.sublist(max(step + 1, lines.length - 6));
    final words = switch (ended.code) {
      _ when reason != null => ': $reason.',
      null => '. The command did not start on this computer.',
      3 => '. Its setup script does not know this operating system.',
      4 => '. Its setup script did not run as root.',
      5 => '. A check failed.',
      6 => '. It runs no systemd.',
      75 => '. Another run is changing the machine. Try again later.',
      255 => '. The connection to it did not stand.',
      final code => '. It ended with $code.',
    };
    return [words, ...last].join('\n');
  }

  static const _ownWords = 'porelo-setup:';

  /// Whether [line] is what one program there answers another, such as porelo-host the setup script, and no words for a
  /// person.
  static bool _isAnAnswer(String line) {
    try {
      return jsonDecode(line) is Map;
    } on FormatException {
      return false;
    }
  }

  void _stop(String words) {
    shown = null;
    answerIsNew = false;
    problem = words.trim();
    step = TakeOffStep.stopped;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Ends asking the machine; a run that takes Porelo off goes on.
  @override
  void dispose() {
    _disposed = true;
    _password = null;
    _asking?.complete();
    super.dispose();
  }
}

/// Takes a machine Porelo was taken off from the lists of this window and of the organization.
class TakenOffLists {
  /// Takes the lists; [removeFromOrganization] answers why the organization kept the machine, or null, and is null
  /// itself where no organization is read.
  const TakenOffLists({
    required this.machines,
    required this.hostRuns,
    this.removeFromOrganization,
    this.removalLimit = const Duration(minutes: 2),
  });

  /// The machines watched.
  final Machines machines;

  /// What setting servers up kept.
  final HostRuns hostRuns;

  /// Takes a server off the organization's list.
  final Future<String?> Function(String host)? removeFromOrganization;

  /// How long the organization is waited for.
  final Duration removalLimit;

  /// Forgets [rows] alone, after Porelo was taken off the one account they are watched as: the server, its setup and
  /// every other account of it stay.
  Future<String?> account(List<Machine> rows) => _forget(rows);

  /// Forgets a whole machine: what its setup kept as [project], its entry [hostName] in the organization, and every
  /// row of it here, [machine] among them where it has one, and [others], the rows of its other accounts.
  Future<String?> whole({
    Machine? machine,
    String project = '',
    String hostName = '',
    List<Machine> others = const [],
  }) async {
    String? problem;
    if (project.isNotEmpty) {
      try {
        problem = await hostRuns.takeOffTheLists(project);
      } on Exception catch (error) {
        problem = 'What setting it up kept could not be forgotten: $error';
      }
    }
    if (hostName.isNotEmpty) {
      if (removeFromOrganization case final remove?) {
        String? refused;
        try {
          // The dialog waits on this: a removal that does not answer in time is said, and goes on by itself.
          refused = await remove(hostName).timeout(serviceWait(removalLimit));
        } on TimeoutException {
          refused = 'it did not answer in time, and may still go through: look at the list';
        } on Exception catch (error) {
          refused = '$error';
        }
        if (refused == null) {
          // What was said of the organization still naming the machine no longer holds.
          problem = null;
          hostRuns.forgetLeftBehind(project);
        } else {
          problem =
              "$hostName stays on the organization's list: $refused${refused.endsWith('.') ? '' : '.'} Remove it there "
              'with Remove the machine… on its row.';
        }
      }
    }
    final left = await _forget(rowsOfWhole(machine: machine, project: project, hostName: hostName, others: others));
    final said = [?problem, ?left].join('\n');
    return said.isEmpty ? null : said;
  }

  /// Every row here that [whole] forgets.
  List<Machine> rowsOfWhole({
    Machine? machine,
    String project = '',
    String hostName = '',
    List<Machine> others = const [],
  }) => [
    for (final each in machines.all)
      if (each == machine ||
          others.contains(each) ||
          each.kind == 'host' &&
              (project.isNotEmpty && each.hostProject == project ||
                  hostName.isNotEmpty && each.hostCard?.name == hostName))
        each,
  ];

  /// [whole], with Porelo still on the machine: not while a command on this computer works on it.
  Future<({bool done, String? problem})> only({Machine? machine, required String project, String hostName = ''}) async {
    final record = machines.settings.hostUp(project);
    if (hostRuns.of(project)?.running == true || record != null && await hostRuns.commandRuns(project, record)) {
      return (
        done: false,
        problem: 'A command on this computer still works on this machine, so it stays on the lists until that ended.',
      );
    }
    return (done: true, problem: await whole(machine: machine, project: project, hostName: hostName));
  }

  Future<String?> _forget(List<Machine> rows) async {
    for (final row in rows) {
      // This computer always has its entry, which says from now on that it has no Porelo.
      if (row.isAlwaysListed) continue;
      try {
        await machines.forget(row, withoutPorelo: true);
      } on Exception catch (error) {
        return 'This window could not forget ${row.name}, and shows it until it can: $error';
      }
    }
    return null;
  }
}
