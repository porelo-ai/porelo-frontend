import 'dart:async';
import 'dart:convert';

import 'package:porelo_contracts_daemon/setup.dart' show BrokenAnswer, InspectAnswer;

import 'account_setup.dart';
import 'add_machine.dart' show AddMachine;
import 'connection_trial.dart';
import 'connections.dart' show inTheLoginShell, quoteForAShell;
import 'host_keys.dart';
import 'identity.dart' show IdentityCard;
import 'installation_run.dart' show StartEntry;
import 'machine_setup.dart';
import 'machines.dart';
import 'root_way.dart';
import 'settings.dart';
import 'setup_work.dart';

/// Where adding a further user has got to.
enum FurtherUserStep {
  /// The person names the user and the machine it is watched as.
  asking,

  /// The account is there, reached, and can be watched.
  ready,
}

/// Adds a further account that runs work to a machine Porelo is on: by one more call of the setup script there, reached
/// afterwards as a machine of its own.
class FurtherUser extends SetupWork {
  /// Takes the way to root there and the [address] the new account is reached at.
  FurtherUser({
    required this.machineName,
    required this.address,
    required this.way,
    required this.setup,
    required this.taken,
    this.setAside = const <String>[],
    this.hostKeys,
    this.pin,
    this.card,
    this.trying,
    this.countKeyslots,
    this.people,
    this.raise,
    this.wayAs,
    this.start,
  });

  /// What the machine is called here.
  final String machineName;

  /// The machine as ssh takes it: a login, an address or an alias.
  final String address;

  /// How a program is run as root there; with [wayAs], as another login once the person named one.
  RootWay way;

  /// The way as another login; null where none can be named.
  final RootWay? Function(String login)? wayAs;

  /// The login the person named that became root there, for the machine to keep; null where none did.
  String? loginFound;

  /// Runs the commands as the new account, and keeps its `Host` entry.
  final MachineSetup setup;

  /// The names of the machines watched already.
  final Iterable<String> taken;

  /// The names of saved machines that cannot be read and so are on no list.
  final Iterable<String> setAside;

  /// Confirms the machine's host key; null where nothing can.
  final HostKeys? hostKeys;

  /// Where the machine is and the only host keys it is trusted with, for the new account too; null where [hostKeys]
  /// says whether its key is known.
  final HostPin? pin;

  /// Reads the person's card, whose key logs in.
  final Future<IdentityCard> Function()? card;

  /// Tries the account the way watching it will.
  final Future<Trial> Function(Machine machine)? trying;

  /// How many ways into the new account's vault there are.
  final Future<int?> Function(Machine machine)? countKeyslots;

  /// For how many people the server was set up last, by whose number its memory is shared; null where it is not known.
  final int? people;

  /// Sets the server up again for this many people; answers null, or why it was refused. Null where nothing here can.
  final Future<String?> Function(int people)? raise;

  /// Starts a program; null for a real one.
  final StartEntry? start;

  /// Where it has got to.
  FurtherUserStep step = FurtherUserStep.asking;

  /// The account asked for.
  String user = '';

  /// What the machine is called that is watched as this account.
  String name = '';

  /// Whether sudo wants the password there before it goes on.
  bool wantsPassword = false;

  /// Whether another login is needed before it goes on, since the one used may not become root there.
  bool wantsLogin = false;

  /// What the setup script says it would do for the account; empty until it was asked.
  List<String> preview = const [];

  /// What the setup script printed while it made the account.
  List<String> output = const [];

  /// For how many people the server is set up before the account is made; null where no number is raised.
  int? raisedTo;

  /// The number the server was raised to here.
  int? _raised;

  /// The machine the new account is watched as, once it answers.
  Machine? ready;

  /// Whether the new account has a vault; null while nobody said.
  bool? hasVault;

  String? _login;
  String? _password;
  String? _where;
  bool _put = false;
  bool _onlyReads = false;
  final _left = Completer<void>();

  late AccountSetup _account = _newAccount();

