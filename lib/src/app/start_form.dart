import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'connections.dart' show onTheMachine, onTheMachineAsWritten;
import 'fleet_model.dart';
import 'machine_actions.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'missing_credentials.dart';
import 'operations.dart';
import 'shell_model.dart';
import 'start_agents.dart';
import 'start_refusals.dart' show SignInsNeeded;
import 'start_terminals.dart';
import 'start_work.dart';
import 'templates.dart';
import 'vault_devices.dart' show sitsAtTheMachine;

/// What the start form offers the person besides its own fields: each is null where the machine it was opened on
/// cannot do it. Every one acts on the machine the form was opened on, never on one chosen since.
class StartFormHandlers {
  /// Constructor taking each way the form can go on, the machine's name and the form's way back to a project choice.
  const StartFormHandlers({
    required this.onStart,
    required this.onKeep,
    required this.machine,
    this.thisComputer = false,
    this.checkoutsHere = false,
    this.onStoreTheCredential,
    this.onImportTheSignIn,
    this.onLogIn,
    this.onOpenWithThisDevice,
    this.onGrant,
    this.onFixInATerminal,
    this.onStoreTheMissing,
    this.onChangeProject,
  });

  /// Runs what the form asks for, and answers whether a start was sent.
  final bool Function() onStart;

  /// Keeps what is on screen as a recurring job.
  final VoidCallback onKeep;

  /// The name of the machine the form was opened on.
  final String machine;

  /// Whether that machine is this computer, where a folder picked here means something.
  final bool thisComputer;

  /// Whether that machine works in the person's own checkouts, whose subtrees the form shows: this computer, or a WSL
  /// distribution on it.
  final bool checkoutsHere;

  /// Stores the credential starting said is missing, on the machine.
  final Future<void> Function()? onStoreTheCredential;

  /// Imports the machine's own sign-in.
  final Future<void> Function()? onImportTheSignIn;

  /// Runs an agent's own login on the machine.
  final Future<void> Function(Agent agent)? onLogIn;

  /// Opens the machine's vault with this device.
  final Future<void> Function()? onOpenWithThisDevice;

  /// Gives a grant the entry names.
  final Future<void> Function(String entry)? onGrant;

  /// Opens a terminal on the machine to fix the upstream's access.
  final Future<void> Function()? onFixInATerminal;

  /// Stores on the host what its vault lacks.
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  /// Closes the form to choose another project, where the window chose the project itself.
  final VoidCallback? onChangeProject;
}

