import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/checkout_subtrees.dart';
import '../app/default_sources.dart';
import '../app/project_checkout.dart';
import '../app/start_place.dart';
import '../app/run_here.dart';
import '../app/start_sources.dart';
import '../app/shown_address.dart' show saidShown;
import '../app/start_work.dart';
import '../app/templates.dart';
import 'checkout_subtrees_view.dart';
import 'choice_field.dart';
import 'first_start_view.dart';
import 'reading.dart';
import 'tokens.dart';
import 'missing_credentials_view.dart';
import 'pick_a_file.dart';
import 'sign_in_panel.dart';
import 'start_parts.dart';
import 'start_review_view.dart';
import 'start_sources_view.dart';
import 'wizard.dart';
import '../app/links.dart';

/// Starts work in three steps, the repository, the task and more options, and a review the work starts from.
///
/// The mode is the decision here. It is what says whether anybody is going to be there, and it
/// governs the rest of the form: a prompt belongs to an unattended run and to nothing else,
/// because the backend would accept `SHELL` with a prompt and record it — a run nobody is
/// attached to, described as one somebody is driving.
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
    this.place,
    this.inDefault,
    this.pickACheckout = pickFolderWithTheDesktop,
    this.runGit = runHere,
    super.key,
  });

  /// Whether the work runs on this computer: only there does a folder picked here mean anything.
  final bool thisComputer;

  /// Whether the machine works in the person's own checkouts, as this computer and a WSL distribution on it do: there
  /// the form shows the subtrees of the one it starts in.
  final bool checkoutsHere;

  /// Asks the desktop for the folder a new checkout is made in.
  final PickAFolder pickAFolder;

  /// Where the work goes, chosen on the first step; null where the form offers no choice of it.
  final StartPlace? place;

  /// What a start in Default needs of the window; null where the form offers none.
  final DefaultStart? inDefault;

  /// Asks the desktop for the checkout a start in Default is made from.
  final PickAFolder pickACheckout;

  /// Reads a checkout's branch and origin on this computer.
  final RunHere runGit;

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

  /// The repository work goes on in: where the machine still has it, continuing never moves it to another.
  late final String? _goesOnIn;

  /// What several repositories are chosen from; null for a form opened on no machine.
  late final StartSources? _sources = switch (widget.starting.openedOn) {
    final machine? => StartSources(machine),
    _ => null,
  };

  /// The subtrees of the checkout the work starts in; null where [StartWorkDialog.checkoutsHere] is not set.
  late final CheckoutSubtrees? _subtrees = widget.checkoutsHere
      ? CheckoutSubtrees(widget.starting, folderHere: () => _fromACheckoutInDefault ? _default?.folder : null)
      : null;

  /// What names the repository of a start in Default; made once the form first stands on such a start.
  DefaultSources? _default;

  /// [_default] while the start is one in Default whose repository is named here.
  DefaultSources? get _inDefault => widget.starting.namesFirst ? _default : null;

  /// What names a project's repository by a checkout here; null where the work runs elsewhere or has its checkout.
  late final ProjectCheckout? _ofTheProject = widget.thisComputer && _mayTakeSeveral
      ? ProjectCheckout(
          widget.starting,
          pickAFolder: () => widget.pickACheckout(title: 'Use this checkout'),
          runGit: widget.runGit,
        )
      : null;

  late final Listenable _changes = Listenable.merge(<Listenable?>[widget.starting, _subtrees, _ofTheProject]);

  void _nameInDefault() {
    final window = widget.inDefault;
    if (_default != null || window == null || !widget.starting.namesFirst || widget.starting.openedOn == null) return;
    _default = DefaultSources(
      widget.starting,
      window,
      ask: (first) async => mounted ? await askFirstStart(context, first: first) : null,
      pickAFolder: () => widget.pickACheckout(title: 'Use this checkout'),
      runGit: widget.runGit,
    )..addListener(_redraw);
    unawaited(_default!.read());
  }

  void _redraw() {
    if (!mounted) return;
    _subtrees?.follow();
    setState(() {});
  }

  /// Why the first step holds the start, or null where it does not.
  String? get _firstStepProblem {
    if (widget.place?.whyNot case final why?) return why;
    final inDefault = _inDefault;
    if (widget.starting.inANewCheckout) return widget.starting.repositoryProblem;
    return inDefault == null
        ? _ofTheProject?.whyNot ?? widget.starting.repositoryProblem
        : inDefault.whyNot ?? (_fromACheckoutInDefault ? widget.starting.subtreesProblem?.call() : null);
  }

  /// Puts the repository named for Default where the start can use it; a checkout found to hold subtrees keeps the
  /// first step once more, so that they are seen.
  Future<bool> _settleTheRepository() async {
    final named = _default;
    if (named == null) return true;
    if (_inDefault == null || widget.starting.inANewCheckout) {
      await named.drop();
      return true;
    }
    if (named.settled) return true;
    final subtrees = _subtrees;
    final seen = <String>{for (final each in subtrees?.rows ?? const <SubtreeRow>[]) each.directory};
    if (!await named.settle()) return false;
    if (subtrees == null) return true;
    while (mounted && subtrees.asking) {
      final changed = Completer<void>();
      void done() => changed.isCompleted ? null : changed.complete();
      subtrees.addListener(done);
      await changed.future;
      subtrees.removeListener(done);
    }
    return mounted &&
        subtrees.problem == null &&
        subtrees.rows.every((each) => !each.holds && seen.contains(each.directory));
  }

  /// Set once to the first step, where a start from a checkout here turns out to hold subtrees.
  final _toTheSubtrees = ValueNotifier<int?>(null);

  void _showTheSubtrees() {
    if (widget.starting.checkout != null && _opensOn != 0 && (_subtrees?.rows.isNotEmpty ?? false)) {
      _toTheSubtrees.value = 0;
    }
  }

  bool get _fromACheckoutInDefault => !widget.starting.inANewCheckout && _inDefault?.place == DefaultPlace.checkout;

  /// Whether several repositories can be put together: never for work that has its checkout already.
  bool get _mayTakeSeveral =>
      _sources != null && widget.starting.continuing == null && widget.starting.restarting == null;

  /// Whether the first step has something to choose.
  bool get _choosesARepository {
    final starting = widget.starting;
    if (starting.project == null ||
        _mayTakeSeveral ||
        starting.goneCheckout != null ||
        starting.refusedOnStarting != null) {
      return true;
    }
    return starting.needsARepository && (_goesOnIn == null || starting.repository != _goesOnIn);
  }

  /// The step the dialog opens on: the task, where the repository is known or is the only one offered.
  late final int _opensOn;

  @override
  void initState() {
    super.initState();
    final starting = widget.starting;
    _goesOnIn = starting.continuing == null ? null : starting.repository;
    _opensOn =
        starting.project == null ||
            (widget.place?.chosenHere ?? false) ||
            starting.namesFirst ||
            starting.inANewCheckout ||
            starting.goneCheckout != null ||
            starting.refusedOnStarting != null
        ? 0
        : starting.repositoryProblem == null || starting.offeredRepositories.length == 1
        ? 1
        : 0;
    _changes
      ..addListener(_showTheSubtrees)
      ..addListener(_nameInDefault);
    _nameInDefault();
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
    _changes
      ..removeListener(_showTheSubtrees)
      ..removeListener(_nameInDefault);
    if (_default case final named?) {
      unawaited(named.leave());
      named.dispose();
    }
    _toTheSubtrees.dispose();
    _ofTheProject?.dispose();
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
  /// review, whose marks lead to the step.
  Future<bool> _start() async {
    final starting = widget.starting;
    await starting.confirm();
    if (!mounted || !starting.ready || _firstStepProblem != null || _jobProblem != null) return false;
    if (_keepsAJob && !_jobKept) _keep();
    if (!widget.onStart()) throw const StartHeld('nothing was sent, as this machine is not watched from here now.');
    _default?.keep();
    return true;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _changes,
    builder: (context, _) {
      final starting = widget.starting;
      return Wizard(
        title: 'Start work',
        titleAt: (step) => switch ((starting.continuing, starting.from)) {
          (final Task task, _) => 'Continue ${task.shown}',
          (_, final Template job) => 'Run ${job.name} in ${starting.startsIn ?? ''}',
          _ when step > 0 || starting.startsIn == null => 'Start work',
          _ when starting.startsIn == defaultProject => 'Start work in the Default project',
          _ => 'Start work in ${starting.startsIn ?? ''}',
        },
        firstStep: _opensOn,
        goBackTo: _toTheSubtrees,
        given: () => starting.givenByThePerson || (widget.place?.chosenHere ?? false),
        marksSteps: true,
        leaveWords: 'Cancel',
        review: _review,
        reviewWords: 'Check it before it starts. To change something, click its step above.',
        action: 'Start it',
        actionKey: const Key('start-go'),
        actionWords: () => starting.continuing == null ? 'Start it' : 'Continue it',
        start: _start,
        steps: <WizardStep>[
          WizardStep(
            title: 'Repositories',
            words: starting.startsIn == defaultProject && !_fromACheckoutInDefault
                ? 'Repositories here are worked on without writing a project first, with Porelo’s own settings: '
                      'guarded, the default image, no connection beyond what the agent needs. Approved work goes to '
                      'each repository’s origin.'
                : '',
            next: 'Next: the task',
            beforeNext: _settleTheRepository,
            shown: () => _choosesARepository,
            check: () => _firstStepProblem,
            summary: () => const <String>[],
            panel: (context) => _onLightFields(context, _repositoryPanel),
          ),
          WizardStep(
            title: 'The task',
            next: 'More options',
            mayBeLast: true,
            words: '',
            // With a credential given, what the machine holds may be that one: its step stays within reach to take it
            // back, and holds the start itself.
            check: () => starting.credentials.isEmpty ? starting.taskProblem : starting.givenProblem,
            summary: () => const <String>[],
            panel: (context) => _onLightFields(context, _taskPanel),
          ),
          WizardStep(
            title: 'More options',
            next: 'Check and start',
            words: 'Optional. Everything here has a default; you can go on without changing anything.',
            check: () => _jobProblem ?? (starting.credentials.isEmpty ? null : starting.machineProblem),
            summary: () => const <String>[],
            panel: (context) => _onLightFields(context, _morePanel),
          ),
        ],
      );
    },
  );

  /// Every answer, read before the start: where it works, what on, and what it is given besides.
  Widget _review(BuildContext context) {
    final starting = widget.starting;
    final branches = _branchesOfTheOne;
    if (branches != null && branches.answer == null && !branches.asking && branches.problem == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && branches.answer == null) unawaited(branches.read());
      });
    }
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[_sources?.place, branches]),
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        spacing: Space.normal,
        children: <Widget>[
          ReviewedStep(answers: _whereAnswers(), notes: _whereNotes()),
          ReviewedStep(answers: _taskAnswers(), notes: <String>[?starting.whatItWouldCost]),
          ReviewedStep(
            answers: <Answer>[
              (
                asked: 'More credentials',
                answer: starting.credentials.isEmpty
                    ? 'None'
                    : <String>[
                        for (final given in starting.credentials.entries)
                          '${saidShown(given.key)} for ${saidShown(given.value)}',
                      ].join(', '),
              ),
              (
                asked: 'Keep it to start again',
                answer: _keepsAJob && starting.templateName.isNotEmpty
                    ? 'As ${saidShown(starting.templateName)}'
                    : 'No',
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The branches of the one repository worked on, whose default one the work starts from; null where its branch is
  /// known otherwise, or there is none.
  SearchedRows<BranchListing, BranchRow>? get _branchesOfTheOne {
    final starting = widget.starting;
    final sources = _sources;
    if (sources == null || !_mayTakeSeveral) return null;
    if (starting.inANewCheckout) {
      final one = starting.sources.length == 1 ? starting.sources.single : null;
      if (one == null || one.branch != null || sources.defaults.containsKey(one.address)) return null;
      return sources.branchesOf(branchesOfSource(starting, one));
    }
    final project = starting.startsIn;
    final repository = starting.repository;
    if (project == null || repository == null || starting.checkoutBranch != null) return null;
    return sources.branchesOf(BranchesOf.repository(project, repository));
  }

  List<Answer> _whereAnswers() {
    final starting = widget.starting;
    final project = starting.startsIn;
    final several = starting.inANewCheckout;
    final folder = starting.checkoutFolder ?? _sources?.place.value;
    final name = saidShown(starting.checkoutName);
    final one = several && starting.sources.length == 1 ? starting.sources.single : null;
    final repository = one == null ? starting.repository : sourceShown(one);
    final branch = one == null
        ? starting.checkoutBranch ?? _branchesOfTheOne?.answer?.defaultBranch
        : one.branch ?? _sources?.defaultBranchOf(one.address, branchesOfSource(starting, one));
    return <Answer>[
      (asked: 'Machine', answer: widget.machine.isEmpty ? 'this machine' : widget.machine),
      if (project != null) (asked: 'Project', answer: project == defaultProject ? 'Default' : saidShown(project)),
      if (several && one == null)
        (asked: 'Repositories', answer: '${starting.sources.length}')
      else if (repository != null)
        (
          asked: 'Repository',
          answer: <String>[
            saidShown(repository),
            if (branch != null) nameShown(branch) else if (_mayTakeSeveral) 'its default branch',
          ].join(' · '),
        ),
      if (several)
        (
          asked: 'New checkout',
          answer: folder == null
              ? '$name in ${widget.machine.isEmpty ? 'the machine' : widget.machine}’s place for checkouts'
              : '${saidShown(folder)}/$name',
        ),
    ];
  }

  /// What the machine found that holds nothing, such as a push nobody could check.
  List<String> _whereNotes() {
    final starting = widget.starting;
    return <String>[
      if (starting.inANewCheckout)
        for (final (at, source) in starting.sources.indexed)
          if (starting.checkOf(at) case final check? when check.ready)
            if (sourceCheckWords(check) case final words?) '${saidShown(source.takes)}: $words',
      if (!starting.inANewCheckout)
        for (final row in _subtrees?.rows ?? const <SubtreeRow>[])
          for (final check in row.checks)
            if (checkoutCheckWords(check) case final words?) '${saidShown(row.directory)}/: $words',
    ];
  }

  List<Answer> _taskAnswers() {
    final starting = widget.starting;
    final agent = starting.chosenAgent?.label ?? starting.agentToRun;
    return <Answer>[
      if (starting.continuing case final task?)
        (asked: 'Goes on with', answer: task.shown)
      else
        (asked: 'Name', answer: starting.name),
      (
        asked: 'Agent',
        answer: '${agent ?? 'None yet'} · ${starting.model.isEmpty ? 'the default model' : saidShown(starting.model)}',
      ),
      if (starting.mode case final mode?)
        (
          asked: 'How you are involved',
          answer: '${_modeWords(mode)}${starting.takesAPrompt ? ' · at most ${starting.minutesText} minutes' : ''}',
        ),
      if (starting.takesAPrompt) (asked: 'Prompt', answer: starting.prompt.trim()),
    ];
  }

  /// The machine and the project the work goes to, each with the way to another.
  List<Widget> _whereRows(BuildContext context) {
    final place = widget.place;
    if (place == null || !place.mayChange) return const <Widget>[];
    final answering = place.answering;
    final held = place.asking != null || (_default?.busy ?? false);
    String shown(String name) => name == defaultProject ? 'Default' : saidShown(name);
    final project = place.project;
    return <Widget>[
      if (answering.length > 1)
        _WhereRow(
          id: 'start-machine',
          label: 'Machine',
          chosen: place.machine?.name,
          held: held,
          offered: <(String, String)>[for (final each in answering) (each.name, saidShown(each.name))],
          onChosen: (name) => unawaited(place.chooseMachine(answering.firstWhere((each) => each.name == name))),
        ),
      if (place.machine != null)
        _WhereRow(
          id: 'start-project',
          label: 'Project',
          chosen: project == null ? null : shown(project),
          held: held,
          offered: <(String, String)>[
            (defaultProject, 'Default'),
            for (final each in place.projects) (each.name, saidShown(each.label)),
          ],
          onChosen: (name) => unawaited(place.chooseProject(name)),
        ),
      if (place.asking case final asking?) Reading(words: asking),
      if (place.problem case final why?)
        Text(
          why,
          key: const Key('start-where-problem'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (place.asking == null && project == null)
        Text(
          place.machine == null
              ? 'Its projects and repositories are read once the machine is chosen.'
              : 'Its repositories are read once the project is chosen.',
          key: const Key('start-where-waits'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      const SizedBox(height: Space.small),
    ];
  }

  /// [panel] with fields of the lightest ground, as they stand on the dialog's darker one.
  Widget _onLightFields(BuildContext context, WidgetBuilder panel) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: theme.colorScheme.surfaceContainerLowest,
        ),
      ),
      child: Builder(builder: panel),
    );
  }

  Widget _repositoryPanel(BuildContext context) {
    final starting = widget.starting;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ..._whereRows(context),
        if (starting.goneCheckout case final gone?) _GoneCheckout(starting: starting, gone: gone),
        if (starting.refusedOnStarting case final refused?) _RefusedOnStarting(starting: starting, words: refused),
        if (starting.project == null)
          const SizedBox.shrink()
        else if (_mayTakeSeveral)
          StartSourcesPanel(
            starting: starting,
            sources: _sources!,
            machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
            thisComputer: widget.thisComputer,
            pickAFolder: widget.pickAFolder,
            onStoreTheMissing: widget.onStoreTheMissing,
            inDefault: _inDefault,
            ofTheProject: starting.startsIn == defaultProject && !starting.inANewCheckout ? null : _ofTheProject,
            subtrees: _subtreesView(),
          )
        else if (!starting.belongsToTheGoneCheckout)
          _oneRepository(context),
      ],
    );
  }

  Widget? _subtreesView() => switch (_subtrees) {
    final subtrees? => CheckoutSubtreesView(
      subtrees: subtrees,
      machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
      onStoreTheMissing: widget.onStoreTheMissing,
    ),
    _ => null,
  };

  Widget _oneRepository(BuildContext context) {
    final starting = widget.starting;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (!starting.needsARepository)
          const Text('This machine names no repository of the project to choose.')
        else ...<Widget>[_WhichRepository(starting: starting), ?_subtreesView()],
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
        _ChosenRepositories(
          starting: starting,
          sources: _sources,
          machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
          mayChange: _choosesARepository,
        ),
        const SizedBox(height: Space.normal),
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
          LabelledField(
            label: 'A name for this run',
            child: TextField(
              key: const Key('start-name'),
              controller: _nameShown(starting.name),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                helperText:
                    'Filled in from ${starting.sources.length > 1 ? 'the repositories' : 'the repository'}; change it '
                    'if you like. It names this piece of work and its container on the machine.',
                errorText: starting.nameProblem,
              ),
              onChanged: starting.callIt,
            ),
          ),
        ],
        const SizedBox(height: Space.wide),
        Text('Which agent', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: Space.small),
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
          ),
        _SideBySide(
          first: starting.busy || starting.agents.isEmpty
              ? null
              : DropdownButtonFormField<String>(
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
          second: StartModelField(
            fieldKey: const Key('start-model'),
            controller: _modelShown(starting.model),
            onChanged: starting.chooseModel,
          ),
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
        Padding(
          padding: const EdgeInsets.only(top: Space.tight),
          child: Text(
            starting.modelHelp,
            key: const Key('start-model-help'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        if (starting.modelWords case final words?)
          Padding(
            padding: const EdgeInsets.only(top: Space.tight),
            child: Text(words, key: const Key('start-model-words')),
          ),
        const SizedBox(height: Space.wide),
        Text('How you are involved', style: Theme.of(context).textTheme.titleSmall),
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

  /// A job kept names its repository, so that stays in Default though nothing starts now.
  void _keep() {
    widget.onKeep();
    _default?.keep();
    setState(() => _jobKept = true);
  }

  /// Whether the person asked to keep these choices as a job, and whether that is done.
  late bool _keepsAJob = widget.starting.templateName.isNotEmpty;
  late bool _jobKept = _keepsAJob;

  /// Why the job asked for cannot be kept, or null where nothing is in its way.
  String? get _jobProblem => !_keepsAJob || _jobKept
      ? null
      : widget.starting.templateProblem ??
            (widget.starting.templateName.isEmpty ? 'Give what is kept a name, or take its check mark away.' : null);

  Widget _morePanel(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      StartCard(child: _MoreCredentials(starting: widget.starting)),
      const SizedBox(height: Space.normal),
      StartCard(
        child: _KeepAsTemplate(
          starting: widget.starting,
          wanted: _keepsAJob,
          onWanted: (wanted) {
            if (!wanted) widget.starting.callTheTemplate('');
            setState(() {
              _keepsAJob = wanted;
              _jobKept = false;
            });
          },
          onNamed: (name) {
            widget.starting.callTheTemplate(name);
            setState(() => _jobKept = false);
          },
        ),
      ),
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

/// What the task works on, only shown: it is changed on the first step.
class _ChosenRepositories extends StatelessWidget {
  const _ChosenRepositories({
    required this.starting,
    required this.sources,
    required this.machine,
    required this.mayChange,
  });

  final StartWork starting;
  final StartSources? sources;
  final String machine;
  final bool mayChange;

  @override
  Widget build(BuildContext context) {
    final several = starting.inANewCheckout;
    final names = several
        ? starting.sources.length == 1
              ? sourceShown(starting.sources.single)
              : '${starting.sources.length} repositories'
        : saidShown(starting.repository ?? starting.startsIn ?? '');
    final project = starting.startsIn;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[sources?.place]),
      builder: (context, _) {
        final folder = starting.checkoutFolder ?? sources?.place.value;
        final name = saidShown(starting.checkoutName);
        return StartCard(
          shownOnly: true,
          child: Row(
            spacing: Space.normal,
            children: <Widget>[
              Icon(Icons.folder_outlined, color: Theme.of(context).colorScheme.primary),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(names, key: const Key('start-chosen'), style: Theme.of(context).textTheme.bodyLarge),
                    Text(
                      <String>[
                        if (several)
                          folder == null
                              ? 'A new checkout $name in $machine’s place for checkouts'
                              : 'A new checkout in ${saidShown(folder)}/$name'
                        else if (starting.checkout case final here? when here.path.isNotEmpty)
                          'The checkout in ${saidShown(here.path)}${here.branch == null ? '' : ' on ${saidShown(here.branch!)}'}',
                        if (project != null)
                          project == defaultProject ? 'Default project' : 'Project ${saidShown(project)}',
                        if (mayChange) 'to change it, go back to step 1',
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Two fields beside each other, or under each other where the window is narrow.
class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.first, required this.second});

  final Widget? first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => first == null || room.maxWidth < Sizes.sideBySide
        ? Column(spacing: Space.normal, children: <Widget>[?first, second])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.normal,
            children: <Widget>[
              Expanded(child: first!),
              Expanded(child: second),
            ],
          ),
  );
}

typedef _Place = ({String name, String label, String reaches});

/// Credentials the work is given beyond what its project names, each a vault entry for one of the
/// machine's destinations. **None is given until somebody gives it.**
class _MoreCredentials extends StatefulWidget {
  const _MoreCredentials({required this.starting});

  final StartWork starting;

  @override
  State<_MoreCredentials> createState() => _MoreCredentialsState();
}

class _MoreCredentialsState extends State<_MoreCredentials> {
  bool _adding = false;
  String? _entry;

  /// What an entry can be for: the destinations in force, then the providers. One of each name, the destination first,
  /// as a menu of two items with one value cannot be drawn.
  List<_Place> get _places {
    final starting = widget.starting;
    final places = <_Place>[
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
    return places;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final starting = widget.starting;
    final places = _places;
    final given = starting.credentials;
    return Column(
      key: const Key('start-credentials'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: <Widget>[
        Text('More credentials', style: text.titleSmall),
        Text(
          "Credentials from the vault this task may use beyond its agent's own."
          '${given.isEmpty ? ' None is chosen.' : ''}',
          style: text.bodySmall,
        ),
        for (final each in given.entries) _givenRow(context, each.key, each.value, places),
        if (!_adding)
          OutlinedButton(
            key: const Key('start-credential-add'),
            onPressed: () => setState(() => _adding = true),
            child: const Text('Add a credential'),
          )
        else
          ..._choice(context, places),
      ],
    );
  }

  /// One given, said before it starts: entry, host, and the names inside. Never a value.
  Widget _givenRow(BuildContext context, String entry, String place, List<_Place> places) => Row(
    children: <Widget>[
      Expanded(
        child: Text(
          '$entry for $place${_host(places, place)}: inside the task as PORELO_TOKEN_${Credential.variableOf(entry)} '
          'and PORELO_URL_${Credential.variableOf(entry)}, a token worthless anywhere else.',
          key: ValueKey<String>('start-given $entry'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      IconButton(
        key: ValueKey<String>('start-credential-remove $entry'),
        tooltip: 'Do not give it',
        icon: const Icon(Icons.close, size: Sizes.rowIcon),
        onPressed: () => widget.starting.withdraw(entry),
      ),
    ],
  );

  List<Widget> _choice(BuildContext context, List<_Place> places) {
    final starting = widget.starting;
    // The project's own are given anyway and cannot be pointed elsewhere, so not offered.
    final entries = <String>[
      for (final each in starting.vaultEntries)
        if (!(starting.project?.credentials.containsKey(each.name) ?? false) &&
            !starting.credentials.containsKey(each.name))
          each.name,
    ];
    return <Widget>[
      ..._fromTheProject(context, starting.project),
      if (starting.destinations == null)
        const Text('This machine cannot list destinations.', key: Key('start-credentials-unsupported'))
      else if (places.length == starting.providers.length)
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
      if (places.isNotEmpty && entries.isNotEmpty)
        _SideBySide(
          first: ChoiceField<String>(
            id: 'start-credential',
            label: 'Which credential',
            value: entries.contains(_entry) ? _entry : null,
            onChanged: (chosen) => setState(() => _entry = chosen),
            choices: <Choice<String>>[for (final each in entries) Choice(each, each, id: 'start-credential $each')],
          ),
          second: ChoiceField<String>(
            id: 'start-credential-for',
            label: 'What it is for',
            value: null,
            hint: entries.contains(_entry) ? 'Choose one' : 'Choose the credential first',
            onChanged: (place) {
              final entry = _entry;
              if (place == null || entry == null || !entries.contains(entry)) return;
              setState(() {
                _adding = false;
                _entry = null;
              });
              starting.grant(entry, place);
            },
            choices: <Choice<String>>[
              if (entries.contains(_entry))
                for (final place in places)
                  Choice(
                    place.name,
                    place.label.isEmpty || place.label == place.name ? place.name : '${place.label} (${place.name})',
                    id: 'start-credential-for ${place.name}',
                  ),
            ],
          ),
        ),
      TextButton(
        key: const Key('start-credential-none'),
        onPressed: () => setState(() {
          _adding = false;
          _entry = null;
        }),
        child: const Text('Add none'),
      ),
    ];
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
    label: 'How you are involved',
    labelled: false,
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

/// Keeping what is on screen as a recurring job: asked by a check, and its name only then.
///
/// Nothing here can carry a setting the dialog above does not show, which is what keeps a job from quietly widening
/// what work may reach.
class _KeepAsTemplate extends StatefulWidget {
  const _KeepAsTemplate({required this.starting, required this.wanted, required this.onWanted, required this.onNamed});

  final StartWork starting;
  final bool wanted;
  final ValueChanged<bool> onWanted;
  final ValueChanged<String> onNamed;

  @override
  State<_KeepAsTemplate> createState() => _KeepAsTemplateState();
}

class _KeepAsTemplateState extends State<_KeepAsTemplate> {
  late final TextEditingController _name = TextEditingController(text: widget.starting.templateName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _want(bool wanted) {
    if (!wanted) _name.clear();
    widget.onWanted(wanted);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final starting = widget.starting;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.normal,
      children: <Widget>[
        InkWell(
          onTap: () => _want(!widget.wanted),
          child: Row(
            spacing: Space.normal,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.tight,
                  children: <Widget>[
                    Text('Keep it to start again', style: text.titleSmall),
                    Text(
                      "Keeps this task's settings, so it starts again with one click from the list of work.",
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              Checkbox(
                key: const Key('template-wanted'),
                semanticLabel: 'Keep it to start again',
                value: widget.wanted,
                onChanged: (wanted) => _want(wanted ?? false),
              ),
            ],
          ),
        ),
        if (widget.wanted)
          LabelledField(
            label: 'Its name',
            child: TextField(
              key: const Key('template-name'),
              controller: _name,
              decoration: InputDecoration(
                errorText: starting.templateName.isEmpty ? null : starting.templateProblem,
                hintText: 'nightly-tests',
                helperText: 'Kept when it starts.',
              ),
              onChanged: widget.onNamed,
            ),
          ),
      ],
    );
  }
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

/// One row of where the work goes: what is chosen, and the list it is chosen from.
class _WhereRow extends StatelessWidget {
  const _WhereRow({
    required this.id,
    required this.label,
    required this.chosen,
    required this.held,
    required this.offered,
    required this.onChosen,
  });

  final String id;
  final String label;
  final String? chosen;
  final bool held;
  final List<(String, String)> offered;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) => Row(
    spacing: Space.small,
    children: <Widget>[
      SizedBox(
        width: Sizes.whereLabel,
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
      if (chosen case final name?)
        Flexible(
          child: Text(name, key: Key('$id-chosen'), overflow: TextOverflow.ellipsis),
        ),
      DropDown(
        field: (context, toggle, {required open}) => TextButton(
          key: Key('$id-change'),
          onPressed: held ? null : toggle,
          child: Text(chosen == null ? 'choose' : 'change'),
        ),
        list: (context, close) => ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: <Widget>[
            for (final (name, words) in offered)
              ListTile(
                key: ValueKey<String>('$id $name'),
                dense: true,
                selected: words == chosen,
                title: Text(words),
                onTap: () {
                  close();
                  onChosen(name);
                },
              ),
          ],
        ),
      ),
    ],
  );
}
