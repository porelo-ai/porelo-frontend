import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/branch_review.dart';
import '../app/checkout_subtrees.dart';
import '../app/connections.dart' show quoteForAShell;
import '../app/default_sources.dart';
import '../app/source_problems.dart';
import '../app/start_place.dart';
import '../app/start_sources.dart';
import '../app/shown_address.dart' show saidShown;
import '../app/start_work.dart';
import '../app/target_words.dart';
import 'command_to_copy.dart';
import 'field_column.dart';
import 'checkout_subtrees_view.dart';
import 'choice_field.dart';
import 'choose_folder_dialog.dart';
import 'first_start_view.dart';
import 'pull_request_field.dart';
import 'reading.dart';
import 'source_problems_view.dart';
import 'tokens.dart';
import 'missing_credentials_view.dart';
import 'sign_in_panel.dart';
import 'start_parts.dart';
import 'start_review_view.dart';
import 'start_place_view.dart';
import 'start_sources_view.dart';
import 'wizard.dart';
import 'package_install_dialog.dart';
import '../app/links.dart';

/// Starts work in four steps, the machine and project, the repositories, the task and more options, and a review the
/// work starts from.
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
    this.onStoreTheCredential,
    this.onImportTheSignIn,
    this.onLogIn,
    this.onOpenWithThisDevice,
    this.onGrant,
    this.onFixInATerminal,
    this.onStoreTheMissing,
    this.onInstallAnAgent,
    this.machine = '',
    this.thisComputer = false,
    this.checkoutsHere = false,
    this.place,
    this.inDefault,
    super.key,
  });

  /// Installs an agent on the machine; null where nothing reaches a shell there.
  final Future<void> Function()? onInstallAnAgent;

  /// Whether the work runs on this computer.
  final bool thisComputer;

  /// Whether the machine works in the person's own checkouts, as this computer and a WSL distribution on it do: there
  /// the form shows the subtrees of the one it starts in.
  final bool checkoutsHere;

  /// Where the work goes, chosen on the first step; null where the form offers no choice of it.
  final StartPlace? place;

  /// What a start in Default needs of the window; null where the form offers none.
  final DefaultStart? inDefault;

  /// What is being started.
  final StartWork starting;

  /// Starts it, and answers whether a start was sent: the dialog closes only then.
  final bool Function() onStart;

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

  late final TextEditingController _chat = TextEditingController(text: widget.starting.chat);

  late final TextEditingController _minutes = TextEditingController(text: widget.starting.minutesText);

  late final TextEditingController _name = TextEditingController(text: widget.starting.name);

  late final TextEditingController _model = TextEditingController(text: widget.starting.model);

  /// What several repositories are chosen from; null for a form opened on no machine.
  late final StartSources? _sources = switch (widget.starting.openedOn) {
    final machine? => StartSources(machine),
    _ => null,
  };

  /// The subtrees of the checkout the work starts in; where [StartWorkDialog.checkoutsHere] is not set, only of one a
  /// start in Default is chosen from.
  late final CheckoutSubtrees _subtrees = CheckoutSubtrees(
    widget.starting,
    folderHere: () => _folderChosen,
    onlyFromAFolder: !widget.checkoutsHere,
  );

  /// The folder of the checkout a start in Default is chosen from. For one worked on before it counts only online, as
  /// the machine says of a guarded one itself that all of it goes back.
  String? get _folderChosen {
    final starting = widget.starting;
    if (starting.inANewCheckout) return null;
    if (_inDefault case final named?) {
      return named.place == DefaultPlace.checkout || starting.online ? named.startsFrom : null;
    }
    return starting.online ? starting.checkout?.path : null;
  }

  /// What names the repository of a start in Default; made once the form first stands on such a start.
  DefaultSources? _default;

  /// [_default] while the start is one in Default whose repository is named here.
  DefaultSources? get _inDefault => widget.starting.namesFirst ? _default : null;

  late final Listenable _changes = Listenable.merge(<Listenable?>[widget.starting, _subtrees, _sources?.keys]);

  void _nameInDefault() {
    final window = widget.inDefault;
    if (_default != null || window == null || !widget.starting.namesFirst || widget.starting.openedOn == null) return;
    _default = DefaultSources(
      widget.starting,
      window,
      ask: (first) async => mounted ? await askFirstStart(context, first: first) : null,
      chooseACheckout: () async => mounted
          ? await chooseACheckout(
              context,
              sources: widget.starting.openedOn!.sources,
              machine: window.machineName,
              thisComputer: window.thisComputer,
            )
          : null,
    )..addListener(_redraw);
    unawaited(_default!.read());
  }

  void _redraw() {
    if (!mounted) return;
    _subtrees.follow();
    setState(() {});
  }

  /// Why the repositories hold the start, or null where they do not.
  String? get _repositoriesProblem {
    final inDefault = _inDefault;
    if (widget.starting.inANewCheckout) return widget.starting.repositoryProblem;
    return inDefault == null
        ? widget.starting.repositoryProblem
        : inDefault.whyNot ?? (_folderChosen != null ? widget.starting.subtreesProblem?.call() : null);
  }

  /// Why the task's step holds the start, naming the way over SSH where the step offers it; null where nothing does.
  String? get _taskProblem {
    final starting = widget.starting;
    final problem = starting.taskProblem;
    if (problem != StartWork.changeTheRepositories) return problem;
    final offered = sourceProblems(
      starting.sources,
      starting.checkOf,
    ).any((each) => _sources?.overSshFor(each, starting.sshOf)?.served.isNotEmpty ?? false);
    return offered ? 'A repository cannot take part as chosen; use SSH above, or go back to Repositories.' : problem;
  }

  /// Puts the repository named for Default where the start can use it; a checkout found to hold subtrees keeps the
  /// step once more, so that they are seen.
  Future<bool> _settleTheRepository() async {
    final named = _default;
    if (named == null) return true;
    if (_inDefault == null || widget.starting.inANewCheckout) {
      await named.drop();
      return true;
    }
    // A checkout is named to the machine each time: an address of its subtrees may have been confirmed since.
    if (named.settled && named.place != DefaultPlace.checkout && !named.online) return true;
    final subtrees = _subtrees;
    final seen = <String>{for (final each in subtrees.rows) each.directory};
    if (!await named.settle()) return false;
    if (subtrees.goBackWithIt) return true;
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

  bool get _fromACheckoutInDefault => !widget.starting.inANewCheckout && _inDefault?.place == DefaultPlace.checkout;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_nameInDefault);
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

  /// The chat's field, showing what the form holds: a pick, or a change of the place, says it too.
  TextEditingController _chatShown(String chat) {
    if (_chat.text.trim() != chat) {
      _chat.value = TextEditingValue(
        text: chat,
        selection: TextSelection.collapsed(offset: chat.length),
      );
    }
    return _chat;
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
    _chat.dispose();
    _name.dispose();
    _model.dispose();
    _changes.removeListener(_nameInDefault);
    if (_default case final named?) {
      unawaited(named.leave());
      named.dispose();
    }
    _subtrees.dispose();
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
    if (!mounted || !starting.ready || widget.place?.whyNot != null || _repositoriesProblem != null) return false;
    if (!widget.onStart()) throw const StartHeld('nothing was sent, as this machine is not watched from here now.');
    // Only now that it was sent: whoever leaves without a start leaves no repository behind.
    _default?.keep();
    return true;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _changes,
    builder: (context, _) {
      final starting = widget.starting;
      final place = widget.place;
      return Wizard(
        title: 'Start work',
        titleAt: (step) => switch (starting.startsIn) {
          final project? when step == 1 && !starting.withoutAGate =>
            project == defaultProject ? 'Start work in the Default project' : 'Start work in $project',
          _ => 'Start work',
        },
        given: () => starting.givenByThePerson || (place?.chosenHere ?? false),
        marksSteps: true,
        // Without a gate this is the task's step, the first after the place.
        firstStep: (place?.opensOnTheRepositories ?? false) && !place!.chosenHere ? 1 : null,
        leaveWords: 'Cancel',
        review: _review,
        reviewWords: 'Check it before it starts. To change something, click its step above.',
        action: 'Start it',
        actionKey: const Key('start-go'),
        start: _start,
        steps: <WizardStep>[
          WizardStep(
            title: 'Machine & project',
            words: '',
            next: starting.withoutAGate ? 'Next: the task' : 'Next: the repositories',
            shown: () => place != null,
            saysWhyItself: true,
            check: () => place?.whyNot,
            summary: () => const <String>[],
            panel: (context) => switch (place) {
              final place? => StartPlaceView(place: place, held: _default?.busy ?? false),
              _ => const SizedBox.shrink(),
            },
          ),
          if (!starting.withoutAGate)
            WizardStep(
              title: 'Repositories',
              words: starting.startsIn == defaultProject && !_fromACheckoutInDefault
                  ? 'Repositories here are worked on without writing a project first, with Porelo’s own settings: '
                        'guarded, the default image, no connection beyond what the agent needs. Approved work goes to '
                        'each repository’s address, or back into the checkout it was added from. A start from a '
                        'checkout may choose online instead.'
                  : '',
              next: 'Next: the task',
              beforeNext: _settleTheRepository,
              check: () => _repositoriesProblem,
              summary: () => const <String>[],
              panel: (context) => _onLightFields(context, _repositoryPanel),
            ),
          WizardStep(
            title: 'The task',
            next: _moreOptions ? 'More options' : 'Check and start',
            mayBeLast: _moreOptions,
            words: '',
            // With a credential given, what the machine holds may be that one: its step stays within reach to take it
            // back, and holds the start itself.
            check: () => starting.credentials.isEmpty ? _taskProblem : starting.givenProblem,
            summary: () => const <String>[],
            panel: (context) => _onLightFields(context, _taskPanel),
            foot: (context) => _onLightFields(context, _taskMessages),
          ),
          if (_moreOptions)
            WizardStep(
              title: 'More options',
              next: 'Check and start',
              words: 'Optional. Everything here has a default; you can go on without changing anything.',
              check: () => starting.chatProblem ?? (starting.credentials.isEmpty ? null : starting.machineProblem),
              summary: () => const <String>[],
              panel: (context) => _onLightFields(context, _morePanel),
            ),
        ],
      );
    },
  );

  /// Whether the step of more options is there: a review is given no credential beyond its own, and talks in no chat.
  bool get _moreOptions =>
      (widget.starting.givesCredentials || widget.starting.offersChats) && widget.starting.reviewing == null;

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
          ReviewedStep(
            answers: _taskAnswers(),
            notes: <String>[?starting.whatItWouldCost],
            whole: const <String>{'Agent', 'How you are involved'},
          ),
          if (_moreOptions)
            ReviewedStep(
              answers: <Answer>[
                if (starting.offersChats) (asked: 'Chat', answer: starting.chatNamed ?? 'None'),
                if (starting.givesCredentials)
                  (
                    asked: 'More credentials',
                    answer: starting.credentials.isEmpty
                        ? 'None'
                        : <String>[
                            for (final given in starting.credentials.entries)
                              '${saidShown(given.key)} for ${saidShown(given.value)}',
                          ].join(', '),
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
    if (sources == null || !starting.putsTogether) return null;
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
    final reviewed = starting.reviewedCheckout;
    final repository = one != null
        ? sourceShown(one)
        : reviewed == null
        ? starting.repository
        : _folderName(reviewed.path);
    final branch = one == null
        ? reviewed?.branch ?? starting.checkoutBranch ?? _branchesOfTheOne?.answer?.defaultBranch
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
            if (branch != null) nameShown(branch) else 'its default branch',
          ].join(' · '),
        ),
      if (several)
        (
          asked: 'New checkout',
          answer: folder == null
              ? '$name in ${widget.machine.isEmpty ? 'the machine' : widget.machine}’s place for checkouts'
              : '${saidShown(folder)}/$name',
        ),
      if (starting.reviewing != null) (asked: 'Class', answer: BranchReview.classWords(online: starting.online)),
      if (starting.fromACheckout && starting.reviewing == null)
        (asked: 'Class', answer: starting.online ? 'Online, without a review' : 'Guarded, reviewed by you'),
      if (!starting.withoutAGate && starting.reviewing == null)
        (
          asked: starting.online || starting.project?.securityClass == 'online' ? 'Its work' : 'Approved work',
          answer: switch (starting.readiness?.target) {
            null when starting.project?.securityClass == 'offline' => 'Goes nowhere: the project is offline.',
            final target => TargetWords.line(target, machine: widget.machine.isEmpty ? 'this machine' : widget.machine),
          },
        ),
    ];
  }

  /// What the machine found that holds nothing, such as a push nobody could check.
  List<String> _whereNotes() {
    final starting = widget.starting;
    return <String>[
      if (starting.withoutAGate)
        'The agent works in an empty folder. Nothing it makes is committed, and it is gone when the task is removed.',
      if (starting.inANewCheckout)
        for (final each in sourceProblems(starting.sources, starting.checkOf))
          if (each.check.ready) each.words,
      if (!starting.inANewCheckout)
        for (final row in _subtrees.rows)
          for (final check in row.checks)
            if (checkoutCheckWords(check) case final words?) '${saidShown(row.directory)}/: $words',
    ];
  }

  List<Answer> _taskAnswers() {
    final starting = widget.starting;
    final agent = starting.agentToRun == null ? 'None yet' : starting.agentShown;
    // An emptied field runs the default the machine named, which is the agent's own only where nothing names one.
    final fallback = starting.defaultModel;
    final model = starting.model.isNotEmpty
        ? saidShown(starting.model)
        : (fallback?.model.isNotEmpty ?? false)
        ? saidShown(fallback!.shown)
        : 'its own default model';
    if (starting.reviewing case final chosen?) {
      return <Answer>[
        (asked: 'Task', answer: 'Review pull request ${pullRequestWords(chosen)}'),
        (asked: 'Agent', answer: agent),
        if (starting.prompt.trim().isNotEmpty) (asked: 'Told besides', answer: starting.prompt.trim()),
      ];
    }
    return <Answer>[
      (asked: 'Name', answer: starting.name),
      (asked: 'Agent', answer: '$agent · $model'),
      if (starting.mode case final mode?)
        (
          asked: 'How you are involved',
          answer:
              '${mode.wordsWith(starting.agentShown)}${starting.takesAPrompt ? ' · at most ${starting.minutesText} minutes' : ''}',
        ),
      if (starting.takesAPrompt) (asked: 'Prompt', answer: starting.prompt.trim()),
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
        if (starting.refusedOnStarting case final refused? when starting.reviewRefused == null)
          _RefusedOnStarting(starting: starting, words: refused),
        if (_sources case final sources? when starting.project != null)
          StartSourcesPanel(
            starting: starting,
            sources: sources,
            machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
            thisComputer: widget.thisComputer,
            onStoreTheMissing: widget.onStoreTheMissing,
            inDefault: _inDefault,
            subtrees: _subtreesView(),
            underTheReviewsClass: _underTheReviewsClass(),
          ),
      ],
    );
  }

  /// Why the review cannot start in the class chosen, and what to do about it; null where nothing says so.
  Widget? _underTheReviewsClass() {
    final starting = widget.starting;
    if (starting.reviewRefused case final refused?) {
      return _ScrolledTo(
        key: ValueKey<String>('start-refused $refused'),
        child: _RefusedOnStarting(starting: starting, words: refused),
      );
    }
    return starting.reviewCannotBeOnline
        ? _ScrolledTo(
            key: ValueKey<StartOutcome>(starting.readiness!.outcome),
            child: _NotReady(starting: starting, sources: _sources),
          )
        : null;
  }

  Widget _subtreesView() => CheckoutSubtreesView(
    subtrees: _subtrees,
    machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
    onStoreTheMissing: widget.onStoreTheMissing,
  );

  /// What the machine's answers say about the start. They come late, so they stand apart from the fields, which would
  /// move under the pointer.
  Widget _taskMessages(BuildContext context) {
    final starting = widget.starting;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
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
            // Said under the choice.
            !starting.reviewCannotBeOnline &&
            // Said on the first step, on the row of each directory.
            !(_subtrees.rows.isNotEmpty && starting.readiness!.outcome == StartOutcome.sourcesRefused)) ...<Widget>[
          _NotReady(
            starting: starting,
            sources: _sources,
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
        // Last, so that what a start needs is seen without scrolling.
        if (starting.machineChoice case final words? when !starting.reviewNeedsAnAgent)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.normal),
            child: Text(words, key: const Key('start-machine-chose')),
          ),
        if (starting.modelWords case final words? when starting.reviewing == null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.normal),
            child: Text(words, key: const Key('start-model-words')),
          ),
      ],
    );
  }

  Widget _taskPanel(BuildContext context) {
    final starting = widget.starting;
    return FieldColumn(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (!starting.withoutAGate) ...<Widget>[
          _ChosenRepositories(
            starting: starting,
            sources: _sources,
            machine: widget.machine.isEmpty ? 'the machine' : widget.machine,
          ),
        ],
        // Required, and filled in from the repository.
        if (starting.reviewing == null)
          LabelledField(
            label: 'A name for this run',
            child: TextField(
              key: const Key('start-name'),
              controller: _nameShown(starting.name),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                helperText:
                    'Filled in from ${starting.withoutAGate
                        ? 'the project'
                        : starting.sources.length > 1
                        ? 'the repositories'
                        : 'the repository'}; change it '
                    'if you like. It names this piece of work and its container on the machine.',
                errorText: starting.nameProblem,
              ),
              onChanged: starting.callIt,
            ),
          ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.tight,
          children: [
            Text('Which agent', style: Theme.of(context).textTheme.titleSmall),
            if (starting.busy)
              const Reading(words: 'Asking the machine what it has…')
            else if (starting.agents.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.small),
                child: NoAgentYet(
                  onInstall: widget.onInstallAnAgent == null ? null : () => unawaited(widget.onInstallAnAgent!()),
                  wordsKey: const Key('start-no-agents'),
                ),
              ),
            _SideBySide(
              first: starting.busy || starting.agents.isEmpty
                  ? null
                  : DropdownButtonFormField<String>(
                      key: const Key('start-agent'),
                      hint: const Text('Choose an agent'),
                      initialValue: starting.agent,
                      isExpanded: true,
                      itemHeight: null,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      selectedItemBuilder: (context) => <Widget>[
                        if (starting.reviewing == null || starting.agents.length == 1)
                          Text(starting.machineMayChoose ? 'The machine chooses' : 'Choose an agent'),
                        for (final agent in starting.agentsInOrder)
                          Text(_nameOf(agent), overflow: TextOverflow.ellipsis),
                      ],
                      items: <DropdownMenuItem<String>>[
                        // Of several the machine takes none for a review, so there it is not offered.
                        if (starting.reviewing == null || starting.agents.length == 1)
                          const DropdownMenuItem<String>(child: Text('The machine chooses')),
                        for (final agent in starting.agentsInOrder)
                          DropdownMenuItem<String>(
                            value: agent.name,
                            child: StartAgentChoice(agent: agent, foundSignedIn: starting.foundSignedIn(agent)),
                          ),
                      ],
                      onChanged: starting.chooseAgent,
                    ),
              second: starting.reviewing != null
                  ? null
                  : FieldGroup(
                      field: StartModelField(
                        fieldKey: const Key('start-model'),
                        controller: _modelShown(starting.model),
                        onChanged: starting.chooseModel,
                      ),
                      explanation: Stack(
                        children: <Widget>[
                          // The longest words keep room until the machine answers, so the fields below stay in place.
                          Visibility(
                            visible: false,
                            maintainState: true,
                            maintainAnimation: true,
                            maintainSize: true,
                            child: Text(StartWork.modelHelpBefore, style: Theme.of(context).textTheme.bodySmall),
                          ),
                          Text(
                            starting.modelHelp,
                            key: const Key('start-model-help'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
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
          ],
        ),
        if (starting.reviewing == null)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.tight,
            children: [
              Text('How you are involved', style: Theme.of(context).textTheme.titleSmall),
              _WhichMode(starting: starting),
            ],
          ),
        // Only where it belongs: a greyed box for the two ways a person drives took the
        // room the start's buttons needed on a small window.
        if (starting.reviewing != null)
          TextField(
            key: const Key('start-prompt'),
            controller: _prompt,
            maxLines: 4,
            minLines: 2,
            decoration: const InputDecoration(
              labelText: 'What the agent is told besides (optional)',
              border: OutlineInputBorder(),
              helperText: 'It is told to review the pull request; this is added to it.',
            ),
            onChanged: starting.ask,
          )
        else if (starting.takesAPrompt) ...<Widget>[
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
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    spacing: Space.normal,
    children: <Widget>[
      if (widget.starting.offersChats) StartCard(child: _chatField(context)),
      if (widget.starting.givesCredentials) StartCard(child: _MoreCredentials(starting: widget.starting)),
    ],
  );

  Widget _chatField(BuildContext context) {
    final starting = widget.starting;
    final theme = Theme.of(context);
    final locked = starting.takesNoChat;
    final problem = starting.chatProblem;
    final there = locked ? const <String>[] : starting.chatsThere;
    return LabelledField(
      label: 'Chat',
      child: LayoutBuilder(
        builder: (context, room) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DropDown(
              width: room.maxWidth,
              field: (context, toggle, {required open}) => TextField(
                key: const Key('start-chat'),
                controller: _chatShown(starting.chat),
                enabled: !locked,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  errorMaxLines: 3,
                  errorText: problem,
                  suffixIcon: there.isEmpty
                      ? null
                      : IconButton(
                          key: const Key('start-chats'),
                          tooltip: 'Choose a chat',
                          icon: Icon(open ? Icons.arrow_drop_up : Icons.arrow_drop_down),
                          onPressed: toggle,
                        ),
                ),
                onChanged: starting.talkIn,
              ),
              list: (context, close) => ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: <Widget>[
                  for (final each in there)
                    ListTile(
                      key: ValueKey<String>('start-chat $each'),
                      dense: true,
                      selected: each == starting.chat,
                      selectedColor: theme.colorScheme.onSurface,
                      selectedTileColor: theme.colorScheme.primaryContainer.withValues(alpha: Opacities.chosenRow),
                      title: Text(each),
                      onTap: () {
                        close();
                        starting.talkIn(each);
                      },
                    ),
                ],
              ),
            ),
            if (problem == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.fieldGroup, Space.tight, Space.fieldGroup, 0),
                child: Text(
                  locked
                      ? 'This project is offline: its tasks take part in no chat.'
                      : 'Tasks of this project on this machine that are started with the same name talk in one chat. '
                            'Left empty, the task works on its own.',
                  style: theme.textTheme.bodySmall!.copyWith(
                    color: locked ? theme.disabledColor : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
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
  const StartAgentChoice({required this.agent, this.foundSignedIn = false, super.key});

  /// The agent reported by the selected machine.
  final Agent agent;

  /// Whether a start found it signed in, where the machine's list cannot say.
  final bool foundSignedIn;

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
    'CANNOT_SAY' when foundSignedIn => 'found signed in',
    'CANNOT_SAY' => 'cannot say whether it is signed in here',
    final other => other,
  };

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    // The list gives a row any height; a closed field that shows the row has room for one line.
    return LayoutBuilder(
      builder: (context, room) => Column(
        key: ValueKey<String>('start-agent-choice ${agent.name}'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            _mark == null || !room.hasBoundedHeight ? _nameOf(agent) : '${_nameOf(agent)} · $_mark',
            overflow: TextOverflow.ellipsis,
          ),
          if (!room.hasBoundedHeight) ...<Widget>[
            if (_mark case final mark?) Text(mark, style: small),
            if (agent.foundPaths.isNotEmpty)
              Text(agent.foundPaths.join(', '), overflow: TextOverflow.ellipsis, style: small),
          ],
        ],
      ),
    );
  }
}

/// The last part of [folder], by which its checkout is called.
String _folderName(String folder) => folder.split('/').lastWhere((each) => each.isNotEmpty, orElse: () => folder);

/// What the task works on, only shown: it is changed on the first step.
class _ChosenRepositories extends StatelessWidget {
  const _ChosenRepositories({required this.starting, required this.sources, required this.machine});

  final StartWork starting;
  final StartSources? sources;
  final String machine;

  @override
  Widget build(BuildContext context) {
    final several = starting.inANewCheckout;
    final names = several
        ? starting.sources.length == 1
              ? sourceShown(starting.sources.single)
              : '${starting.sources.length} repositories'
        : saidShown(switch (starting.reviewedCheckout) {
            final reviewed? => _folderName(reviewed.path),
            _ => starting.repository ?? starting.startsIn ?? '',
          });
    final project = starting.startsIn;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[sources?.place]),
      builder: (context, _) {
        final folder = starting.checkoutFolder ?? sources?.place.value;
        final name = saidShown(starting.checkoutName);
        final target = starting.readiness?.target;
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
                        else if (starting.reviewedCheckout case final here?)
                          'The checkout in ${saidShown(here.path)}${here.branch == null ? '' : ' on ${saidShown(here.branch!)}'}'
                        else if (starting.checkout case final here? when here.path.isNotEmpty)
                          'The checkout in ${saidShown(here.path)}${here.branch == null ? '' : ' on ${saidShown(here.branch!)}'}',
                        if (starting.reviewing case final chosen?)
                          'its pull request ${pullRequestWords(chosen)} is reviewed'
                        else if (target != null && target.intoACheckout)
                          '${starting.fromACheckout ? 'guarded: ' : ''}approved work goes back into it'
                              '${target.branch.isEmpty ? '' : ' as ${saidShown(target.branch)}'}'
                        else if (starting.online && target != null)
                          'online: each push goes at once to ${TargetWords.place(target)}, without a review',
                        if (project != null)
                          project == defaultProject ? 'Default project' : 'Project ${saidShown(project)}',
                        'to change it, go back to Repositories',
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
  final Widget? second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => first == null || second == null || room.maxWidth < Sizes.sideBySide
        ? FieldColumn(children: <Widget>[?first, ?second])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.normal,
            children: <Widget>[
              Expanded(child: first!),
              Expanded(child: second!),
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
            id: const Key('start-credential'),
            label: 'Which credential',
            value: entries.contains(_entry) ? _entry : null,
            onChanged: (chosen) => setState(() => _entry = chosen),
            choices: <Choice<String>>[
              for (final each in entries) Choice(each, each, id: Key('start-credential $each')),
            ],
          ),
          second: ChoiceField<String>(
            id: const Key('start-credential-for'),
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
                    id: Key('start-credential-for ${place.name}'),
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

/// The ways of being involved: with the agent, by default, or leaving it to run on its own.
class _WhichMode extends StatelessWidget {
  const _WhichMode({required this.starting});

  final StartWork starting;

  @override
  Widget build(BuildContext context) => ChoiceField<Mode>(
    // `Start` would default this — `UNATTENDED` with a prompt, `SHELL` without. Not relied
    // on: work is started *with* a mode, and a screen that picked one quietly
    // would be deciding whether anybody is going to be there.
    id: const Key('start-mode'),
    label: 'How you are involved',
    labelled: false,
    value: starting.mode,
    onChanged: (chosen) => chosen == null ? null : starting.chooseMode(chosen),
    // Two ways: an agent session ends in the container's
    // shell when the agent is left, so a start into a bare shell was a third way to the same
    // place. A shell is offered only to work that was started as one before.
    choices: <Choice<Mode>>[
      Choice(
        Mode.agent,
        Mode.agent.wordsWith(starting.agentShown),
        id: const Key('start-mode-agent'),
        means:
            'The agent starts at once and you talk to it. Leaving it (/exit) leaves you in a shell of the container. '
            'No time limit: it runs until it is stopped.',
      ),
      Choice(
        Mode.unattended,
        Mode.unattended.wordsWith(starting.agentShown),
        id: const Key('start-mode-unattended'),
        means:
            'It runs on its own, at most for the minutes below. A run still going then is ended, and what it made '
            'is kept.',
      ),
      if (starting.mode == Mode.shell)
        Choice(
          Mode.shell,
          Mode.shell.wordsWith(starting.agentShown),
          id: const Key('start-mode-shell'),
          means:
              'A terminal in the container. The agent does not start: nothing runs until you run it. '
              'No time limit: it runs until it is stopped.',
        ),
    ],
  );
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

/// [child], scrolled to when it appears, so that it is read whole.
class _ScrolledTo extends StatefulWidget {
  const _ScrolledTo({required this.child, super.key});

  final Widget child;

  @override
  State<_ScrolledTo> createState() => _ScrolledToState();
}

class _ScrolledToState extends State<_ScrolledTo> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What stands in the way of starting, and what to do about it.
///
/// Coloured by whether the person can act on it here. Unlocking a vault happens at the machine —
/// a daemon has no terminal to take a passphrase at — and that is a different sentence from *this
/// cannot be done*, so it is not drawn as a fault.
class _NotReady extends StatelessWidget {
  const _NotReady({
    required this.starting,
    required this.sources,
    this.onStoreTheCredential,
    this.onImportTheSignIn,
    this.onGrant,
    this.onLogIn,
    this.onOpenWithThisDevice,
    this.onFixInATerminal,
  });

  final StartWork starting;
  final StartSources? sources;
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
    final memoryShort = answer.outcome == StartOutcome.memoryShort;
    final missingOnline = const <StartOutcome>[
      StartOutcome.forgeCredentialMissing,
      StartOutcome.signingKeyMissing,
    ].contains(answer.outcome);
    // Which repository lacks what is told by the machine's answer for each; its one text says it line by line.
    final onTheRepositories =
        answer.outcome == StartOutcome.sourcesRefused &&
        sourceProblems(starting.sources, starting.checkOf).any((each) => !each.check.ready);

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
          if (onTheRepositories)
            SourceProblemsView(key: const Key('not-ready'), starting: starting, sources: sources)
          else
            Text(
              answer.whatToDo == answer.detail ? saidShown(answer.detail) : answer.whatToDo,
              key: const Key('not-ready'),
            ),
          // The daemon's own words, under ours where we have some. Never parsed, only shown. Those on several agents
          // name an option of its command, and the list of agents says the rest.
          if (!onTheRepositories &&
              answer.outcome != StartOutcome.severalAgents &&
              answer.detail.isNotEmpty &&
              answer.detail != answer.whatToDo) ...<Widget>[
            const SizedBox(height: Space.tight),
            // An unreadable upstream's ends with the command that fixes it, to be copied.
            if (upstream)
              SelectableText(
                answer.detail,
                key: const Key('not-ready-detail'),
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              Text(
                saidShown(answer.detail),
                key: const Key('not-ready-detail'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
          // A refused key is fixed on the machine; any of the four may be fixed elsewhere, or by waiting. Memory is
          // free again once a task was stopped, which nothing here sees by itself.
          if (answer.commandThatHelps case final command when command.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.small),
            CommandToCopy(command: command.map(quoteForAShell).join(' ')),
          ],
          if (upstream || memoryShort || missingOnline) ...<Widget>[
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
                '${each.published ?? false ? '  · the forge publishes this key' : ''}',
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
                'The machine could not confirm any of these with the forge, so nothing is trusted from here: '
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
          if (starting.takesAPrompt &&
              starting.refusedOutright &&
              answer.outcome.name != 'UNKNOWN_HOST_KEY' &&
              !memoryShort &&
              !missingOnline &&
              answer.outcome != StartOutcome.onlineRefused &&
              answer.outcome != StartOutcome.runtimeUnavailable) ...<Widget>[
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
