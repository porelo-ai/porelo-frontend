import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/checkout_subtrees.dart';
import '../app/start_sources.dart';
import '../app/shown_address.dart' show saidShown;
import '../app/start_work.dart';
import '../app/templates.dart';
import 'checkout_subtrees_view.dart';
import 'choice_field.dart';
import 'reading.dart';
import 'tokens.dart';
import 'missing_credentials_view.dart';
import 'pick_a_file.dart';
import 'sign_in_panel.dart';
import 'start_sources_view.dart';
import 'wizard.dart';
import '../app/links.dart';

/// Starts work in three steps, the repository, the task and more options, and a review the work starts from.
///
/// The mode is the decision here. It is what says whether anybody is going to be there, and it
/// governs the rest of the form: a prompt belongs to an unattended run and to nothing else,
/// because the backend would accept `SHELL` with a prompt and record it — a run nobody is
/// attached to, described as one somebody is driving.
Future<bool> openStartWork(
  BuildContext context, {
  required StartWork starting,
  required bool Function() onStart,
  required VoidCallback onKeep,
  Future<void> Function()? onStoreTheCredential,
  Future<void> Function()? onImportTheSignIn,
  Future<void> Function(Agent agent)? onLogIn,
  Future<void> Function()? onOpenWithThisDevice,
  Future<void> Function(String entry)? onGrant,
  Future<void> Function()? onFixInATerminal,
  Future<void> Function(MissingCredential missing)? onStoreTheMissing,
  String machine = '',
  bool thisComputer = false,
  bool checkoutsHere = false,
  PickAFolder pickAFolder = pickFolderWithTheDesktop,
  VoidCallback? onChangeProject,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => StartWorkDialog(
        starting: starting,
        onChangeProject: onChangeProject,
        onStart: onStart,
        onKeep: onKeep,
        onStoreTheCredential: onStoreTheCredential,
        onImportTheSignIn: onImportTheSignIn,
        onLogIn: onLogIn,
        onOpenWithThisDevice: onOpenWithThisDevice,
        onGrant: onGrant,
        onFixInATerminal: onFixInATerminal,
        onStoreTheMissing: onStoreTheMissing,
        machine: machine,
        thisComputer: thisComputer,
        checkoutsHere: checkoutsHere,
        pickAFolder: pickAFolder,
      ),
    ) ??
    false;

/// The dialog itself, separated so it can be built directly in a test.
class StartWorkDialog extends StatefulWidget {
  /// Constructor taking the model and what to do with it.
  const StartWorkDialog({
    required this.starting,
    required this.onStart,
    required this.onKeep,
    this.onStoreTheCredential,
    this.onImportTheSignIn,
    this.onLogIn,
    this.onOpenWithThisDevice,
    this.onGrant,
    this.onFixInATerminal,
    this.onStoreTheMissing,
    this.machine = '',
    this.thisComputer = false,
    this.checkoutsHere = false,
    this.pickAFolder = pickFolderWithTheDesktop,
    this.onChangeProject,
    super.key,
  });

  /// Whether the work runs on this computer: only there does a folder picked here mean anything.
  final bool thisComputer;

  /// Whether the machine works in the person's own checkouts, as this computer and a WSL distribution on it do: there
  /// the form shows the subtrees of the one it starts in.
  final bool checkoutsHere;

  /// Asks the desktop for the folder a new checkout is made in.
  final PickAFolder pickAFolder;

  /// Closes the form to choose another project, where the window chose the project itself; null where the person did.
  final VoidCallback? onChangeProject;

  /// What is being started.
  final StartWork starting;

  /// Starts it, and answers whether a start was sent: the dialog closes only then.
  final bool Function() onStart;

  /// Keeps what is on screen as a recurring job under the name that was typed.
  final VoidCallback onKeep;

  /// Stores the missing credential in a terminal on the machine, then asks again; null where
  /// nothing here reaches that machine.
  final Future<void> Function()? onStoreTheCredential;

  /// Runs the machine's own import of a sign-in it found, in a terminal there, then asks again; null likewise.
  final Future<void> Function()? onImportTheSignIn;

  /// Runs the agent's own login in a terminal on the machine, then asks again; null likewise.
  final Future<void> Function(Agent agent)? onLogIn;

  /// Opens a locked vault with this device, then asks again; null where this device is not
  /// enrolled on that machine and so has nothing to open it with.
  final Future<void> Function()? onOpenWithThisDevice;

  /// Grants the authorization an entry names, in a browser, then asks again; null where not offered.
  final Future<void> Function(String entry)? onGrant;

  /// Opens a terminal on the machine to fix an upstream that refused its key, then asks again; null
  /// where nothing here reaches that machine.
  final Future<void> Function()? onFixInATerminal;

  /// Runs on the machine the command it named for a credential its vault lacks beside the agent, in a terminal
  /// there, then asks again; null where this window does not reach that machine itself.
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  /// The name of the machine the form was opened on, as the window shows it.
  final String machine;

  @override
  State<StartWorkDialog> createState() => _StartWorkDialogState();
}

class _StartWorkDialogState extends State<StartWorkDialog> {
  late final TextEditingController _prompt = TextEditingController(text: widget.starting.prompt);

  late final TextEditingController _minutes = TextEditingController(text: widget.starting.minutesText);

  late final TextEditingController _name = TextEditingController(text: widget.starting.name);

  late final TextEditingController _model = TextEditingController(text: widget.starting.model);

  bool _changingRepository = false;

  /// The repository work goes on in: where the machine still has it, continuing never moves it to another.
  late final String? _goesOnIn;

  /// What several repositories are chosen from; null for a form opened on no machine.
  late final StartSources? _sources = switch (widget.starting.openedOn) {
    final machine? => StartSources(machine),
    _ => null,
  };

  /// The subtrees of the checkout the work starts in; null where [StartWorkDialog.checkoutsHere] is not set.
  late final CheckoutSubtrees? _subtrees = widget.checkoutsHere ? CheckoutSubtrees(widget.starting) : null;

  late final Listenable _changes = Listenable.merge(<Listenable?>[widget.starting, _subtrees]);

  /// Set once to the first step, where a start from a checkout here turns out to hold subtrees.
  final _toTheSubtrees = ValueNotifier<int?>(null);

  void _showTheSubtrees() {
    if (widget.starting.checkout != null && _opensOn != 0 && (_subtrees?.rows.isNotEmpty ?? false)) {
      _toTheSubtrees.value = 0;
    }
  }

  /// Whether several repositories can be put together: never for work that has its checkout already.
  bool get _mayTakeSeveral =>
      _sources != null && widget.starting.continuing == null && widget.starting.restarting == null;

  /// Whether the first step has something to choose.
  bool get _choosesARepository {
    final starting = widget.starting;
    if (_mayTakeSeveral || starting.goneCheckout != null || starting.refusedOnStarting != null) return true;
    return starting.needsARepository && (_goesOnIn == null || starting.repository != _goesOnIn);
  }

  /// The step the dialog opens on: the task, where the repository is known or is the only one offered.
  late final int _opensOn;

  @override
  void initState() {
    super.initState();
    final starting = widget.starting;
    _goesOnIn = starting.continuing == null ? null : starting.repository;
    _opensOn = starting.inANewCheckout || starting.goneCheckout != null || starting.refusedOnStarting != null
        ? 0
        : starting.repositoryProblem == null || starting.offeredRepositories.length == 1
        ? 1
        : 0;
    _changes.addListener(_showTheSubtrees);
  }

  /// The name field, showing a suggestion that came in since, but never replacing what is being typed.
  TextEditingController _nameShown(String name) {
    if (_name.text.trim() != name) {
      _name.value = TextEditingValue(
        text: name,
        selection: TextSelection.collapsed(offset: name.length),
      );
    }
    return _name;
  }

  /// The model field, showing a default that came in since, but never replacing what is being typed.
  TextEditingController _modelShown(String model) {
    if (_model.text.trim() != model) {
      _model.value = TextEditingValue(
        text: model,
        selection: TextSelection.collapsed(offset: model.length),
      );
    }
    return _model;
  }

  /// The minutes field, showing what the model holds: set again under the open dialog, the field says it too.
  TextEditingController _minutesShown(String minutes) {
    if (_minutes.text != minutes) {
      _minutes.value = TextEditingValue(
        text: minutes,
        selection: TextSelection.collapsed(offset: minutes.length),
      );
    }
    return _minutes;
  }

  @override
  void dispose() {
    _prompt.dispose();
    _minutes.dispose();
    _name.dispose();
    _model.dispose();
    _changes.removeListener(_showTheSubtrees);
    _toTheSubtrees.dispose();
    _subtrees?.dispose();
    _sources?.dispose();
    super.dispose();
  }

  /// Whether the agent is signed in by the machine's own login, shown here: only on a machine that has them.
  bool _signsInHere(StartWork starting) {
    final signIn = starting.signIn;
    return signIn.served == true &&
        signIn.agent != null &&
        (signIn.holdsTheStart || signIn.words != null || signIn.asking);
  }

  /// Whether the agent's own login in a terminal comes first, as on a machine older than sign-ins of its own.
  bool _signsInFirst(StartWork starting) =>
      starting.needsASignIn && widget.onLogIn != null && starting.signIn.served != true;

  /// Asks the machine again on the choices as they stand, and only then starts: an answer that refuses is read on the
  /// review, whose *Change* leads to the step.
  Future<bool> _start() async {
    final starting = widget.starting;
    await starting.confirm();
    if (!mounted || !starting.ready) return false;
    if (!widget.onStart()) throw const StartHeld('nothing was sent, as this machine is not watched from here now.');
    return true;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _changes,
    builder: (context, _) {
      final starting = widget.starting;
      return Wizard(
        title: switch ((starting.continuing, starting.from)) {
          (final Task task, _) => 'Continue ${task.shown}',
          (_, final Template job) => 'Run ${job.name} in ${starting.startsIn ?? ''}',
          _ => 'Start work in ${starting.startsIn ?? ''}',
        },
        firstStep: _opensOn,
        goBackTo: _toTheSubtrees,
        given: () => starting.givenByThePerson,
        action: 'Start it',
        actionKey: const Key('start-go'),
        actionWords: () => starting.continuing == null ? 'Start it' : 'Continue it',
        start: _start,
        steps: <WizardStep>[
          WizardStep(
            title: 'Repositories',
            words: 'Which repository the work starts in, or which ones it works on together.',
            shown: () => _choosesARepository,
            check: () => starting.repositoryProblem,
            summary: () => <String>[
              if (starting.inANewCheckout)
                ...sourcesSummary(starting, _sources, machine: widget.machine)
              else if (!starting.needsARepository)
                'This machine names no repository of the project to choose.'
              else
                starting.repository ?? 'None is chosen yet.',
              if (_subtrees case final subtrees?) ...subtreesSummary(subtrees),
            ],
            panel: _repositoryPanel,
          ),
          WizardStep(
            title: 'The task',
            words: 'Who works on it, how you take part, and what to ask for.',
            // With a credential given, what the machine holds may be that one: its step stays within reach to take it
            // back, and holds the start itself.
            check: () => starting.credentials.isEmpty ? starting.taskProblem : starting.givenProblem,
            summary: _taskSummary,
            panel: _taskPanel,
          ),
          WizardStep(
            title: 'More options',
            words: 'More credentials, and keeping these choices to start again. Nothing here is needed.',
            check: () => starting.credentials.isEmpty ? null : starting.machineProblem,
            summary: () => <String>[
              if (starting.credentials.isEmpty) 'No credential beyond what its project gives it.',
              for (final given in starting.credentials.entries) '${given.key} for ${given.value}',
            ],
            panel: _morePanel,
          ),
        ],
      );
    },
  );

  /// What is started, for the review: every choice of the step, and what starting costs where it starts all the same.
  List<String> _taskSummary() {
    final starting = widget.starting;
    final agent = starting.chosenAgent;
    final named = agent == null ? starting.agentToRun : _nameOf(agent);
    return <String>[
      if (starting.continuing case final task?) 'Goes on with ${task.shown}' else 'Name: ${starting.name}',
      if (named == null)
        'Agent: none yet'
      else
        'Agent: $named${starting.machineChose ? ', as the machine chooses' : ''}',
      'Model: ${starting.model.isEmpty ? 'the default' : starting.model}',
      if (starting.mode case final mode?) _modeWords(mode),
      if (starting.takesAPrompt) ...<String>[
        'Asked to: ${starting.prompt.trim()}',
        'At most ${starting.minutesText} minutes',
      ],
      ?starting.whatItWouldCost,
    ];
  }

  /// The project work starts in, with the way to another where the window chose it.
  List<Widget> _projectRow(BuildContext context) => <Widget>[
    if (widget.onChangeProject case final change? when widget.starting.continuing == null)
      Padding(
        padding: const EdgeInsets.only(bottom: Space.normal),
        child: Wrap(
          spacing: Space.small,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text('Project', style: Theme.of(context).textTheme.labelLarge),
            Text(widget.starting.project?.name ?? 'not read', key: const Key('start-project-chosen')),
            TextButton(
              key: const Key('start-project-change'),
              onPressed: () {
                Navigator.of(context).pop(false);
                change();
              },
              child: const Text('change'),
            ),
          ],
        ),
      ),
  ];

  Widget _repositoryPanel(BuildContext context) {
    final starting = widget.starting;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ..._projectRow(context),
        if (starting.goneCheckout case final gone?) _GoneCheckout(starting: starting, gone: gone),
        if (starting.refusedOnStarting case final refused?) _RefusedOnStarting(starting: starting, words: refused),
        if (_mayTakeSeveral)
          StartSourcesPanel(
            starting: starting,
            sources: _sources!,
            machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
            thisComputer: widget.thisComputer,
            pickAFolder: widget.pickAFolder,
            onStoreTheMissing: widget.onStoreTheMissing,
            oneRepository: _oneRepository(context),
          )
        else if (!starting.belongsToTheGoneCheckout)
          _oneRepository(context),
      ],
    );
  }

  Widget _oneRepository(BuildContext context) {
    final starting = widget.starting;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (!starting.needsARepository)
          const Text('This machine names no repository of the project to choose.')
        else ...<Widget>[
          Text('Which repository', style: Theme.of(context).textTheme.labelLarge),
          if (starting.openedForRepository != null && !_changingRepository)
            Wrap(
              spacing: Space.small,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(starting.repository!, key: const Key('start-repository-chosen')),
                TextButton(
                  key: const Key('start-repository-change'),
                  onPressed: () => setState(() => _changingRepository = true),
                  child: const Text('Change'),
                ),
              ],
            )
          else
            _WhichRepository(starting: starting),
          if (_subtrees case final subtrees?)
            CheckoutSubtreesView(
              subtrees: subtrees,
              machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
              onStoreTheMissing: widget.onStoreTheMissing,
            ),
        ],
      ],
    );
  }

  Widget _taskPanel(BuildContext context) {
    final starting = widget.starting;
    final continuing = starting.continuing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (continuing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.normal),
            child: Text(
              'What it was asked to do last time is below. Continuing means asking '
              'for something more, so it is here to be edited rather than sent as '
              'it stands.',
              key: const Key('start-continuing'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (starting.apartFromElsewhere case final apart?)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.normal),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.normal),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(Radii.small),
              ),
              child: Text(apart, key: const Key('start-apart-from-elsewhere')),
            ),
          ),
        if (starting.problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.normal),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.normal),
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Sizes.divider),
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(Radii.small),
              ),
              child: Text(starting.problem!, key: const Key('start-problem')),
            ),
          ),
        if (starting.mayAskWhetherAgain)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.normal),
            child: OutlinedButton.icon(
              key: const Key('start-ask-whether-again'),
              onPressed: () => starting.askAgain(),
              icon: const Icon(Icons.refresh, size: Sizes.rowIcon),
              label: const Text('Ask again whether work can start'),
            ),
          ),
        ..._projectRow(context),
        // What a start needs comes first, above the fold: a sign-in nobody saw was why a
        // new person started a shell where the agent said "Not logged in".
        // On a machine with sign-ins of its own: its own login, waited on here.
        if (_signsInHere(starting))
          SignInPanel(signingIn: starting.signIn, onOpenTheVault: widget.onOpenWithThisDevice),
        if (_signsInFirst(starting))
          _SignInFirst(
            starting: starting,
            onLogIn: widget.onLogIn!,
            onStoreTheCredential: widget.onStoreTheCredential,
            onImportTheSignIn: widget.onImportTheSignIn,
          ),
        // Answered before anything is created, and shown before the button. Three of
        // its outcomes are different actions — choose a provider, store a secret,
        // unlock the vault — and sending somebody to the wrong one costs more than
        // saying nothing would.
        if (starting.readiness != null &&
            !starting.readiness!.ready &&
            !_signsInFirst(starting) &&
            !(starting.signIn.served == true && starting.signIn.heldByCanStart) &&
            !starting.readinessIsAboutTheName &&
            !starting.readinessIsAboutTheRepository &&
            // Said on the first step, on the row of each directory.
            !((_subtrees?.rows.isNotEmpty ?? false) &&
                starting.readiness!.outcome == StartOutcome.sourcesRefused)) ...<Widget>[
          _NotReady(
            starting: starting,
            onStoreTheCredential: widget.onStoreTheCredential,
            onImportTheSignIn: widget.onImportTheSignIn,
            onGrant: widget.onGrant,
            onLogIn: widget.onLogIn,
            onOpenWithThisDevice: widget.onOpenWithThisDevice,
            onFixInATerminal: widget.onFixInATerminal,
          ),
          const SizedBox(height: Space.normal),
        ],
        // Beside the start, never in its way: what the vault lacks beside the agent holds nothing back.
        if (starting.readiness?.missing case final missing? when missing.isNotEmpty) ...<Widget>[
          MissingCredentials(
            missing: missing,
            machine: widget.machine.isEmpty ? 'The machine' : widget.machine,
            onStore: widget.onStoreTheMissing,
          ),
          const SizedBox(height: Space.normal),
        ],
        // Required, and filled in from the repository.
        if (continuing == null) ...<Widget>[
          const SizedBox(height: Space.wide),
          TextField(
            key: const Key('start-name'),
            controller: _nameShown(starting.name),
            decoration: InputDecoration(
              labelText: 'A name for this run',
              border: const OutlineInputBorder(),
              helperText:
                  'Filled in from the repository; change it if you like. It names '
                  'this piece of work and its container on the machine.',
              errorText: starting.nameProblem,
            ),
            onChanged: starting.callIt,
          ),
        ],
        const SizedBox(height: Space.wide),
        Text('Which agent', style: Theme.of(context).textTheme.labelLarge),
        if (starting.busy)
          const Reading(words: 'Asking the machine what it has…')
        else if (starting.agents.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Space.small),
            child: Text(
              'None is installed on this machine. That is a state, not a failure, '
              'and nothing can be started until one is.',
              key: Key('start-no-agents'),
            ),
          )
        else
          DropdownButtonFormField<String>(
            key: const Key('start-agent'),
            initialValue: starting.agent,
            isExpanded: true,
            itemHeight: null,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            selectedItemBuilder: (context) => <Widget>[
              Text(starting.machineMayChoose ? 'The machine chooses' : 'Choose an agent'),
              for (final agent in starting.agentsInOrder) Text(_nameOf(agent), overflow: TextOverflow.ellipsis),
            ],
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem<String>(child: Text('The machine chooses')),
              for (final agent in starting.agentsInOrder)
                DropdownMenuItem<String>(
                  value: agent.name,
                  child: StartAgentChoice(agent: agent),
                ),
            ],
            onChanged: starting.chooseAgent,
          ),
        if (starting.machineChoice case final words?)
          Padding(
            padding: const EdgeInsets.only(top: Space.tight),
            child: Text(words, key: const Key('start-machine-chose')),
          ),
        // Shown, never dropped: an agent missing from a list looks exactly like one
        // that was never installed, and only one of those is worth fixing.
        for (final failure in starting.failures.entries)
          Padding(
            padding: const EdgeInsets.only(top: Space.tight),
            child: Text(
              '${failure.key} could not be read: ${failure.value}',
              key: const Key('start-agent-failure'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        // The provider's default is filled in once the machine says which provider runs; sent only
        // when it holds one.
        const SizedBox(height: Space.normal),
        StartModelField(
          fieldKey: const Key('start-model'),
          controller: _modelShown(starting.model),
          help: starting.modelHelp,
          onChanged: starting.chooseModel,
        ),
        if (starting.modelWords case final words?)
          Padding(
            padding: const EdgeInsets.only(top: Space.tight),
            child: Text(words, key: const Key('start-model-words')),
          ),
        const SizedBox(height: Space.wide),
        Text('How you are involved', style: Theme.of(context).textTheme.labelLarge),
        _WhichMode(starting: starting),
        // Only where it belongs: a greyed box for the two ways a person drives took the
        // room the start's buttons needed on a small window.
        if (starting.takesAPrompt) ...<Widget>[
          const SizedBox(height: Space.normal),
          TextField(
            key: const Key('start-prompt'),
            controller: _prompt,
            maxLines: 4,
            minLines: 2,
            decoration: const InputDecoration(
              labelText: 'What to ask it to do',
              border: OutlineInputBorder(),
              helperText: 'It runs on its own until this is done or its time is up.',
            ),
            onChanged: starting.ask,
          ),
          const SizedBox(height: Space.normal),
          TextField(
            key: const Key('start-minutes'),
            controller: _minutesShown(starting.minutesText),
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Minutes it may run',
              border: const OutlineInputBorder(),
              helperText: 'The longest it may run: a whole number, 1 or more.',
              errorText: starting.minutesProblem,
            ),
            onChanged: starting.allowMinutes,
          ),
        ],
      ],
    );
  }

  Widget _morePanel(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      _MoreCredentials(starting: widget.starting),
      const SizedBox(height: Space.wide),
      _KeepAsTemplate(starting: widget.starting, onKeep: widget.onKeep),
    ],
  );
}