/// What a person does to start work: from a recurring job, in the selected project, again after a finished run, the
/// form and what it offers, the wizard that starts each repository's agent, and the dry run that says what a project
/// would open. It holds no state of its own: it is made where it is used, reading the machines, the form and the
/// window's answers as they are then, and asks the window only through what it is given.
class StartForm {
  /// Constructor taking the machines watched, the form, the recurring jobs, the wizard's model, the sign-ins started
  /// work was refused for and those offered after a failed start, the use cases run on one machine, the form's
  /// terminals and the operations and the window's place; then the window's ways to find a machine's tools, to say a
  /// machine is not watched yet or something in a status line, to ask why work cannot start in a waiting project, to
  /// read the host keys published, to start in the default project, to find the project on screen a task belongs to,
  /// to run what the form asks for, to show the form and the wizard, and whether it is still open.
  StartForm({
    required this.machines,
    required this.starting,
    required this.templates,
    required this.startingAgents,
    required this.signInsNeeded,
    required this.signInsAfterAFailedStart,
    required this.actions,
    required this.terminals,
    required this.operations,
    required this.shell,
    required this.toolsFor,
    required this.notWatchedYet,
    required this.say,
    required this.waitWhyNot,
    required this.publishedHostKeys,
    required this.startInDefault,
    required this.projectOf,
    required this.begin,
    required this.showForm,
    required this.showAgents,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// The start form.
  final StartWork starting;

  /// The recurring jobs.
  final Templates templates;

  /// The wizard that starts the agent each repository of a project names.
  final StartAgents startingAgents;

  /// The sign-ins a start was refused for.
  final SignInsNeeded signInsNeeded;

  /// The sign-in offered on a start that failed while its agent read not signed in, by operation.
  final Map<String, SigningIn> signInsAfterAFailedStart;

  /// The use cases run on one machine.
  final MachineActions actions;

  /// The form's terminals, and the host's offer.
  final StartTerminals terminals;

  /// Where what is run is kept, as it runs.
  final Operations operations;

  /// Where the window is, which a dry run's view is opened on.
  final ShellModel shell;

  /// The tools of a machine, made on first use.
  final MachineTools Function(Machine machine) toolsFor;

  /// Says the machine given, or the one acted on where none is given, is not watched yet, so nothing is done on it.
  final void Function([Machine? machine]) notWatchedYet;

  /// Says words in the status line of a machine, the one acted on where none is named.
  final void Function(String words, {Machine? on}) say;

  /// Why work cannot start in a project on a machine while it waits for its token, or null.
  final String? Function(Machine machine, String project) waitWhyNot;

  /// The host keys the forges published.
  final Future<List<String>> Function() publishedHostKeys;

  /// Starts work in the default project, whose repository is named first.
  final Future<void> Function() startInDefault;

  /// The project on screen a task belongs to, or null.
  final Project? Function(Task task) projectOf;

  /// Runs what the form was opened to ask for, on the machine it was opened on; answers whether a start was sent.
  final bool Function(Machine machine) begin;

  /// Shows the form with what it offers, and answers once it is closed.
  final Future<void> Function(StartFormHandlers handlers) showForm;

  /// Shows the agents' wizard with what it offers, and answers once it is closed.
  final Future<void> Function(
    StartAgents starting, {
    required Future<void> Function(Agent agent)? onLogIn,
    required Future<void> Function(MissingCredential missing)? onStoreTheMissing,
  })
  showAgents;

  /// Whether the window is still open.
  final bool Function() open;

  /// What is on the machine being acted on while it is watched, as it is at the moment asked.
  FleetModel? get _fleet => machines.watching(machines.current);

  /// Starts work from a recurring job somebody named.
  Future<void> startFromTemplate(Template job) async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final selected = fleet.selectedProject?.project;
    if (selected == null) return;
    // Its machine waits for the token: it takes nothing of the project, and would refuse the start.
    if (waitWhyNot(machines.current, selected.name) case final waits?) return fleet.say(waits);
    final why = await _takeIfCarried(selected.name, on: fleet);
    if (!open()) return;
    if (why != null) return fleet.say(why);
    final project = _listed(selected.name, on: fleet) ?? selected;
    // Open at once and read behind it: waiting for the machine first left the press unanswered.
    starting.publishedHostKeys = publishedHostKeys;
    starting.runningElsewhere = runningElsewhere(project.name);
    unawaited(starting.openFrom(fleet.backend, project, job));
    unawaited(terminals.offerWhatTheHostHas(project.name));
    await offerToStart();
  }

  /// Starts work in the selected project.
  Future<void> startWork({String? repository, VoidCallback? onChangeProject}) async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final selected = fleet.selectedProject?.project;
    if (selected == null) return;
    // In default, work starts on a repository named first: the one way, wherever it is asked for.
    if (selected.name == defaultProject) return startInDefault();
    // Its machine waits for the token: it takes nothing of the project, and would refuse the start.
    if (waitWhyNot(machines.current, selected.name) case final waits?) return fleet.say(waits);
    final why = await _takeIfCarried(selected.name, on: fleet);
    if (why != null) return fleet.say(why);
    final project = _listed(selected.name, on: fleet);
    if (project == null || !open()) return;
    // Open at once and read behind it: waiting for the machine first left the press unanswered.
    starting.publishedHostKeys = publishedHostKeys;
    starting.runningElsewhere = runningElsewhere(project.name);
    unawaited(starting.open(fleet.backend, project, repository: repository));
    unawaited(terminals.offerWhatTheHostHas(project.name));
    await offerToStart(onChangeProject: onChangeProject);
  }

