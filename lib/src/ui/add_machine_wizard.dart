import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/add_machine.dart';
import '../app/desk.dart';
import '../app/found_machine.dart' show FoundStanding;
import '../app/hidden_values.dart';
import '../app/lima_lines.dart';
import '../app/lima_setup.dart';
import '../app/install_run.dart' show InstallStage;
import '../app/machine_install.dart';
import '../app/machine_look.dart';
import '../app/machine_setup.dart' show MachineSetupFailed;
import '../app/machines.dart' show Machine;
import '../app/root_there.dart' show ToRoot;
import '../app/session.dart' show OpenTerminal, copyToClipboard;
import '../app/organization_server.dart';
import '../app/server_setup.dart' show IdentityWay;
import '../app/server_first_login.dart' show firstLoginCommand;
import '../app/setup_options.dart';
import '../app/wsl_answers.dart';
import 'add_machine_gets.dart';
import 'add_machine_install.dart';
import 'add_machine_machine.dart';
import 'add_machine_organization.dart';
import 'add_machine_review.dart';
import 'add_machine_use.dart';
import 'add_machine_vm.dart';
import 'add_machine_wsl.dart';
import 'field_column.dart';
import 'hidden_text.dart';
import 'other_account_dialog.dart' show OtherAccountAnswer;
import 'setup_parts.dart';
import 'tokens.dart';
import 'wizard.dart';

/// Makes the installation on a machine, by its login and how that becomes root; `password` is what `sudo` is told where
/// it asks.
typedef InstallOnMachine = MachineInstall Function(
  AddMachine adding, {
  required String login,
  required ToRoot toRoot,
  required String Function() password,
});

/// Makes the installation in a VM of this Mac: a new one with that much memory, or for null the one chosen in the setup.
typedef InstallInTheVm = MachineInstall Function(AddMachine adding, LimaSetup setup, {int? memoryGb});

/// *Add a machine*: one wizard for every machine, whose steps follow from what is answered.
class AddMachineWizard extends StatefulWidget {
  /// Constructor taking the answers so far and which computer this is.
  const AddMachineWizard({
    required this.adding,
    required this.desk,
    required this.onMachine,
    required this.inTheVm,
    this.limaSetup,
    this.organizationServer,
    this.onServer,
    this.onUnlock,
    this.openTerminal,
    this.looking = MachineLook.new,
    this.watchedVms = const <String>{},
    this.wsl,
    this.askForTheOtherAccount,
    this.left,
    this.goesOn = false,
    this.keep,
    super.key,
  });

  /// What is answered so far. It belongs to whoever opened the wizard.
  final AddMachine adding;

  /// The computer the window runs on, which names the first choice.
  final Desk desk;

  /// Makes the installation on a machine.
  final InstallOnMachine onMachine;

  /// Makes the installation in a VM of this Mac.
  final InstallInTheVm inTheVm;

  /// How the terminal for the passphrase is opened; null means a real pty.
  final OpenTerminal? openTerminal;

  /// Makes the setup of a Lima VM, on a Mac.
  final LimaSetup Function()? limaSetup;

  /// Makes the setup of an organization's server; null where this computer knows no organization.
  final OrganizationServer Function()? organizationServer;

  /// Opens a terminal on this computer running a command that logs in on a server, and returns once it ended.
  final Future<void> Function(BuildContext context, List<String> command)? onServer;

  /// Opens this computer's vault, from the token's step; null where it has none.
  final VoidCallback? onUnlock;

  /// Makes the look at a machine, by its login and what ssh is given; without the latter at this computer.
  final MachineLook Function({required String login, String? destination}) looking;

  /// The Lima VMs on the list of machines already, which are not offered again.
  final Set<String> watchedVms;

  /// The WSL of this computer and the installation in one of its distributions, on Windows.
  final WslWay? wsl;

  /// Asks which other account of a WSL distribution has the person's Porelo, and answers the machine in it.
  final Future<OtherAccountAnswer?> Function(
    BuildContext context, {
    required String name,
    required String distribution,
  })?
  askForTheOtherAccount;

  /// The setup that was left, as [keep] was given it; null where none was.
  final Map<String, Object?>? left;