/// Copies what the agent already holds on the machine into the vault there, by the machine's own command.
class _ImportTheSignIn extends StatelessWidget {
  const _ImportTheSignIn({required this.onImport});

  final Future<void> Function() onImport;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const Key('start-import'),
    onPressed: () => onImport(),
    icon: const Icon(Icons.download_outlined, size: Sizes.rowIcon),
    label: const Text('Use the sign-in found on the machine'),
  );
}

String _nameOf(Agent agent) => agent.version.isEmpty ? agent.label : '${agent.label} · ${agent.version}';

/// One agent of the list, with what it finds of itself on the machine.
class StartAgentChoice extends StatelessWidget {
  /// Shows the installed agent's identity and availability.
  const StartAgentChoice({required this.agent, super.key});

  /// The agent reported by the selected machine.
  final Agent agent;

  /// **Cannot say never reads as signed out**: an agent that could not be asked may well be signed in.
  String? get _mark => switch (agent.found) {
    '' => null,
    // The vault's credential is not a sign-in of the agent's own on the machine, and is said apart from one.
    'SIGNED_IN' when agent.signedInThroughTheVault =>
      agent.foundProvider.isEmpty
          ? 'signed in through the Porelo-Vault'
          : 'signed in through the Porelo-Vault to ${agent.foundProvider}',
    'SIGNED_IN' => agent.foundProvider.isEmpty ? 'signed in here' : 'signed in here to ${agent.foundProvider}',
    'NOT_SIGNED_IN' => 'not signed in here',
    'CANNOT_SAY' => 'cannot say whether it is signed in here',
    final other => other,
  };

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey<String>('start-agent-choice ${agent.name}'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(_mark == null ? _nameOf(agent) : '${_nameOf(agent)} · $_mark', overflow: TextOverflow.ellipsis),
      if (agent.foundPaths.isNotEmpty)
        Text(
          agent.foundPaths.join(', '),
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
    ],
  );
}