  /// Whether it can be left now: nothing runs, or only a question that changes nothing, which leaving ends.
  bool get mayLeave => !busy || _onlyReads;

  /// What reaching the new account did, and what `porelo doctor` found there.
  AccountSetup get account => _account;

  /// Where a server's part of Porelo keeps what it set up, there only on one that was set up as a server.
  static const serversPart = '/etc/porelo-host';

  /// How long a question that only reads waits for its answer.
  static const _readLimit = Duration(minutes: 1);

  /// The most the script may print.
  static const _most = 1024 * 1024;

  AccountSetup _newAccount() => AccountSetup(
    name: name.trim(),
    user: user.trim(),
    alias: 'porelo-${Machine.slug(name.trim())}',
    setup: setup,
    card: card,
    trying: trying,
    letIn: _letIn,
    hostKeys: pin?.keys,
    onLine: changed,
  );

  /// What makes the account: what the dialog shows, and what runs.
  List<String> get _program => ['/bin/sh', packagedSetupScript, '--user', user.trim()];

  /// The command that makes the account on the machine as root, as a person would type it; null while no user is named.
  String? get line => _userProblem == null ? _program.map(quoteForAShell).join(' ') : null;

  String? get _userProblem {
    if (user.trim().isEmpty) return '';
    if (!Settings.isUserName(user.trim())) return 'A user name has small letters, digits, "_" and "-" only.';
    if (user.trim() == 'root') return 'Work never runs as root.';
    return null;
  }

  /// Why this cannot go on yet, or null.
  String? get problem {
    if (user.trim().isEmpty || name.trim().isEmpty) return '';
    if (_userProblem case final why?) return why;
    if (taken.any((each) => Machine.slug(each) == Machine.slug(name.trim()))) {
      return 'A machine of this name is on your list already.';
    }
    return AddMachine.whyNotBeside(setAside, name.trim());
  }

  /// Names what is asked for; what was shown for another user no longer counts.
  void ask({String? user, String? name}) {
    if (busy || step == FurtherUserStep.ready) return;
    this.name = name ?? this.name;
    if (user != null && user != this.user) {
      this.user = user;
      _put = false;
      preview = const [];
      output = const [];
      raisedTo = null;
      said = null;
    }
    changed();
  }

  /// Goes on as [login], which is root there or may use sudo; answers why it cannot, or null.
  String? takeLogin(String login) {
    final as = Settings.isUserName(login) ? wayAs?.call(login) : null;
    if (as == null) return '"$login" cannot be a login.';
    way = as;
    _login = login;
    _password = null;
    wantsLogin = false;
    return null;
  }

  /// Gives sudo's password, which stays in memory until this is over or another login is taken.
  void give(String password) {
    _password = password;
    wantsPassword = false;
  }

  /// Asks the setup script what it would do for the account, without doing it.
  Future<void> look() => _reading(true, 'Asking the machine what this would do…', () async {
    if (_userProblem case final why?) throw MachineSetupFailed(why);
    final there = await _whoIsThere();
    if (there == null) return null;
    raisedTo = _peopleAfter(there);
    final shown = await _asRoot([..._program, '--show'], reads: true);
    if (shown == null) return null;
    if (shown.code != 0) throw MachineSetupFailed(_whyNot(shown));
    preview = _lines(shown);
    return null;
  });