  /// Whether the wizard goes on with [left] by itself, instead of offering it on its first page.
  final bool goesOn;

  /// Keeps the answers so far, so that a setup left at any step can be gone on with; null forgets them.
  final Future<void> Function(Map<String, Object?>? answers)? keep;

  @override
  State<AddMachineWizard> createState() => _AddMachineWizardState();
}

class _AddMachineWizardState extends State<AddMachineWizard> {
  late final _address = TextEditingController(text: _adding.address);
  late final _login = TextEditingController(text: _adding.login);
  late final _socket = TextEditingController(text: _adding.socket);
  late final void Function() _letGoOfTheAddress;
  AddStep _at = AddStep.where;

  AddMachine get _adding => widget.adding;

  /// The VM on this Mac, asked of Lima once its step is first shown.
  VmAnswers? _vm;

  /// The WSL distribution on Windows, asked for once its step is first shown.
  WslAnswers? _wsl;

  /// The look at the machine named, made anew once another one or another login is named.
  MachineLook? _look;

  /// The password `sudo` asks for, as typed; gone once the installation runs without it.
  final _password = TextEditingController();

  /// The installation, once it was started.
  MachineInstall? _install;

  /// The setup of an organization's server, made once its use is asked.
  OrganizationServer? _server;

  /// Whether that setup was started, so nothing answered before can change.
  bool _serverStarted = false;

  /// Whether it came so far that `porelo-host` was started.
  bool _serverRan = false;

  /// The setup that was left, while the first page offers it.
  late Map<String, Object?>? _left = widget.left;

  /// The step a setup that was left goes on at, until it is reached or the person goes another way.
  AddStep? _goesOnAt;

  /// Whether the person took the lines, to run them themselves.
  bool _taken = false;

  /// The setup gone on with, for the organization's part of it.
  Map<String, Object?>? _goneOnWith;

  /// Why the person could not take them, or null.
  String? _notTaken;

  /// Whether what is on the machine comes from the setup gone on with, so a Porelo found there is its own.
  bool _isItsOwn = false;

  bool get _asksLima => widget.desk.isMac && widget.limaSetup != null;

  /// The place that means this computer: itself on Linux, else a VM or a WSL distribution in it.
  MachinePlace get _here => widget.desk.isMac || widget.desk.isWindows ? MachinePlace.here : MachinePlace.thisLinux;

  @override
  void initState() {
    super.initState();
    _adding.addListener(_changed);
    _letGoOfTheAddress = hiddenValues.follow(() => [_address.text]);
    _adding.keep = _keep;
    if (_left != null && widget.goesOn) unawaited(Future.microtask(_goOnWithTheLeft));
  }

  @override
  void dispose() {
    _adding
      ..removeListener(_changed)
      ..keep = null;
    _letGoOfTheAddress();
    _vm
      ?..removeListener(_changed)
      ..dispose();
    _wsl
      ?..removeListener(_changed)
      ..dispose();
    _look
      ?..removeListener(_looked)
      ..dispose();
    _install
      ?..removeListener(_installed)
      ..dispose();
    if (_server case final server?) {
      server.setup.removeListener(_serverChanged);
      server.setup.access?.removeListener(_serverChanged);
      server.setup.keyChangedSinceCompared.removeListener(_keyChanged);
      server.dispose();
    }
    _address.dispose();
    _login.dispose();
    _password.dispose();
    _socket.dispose();
    super.dispose();
  }

  void _changed() {
    if (_adding.isForAnOrganization) _server?.fill(_adding);
    setState(() {});
  }

  void _serverChanged() {
    final setup = _server?.setup;
    // Once it runs, the setup of the server keeps itself, and its row opens it again.
    if (_serverStarted && !_serverRan && setup?.run != null) {
      _serverRan = true;
      _forget();
    }
    _server?.sayTo(_adding);
    _goOnWhereItStood();
  }

  /// Keeps the answers, with the step they stand at.
  Future<void> _keep() async => widget.keep?.call({
    ..._adding.kept,
    'step': _at.name,
    if (_adding.isForAnOrganization) 'identity': ?(_server?.setup.identityWay.name ?? _goneOnWith?['identity']),
    if (_adding.place == MachinePlace.here) ...{
      if (_vm case final vm?) ...{'vm': vm.vm, 'memory': vm.memory.text},
      'distribution': ?_wsl?.chosen,
    },
  });