/// Credentials the work is given beyond what its project names, each a vault entry for one of the
/// machine's destinations. **None is given until somebody gives it.**
class _MoreCredentials extends StatelessWidget {
  const _MoreCredentials({required this.starting});

  final StartWork starting;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // What an entry can be for: the destinations in force, then the providers. One of each name,
    // the destination first, as a menu of two items with one value cannot be drawn.
    final places = <({String name, String label, String reaches})>[
      for (final each in starting.destinations ?? const <Destination>[])
        if (each.inForce) (name: each.name, label: each.label, reaches: each.upstream),
    ];
    for (final each in starting.providers) {
      if (places.every((place) => place.name != each.name)) {
        places.add((
          name: each.name,
          label: '${each.label.isEmpty ? each.name : each.label}, a provider',
          reaches: each.upstream,
        ));
      }
    }
    return Column(
      key: const Key('start-credentials'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('More credentials', style: text.labelLarge),
        ..._fromTheProject(context, starting.project),
        Text(
          'Beside what its project gives it, it can be given vault entries, each for a destination or '
          'a provider.',
          style: text.bodySmall,
        ),
        const SizedBox(height: Space.tight),
        if (starting.destinations == null)
          const Text('This machine cannot list destinations.', key: Key('start-credentials-unsupported')),
        if (starting.destinations != null && places.length == starting.providers.length)
          const Text(
            'No destination is declared on this machine. One is added under Credentials, '
            'beside the machine in My machines.',
            key: Key('start-no-destinations'),
          ),
        if (places.isNotEmpty && starting.vaultEntries.isEmpty)
          const Text(
            'The vault holds nothing that could be given, or cannot be read now.',
            key: Key('start-no-vault-entries'),
          ),
        if (places.isNotEmpty)
          for (final entry in starting.vaultEntries)
            // The project's own are given anyway and cannot be pointed elsewhere, so not offered.
            if (!(starting.project?.credentials.containsKey(entry.name) ?? false))
              Padding(
                padding: const EdgeInsets.only(top: Space.tight),
                child: DropdownButtonFormField<String>(
                  key: ValueKey<String>('start-credential ${entry.name}'),
                  isExpanded: true,
                  initialValue: starting.credentials[entry.name] ?? '',
                  decoration: InputDecoration(labelText: entry.name, border: const OutlineInputBorder()),
                  items: <DropdownMenuItem<String>>[
                    const DropdownMenuItem<String>(value: '', child: Text('Not given')),
                    for (final place in places)
                      DropdownMenuItem<String>(
                        value: place.name,
                        child: Text(
                          place.label.isEmpty || place.label == place.name
                              ? place.name
                              : '${place.label} (${place.name})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (chosen) => chosen == null || chosen.isEmpty
                      ? starting.withdraw(entry.name)
                      : starting.grant(entry.name, chosen),
                ),
              ),
        // What it will be given, said before it starts: entry, host, and the names inside. Never a value.
        for (final given in starting.credentials.entries)
          Padding(
            padding: const EdgeInsets.only(top: Space.tight),
            child: Text(
              '${given.key} for ${given.value}'
              '${_host(places, given.value)}: inside the task as PORELO_TOKEN_${Credential.variableOf(given.key)} '
              'and PORELO_URL_${Credential.variableOf(given.key)}, a token worthless anywhere else.',
              key: ValueKey<String>('start-given ${given.key}'),
              style: text.bodySmall,
            ),
          ),
      ],
    );
  }

  /// What its project gives every task, named where the machine says, and said as unnamed where not.
  static List<Widget> _fromTheProject(BuildContext context, Project? project) {
    final text = Theme.of(context).textTheme;
    if (project == null || !project.credentialsAnswered) {
      return <Widget>[
        Text(
          "What project.yml or the repository's porelo.yml names under credentials is given anyway; this "
          'machine does not say what that is.',
          key: const Key('start-project-credentials-unsaid'),
          style: text.bodySmall,
        ),
      ];
    }
    if (project.credentials.isEmpty) {
      return <Widget>[
        Text(
          'Its project gives it no credential of its own.',
          key: const Key('start-project-credentials-none'),
          style: text.bodySmall,
        ),
      ];
    }
    return <Widget>[
      Text('Its project gives it these, and they cannot be pointed elsewhere here:', style: text.bodySmall),
      for (final given in project.credentials.entries)
        Text(
          '${given.key} for ${given.value}: inside the task as PORELO_TOKEN_${Credential.variableOf(given.key)}',
          key: ValueKey<String>('start-project-credential ${given.key}'),
          style: text.bodySmall,
        ),
    ];
  }

  /// The host a place reaches: a destination names a URL, a provider may name the host alone.
  static String _host(List<({String name, String label, String reaches})> places, String name) {
    final reaches = places.where((each) => each.name == name).firstOrNull?.reaches;
    if (reaches == null || reaches.isEmpty) return '';
    final host = Uri.tryParse(reaches)?.host ?? '';
    return ', reaching ${host.isEmpty ? reaches : host}';
  }
}

/// The repositories work can start in, with the current choice when one was made.
class _WhichRepository extends StatelessWidget {
  const _WhichRepository({required this.starting});

  final StartWork starting;

  @override
  Widget build(BuildContext context) {
    final project = starting.project!;
    return ChoiceField<String>(
      id: 'start-repository',
      label: 'Which repository',
      helper: starting.notOfferedWords,
      value: starting.repository,
      onChanged: (chosen) => chosen == null ? null : starting.chooseRepository(chosen),
      choices: <Choice<String>>[
        // Only where work happens: a project naming others under `repositories:` is never worked
        // in itself, and the person found the two kinds side by side unclear.
        for (final name in starting.offeredRepositories)
          Choice(
            name,
            name,
            id: 'start-repository-$name',
            means: project.workRepositories.length < project.repositories.length
                ? ''
                : (name == project.ownRepository ? 'The project itself: its code, its file and its planning.' : ''),
          ),
      ],
    );
  }
}

/// What a way of taking part is called, in its choice and in the review.
String _modeWords(Mode mode) => switch (mode) {
  Mode.agent => 'A shell, driven by hand',
  Mode.unattended => 'Unattended, against a prompt',
  Mode.shell => 'A bare shell, without the agent',
  _ => mode.name,
};

/// The ways of being involved: with the agent, by default, or leaving it to run on its own.
class _WhichMode extends StatelessWidget {
  const _WhichMode({required this.starting});

  final StartWork starting;

  @override
  Widget build(BuildContext context) => ChoiceField<Mode>(
    // `Start` would default this — `UNATTENDED` with a prompt, `SHELL` without. Not relied
    // on: work is started *with* a mode, and a screen that picked one quietly
    // would be deciding whether anybody is going to be there.
    id: 'start-mode',
    label: 'How you take part',
    value: starting.mode,
    onChanged: (chosen) => chosen == null ? null : starting.chooseMode(chosen),
    // Two ways: an agent session ends in the container's
    // shell when the agent is left, so a start into a bare shell was a third way to the same
    // place. A shell is offered only to work that was started as one before.
    choices: <Choice<Mode>>[
      // Called a shell, as a person reads it, and the agent is started in it.
      Choice(
        Mode.agent,
        _modeWords(Mode.agent),
        id: 'start-mode-agent',
        means:
            'A terminal in the container with the agent already started in it. Leaving the '
            'agent (/exit) leaves you in the shell. No time limit: it runs until it is stopped.',
      ),
      Choice(
        Mode.unattended,
        _modeWords(Mode.unattended),
        id: 'start-mode-unattended',
        means:
            'It runs on its own, at most for the minutes below. A run still going then is ended, and what it made '
            'is kept.',
      ),
      if (starting.mode == Mode.shell)
        Choice(
          Mode.shell,
          _modeWords(Mode.shell),
          id: 'start-mode-shell',
          means:
              'A terminal in the container. The agent does not start: nothing runs until you run it. '
              'No time limit: it runs until it is stopped.',
        ),
    ],
  );
}

/// Says that the checkout the work or the job had is gone, and offers to make it anew.
class _GoneCheckout extends StatelessWidget {
  const _GoneCheckout({required this.starting, required this.gone});

  final StartWork starting;
  final String gone;

  @override
  Widget build(BuildContext context) {
    final name = saidShown(gone);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            starting.inANewCheckout
                ? 'The checkout $name is not on this machine. It is made anew from the repositories below: look at '
                      'their branches, and at the folder and the name of the new one.'
                : starting.madeAnewFrom == null
                ? 'The checkout $name is no longer on this machine, and the record of the work does not name every '
                      'repository it was made of. Start new work to choose them.'
                : 'The checkout $name is no longer on this machine. It can be made anew from the same repositories, as '
                      'new work under a name of its own.',
            key: const Key('start-checkout-gone'),
          ),
          if (starting.madeAnewFrom != null) ...<Widget>[
            const SizedBox(height: Space.small),
            OutlinedButton(
              key: const Key('start-make-anew'),
              onPressed: () => unawaited(starting.makeItAnew()),
              child: const Text('Make the checkout anew'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Says what the machine refused once it had begun the start, and lets the same choices be tried once more.
class _RefusedOnStarting extends StatelessWidget {
  const _RefusedOnStarting({required this.starting, required this.words});

  final StartWork starting;
  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.normal),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          words,
          key: const Key('start-refused-late'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: Space.small),
        OutlinedButton(
          key: const Key('start-try-again'),
          onPressed: starting.tryAgainAsItIs,
          child: const Text('Try it again as it is'),
        ),
      ],
    ),
  );
}

/// Keeping what is on screen as a recurring job.
///
/// Deliberately at the bottom and deliberately small: a template is worth naming after the choices
/// have been made, not before. Nothing here can carry a setting the dialog above does not show,
/// which is what keeps a template from quietly widening what work may reach.
class _KeepAsTemplate extends StatefulWidget {
  const _KeepAsTemplate({required this.starting, required this.onKeep});

  final StartWork starting;
  final VoidCallback onKeep;

  @override
  State<_KeepAsTemplate> createState() => _KeepAsTemplateState();
}

class _KeepAsTemplateState extends State<_KeepAsTemplate> {
  late final TextEditingController _name = TextEditingController(text: widget.starting.templateName);
  bool _kept = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(
        child: TextField(
          key: const Key('template-name'),
          controller: _name,
          decoration: InputDecoration(
            // **Not "a recurring job".** That wording reads as *recurring on its own*, and
            // it misled the backend into answering a question about schedules that nobody
            // asked — there is no scheduler, and a job kept here starts when somebody starts
            // it. Both facts a person would otherwise assume wrongly are said in the helper.
            labelText: 'Save these choices as a job, under a name',
            errorText: widget.starting.templateName.isEmpty ? null : widget.starting.templateProblem,
            errorMaxLines: 3,
            hintText: 'nightly-tests',
            border: const OutlineInputBorder(),
            helperText:
                'For starting the same again with one click: it keeps the repository, or the '
                'several with their branches, the agent, the mode and the prompt — nothing else. '
                'It is a job of the project ${widget.starting.startsIn ?? ''} and stays with you rather '
                'than with the project, and nothing starts it but you. Not the name of this run.',
          ),
          onChanged: (typed) {
            widget.starting.callTheTemplate(typed);
            if (_kept) setState(() => _kept = false);
          },
        ),
      ),
      const SizedBox(width: Space.small),
      Padding(
        padding: const EdgeInsets.only(top: Space.small),
        child: OutlinedButton(
          key: const Key('template-keep'),
          onPressed: widget.starting.asTemplate == null
              ? null
              : () {
                  widget.onKeep();
                  setState(() => _kept = true);
                },
          child: Text(_kept ? 'Kept' : 'Keep'),
        ),
      ),
    ],
  );
}