  /// Makes the account and connects to it. A server's number of people is raised first: refused, no account is made.
  /// Where the person was not told of that number yet, nothing runs and they are.
  Future<void> add(Future<bool> Function(HostKeyCheck check) confirm) => _reading(
    !_put,
    'Setting up ${user.trim()}…',
    () async {
      if (step == FurtherUserStep.ready) return null;
      if (problem case final why?) throw MachineSetupFailed(why);
      if (!_put) {
        output = const [];
        final there = await _whoIsThere();
        if (there == null) return null;
        final needed = _peopleAfter(there);
        final told = needed == null || needed == raisedTo;
        raisedTo = needed;
        if (!told || _left.isCompleted) return null;
        // Its key logs in as the account: without it one would stand there that nobody can reach.
        await setup.identityFromAgent(card);
        if (_left.isCompleted) return null;
        _onlyReads = false;
        changed();
        if (needed != null) {
          showProgress('Setting the server up for $needed people');
          if (await raise!(needed) case final refused?) {
            throw MachineSetupFailed('The server was not set up for $needed people, so no account was made: $refused');
          }
          _raised = needed;
          raisedTo = null;
        }
        showProgress('Making the account ${user.trim()}');
        final made = await _asRoot(_program);
        if (made == null) return null;
        output = _lines(made);
        if (made.code != 0) throw MachineSetupFailed(_whyNot(made));
        _put = true;
      }
      showProgress('Connecting as ${user.trim()}');
      final where = _where ??= await _confirmed(confirm);
      _account = _newAccount();
      ready = await _account.reach(where);
      _password = null;
      step = FurtherUserStep.ready;
      return _account.readiness;
    },
    namePhase: true,
  );

  /// Runs one action that begins with questions alone where it [reads], and can be left as long as it does.
  Future<void> _reading(bool reads, String what, Future<String?> Function() action, {bool namePhase = false}) {
    _onlyReads = reads;
    return during(what, action, namePhase: namePhase);
  }

  /// The command the person makes the new account's vault with, in a terminal.
  List<String> get vaultCommand => [
    openSsh('ssh'),
    ...withoutFarewell,
    '-t',
    _account.alias,
    inTheLoginShell('porelo vault init'),
  ];

  /// Asks whether the vault is there now; never read out of the terminal.
  Future<void> checkVault() => during('Asking the machine whether its vault is there…', () async {
    final slots = await countKeyslots?.call(ready!);
    if (slots == null) throw const MachineSetupFailed('The machine could not be asked about its vault.');
    hasVault = slots > 0;
    return hasVault! ? 'The vault is there, and it opens with the passphrase typed.' : 'There is no vault yet.';
  });

  /// Who runs work there, and whether the machine shares its memory by a number of people: only a server on Ubuntu
  /// 26.04 does. Null where sudo wants the password first.
  Future<({Set<String> accounts, bool shared})?> _whoIsThere() async {
    final said = await _asRoot(['/bin/sh', packagedSetupScript, '--inspect'], reads: true);
    if (said == null) return null;
    if (isOlderPorelo(said)) throw MachineSetupFailed(olderPorelo('to get a user from here'));
    if (said.code != 0) throw MachineSetupFailed('The machine did not say what is on it. ${_whyNot(said)}');
    final InspectAnswer answer;
    try {
      answer = InspectAnswer.fromJson(jsonDecode(utf8.decode(said.printed)));
      if (answer.v != 1) throw const FormatException();
    } on FormatException {
      throw const MachineSetupFailed('What the machine said of itself cannot be read, so nothing was done.');
    } on BrokenAnswer {
      throw const MachineSetupFailed('What the machine said of itself cannot be read, so nothing was done.');
    }
    final accounts = answer.accounts;
    if (accounts == null) {
      throw const MachineSetupFailed('The machine cannot say which accounts run work on it, so nothing was done.');
    }
    var shared = answer.system.id == 'ubuntu' && answer.system.version == '26.04';
    if (shared) {
      final server = await _asRoot([
        '/bin/sh',
        '-c',
        'if test -e $serversPart; then echo yes; else echo no; fi',
      ], reads: true);
      if (server == null) return null;
      shared = switch ((server.code, utf8.decode(server.printed, allowMalformed: true).trim())) {
        (0, 'yes') => true,
        (0, 'no') => false,
        _ => throw MachineSetupFailed('The machine did not say whether it is a server. ${_whyNot(server)}'),
      };
    }
    return (accounts: {for (final each in accounts) each.name}, shared: shared);
  }