  void _forget() => unawaited(widget.keep?.call(null));

  /// Goes on with the setup that was left: its answers are taken, and its machine is looked at anew.
  Future<void> _goOnWithTheLeft() async {
    final left = _left;
    if (left == null || !mounted) return;
    _left = null;
    _goneOnWith = left;
    if (_server case final server?) _tellWhatWasLeft(server);
    _adding.takeKept(left);
    _address.text = _adding.address;
    _login.text = _adding.login;
    _socket.text = _adding.socket;
    final to = _goesOnAt = AddStep.values.asNameMap()[left['step']];
    _isItsOwn = to == AddStep.install && _adding.setupRun != null;
    if (_adding.place != MachinePlace.here) return _go(AddStep.machine, goingOn: true);
    _go(AddStep.vm, goingOn: true);
    if (_wsl case final wsl?) return _goOnIn(wsl, left['distribution']);
    final vm = _vm;
    if (vm == null) return;
    await vm.look();
    if (!mounted || !vm.asksForAVm) return;
    vm.takeLeft('${left['vm'] ?? ''}', '${left['memory'] ?? ''}');
    // Porelo runs there already where the setup left came that far.
    if (!await vm.goOn() && !(_isItsOwn && vm.ready != null) || !mounted) return;
    _adding.system = vm.system;
    _goOnWhereItStood();
  }

  /// Goes on in the [distribution] that was chosen, where it still can be.
  Future<void> _goOnIn(WslAnswers wsl, Object? distribution) async {
    await wsl.look();
    if (!mounted || !wsl.offered.any((each) => each.name == distribution)) return;
    wsl.choose('$distribution');
    // Past this step the person had chosen a new Porelo already.
    if (_goesOnAt != AddStep.vm) wsl.setUpANewOne();
    // Porelo runs there already where the setup left came that far.
    if (!await wsl.goOn() && !(_isItsOwn && wsl.ready) || !mounted) return;
    _adding.system = wsl.system;
    _goOnWhereItStood();
  }

  /// Goes to the step a setup that was left stood at, as soon as every step before it holds again; at one that does not,
  /// the person is asked.
  void _goOnWhereItStood() {
    final to = _goesOnAt;
    if (to == null || !mounted) return;
    final look = _look;
    if (_adding.place != MachinePlace.here) {
      if (look == null || look.busy) return;
      if (_isItsOwn ? look.found == null || look.asksForTheKey : look.whyNot != null) return;
      if (!_isItsOwn && look.found?.standing == FoundStanding.runs) return;
    }
    if (_adding.isForAnOrganization) {
      _askTheOrganization();
      if (_server?.setup.accessRead == false) return;
    }
    final steps = _adding.steps;
    for (final step in steps) {
      final holds = switch (step) {
        AddStep.where => _adding.whyNotWhere == null,
        AddStep.vm || AddStep.machine => _adding.whyNotName == null,
        AddStep.use => _adding.whyNotUse == null,
        AddStep.gets => _adding.whyNotGets == null,
        // Root's login is tried anew, and the start waits for its button.
        AddStep.login || AddStep.review => false,
        _ => true,
      };
      if (step == to || !holds) {
        _goesOnAt = null;
        final starts = step == AddStep.review && _isItsOwn && !_asksForThePassword;
        return starts ? _startTheInstallation() : _go(step);
      }
    }
  }

  /// The server shows another key than the one compared: nothing was started, and it is compared anew.
  void _keyChanged() {
    final changed = _server?.setup.keyChangedSinceCompared;
    if (changed == null || !changed.value || !mounted) return;
    changed.value = false;
    _serverStarted = false;
    setState(() => _at = AddStep.login);
  }

  void _askTheOrganization() {
    if (_server != null || widget.organizationServer == null) return;
    final server = _server = widget.organizationServer!();
    _tellWhatWasLeft(server);
    server.setup.addListener(_serverChanged);
    server.setup.access?.addListener(_serverChanged);
    server.setup.keyChangedSinceCompared.addListener(_keyChanged);
    unawaited(server.setup.start());
  }