/// What stands in the way of starting, and what to do about it.
///
/// Coloured by whether the person can act on it here. Unlocking a vault happens at the machine —
/// a daemon has no terminal to take a passphrase at — and that is a different sentence from *this
/// cannot be done*, so it is not drawn as a fault.
class _NotReady extends StatelessWidget {
  const _NotReady({
    required this.starting,
    this.onStoreTheCredential,
    this.onImportTheSignIn,
    this.onGrant,
    this.onLogIn,
    this.onOpenWithThisDevice,
    this.onFixInATerminal,
  });

  final StartWork starting;
  final Future<void> Function()? onStoreTheCredential;
  final Future<void> Function()? onImportTheSignIn;
  final Future<void> Function(String entry)? onGrant;
  final Future<void> Function(Agent agent)? onLogIn;
  final Future<void> Function()? onOpenWithThisDevice;
  final Future<void> Function()? onFixInATerminal;

  /// One setting to allow, in the machine's words: where, what it was, and what it is to be.
  static String _settingWords(SettingToAllow setting) => switch (setting) {
    SettingToAllow(removed: true, :final key, :final was) => '$key  removed${was.isEmpty ? '' : ' (was $was)'}',
    SettingToAllow(:final key, :final value, was: '') => '$key  $value  (new)',
    SettingToAllow(:final key, :final value, :final was) => '$key  $value  (was $was)',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final answer = starting.readiness!;
    final upstream = answer.outcome.upstreamCannotBeRead;
    final elsewhere = answer.outcome.answeredAtTheMachine;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.normal),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Sizes.divider),
        color: elsewhere ? scheme.tertiaryContainer : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(answer.whatToDo, key: const Key('not-ready')),
          // The daemon's own words, under ours. Never parsed, only shown.
          if (answer.detail.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.tight),
            // An unreadable upstream's ends with the command that fixes it, to be copied.
            if (upstream)
              SelectableText(
                answer.detail,
                key: const Key('not-ready-detail'),
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              Text(answer.detail, key: const Key('not-ready-detail'), style: Theme.of(context).textTheme.bodySmall),
          ],
          // A refused key is fixed on the machine; any of the four may be fixed elsewhere, or by waiting.
          if (upstream) ...<Widget>[
            const SizedBox(height: Space.small),
            Wrap(
              spacing: Space.small,
              runSpacing: Space.tight,
              children: <Widget>[
                if (onFixInATerminal != null && answer.outcome == StartOutcome.upstreamKeyRefused)
                  OutlinedButton.icon(
                    key: const Key('start-fix-in-a-terminal'),
                    onPressed: () => onFixInATerminal!(),
                    icon: const Icon(Icons.terminal, size: Sizes.rowIcon),
                    label: const Text('Fix it in a terminal on the machine'),
                  ),
                OutlinedButton.icon(
                  key: const Key('start-ask-again'),
                  onPressed: () => starting.askAgain(),
                  icon: const Icon(Icons.refresh, size: Sizes.rowIcon),
                  label: const Text('Ask again'),
                ),
              ],
            ),
          ],
          // A host the machine never met: its keys, the one the forge publishes marked and trusted with
          // one press, as binding a machine does; a changed key offers nothing.
          if (answer.hostKeys.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.small),
            for (final each in answer.hostKeys)
              SelectableText(
                '${each.type}  ${each.fingerprint}'
                '${starting.published.contains(each.fingerprint) ? '  · the forge publishes this key' : ''}',
                key: ValueKey<String>('start-host-key ${each.fingerprint}'),
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            if (starting.publishedOffer != null) ...<Widget>[
              const SizedBox(height: Space.small),
              FilledButton(
                key: const Key('start-trust-host-key'),
                onPressed: () => starting.trustThePublishedKey(),
                child: const Text('Trust the key the forge publishes, and ask again'),
              ),
            ] else if (answer.outcome.name == 'UNKNOWN_HOST_KEY')
              Text(
                'None of these is a key the forge kept here publishes, so nothing is trusted from here: '
                'compare one with what the machine publishes, and trust it at the machine.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
          // In default the person allows what the repository's porelo.yml sets: only what changed, and exactly that.
          if (answer.outcome == StartOutcome.settingsNotAllowed && answer.settingsToAllow.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.small),
            for (final each in answer.settingsToAllow)
              SelectableText(
                _settingWords(each),
                key: ValueKey<String>('start-setting ${each.key}'),
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            if (answer.settingsHash.isNotEmpty) ...<Widget>[
              const SizedBox(height: Space.small),
              FilledButton(
                key: const Key('start-allow-settings'),
                onPressed: starting.allowing ? null : () => starting.allowTheSettings(),
                child: const Text('Allow these settings on this machine, and ask again'),
              ),
            ],
          ],
          // The one way a locked vault opens from here: a device enrolled there, never a passphrase.
          if (onOpenWithThisDevice != null && answer.outcome.name == 'VAULT_LOCKED') ...<Widget>[
            const SizedBox(height: Space.small),
            OutlinedButton.icon(
              key: const Key('open-with-this-device'),
              onPressed: () => onOpenWithThisDevice!(),
              icon: const Icon(Icons.lock_open_outlined, size: Sizes.rowIcon),
              label: const Text('Open it with this device'),
            ),
          ],
          // Granting, once, in a browser: not storing a secret, and not a terminal.
          if (onGrant != null &&
              answer.outcome.name == 'AUTHORIZATION_NEEDED' &&
              answer.credential.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.small),
            OutlinedButton.icon(
              key: const Key('grant-to-start'),
              onPressed: () => onGrant!(answer.credential),
              icon: const Icon(Icons.verified_user_outlined, size: Sizes.rowIcon),
              label: Text('Grant ${answer.credential} now, in a browser'),
            ),
          ],
          // The machine's login first, where it names one: the agent's own sign-in, kept in the vault.
          if (onLogIn != null &&
              starting.chosenAgent != null &&
              answer.outcome.name == 'CREDENTIAL_MISSING' &&
              answer.loginCommand.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.small),
            FilledButton.icon(
              key: const Key('start-vault-login'),
              onPressed: () => onLogIn!(starting.chosenAgent!),
              icon: const Icon(Icons.login, size: Sizes.rowIcon),
              label: Text('Sign in to ${_labelOf(starting.chosenAgent!)}'),
            ),
          ],
          // Before storing a key, the other way: nothing has to be retyped. Only the machine's own command.
          if (onImportTheSignIn != null && answer.importCommand.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.small),
            _ImportTheSignIn(onImport: onImportTheSignIn!),
          ],
          // Not a sentence to act on elsewhere: the way to store it, here, in a terminal there.
          if (onStoreTheCredential != null &&
              const <String>{'CREDENTIAL_MISSING', 'CREDENTIAL_UNUSABLE'}.contains(answer.outcome.name)) ...<Widget>[
            const SizedBox(height: Space.small),
            OutlinedButton.icon(
              key: const Key('store-the-credential'),
              onPressed: () => onStoreTheCredential!(),
              icon: const Icon(Icons.terminal, size: Sizes.rowIcon),
              label: Text(
                'Store ${answer.credential.isEmpty ? 'it' : answer.credential} now, in a '
                'terminal on the machine',
              ),
            ),
          ],
          if (starting.refusedOutright) ...<Widget>[
            const SizedBox(height: Space.small),
            Text(
              'An unattended run that cannot authenticate is refused before anything is created — '
              'no container, no workspace, nothing to clear up. Nobody would be watching it fail.',
              key: const Key('refused-outright'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (starting.whatItWouldCost != null) ...<Widget>[
            const SizedBox(height: Space.small),
            Text(
              starting.whatItWouldCost!,
              key: const Key('what-it-would-cost'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

String _labelOf(Agent agent) => agent.label.isEmpty ? agent.name : agent.label;

/// The sign-in a start needs, at the top of the form: the agent's own login, in a terminal on the
/// machine, and storing a key there as the other way.
class _SignInFirst extends StatelessWidget {
  const _SignInFirst({
    required this.starting,
    required this.onLogIn,
    this.onStoreTheCredential,
    this.onImportTheSignIn,
  });

  final StartWork starting;
  final Future<void> Function(Agent agent) onLogIn;
  final Future<void> Function()? onStoreTheCredential;
  final Future<void> Function()? onImportTheSignIn;

  @override
  Widget build(BuildContext context) {
    final agent = starting.chosenAgent!;
    final label = _labelOf(agent);
    return Container(
      key: const Key('start-sign-in'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: Space.normal),
      padding: const EdgeInsets.all(Space.normal),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Sign in to $label first', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Space.tight),
          Text(
            'Nothing is stored for $label on this machine yet. Signing in runs its own login in a '
            'terminal there: you sign in in your browser, and what it gives is kept in the vault, '
            'never by this program. Then work can start.',
          ),
          const SizedBox(height: Space.small),
          Wrap(
            spacing: Space.small,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                key: const Key('log-in-with-the-agent'),
                onPressed: () => onLogIn(agent),
                icon: const Icon(Icons.login, size: Sizes.rowIcon),
                label: Text('Sign in to $label'),
              ),
              // The other way, after the sign-in: copy what the agent already holds on the machine.
              if (onImportTheSignIn != null && (starting.readiness?.importCommand.isNotEmpty ?? false))
                _ImportTheSignIn(onImport: onImportTheSignIn!),
              // The daemon's words: one that does not parse is not offered, rather than thrown on a press.
              if (Uri.tryParse(agent.loginDocumentation) case final page? when page.hasScheme)
                TextButton.icon(
                  key: const Key('login-documentation'),
                  onPressed: () => unawaited(openLink(page)),
                  icon: const Icon(Icons.open_in_new, size: Sizes.rowIcon),
                  label: const Text('How this login works'),
                ),
              if (onStoreTheCredential != null)
                TextButton(
                  key: const Key('store-the-credential'),
                  onPressed: () => onStoreTheCredential!(),
                  child: const Text('or store a key instead'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The model entry shared by task starts and repository choices in a story start.
class StartModelField extends StatelessWidget {
  /// Uses the caller's controller, or a form-owned initial value for a proposal.
  const StartModelField({
    required this.fieldKey,
    required this.onChanged,
    this.controller,
    this.initialValue,
    this.help,
    this.hint = 'The default',
    this.enabled = true,
    super.key,
  });

  /// The key of the actual text input.
  final Key fieldKey;

  /// The explicit model choice to retain.
  final ValueChanged<String> onChanged;

  /// A controller owned by the task start form, when present.
  final TextEditingController? controller;

  /// The model proposed for this repository, when no controller is supplied.
  final String? initialValue;

  /// The daemon's explanation of the proposal.
  final String? help;

  /// The words shown for an unfilled model.
  final String hint;

  /// Whether the captured source still accepts choices.
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final decoration = InputDecoration(
      labelText: 'Model',
      hintText: hint,
      border: const OutlineInputBorder(),
      helperText: help,
      helperMaxLines: 4,
    );
    if (controller != null) {
      return TextField(
        key: fieldKey,
        controller: controller,
        decoration: decoration,
        enabled: enabled,
        onChanged: onChanged,
      );
    }
    return TextFormField(
      key: fieldKey,
      initialValue: initialValue,
      decoration: decoration,
      enabled: enabled,
      onChanged: onChanged,
    );
  }
}