  /// The machines other than [than], the one acted on unless another is named, where work of the project called [name]
  /// runs, as each last said.
  List<String> runningElsewhere(String name, {Machine? than}) => <String>[
    for (final machine in machines.all)
      if (machine != (than ?? machines.current) &&
          (machines.watching(machine)?.tasks.any((task) => task.runningWork && task.project == name) ?? false))
        machine.name,
  ];

  /// The project [name] as [on] lists it, the machine acted on unless another is named.
  Project? _listed(String name, {FleetModel? on}) {
    final fleet = on ?? _fleet;
    return fleet == null ? null : MachineActions.listed(fleet, name);
  }

  /// Takes [name] if this machine carries it and this person has not taken it yet; answers why it could not be, in
  /// words, or null. On [on], the machine acted on unless another is named.
  Future<String?> _takeIfCarried(String name, {FleetModel? on}) async {
    final fleet = on ?? _fleet;
    return fleet == null ? null : MachineActions.takeIfCarried(fleet, name);
  }

  /// Continues a finished unattended run, with what it was asked to do last time in the box.
  Future<void> continueTheWork([Task? work]) async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final task = work ?? fleet.selectedTask;
    final project = (task == null ? null : projectOf(task)) ?? fleet.selectedProject?.project;
    if (task == null || project == null) return;
    unawaited(starting.continueFrom(fleet.backend, project, task));
    await offerToStart();
  }

  /// Opens the form again on the choices of a start the machine refused once it fetched them, on the machine that
  /// refused it; does nothing while another start is being chosen, or where that machine is not watched now.
  Future<void> openAgain(Machine machine, StartPress pressed, Object refusal) async {
    if (!open() || starting.project != null || !machines.all.contains(machine)) return;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    final choices = pressed.choices;
    final project = _listed(choices.project.name, on: fleet) ?? choices.project;
    if (waitWhyNot(machine, project.name) case final waits?) return fleet.say(waits);
    starting.publishedHostKeys = publishedHostKeys;
    starting.runningElsewhere = runningElsewhere(project.name, than: machine);
    unawaited(starting.openAgain(fleet.backend, project, choices, refusal));
    unawaited(terminals.offerWhatTheHostHas(project.name));
    await offerToStart();
  }

  /// Shows the form, on the machine it was opened on and no other, and lets go of its sign-in once it is closed.
  Future<void> offerToStart({VoidCallback? onChangeProject}) async {
    // Every step around the start takes the machine the form was opened on, whichever is chosen meanwhile.
    // A form whose machine is gone starts nothing, rather than on the machine chosen meanwhile.
    final machine = starting.openedOn == null ? machines.current : terminals.startMachine;
    if (machine == null) {
      starting.close();
      return;
    }
    final vault = toolsFor(machine).vault;
    final signIn = terminals.signInOn(starting.signIn, machine);
    await showForm(
      StartFormHandlers(
        onChangeProject: onChangeProject,
        onStart: () => begin(machine),
        onKeep: _keepAsTemplate,
        onStoreTheCredential: onTheMachineAsWritten(machine, 'porelo') == null
            ? null
            : () => _storeTheCredentialToStart(machine),
        onImportTheSignIn: onTheMachineAsWritten(machine, 'porelo') == null
            ? null
            : () => terminals.importTheSignInToStart(machine),
        onLogIn: onTheMachineAsWritten(machine, 'porelo') == null
            ? null
            : (agent) => terminals.logInWithTheAgent(agent, machine),
        onOpenWithThisDevice: vault.devices.enrolledHere ? () => terminals.openWithThisDeviceToStart(machine) : null,
        onGrant: (entry) => terminals.grantToStart(entry, machine),
        onFixInATerminal: onTheMachine(machine, StartTerminals.aShell, terminal: true) == null
            ? null
            : () => terminals.fixTheUpstreamToStart(machine),
        onStoreTheMissing: reachesTheHostItself(machine)
            ? (missing) => terminals.storeTheMissingToStart(machine, missing)
            : null,
        machine: machine.name,
        thisComputer: machine.isThisComputer,
        checkoutsHere: sitsAtTheMachine(machine),
      ),
    );
    // Left however it was left: only the wait is dropped, and the sign-in goes on on the machine, which is said.
    final left = signIn.leave();
    signIn.attachHere = null;
    if (left != null && machines.all.contains(machine)) say(left, on: machine);
    starting.close();
  }

  /// Leaves the waits on sign-ins of a machine no longer watched: their connections close, and the sign-ins go on
  /// on the machine.
  void leaveTheSignInsOfForgottenMachines() {
    signInsNeeded.keepOnly((name) => machines.all.any((each) => each.name == name));
    bool forgotten(SigningIn signIn) {
      final on = signIn.on;
      return on != null && !machines.all.any((each) => identical(machines.watching(each)?.backend, on));
    }

    for (final signIn in <SigningIn>[starting.signIn, startingAgents.signing, ...signInsAfterAFailedStart.values]) {
      // Whatever is still out is left too, a start or a question among them: its late answer opens nothing.
      if (forgotten(signIn) && (signIn.out || signIn.running)) signIn.leave();
    }
  }

  /// Stores the credential starting said is missing, by the line the machine names for its
  /// provider, in a terminal there, then asks the machine again whether work can start.
  Future<void> _storeTheCredentialToStart(Machine machine) =>
      actions.storeTheCredentialToStart(machine, starting: starting, formStillOn: () => terminals.formStillOn(machine));

  /// Opens the wizard that starts the agent each repository of [name] names, on the machine acted on.
  ///
  /// **On the machine it was chosen on**, taken at the press: another chosen while that one is read changes nothing.
  Future<void> startTheAgents(String name) async {
    final machine = machines.current;
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet(machine);
    await actions.startTheAgents(
      machine,
      name,
      fleet: fleet,
      starting: startingAgents,
      signInOn: (starting) => terminals.signInOn(starting.signing, machine),
      openWizard: (starting) => showAgents(
        starting,
        onLogIn: onTheMachineAsWritten(machine, 'porelo') == null
            ? null
            : (agent) => terminals.logIn(
                agent,
                machine: machine,
                stillOpen: () => open() && machines.all.contains(machine) && starting.project != null,
                askAgain: starting.askAgain,
                stillMissing: () => starting.signInsNeeded.any((each) => each.name == agent.name),
                from: 'the wizard',
              ),
        onStoreTheMissing: reachesTheHostItself(machine)
            ? (missing) async {
                await terminals.storeOnTheHost(machine, missing);
                if (open() && machines.all.contains(machine) && starting.project != null) {
                  await starting.askAgain();
                }
              }
            : null,
      ),
    );
  }

  /// Keeps what is on screen as a recurring job.
  void _keepAsTemplate() {
    final job = starting.asTemplate;
    if (job == null) return;
    unawaited(templates.keep(job));
  }

  /// Reports what the project file opens, creating nothing.
  ///
  /// Without [repository] this is the plan every repository of the project gets; with one, that
  /// plan and what the repository adds to it.
  void checkWorkCanStart({String? repository}) {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final project = fleet.selectedProject?.project;
    if (project == null) return;
    final operation = operations.run(
      title: repository == null
          ? 'Show what ${project.name} would open'
          : 'Show what ${project.name} · $repository would open',
      machine: machines.current.name,
      output: fleet.backend.startTask(project: project.name, dryRun: true, repository: repository),
    );
    shell.openOperation(operation.id);
  }
}