  void _tellWhatWasLeft(OrganizationServer server) {
    if (_goneOnWith?['organizationMachine'] case final String machine) {
      server.goOnWith(machine, IdentityWay.values.asNameMap()[_goneOnWith?['identity']] ?? IdentityWay.anew);
    }
  }

  Future<void> _openTheServer(OrganizationServer server) async {
    final setup = server.setup;
    final pin = await setup.pin();
    if (pin == null || !mounted) return;
    await widget.onServer?.call(
      context,
      firstLoginCommand(pin: pin.file.path, user: setup.firstLogin, address: setup.address),
    );
    // Once the terminal ends, whether the line ran is asked of root itself.
    if (mounted) await setup.tryRoot();
  }

  void _startTheServer(OrganizationServer server) {
    _serverStarted = true;
    _go(AddStep.install);
    unawaited(server.setup.prepare());
  }

  void _looked() {
    final found = _look?.found;
    if (found != null) {
      _adding
        ..system = found.answer.system
        ..runsPorelo = found.standing == FoundStanding.runs && !_isItsOwn;
    }
    _changed();
    _goOnWhereItStood();
  }

  void _installed() {
    // Asked for nothing more once Porelo is installed.
    if (_install?.moment == InstallMoment.passphrase) _password.clear();
    if (_install?.moment == InstallMoment.done) _forget();
    _changed();
  }

  bool get _asksForThePassword => _adding.place != MachinePlace.here && _look != null && _look?.mayInstall == null;

  Widget get _passwordField => TextField(
    key: const Key('sudo-password'),
    controller: _password,
    obscureText: true,
    enableSuggestions: false,
    autocorrect: false,
    onChanged: (_) => _changed(),
    decoration: InputDecoration(
      labelText: 'Password of $_loginThere',
      helperText: 'sudo on the machine asks for it. This window does not keep it.',
      border: const OutlineInputBorder(),
    ),
  );

  /// Whether what was answered can be changed after the installation started: the setup script ended badly, such as with
  /// a refusal before it changed anything, and nothing of it runs any more.
  bool get _mayAnswerAnew =>
      _adding.place != MachinePlace.here &&
      _install?.moment == InstallMoment.stopped &&
      _install?.run?.stage == InstallStage.failed;

  void _startTheInstallation() {
    final install = _install ??= switch ((_adding.place, _vm)) {
      (MachinePlace.here, _) when _wsl != null => widget.wsl!.install(
        _adding,
        distribution: _wsl!.chosen!,
        login: _loginThere,
      ),
      (MachinePlace.here, final vm?) => widget.inTheVm(
        _adding,
        vm.setup,
        memoryGb: vm.there == null ? vm.memoryGb : null,
      ),
      _ => widget.onMachine(
        _adding,
        login: _loginThere,
        toRoot: switch (_look) {
          MachineLook(uid: 0) => ToRoot.isRoot,
          MachineLook(mayInstall: null) => ToRoot.sudoWithPassword,
          _ => ToRoot.sudo,
        },
        password: () => _password.text,
      ),
    }..addListener(_installed);
    _go(AddStep.install);
    unawaited(install.goOn());
  }

  void _lookAtTheMachine() {
    final here = _adding.place == MachinePlace.thisLinux;
    final login = here ? widget.desk.environment['USER'] ?? '' : _adding.login;
    final destination = here ? null : '$login@${_adding.address}';
    if (_look case final look? when look.login == login && look.destination == destination) return;
    _look
      ?..removeListener(_looked)
      ..dispose();
    // Typed for the login before, at the machine before.
    _password.clear();
    final look = _look = widget.looking(login: login, destination: destination)..addListener(_looked);
    unawaited(look.look());
  }

  /// The machine Porelo was found running on, as this window watches it.
  Machine _found(MachineLook look) => look.destination == null
      ? Machine(name: _adding.name, socketPath: '/run/user/${look.uid}/porelo/porelod.sock')
      : Machine(
          name: _adding.name,
          socketPath: Machine.endpointFor(_adding.name),
          host: look.destination!,
          remoteSocket: '/run/user/${look.uid}/porelo/porelod.sock',
        );