  /// The number of people the server has to be set up for before the account is made, or null where it holds it.
  int? _peopleAfter(({Set<String> accounts, bool shared}) there) {
    if (!there.shared || there.accounts.contains(user.trim())) return null;
    final now = _raised ?? people;
    if (now == null) {
      throw const MachineSetupFailed(
        'This server shares its memory by the number of people it was set up for, and this window does not know that '
        'number, so no account is added.',
      );
    }
    final after = there.accounts.length + 1;
    if (after <= now) return null;
    if (raise == null) {
      throw MachineSetupFailed(
        'This server was set up for ${now == 1 ? 'one person' : '$now people'}, and has to be set up again for $after '
        'before the account is made. This window cannot do that, so no account is added.',
      );
    }
    return after;
  }

  /// Runs [program] as root, or answers null where sudo wants the password first. One that only [reads] ends with this
  /// or at its limit.
  Future<RootEnded?> _asRoot(List<String> program, {bool reads = false}) async {
    final ended = await way.run(
      program,
      most: _most,
      password: _password,
      cancelled: reads ? _left.future : null,
      limit: reads ? _readLimit : null,
      start: start,
    );
    if (wayAs != null && way.asksForALogin(ended)) {
      wantsLogin = true;
      if (_login != null) throw MachineSetupFailed('The machine did not let $_login in.');
      return null;
    }
    if (!way.asksForPassword(ended, given: _password != null)) {
      if (ended.code == 0) loginFound = _login;
      return ended;
    }
    final refused = _password != null;
    _password = null;
    wantsPassword = true;
    if (refused) throw MachineSetupFailed(ended.said.split('\n').last);
    return null;
  }

  /// Puts the person's key into the account's own list, as that account: root writes nothing in a folder somebody else
  /// could have changed.
  Future<void> _letIn(String publicKey) async {
    const script =
        'set -e; umask 077; cd; mkdir -p .ssh; touch .ssh/authorized_keys; '
        r'grep -qxF -- "$1" .ssh/authorized_keys || printf "\n%s\n" "$1" >> .ssh/authorized_keys';
    final done = await _asRoot([
      ...['runuser', '-l', user.trim(), '-c'],
      'sh -c ${quoteForAShell(script)} porelo ${quoteForAShell(publicKey)}',
    ]);
    if (done == null) throw const MachineSetupFailed('The machine asks for the administrator password again.');
    if (done.code != 0) throw MachineSetupFailed('Your key could not be let in for ${user.trim()}. ${_whyNot(done)}');
  }

  /// The machine's address as the new account's `Host` entry names it, once its host key is trusted.
  Future<String> _confirmed(Future<bool> Function(HostKeyCheck check) confirm) async {
    // The entry written for the account trusts these keys alone, so ssh itself refuses any other machine there.
    if (pin case final pin?) return pin.address;
    final keys = hostKeys;
    if (keys == null) throw const MachineSetupFailed('This window cannot check the SSH host key of the machine.');
    final check = await keys.check(address);
    if (check.problem case final problem?) throw MachineSetupFailed(problem);
    if (check.host.startsWith('[')) {
      throw const MachineSetupFailed('The machine answers ssh on another port than 22, which this does not reach yet.');
    }
    if (!check.known) {
      if (!await confirm(check)) {
        throw MachineSetupFailed('The SSH host key of ${check.host} was not trusted, so nothing logged in.');
      }
      await keys.accept(check);
    }
    return check.host;
  }

  static List<String> _lines(RootEnded ended) => [
    ...const LineSplitter().convert(utf8.decode(ended.printed, allowMalformed: true)),
    if (ended.said.isNotEmpty) ...ended.said.split('\n'),
  ];

  static String _whyNot(RootEnded ended) => [
    switch (ended.code) {
      null => 'The command did not start on this computer.',
      6 => 'It runs no systemd.',
      RootWay.noAnswer => 'It gave no answer in time, so nothing more is asked.',
      75 => 'Another run is changing the machine. Try again later.',
      255 => 'The connection to it did not stand.',
      final code => MachineSetup.whatTheScriptSaid(code),
    },
    if (ended.said.isNotEmpty) ended.said,
  ].join('\n');

  /// Ends a question that only reads; what changes the machine goes on.
  @override
  void dispose() {
    _password = null;
    _left.complete();
    super.dispose();
  }
}