  /// The person's account on the machine.
  String get _loginThere => switch (_adding.place) {
    MachinePlace.here => _wsl?.user ?? _vm?.setup.user ?? '',
    MachinePlace.thisLinux => widget.desk.environment['USER'] ?? '',
    _ => _adding.login,
  };

  String? get _vmWords => switch (_vm) {
    null => _wsl == null ? null : 'the WSL distribution ${_wsl?.chosen} on $_computer',
    VmAnswers(:final there?) => 'the VM $there on $_computer',
    final vm => 'a new VM on $_computer with ${vm.memoryGb} GB of memory',
  };

  String get _computer => widget.desk.isMac ? 'this Mac' : 'this computer';

  /// The line that runs there, as root.
  String get _lines {
    try {
      if (_vm case final vm? when _adding.place == MachinePlace.here) return _linesOnThisMac(vm).join(' &&\n');
      return 'sh porelo-setup.sh ${SetupOptions.of(_adding, login: _loginThere).arguments().join(' ')}';
    } on MachineSetupFailed catch (failed) {
      return failed.message;
    }
  }

  List<String> _linesOnThisMac(VmAnswers vm) => linesOnThisMac(
    _adding,
    vm: vm.vm,
    isNew: vm.there == null,
    options: SetupOptions.of(_adding, login: _loginThere),
  );

  /// Copies the lines for a person who runs them themselves; the first reads the VM's definition from where it is
  /// written here.
  Future<void> _takeTheLines(VmAnswers vm) async {
    final String lines;
    setState(() => _notTaken = null);
    try {
      lines = _linesOnThisMac(vm).join(' &&\n');
    } on MachineSetupFailed {
      return;
    }
    if (vm.there == null && vm.memoryGb != null) {
      final failed = await vm.setup.writeDefinition(vm.setup.definition(vm.memoryGb!));
      if (failed != null) {
        if (mounted) setState(() => _notTaken = failed);
        return;
      }
    }
    await copyToClipboard(lines);
    if (mounted) setState(() => _taken = true);
  }

  /// Looks at the VM the person ran the lines for: one Porelo runs in by now is added on its step.
  Future<void> _checkTheirs(VmAnswers vm) async {
    final (name, memory) = (vm.vm, vm.memory.text);
    _go(AddStep.vm, goingOn: true);
    await vm.look();
    if (!mounted || !vm.asksForAVm) return;
    vm.takeLeft(name, memory);
    await vm.lookAtIt();
  }

  void _leave() {
    if (_install == null && !_serverStarted) unawaited(_look?.dropTheKey());
    if (_at != AddStep.where && !_serverRan && _install?.moment != InstallMoment.done) unawaited(_keep());
    Navigator.of(context).pop();
  }

  void _nextFrom(WslAnswers wsl, VoidCallback next) {
    if (!mounted || _at != AddStep.vm) return;
    _adding.system = wsl.system;
    next();
  }

  /// Asks which other account of the distribution chosen has the person's Porelo, and answers the machine in it.
  Future<void> _useAnotherAccount(WslAnswers wsl, VoidCallback next) async {
    final distribution = wsl.chosen;
    if (distribution == null) return;
    final answer = await widget.askForTheOtherAccount?.call(context, name: _adding.name, distribution: distribution);
    if (!mounted || answer == null) return;
    if (answer.machine case final machine?) return _add(machine);
    if (answer.anew) await setUpANewOneIn(wsl, next: () => _nextFrom(wsl, next));
  }

  /// Answers [machine], which is added.
  void _add(Machine machine) {
    _forget();
    Navigator.of(context).pop(machine);
  }

  void _go(AddStep to, {bool goingOn = false}) {
    if (to != AddStep.install && _mayAnswerAnew) {
      _install
        ?..removeListener(_installed)
        ..dispose();
      _install = null;
      // It ended: the next one is another.
      _adding.setupRun = null;
      _isItsOwn = false;
    }
    if (!goingOn) _goesOnAt = null;
    _taken = false;
    _notTaken = null;
    if (to == AddStep.where) unawaited(_look?.dropTheKey());
    if (to == AddStep.vm && _asksLima && _vm == null) {
      final vm = _vm = VmAnswers(widget.limaSetup!(), watched: widget.watchedVms)..addListener(_changed);
      if (!goingOn) unawaited(vm.look());
    }
    if (to == AddStep.use) _askTheOrganization();
    if (_adding.isForAnOrganization) {
      if (to == AddStep.login) unawaited(_server?.reach(_adding));
      if (to == AddStep.review) _server?.choose(_adding);
      if (to == AddStep.token) {
        final token = _server!.tokenStep..addListener(_changed);
        if (token.answers == null) unawaited(token.ask(stillHere: () => mounted));
      }
    }
    if (to == AddStep.vm && widget.desk.isWindows && _wsl == null) {
      if (widget.wsl case final way?) {
        final wsl = _wsl = WslAnswers(way)..addListener(_changed);
        if (!goingOn) unawaited(wsl.look());
      }
    }
    if (to == AddStep.machine && _adding.place != MachinePlace.forwarded) _lookAtTheMachine();
    setState(() => _at = to);
    if (to != AddStep.where && !goingOn && !_serverStarted) unawaited(_keep());
  }

  @override
  Widget build(BuildContext context) {
    final steps = _adding.steps;
    final server = _adding.isForAnOrganization ? _server : null;
    final at = steps.indexOf(_at);
    final vm = _at == AddStep.vm ? _vm : null;
    final wsl = _at == AddStep.vm ? _wsl : null;
    final forwarded = _at == AddStep.machine && _adding.place == MachinePlace.forwarded;
    final look = _at == AddStep.machine && !forwarded ? _look : null;
    final why = switch (_at) {
      AddStep.where => _adding.whyNotWhere,
      AddStep.vm when vm != null && vm.asksForAVm => _adding.whyNotName ?? vm.whyNot,
      AddStep.vm when wsl != null && wsl.offered.isNotEmpty => _adding.whyNotName ?? wsl.whyNot,
      AddStep.machine => look?.whyNot ?? _adding.whyNotName,
      AddStep.use => _adding.whyNotUse,
      AddStep.gets => _adding.whyNotGets,
      AddStep.login => server?.setup.whyNotLogin,
      AddStep.review when server == null && _asksForThePassword && _password.text.isEmpty =>
        'Type the password of $_loginThere.',
      _ => null,
    };
    void next() => _go(steps[at + 1]);
    final install = _at == AddStep.install && server == null ? _install : null;
    final started = install != null && !_mayAnswerAnew || server != null && _serverStarted;
    return WizardFrame(
      title: const Text('Add a machine'),
      at: StepMarks(
        titles: <String>[for (final step in steps) step.title],
        at: at,
        // Only back: what lies ahead rests on what this step answers.
        // From the installation on, nothing answered before can change, unless the setup script refused it.
        onPressed: (index) => index < at && !started ? () => _go(steps[index]) : null,
      ),
      marksSteps: true,
      width: Sizes.startWizard,
      scrollKey: ValueKey<AddStep>(_at),
      onLeave: _leave,
      said: why,
      back: at > 0 && !started
          ? TextButton(key: const Key('wizard-back'), onPressed: () => _go(steps[at - 1]), child: const Text('Back'))
          : null,
      buttons: Wrap(
        spacing: Space.small,
        children: <Widget>[
          if (install?.moment != InstallMoment.done)
            TextButton(
              key: const Key('wizard-leave'),
              onPressed: _leave,
              child: Text(server != null && _serverStarted ? 'Leave' : 'Cancel'),
            ),
          if (forwarded)
            FilledButton(
              key: const Key('wizard-add'),
              onPressed: why == null ? () => _add(Machine(name: _adding.name, socketPath: _adding.socket)) : null,
              child: const Text('Add it'),
            )
          else if (server != null && _at == AddStep.login)
            ?loginButton(server, onNext: next)
          else if (server != null && _at == AddStep.install)
            ?organizationInstallButton(server, onNext: next, onKey: () => _go(AddStep.login))
          else if (_at == AddStep.token)
            FilledButton(key: const Key('wizard-finish'), onPressed: _leave, child: const Text('Finish'))
          else if (install != null)
            ?installButton(install, onDone: _add)
          else if (_at == AddStep.review && _taken)
            FilledButton(
              key: const Key('setup-check-again'),
              onPressed: () => unawaited(_checkTheirs(_vm!)),
              child: const Text('Check again'),
            )
          else if (_at == AddStep.review)
            FilledButton(
              key: const Key('wizard-install'),
              onPressed: why != null
                  ? null
                  : server == null
                  ? _startTheInstallation
                  : () => _startTheServer(server),
              child: const Text('Install Porelo'),
            )
          else if (look != null)
            ?_machineButton(look, why, next)
          else if (wsl != null)
            ?wslButton(
              wsl,
              _adding,
              why: why,
              next: () => _nextFrom(wsl, next),
              onAdd: (machine) => Navigator.of(context).pop(machine),
              onOtherAccount: () => unawaited(_useAnotherAccount(wsl, next)),
            )
          else if (vm == null)
            FilledButton(
              key: const Key('wizard-next'),
              onPressed: why == null && at + 1 < steps.length ? next : null,
              child: const Text('Next'),
            )
          else
            ?_vmButton(vm, why, next),
        ],
      ),
      children: switch (_at) {
        AddStep.where => _where(context),
        AddStep.vm when vm != null => vmPage(context, vm, _adding),
        AddStep.vm when wsl != null => wslPage(context, wsl, _adding),
        AddStep.machine when forwarded => forwardedPage(context, _adding),
        AddStep.machine when look != null => machinePage(context, look, _adding),
        AddStep.use => usePage(context, _adding, bringBack: server == null ? null : bringBack(server.setup)),
        AddStep.gets => getsPage(context, _adding),
        AddStep.login when server != null => loginPage(
          context,
          server,
          onTerminal: () => unawaited(_openTheServer(server)),
        ),
        AddStep.install when server != null => organizationInstallPage(context, server),
        AddStep.token when server != null => tokenPage(context, server, onUnlock: widget.onUnlock),
        AddStep.review => reviewPage(
          context,
          _adding,
          login: _loginThere,
          computer: _computer,
          vm: _vmWords,
          inside: _wsl?.chosen ?? 'the VM',
          changed: _adding.place == MachinePlace.here && (_wsl?.turnedSystemdOn ?? false)
              ? 'Until now only systemd was turned on in ${_wsl?.chosen}.'
              : null,
          lines: server?.line ?? _lines,
          password: server == null && _asksForThePassword ? _passwordField : null,
          onTakeLines: switch (_vm) {
            final vm? when _adding.place == MachinePlace.here => () => unawaited(_takeTheLines(vm)),
            _ => null,
          },
          taken: _taken,
          notTaken: _notTaken,
        ),
        AddStep.install when install != null => installPage(
          context,
          install,
          where: _adding.place == MachinePlace.overSsh ? _adding.name : _computer,
          makingNow: _vm?.setup.makingNow,
          password: _asksForThePassword ? _passwordField : null,
          openTerminal: widget.openTerminal,
        ),
        _ => const <Widget>[],
      },
    );
  }

  /// The button of the machine's step, or null while it is looked at.
  Widget? _machineButton(MachineLook look, String? why, VoidCallback next) {
    if (look.busy) return null;
    if (look.found?.standing == FoundStanding.runs) {
      return FilledButton(
        key: const Key('wizard-add'),
        onPressed: why == null ? () => _add(_found(look)) : null,
        child: const Text('Add it'),
      );
    }
    if (look.whyNot != null && !look.asksForTheKey) {
      return FilledButton(
        key: const Key('setup-look-again'),
        onPressed: () => unawaited(look.look()),
        child: const Text('Check again'),
      );
    }
    return FilledButton(key: const Key('wizard-next'), onPressed: why == null ? next : null, child: const Text('Next'));
  }

  /// The button of the VM's step, or null while Lima is asked.
  Widget? _vmButton(VmAnswers vm, String? why, VoidCallback next) {
    if (vm.busy) return null;
    if (vm.ready case final ready?) {
      return FilledButton(
        key: const Key('wizard-add'),
        onPressed: _adding.whyNotName == null
            ? () => _add(Machine.lima(name: _adding.name, vm: ready.vm, hostKey: ready.hostKey))
            : null,
        child: const Text('Add it'),
      );
    }
    if (!vm.asksForAVm || vm.refused) {
      return FilledButton(
        key: const Key('setup-look-again'),
        onPressed: () => unawaited(vm.refused ? vm.lookAtIt() : vm.look()),
        child: const Text('Check again'),
      );
    }
    return FilledButton(
      key: const Key('wizard-next'),
      onPressed: why != null
          ? null
          : () async {
              if (!await vm.goOn() || !mounted || _at != AddStep.vm) return;
              _adding.system = vm.system;
              next();
            },
      child: const Text('Next'),
    );
  }

  List<Widget> _where(BuildContext context) => <Widget>[
    Text(
      'Porelo runs on a Linux machine, and this window shows what happens there.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    if (_left case final left?)
      ListTile(
        key: const Key('setup-left'),
        contentPadding: EdgeInsets.zero,
        title: Text('The setup of ${left['name']} was left'),
        subtitle: Text(
          'At the step ${AddStep.values.asNameMap()[left['step']]?.title ?? AddStep.where.title}. The machine is looked at '
          'again before it goes on.',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.small,
          children: <Widget>[
            TextButton(
              key: const Key('setup-discard'),
              onPressed: () {
                setState(() => _left = null);
                _forget();
              },
              child: const Text('Discard'),
            ),
            OutlinedButton(
              key: const Key('setup-go-on'),
              onPressed: () => unawaited(_goOnWithTheLeft()),
              child: const Text('Go on with it'),
            ),
          ],
        ),
      ),
    RadioGroup<MachinePlace>(
      groupValue: _adding.place,
      onChanged: (chosen) => _adding.place = chosen ?? _adding.place,
      child: FieldColumn(
        children: <Widget>[
          Column(
            children: <Widget>[
              _place(_here, widget.desk.isMac ? 'This Mac' : 'This computer', switch (widget.desk) {
                Desk(isMac: true) =>
                  'In a VM, a small Linux computer inside this Mac, which sees none of your folders.',
                Desk(isWindows: true) => 'In WSL, the Linux inside Windows.',
                _ => 'Porelo is installed on this computer itself.',
              }),
              _place(
                MachinePlace.overSsh,
                'A machine I reach over SSH',
                'A server, or another computer in your network.',
              ),
            ],
          ),
          if (_adding.place == MachinePlace.overSsh) ...<Widget>[
            HidesFields(
              child: _field(
                const Key('machine-address'),
                _address,
                'Address',
                'Its IP address or name, or a name from your SSH settings.',
                (value) => _adding.address = value,
              ),
            ),
            _field(
              const Key('machine-login'),
              _login,
              'Login',
              'Your account there. To install Porelo, it must be root or may use sudo.',
              (value) => _adding.login = value,
            ),
          ],
          Folded(
            what: 'other ways to reach it',
            foldKey: const Key('machine-other-ways'),
            opens: _adding.place == MachinePlace.forwarded,
            child: FieldColumn(
              children: <Widget>[
                _place(
                  MachinePlace.forwarded,
                  'Something else already connects it',
                  'Another program connects its socket to this computer. This window uses that connection and leaves it '
                      'running when it closes.',
                ),
                if (_adding.place == MachinePlace.forwarded)
                  _field(
                    const Key('machine-socket'),
                    _socket,
                    'Forwarded socket',
                    'Its whole path on this computer, such as /tmp/porelod-remote.sock.',
                    (value) => _adding.socket = value,
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  ];

  Widget _place(MachinePlace place, String title, String words) => RadioListTile<MachinePlace>(
    key: Key('machine-place ${place.name}'),
    contentPadding: EdgeInsets.zero,
    value: place,
    title: Text(title),
    subtitle: Text(words),
  );

  Widget _field(
    Key key,
    TextEditingController controller,
    String label,
    String helper,
    ValueChanged<String> onChanged,
  ) => TextField(
    key: key,
    controller: controller,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 2,
      border: const OutlineInputBorder(),
    ),
  );
}
