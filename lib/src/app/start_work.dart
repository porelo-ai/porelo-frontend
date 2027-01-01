import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'chat_choice.dart';
import 'fleet_backend.dart';
import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'start_refusals.dart' show SignInNeeded, checkoutRefusedWords, reviewClassRefusalWords, startRefusalWords;
import 'task_names.dart';
import '../wire/limit_factors.dart';
import 'lost_contact.dart';

/// The most characters Porelo accepts in a checkout name, including any number added to it.
const int longestCheckoutName = 63;

/// Where the repositories of a start come from.
enum StartWay {
  /// One repository of the project, in the machine's copy of it.
  oneRepository,

  /// Several repositories the person's own forge credentials reach, in a new checkout of the Default project.
  myForges,

  /// Several of the project's repositories, in a new checkout of that project.
  theProjects,
}

/// The name suggested for the checkout of [sources]: their directories joined, from four on the first two and how many
/// more there are. The word all of them begin with, up to a hyphen, stands once at the front. A name in [taken] is
/// numbered on.
String suggestedCheckoutName(List<ChosenSource> sources, [Set<String> taken = const <String>{}]) {
  final all = <String>[for (final each in sources) each.takes.toLowerCase()];
  final words = <String>{for (final each in all) each.split('-').first};
  final shared = all.length > 1 && words.length == 1 ? words.single : null;
  final named = <String>[
    ?shared,
    for (final each in all.length < 4 ? all : all.take(2))
      if (shared == null) each else if (each.length > shared.length) each.substring(shared.length + 1),
    if (all.length >= 4) ...<String>['plus', '${all.length - 2}'],
  ];
  return named.isEmpty ? '' : suggestedTaskName(named.join('-'), taken, maxLength: longestCheckoutName);
}

/// Starting work: which project, which agent, which way of being involved, and what to ask for.
///
/// The mode is the part worth being careful about. It is not decoration on a start button — it
/// says whether a person is going to be there. `Start` will default it (`UNATTENDED` when a
/// prompt is given, `SHELL` otherwise), and the default is deliberately not relied on here,
/// because work is started *with* a mode, and a screen that quietly picked one
/// would be answering that for somebody.
class StartWork extends ChangeNotifier with QuietAfterDispose, ChatChoice {
  /// Constructor: the sign-in it owns asks again whether work can start once the machine says signed in.
  StartWork() {
    signIn
      ..onSignedIn = _askAfterTheSignIn
      ..addListener(notifyListeners);
  }

  /// Asks again whether work can start once the sign-in ended, keeping what it ended as: the machine just said it.
  Future<void> _askAfterTheSignIn() async {
    final machine = _machine;
    if (machine != null) await _askWhetherItCanStart(machine);
  }

  /// The sign-in of the agent to run, on the machine the form was opened on: owned here, not by the dialog, so a
  /// rebuild or a step back never drops what it waits on.
  final SigningIn signIn = SigningIn();

  @override
  void dispose() {
    _typing?.cancel();
    // An answer still out is about nothing any more, and must not ask on.
    _dropTheQuestion();
    signIn
      ..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }

  /// Which project the work starts in, or null when nothing is being started.
  Project? project;

  /// The agents installed on this machine.
  List<Agent> agents = const <Agent>[];

  /// Agents that could not be read, and why. Shown rather than dropped: an agent missing from a
  /// list is indistinguishable from one that was never installed.
  Map<String, String> failures = const <String, String>{};

  /// Which agent was chosen, by the name `Agents` reports.
  String? agent;

  /// What the machine the form was opened on offers, as it said when it was opened; null while it did not say. Kept
  /// while the form is open, so that its steps do not change under the person, and until another one is opened.
  ContractCapabilities? _offered;

  bool _offers(String function) => _offered?.offers(function) ?? true;

  void _takeWhatItOffers(FleetBackend backend) => _offered = _offeredNow(backend);

  /// Whether the work starts without a gate, in an empty folder and without a repository, as the machine offers none.
  bool get withoutAGate => !_offers(PoreloFunction.gate);

  /// Whether several repositories, a new checkout and a repository of Default can be named, and the branches of one be
  /// read.
  bool get putsTogether => _offers(PoreloFunction.projects) && !withoutAGate;

  /// Whether the machine's folders and checkouts can be looked through.
  bool get readsFolders => _offers(PoreloFunction.machine);

  @override
  bool get offersChats => _offers(PoreloFunction.messaging);

  /// Whether the work can be given credentials beyond what its project names.
  bool get givesCredentials => _offers(PoreloFunction.vault);

  /// Whether a folder of the host can be given to the task. **Only where the machine said so**: any other refuses the
  /// start by name, so offering the choice there would only lead to that refusal. One given is always shown.
  bool get offersHostFolder => _given != null || (_offered?.offers(hostFolderFunction) ?? false);

  /// The function of a machine that gives a task a folder of its own.
  static const hostFolderFunction = PoreloFunction.hostDirectory;

  /// The folder of the machine given to the task, by its whole path as that machine said it; null for none. It is a path
  /// on that machine alone, so it goes with the machine.
  String? get hostFolder => _given?.path;

  _HostFolder? _given;

  /// The folder the person pressed for beside the reminder that named it, until the one start that takes it.
  _HostFolder? _accepted;

  /// Whether the person unfolded the card of the machine's folder in this form.
  bool hostFolderOpen = false;

  /// Whether the start gives the task a folder: a review is given none of what was chosen for work.
  bool get givesHostFolder => _given != null && reviewing == null;

  /// Gives the task the folder [path] of the machine the form is open on, or none.
  void giveHostFolder(String? path) {
    final on = _machine;
    givenByThePerson = true;
    _given = path == null || on == null ? null : _HostFolder(path, on: on, offered: _offeredNow(on));
    _accepted = null;
    // Taken back, the card stays as the person sees it.
    hostFolderOpen = true;
    notifyListeners();
  }

  /// Takes what a person chooses among the folders of the machine as it is now; null where the form is open on none. An
  /// answer that comes once the form is on another machine, or its machine was exchanged, gives nothing.
  void Function(String path)? asksForAHostFolder() {
    final on = _machine;
    if (on == null) return null;
    final asked = _HostFolder('', on: on, offered: _offeredNow(on));
    return (path) {
      if (_machine case final now? when asked.isOf(now)) giveHostFolder(path);
    };
  }

  /// Folds or unfolds the card of the machine's folder.
  void foldTheHostFolder() {
    hostFolderOpen = !hostFolderOpen;
    notifyListeners();
  }

  /// Takes the press on the button beside the reminder as the person's word for the folder it names, for the one start
  /// this press leads to.
  void acceptTheRisk() => _accepted = _given;

  /// Takes the person's word back: the press it came with started nothing.
  void dropTheAcceptance() => _accepted = null;

  _HostFolder? _takeTheAcceptance() {
    final accepted = _accepted;
    _accepted = null;
    return accepted;
  }

  void _dropTheHostFolder() {
    _given = null;
    _accepted = null;
    hostFolderOpen = false;
  }

  static ContractCapabilities? _offeredNow(FleetBackend on) =>
      on is SaysWhatItOffers ? (on as SaysWhatItOffers).offered : null;

  /// How somebody is meant to be involved. **Null until chosen.**
  Mode? mode;

  /// Which repository work starts in: the row it opened from, the only one, or a choice in the form.
  String? repository;

  /// The repository whose row opened this form, or null for a project-wide start.
  String? openedForRepository;

  /// The project's repositories an organization's machine has taken, where it said so; null offers every one, as on
  /// a machine that is no organization's.
  Set<String>? takenHere;

  /// Why the project's other repositories are not offered, one line per reason; null where all are.
  String? notOfferedWords;

  /// Where the work's repositories come from.
  StartWay way = StartWay.oneRepository;

  /// The repositories chosen for a new checkout, in their order; empty for a start in one repository.
  List<ChosenSource> sources = const <ChosenSource>[];

  /// The folder the new checkout is made in, on the machine; null for the machine's own place for checkouts.
  String? checkoutFolder;

  /// The new checkout's name, which its repository has too.
  String checkoutName = '';

  bool _checkoutNamed = false;

  /// The suggested names the machine refused in [checkoutFolder] as taken: only it knows what stands there.
  final Set<String> _checkoutsTaken = <String>{};

  /// How many suggested names are tried: each one has the machine ask every repository's forge again.
  static const int _mostNamesTried = 10;

  /// Whether the work starts on repositories put together in a new checkout.
  bool get inANewCheckout => way != StartWay.oneRepository;

  /// The project the work belongs to: Default for repositories of the person's own forges, else the one opened.
  String? get startsIn => way == StartWay.myForges && project != null ? defaultProject : project?.name;

  /// Where the new checkout is made, as the start names it; null for a start in one repository.
  NewCheckout? get newCheckout => inANewCheckout ? NewCheckout(checkoutName, folder: checkoutFolder) : null;

  /// Chooses where the repositories come from. What another way held is dropped: **a start goes one way alone**.
  Future<void> chooseWay(StartWay chosen) async {
    if (chosen == way) return;
    _goAnotherWay(chosen);
    if (chosen == StartWay.oneRepository) {
      if (!namesFirst && offeredRepositories.length == 1) return _takeRepository(offeredRepositories.single);
      final machine = _machine;
      if (machine != null && repositoryProblem == null) {
        unawaited(_askTheModels(machine));
        unawaited(_askWhetherItCanStart(machine));
      }
      return;
    }
    _askAboutTheSources();
  }

  void _goAnotherWay(StartWay chosen, {List<ChosenSource> of = const <ChosenSource>[]}) {
    givenByThePerson = true;
    final before = startsIn;
    _forgetTheWay();
    way = chosen;
    _leaveTheChatUnlessIn(before);
    sources = List<ChosenSource>.unmodifiable(of);
    repository = null;
    openedForRepository = null;
    checkout = null;
    _theRepositoriesChanged();
  }

  /// The project's repositories chosen, however many: one alone is worked on in the machine's copy of it, several in a
  /// new checkout.
  List<String> get chosenOfTheProject => way == StartWay.theProjects
      ? <String>[for (final each in sources) each.address]
      : <String>[if (way == StartWay.oneRepository) ?repository];

  /// Chooses the project's repository called [name], or takes it back where it is not [wanted].
  void chooseOfTheProject(String name, {required bool wanted}) {
    final chosen = chosenOfTheProject;
    if (wanted == chosen.contains(name)) return;
    if (wanted && !putsTogether) {
      _goAnotherWay(StartWay.oneRepository);
      return _takeRepository(name);
    }
    final together = way == StartWay.theProjects;
    final left = wanted ? chosen.length + 1 : chosen.length - 1;
    if (together && left > 1) return wanted ? putIn(ChosenSource(name)) : takeOut(name);
    if (left > 1) {
      _goAnotherWay(
        StartWay.theProjects,
        of: <ChosenSource>[
          for (final each in <String>[...chosen, name]) ChosenSource(each),
        ],
      );
      _askAboutTheSources();
      return;
    }
    _goAnotherWay(StartWay.oneRepository);
    final one = wanted ? name : chosen.where((each) => each != name).firstOrNull;
    if (one != null) _takeRepository(one);
  }

  void _forgetTheWay() {
    _typing?.cancel();
    _typing = null;
    way = StartWay.oneRepository;
    sources = const <ChosenSource>[];
    online = false;
    _classIsTheReviewers = false;
    checkoutFolder = null;
    checkoutName = '';
    _checkoutNamed = false;
    _checkoutsTaken.clear();
    _refusal = null;
    _review = null;
  }

  _Refusal? _refusal;

  SourceCheck? _refusedOnStarting(ChosenSource source) => switch (_refusal) {
    _Refusal(error: SourcesRefused(:final checks), :final choices) when choices._sources.contains(source) =>
      checks.where((each) => !each.ready && each.directory == source.takes).firstOrNull,
    _ => null,
  };

  /// What the machine said of the repository chosen [at] this place: what it refused while it started the work, until
  /// that repository is changed, else its answer to whether work can start.
  SourceCheck? checkOf(int at) => _refusedOnStarting(sources[at]) ?? sourceChecks.elementAtOrNull(at);

  /// Why the machine refused exactly these choices when it started the work, or null where it did not. **An answer that
  /// work can start does not take it back**: the machine finds it only once it fetches.
  String? get refusedOnStarting {
    final refusal = _refusal;
    if (refusal == null) return null;
    final choices = refusal.choices;
    switch (refusal.error) {
      case CheckoutRefused(:final reason, :final detail) when choices._newCheckout != null:
        return inANewCheckout && newCheckout == choices._newCheckout
            ? 'The new checkout could not be made: ${checkoutRefusedWords(reason, saidShown(detail))}'
            : null;
      case SourcesRefused(:final checks) when inANewCheckout:
        if (sources.any((each) => _refusedOnStarting(each) != null)) {
          return 'A repository could not take part when the work was started; the reason stands below.';
        }
        final onARow = checks.any(
          (check) => !check.ready && choices._sources.any((each) => each.takes == check.directory),
        );
        return !onARow && listEquals(sources, choices._sources)
            ? startRefusalWords(refusal.error, machine: 'the machine')
            : null;
      case final error when choices._refusedForItsClass(error) != null:
        return reviewRefused;
      default:
        return !inANewCheckout && choices._newCheckout == null && repository == choices._repository
            ? startRefusalWords(refusal.error, machine: 'the machine')
            : null;
    }
  }

  /// Why the machine refused the review on screen for its class when it was started, or null where it did not.
  String? get reviewRefused => switch (_refusal) {
    _Refusal(:final error, :final choices)
        when reviewing?.url == choices._review?.pullRequest.url && online == choices._online =>
      choices._refusedForItsClass(error),
    _ => null,
  };

  /// Lets the same choices be started once more, after what was refused was put right elsewhere.
  void tryAgainAsItIs() {
    _refusal = null;
    readiness = null;
    notifyListeners();
    final machine = _machine;
    if (machine != null) unawaited(_askWhetherItCanStart(machine));
  }

  /// Opens it again on [choices], whose start failed once the form had closed, asking [backend] everything anew.
  /// [refusal] is what the machine refused of them, null where it was not for them that the start failed.
  Future<void> openAgain(FleetBackend backend, Project project, StartChoices choices, Object? refusal) async {
    _defaultRepository = null;
    _takeWhatItOffers(backend);
    this.project = project;
    // A review is picked on the step that names a checkout.
    namesFirst = choices._review != null;
    openedForRepository = null;
    _forgetTheWay();
    _review = choices._review;
    _offerEvery();
    checkout = choices._checkout;
    way = choices._way;
    sources = choices._sources;
    checkoutFolder = choices._newCheckout?.folder;
    checkoutName = choices._newCheckout?.name ?? '';
    _checkoutNamed = checkoutName.isNotEmpty;
    repository = choices._repository;
    agent = choices._agent;
    mode = choices._mode;
    // The folder is there again, the word for it is not: the reminder stands before each start.
    _dropTheHostFolder();
    if (choices._hostFolder case final given? when given.isOf(backend)) _given = given;
    prompt = choices._prompt;
    name = choices._name;
    _named = name.isNotEmpty;
    chat = choices._chat;
    _listed = const <Task>[];
    problem = null;
    _forgetTheModel();
    if (choices._modelChosen) {
      model = choices._model;
      _modelChosen = true;
      _modelFor = choices._modelFor;
    }
    _forgetReadiness();
    _refusal = refusal == null ? null : _Refusal(refusal, choices);
    if (_review != null) {
      online = choices._online;
      _classIsTheReviewers = choices._classIsTheReviewers;
      _chosenOnline = choices._chosenOnline;
    } else if (choices._online) {
      final opening = _opening;
      busy = true;
      notifyListeners();
      final same = await _standsForItsCheckout(backend, choices);
      if (opening != _opening) return;
      online = same;
    }
    final reading = _reading(backend);
    // An opening empties these two, which belong to this very start.
    credentials = choices._credentials;
    minutesText = choices._minutesText;
    // All of it was given by the person before.
    givenByThePerson = true;
    notifyListeners();
    await reading;
  }

  /// Whether the repository of [choices] is still the checkout its person chose online for: its name in Default may
  /// stand for another one by now. Where the machine does not say, it is not.
  Future<bool> _standsForItsCheckout(FleetBackend backend, StartChoices choices) async {
    try {
      return (await backend.defaultRepositories()).any(
        (each) =>
            each.name == choices._repository && each.source == 'CHECKOUT' && each.upstream == choices._checkout?.path,
      );
    } on Exception {
      return false;
    }
  }

  /// Puts [source] into the new checkout, or in the place of the one with its address; [typed] while a person still
  /// types.
  void putIn(ChosenSource source, {bool typed = false}) {
    if (!inANewCheckout) return;
    givenByThePerson = true;
    _checkoutNamed = _checkoutNamed && checkoutName.isNotEmpty;
    final at = sources.indexWhere((each) => each.address == source.address);
    sources = List<ChosenSource>.unmodifiable(
      at < 0
          ? <ChosenSource>[...sources, source]
          : <ChosenSource>[...sources.take(at), source, ...sources.skip(at + 1)],
    );
    _theRepositoriesChanged();
    _askAboutTheSources(typed: typed);
  }

  /// The SSH address of each repository chosen from a forge's list, by its https one; kept over a start that is refused
  /// and opened again.
  final Map<String, String> sshOf = <String, String>{};

  /// What a forge's list said of each repository chosen from it, by the address it is reached at; kept as [sshOf] is, so
  /// that it is called the same once the list no longer shows it.
  final Map<String, ReachedRepository> listedAs = <String, ReachedRepository>{};

  /// Reaches each repository of [addresses] at the address named there instead, with the branch and the directory it
  /// had, and asks the machine again.
  void reachOver(Map<String, String> addresses) {
    if (!inANewCheckout) return;
    givenByThePerson = true;
    for (final MapEntry(key: https, value: over) in addresses.entries) {
      if (listedAs[https] case final listed?) listedAs[over] = listed;
    }
    sources = List<ChosenSource>.unmodifiable(<ChosenSource>[
      for (final each in sources)
        ChosenSource(addresses[each.address] ?? each.address, branch: each.branch, directory: each.directory),
    ]);
    _theRepositoriesChanged();
    _askAboutTheSources();
  }

  /// Takes the repository at [address] out of the new checkout.
  void takeOut(String address) {
    if (!inANewCheckout) return;
    givenByThePerson = true;
    _checkoutNamed = _checkoutNamed && checkoutName.isNotEmpty;
    sources = List<ChosenSource>.unmodifiable(sources.where((each) => each.address != address));
    _theRepositoriesChanged();
    _askAboutTheSources();
  }

  /// Takes what was typed as the new checkout's name.
  void callTheCheckout(String typed) {
    if (!inANewCheckout) return;
    givenByThePerson = true;
    checkoutName = typed.trim();
    // Emptied, it stays empty while somebody types: a suggestion put back at once could never be replaced.
    _checkoutNamed = true;
    _theRepositoriesChanged();
    _askAboutTheSources(typed: true);
  }

  /// Chooses the folder on the machine the new checkout is made in; null for the machine's own place.
  void makeItIn(String? folder) {
    if (!inANewCheckout) return;
    givenByThePerson = true;
    checkoutFolder = folder;
    _checkoutsTaken.clear();
    _theRepositoriesChanged();
    _askAboutTheSources();
  }

  /// Drops what was said of the repositories before: no answer about them, one still out included, ever makes this
  /// start ready.
  void _theRepositoriesChanged() {
    _typing?.cancel();
    _typing = null;
    _dropTheQuestion();
    _modelsAsked++;
    readiness = null;
    _models = null;
    _canStartFailed = false;
    _takeBackTheAskProblem();
    if (!_modelChosen) {
      model = '';
      _modelFor = '';
    }
    if (!_checkoutNamed) checkoutName = suggestedCheckoutName(sources, _checkoutsTaken);
    _readTheNamesTaken();
    _suggestAName();
    notifyListeners();
  }

  /// Whether [answer] refuses a name only suggested here as taken: the next number is then asked about in its place. A
  /// name the person typed is never changed.
  bool _numbersTheNameOn(Readiness answer) {
    if (!inANewCheckout || _checkoutNamed || _checkoutsTaken.length >= _mostNamesTried) return false;
    if (answer.outcome != StartOutcome.checkoutRefused || answer.checkoutReason != 'NAME_TAKEN') return false;
    _checkoutsTaken.add(checkoutName);
    _theRepositoriesChanged();
    _askAboutTheSources();
    return true;
  }

  void _askAboutTheSources({bool typed = false}) {
    if (_machine == null || _sourcesProblem != null) return;
    if (typed) {
      _typing = Timer(askAfterTyping, _askAboutTheSources);
      notifyListeners();
      return;
    }
    _typing = null;
    final machine = _machine!;
    unawaited(_askTheModels(machine));
    unawaited(_askWhetherItCanStart(machine));
  }

  /// How long after the last letter typed about a new checkout the machine is asked: it then asks every repository's
  /// forge, which must not happen for each letter.
  static Duration askAfterTyping = const Duration(milliseconds: 400);

  Timer? _typing;

  /// What is still to say of the new checkout before the machine is asked about it, or null when nothing is.
  String? get _sourcesProblem {
    if (sources.isEmpty) return 'Choose at least one repository.';
    if (sources.any((each) => each.takes.isEmpty)) return 'Give each repository a directory.';
    if (checkoutNameProblem case final problem?) return problem;
    final folder = checkoutFolder;
    return folder == null || folder.startsWith('/') ? null : 'Name the folder by its whole path.';
  }

  /// Why the new checkout cannot have the name on screen, or null when it can.
  String? get checkoutNameProblem => checkoutName.isEmpty
      ? 'Give the new checkout a name.'
      : checkoutName.length > longestCheckoutName
      ? 'The name of a checkout holds at most $longestCheckoutName characters; this one has ${checkoutName.length}.'
      : RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$').hasMatch(checkoutName)
      ? null
      : 'The name of a checkout holds only lowercase letters, digits and "-", and starts and ends with a letter or '
            'a digit.';

  /// What the machine said of each repository chosen, in their order; empty while it said nothing of these.
  List<SourceCheck> get sourceChecks =>
      inANewCheckout && readiness?.sources.length == sources.length ? readiness!.sources : const <SourceCheck>[];

  /// Why the subtrees of the one repository's checkout hold the start, where the form shows them; null where it does
  /// not.
  String? Function()? subtreesProblem;

  /// Drops what the machine said, an answer still out included: the checkout it is about changed since.
  void dropTheAnswer() {
    _dropTheQuestion();
    readiness = null;
    // What was refused on starting was about the checkout before the change.
    _refusal = null;
    notifyListeners();
  }

  /// Said on the steps after the one a refused repository is changed on.
  static const changeTheRepositories = 'A repository cannot take part as chosen; go back to Repositories to change it.';

  static const _onItsRow = 'A repository cannot take part as chosen; its row says why.';
  static const _saidAbove = 'A repository cannot take part as chosen; the reason stands above.';

  /// What the machine refuses of the repositories or the place of the new checkout, or null when nothing of them.
  String? get _refusedSources => switch (readiness?.outcome) {
    // Only where each has a row to say why on.
    StartOutcome.sourcesRefused when inANewCheckout || subtreesProblem?.call() != null =>
      inANewCheckout ? _saidAbove : _onItsRow,
    StartOutcome.checkoutRefused =>
      'The new checkout cannot be made: '
          '${checkoutRefusedWords(readiness!.checkoutReason, saidShown(readiness!.detail))}',
    _ => null,
  };

  /// Offers only [taken], the repositories the machine has, saying [words] of the others: a task started in one it
  /// does not have would have nothing to work in.
  void offerOnly(Set<String> taken, String? words) {
    takenHere = taken;
    notOfferedWords = words;
    if (openedForRepository != null && !taken.contains(openedForRepository)) openedForRepository = null;
    if (repository != null && !taken.contains(repository)) {
      // Unchosen as a choice is: its name and its answer, one still out too, went with it.
      repository = null;
      _dropTheQuestion();
      readiness = null;
      _suggestAName();
    }
    notifyListeners();
    // One left to work in has nothing to choose, as on opening.
    final offered = offeredRepositories;
    if (!namesFirst && repository == null && offered.length == 1) _takeRepository(offered.single);
  }

  /// Forgets what a machine said it has, for a start opened afresh.
  void _offerEvery() {
    takenHere = null;
    notOfferedWords = null;
  }

  /// The repositories to choose among: the work repositories, of them only those the machine has where it said, and
  /// **never one its own Porelo says it does not carry**, which it would refuse a start in.
  List<String> get offeredRepositories => [
    for (final name in project?.workRepositories ?? const <String>[])
      if ((takenHere == null || takenHere!.contains(name)) && !_notCarried.contains(name)) name,
  ];

  /// The project's repositories the machine's own Porelo says it does not carry.
  Set<String> get _notCarried => <String>{
    for (final each in project?.repositoryStates ?? const <Repository>[])
      if (each.carriedHere == false) each.name,
  };

  /// [name] where work can start in it on the machine, or null where its Porelo says it does not carry it, which is
  /// then said: chosen again, never sent to be refused.
  String? _carried(String? name) {
    if (name == null || !_notCarried.contains(name)) return name;
    notOfferedWords = 'The machine does not carry $name, and would refuse a start there.';
    return null;
  }

  /// The checkout on the machine this start was asked from, or null where none was.
  CheckoutHere? checkout;

  /// Whether the person chose that the work of this one start from a checkout goes to the central forge at once,
  /// without a review, or that a review is online. **Only the person sets it**, or the task that reviews again, and
  /// another checkout, pull request, way, project or machine takes it back.
  bool online = false;

  /// Whether this one start goes out from a checkout in Default, whose class the person chooses.
  bool get fromACheckout =>
      startsIn == defaultProject && !inANewCheckout && !withoutAGate && (checkout?.path.isNotEmpty ?? false);

  /// Whether the start is sent as online: only one in Default from a checkout can be.
  bool get _sendsOnline => online && startsIn == defaultProject && !inANewCheckout && !withoutAGate;

  /// The branch the checkout is on, where the work starts in the repository the checkout is of: the machine cannot
  /// see a checkout here, so it is told. Null for a detached checkout or another repository, which start as the
  /// machine decides.
  String? get checkoutBranch => repository != null && repository == checkout?.repository ? checkout?.branch : null;

  /// Whether the person gave or changed anything since the form was opened. What the machine's answers fill in is
  /// not theirs, so leaving the form never asks about it.
  bool givenByThePerson = false;

  /// Whether a repository has to be chosen: whenever the machine named any. A machine older than
  /// repositories per project names none and is sent none, and work without a gate has none.
  bool get needsARepository =>
      !withoutAGate && !inANewCheckout && (project?.workRepositories ?? const <String>[]).isNotEmpty;

  ({OpenPullRequest pullRequest, CheckoutHere checkout})? _review;

  /// Chooses the review of [pullRequest], open from the checkout [of], in place of work; work with null.
  void review(OpenPullRequest? pullRequest, {CheckoutHere? of}) {
    final before = _review?.pullRequest;
    _review = pullRequest == null || of == null ? null : (pullRequest: pullRequest, checkout: of);
    final now = _review?.pullRequest;
    if (now?.url != before?.url) {
      online = false;
      _classIsTheReviewers = false;
    }
    _keepTheReviewersClass();
    notifyListeners();
  }

  /// The class of the task that reviews the pull request again, guarded or online; null where a new one does, or where
  /// the machine's list says none of it.
  String? get reviewersClass {
    final by = reviewing?.reviewedBy;
    if (by == null) return null;
    final its = _listed.where((each) => each.project == defaultProject && each.task == by).firstOrNull?.securityClass;
    return its == 'guarded' || its == 'online' ? its : null;
  }

  /// What a person calls [task] of Default, which reviewed a pull request.
  String reviewerShown(String task) =>
      _listed.where((each) => each.project == defaultProject && each.task == task).firstOrNull?.shownInItsProject ??
      taskNameShown([task]);

  /// Whether [online] is the class of the task that reviews again, and not what the person chose.
  bool _classIsTheReviewers = false;

  /// What the person had chosen before [online] became the class of such a task.
  bool _chosenOnline = false;

  /// Takes over the class of the task that reviews again, and gives the person's own choice back once none keeps it.
  void _keepTheReviewersClass() {
    if (reviewing == null) return;
    if (reviewersClass case final its?) {
      if (!_classIsTheReviewers) _chosenOnline = online;
      _classIsTheReviewers = true;
      online = its == 'online';
    } else if (_classIsTheReviewers) {
      _classIsTheReviewers = false;
      online = _chosenOnline;
    }
  }

  /// Whether the review on screen cannot be online, by the machine's answer to whether it can start.
  bool get reviewCannotBeOnline => reviewing != null && online && _heldBeforeTheAgent;

  /// Said on the steps after the one that holds the choice, which says why.
  static const changeTheClass = 'The review cannot be online as things are; go back to Repositories to see why.';

  /// The pull request to be reviewed, while the start is one a review can be: from a checkout, in Default.
  OpenPullRequest? get reviewing => inANewCheckout || startsIn != defaultProject ? null : _review?.pullRequest;

  /// The checkout whose pull request is reviewed, on the branch it is open from; null for work.
  CheckoutHere? get reviewedCheckout => reviewing == null ? null : _review?.checkout;

  /// Whether the machine takes the agent itself: of several a review takes none.
  bool get reviewNeedsAnAgent => reviewing != null && agent == null && agents.length > 1;

  /// What an unattended run is asked to do.
  String prompt = '';

  /// The unattended run's time limit as typed, including input that still needs correction.
  String minutesText = '30';

  /// The unattended run's time limit, absent for a session or invalid input.
  int? get minutes => takesAPrompt && minutesProblem == null ? int.tryParse(minutesText) : null;

  /// Why the time limit cannot be used, absent for sessions that have no limit.
  String? get minutesProblem {
    if (!takesAPrompt) return null;
    final number = int.tryParse(minutesText);
    // The contract's int is 32 bits: a larger number would reach the machine as another one.
    return RegExp(r'^[0-9]+$').hasMatch(minutesText) && number != null && number >= 1 && number <= 2147483647
        ? null
        : 'Enter a whole number of minutes, from 1 to 2147483647.';
  }

  /// Takes the time limit typed for unattended work.
  void allowMinutes(String typed) {
    givenByThePerson = true;
    minutesText = typed;
    notifyListeners();
  }

  /// The model the work runs, as the field holds it: the default for the provider the machine names, one typed, one
  /// carried over from the task it goes on with, or empty. Sent only when not empty: absent, the machine takes the
  /// provider's default, else the agent's own.
  String model = '';

  /// Whether [model] was typed, rather than taken from a default.
  bool _modelChosen = false;

  /// The provider [model] is for, or empty while none is known.
  String _modelFor = '';

  /// The agent [model] was typed or carried over under, the person's pick (null where the machine chooses): a model
  /// typed before the machine named a provider is taken for the provider of that agent alone.
  String? _modelAgent;

  /// What became of a model chosen for one provider when the machine named another, or null.
  String? modelWords;

  /// The model a start that names none would run on, per provider, as the form's machine answered for its project
  /// and repository; null while not answered, from a machine older than it, or where it failed.
  List<ProviderModel>? _models;

  /// Counts the questions about [_models], so an answer about another project or repository lands nowhere.
  int _modelsAsked = 0;

  /// The model the machine says a start runs on for the provider it names for this start (`CanStart`'s), **never
  /// another provider's**; null where it said none, or no provider is known.
  ProviderModel? get defaultModel =>
      ProviderModel.forProvider(_models ?? const <ProviderModel>[], readiness?.provider ?? '');

  /// Asks the form's machine which model a start would run on per provider, for the project and repository known
  /// now; not served or failed, the field stays empty and the machine takes the provider's default.
  Future<void> _askTheModels(FleetBackend backend) async {
    final asked = ++_modelsAsked;
    _models = null;
    final where = project;
    if (where == null ||
        !where.canStartWork ||
        !_offers(PoreloFunction.projects) ||
        (needsARepository && repository == null)) {
      return;
    }
    // Counted as a question out: nothing starts on a model said for another repository before this one's is said.
    _questionsOut++;
    try {
      final models = await backend.providerModels(startsIn!, repository: repository);
      if (asked != _modelsAsked || !identical(backend, _machine)) return;
      _models = models;
      _fitTheModel();
    } on FeatureNotSupported {
      return;
    } on DaemonRefusal {
      return;
    } on Disconnected {
      return;
    } finally {
      _questionsOut--;
      notifyListeners();
    }
  }

  /// What [modelHelp] says until the machine named its provider.
  static const modelHelpBefore =
      'Left empty, the machine takes the default model of the provider it uses, else the agent’s own. '
      'It has not said which provider that is yet.';

  /// What the model field says of what it holds, for a person.
  String get modelHelp {
    final provider = readiness?.provider ?? '';
    final fallback = defaultModel;
    if (model.isEmpty) {
      if (provider.isEmpty) {
        return modelHelpBefore;
      }
      if (fallback == null) {
        return 'Left empty, the machine takes the default model of $provider, else the agent’s own; it did not say '
            'which that is.';
      }
      return fallback.model.isEmpty
          ? 'The agent’s own default: nothing names a model for $provider.'
          : 'Left empty, the machine takes ${fallback.shown}, the default for $provider ${_whence(fallback)}.';
    }
    if (!_modelChosen && fallback != null && fallback.model == model) {
      return '${fallback.shown}, the default for $provider ${_whence(fallback)}. Change it if you like.';
    }
    return _modelFor.isEmpty ? 'As typed.' : 'As typed, for $_modelFor.';
  }

  static String _whence(ProviderModel named) => switch (named.from) {
    'repository' => 'from the repository',
    'project' => 'from the project',
    'agent' => 'as the agent’s own',
    '' => 'on the machine',
    final other => 'from $other',
  };

  /// Takes what was typed as the model. Emptied, it follows the provider's default again.
  void chooseModel(String typed) {
    givenByThePerson = true;
    model = typed.trim();
    _modelChosen = model.isNotEmpty;
    // The answer on screen is about the agent chosen now, or there is none yet: never the agent before's provider.
    _modelFor = readiness?.provider ?? '';
    _modelAgent = agent;
    modelWords = null;
    notifyListeners();
  }

  /// Fits the model to the provider the machine now names: a default follows it, and a model chosen for another
  /// provider is cleared, with a word, rather than sent where it means nothing.
  void _fitTheModel() {
    final provider = readiness?.provider ?? '';
    final fallback = defaultModel;
    if (!_modelChosen) {
      // No provider known: none, rather than a default of a provider that may not run.
      model = fallback?.model ?? '';
      _modelFor = provider;
      return;
    }
    // An answer that names no provider, or none at all, says nothing about the model: kept for the agent it was typed
    // for, and never sent for another.
    if (provider.isEmpty || _canStartFailed) {
      if (_modelAgent == agent) return;
      modelWords = '$model was for ${_modelFor.isEmpty ? 'another agent' : _modelFor}; the model is left empty now.';
      model = '';
      _modelChosen = false;
      _modelFor = '';
      return;
    }
    if (_modelFor == provider) return;
    // Typed before any provider was named: it is that agent's, and taken only for an answer about it.
    if (_modelFor.isEmpty && _modelAgent == agent) {
      _modelFor = provider;
      return;
    }
    modelWords =
        '$model was for ${_modelFor.isEmpty ? 'another agent' : _modelFor}; the model is '
        '${fallback == null ? 'the agent’s own default' : fallback.shown} now.';
    model = fallback?.model ?? '';
    _modelChosen = false;
    _modelFor = provider;
  }

  /// Starts the model afresh: none until the machine names a provider.
  void _forgetTheModel() {
    model = '';
    _modelChosen = false;
    _modelFor = '';
    _modelAgent = agent;
    modelWords = null;
  }

  /// What to call the work, or empty to let the machine name it.
  ///
  /// Optional on purpose: `Start` names a task when nothing else does, and a name somebody had to
  /// invent before they could begin is a question asked at the worst moment.
  String name = '';

  /// Whether the person typed the name, rather than taking the one suggested.
  bool _named = false;

  /// The names of the project's tasks on the machine, which a suggested name never reuses.
  Set<String> _taken = const <String>{};

  /// The machine's tasks as last read for this form.
  List<Task> _listed = const <Task>[];

  void _readTheNamesTaken() {
    final where = startsIn;
    _taken = <String>{
      for (final task in _listed)
        if (task.project == where && task.task.isNotEmpty) task.task,
    };
  }

  /// Fills the name in from the repository (a task's name is required, and
  /// an unnamed start was called `shell`, which read as the wrong mode): its name, made one a task
  /// can have, and numbered on where a task of the project has it already. Never over a typed one.
  void _suggestAName() {
    if (_named) return;
    final after = inANewCheckout && checkoutName.isNotEmpty ? checkoutName : null;
    name = suggestedTaskName(after ?? repository ?? project?.name ?? '', _taken);
  }

  /// The vault's entries, by name, or empty while the vault cannot be read.
  List<Credential> vaultEntries = const <Credential>[];

  /// The destinations this machine declares, or null when it cannot list them.
  List<Destination>? destinations;

  /// The model providers this machine declares, which a vault entry can be given for as well.
  List<Provider> providers = const <Provider>[];

  /// The credentials this work is given beyond what its project names: a vault entry's name to
  /// the destination it is for. **Never chosen for somebody**, and emptied whenever it is opened.
  Map<String, String> credentials = const <String, String>{};

  /// Gives the work [entry] for [destination], replacing what that entry was for before.
  void grant(String entry, String destination) {
    givenByThePerson = true;
    credentials = <String, String>{...credentials, entry: destination};
    _askAgainAboutCredentials();
  }

  /// Takes [entry] away from the work again.
  void withdraw(String entry) {
    givenByThePerson = true;
    credentials = <String, String>{...credentials}..remove(entry);
    _askAgainAboutCredentials();
  }

  /// Asked again, not kept: whether work can start turns on what it is given.
  void _askAgainAboutCredentials() {
    readiness = null;
    notifyListeners();
    final machine = _machine;
    if (machine != null) unawaited(_askWhetherItCanStart(machine));
  }

  /// How long to wait before asking once more whether work can start, where the machine refused an
  /// agent it lists.
  static Duration askAgainAfter = const Duration(seconds: 2);

  bool _askedAgain = false;

  /// The key the host offers that the forge publishes too, where the machine never met the host:
  /// trusted from here with one press, as binding a machine does.
  HostKey? get publishedOffer => readiness?.outcome.name != 'UNKNOWN_HOST_KEY'
      ? null
      : readiness!.hostKeys.where((each) => each.published ?? false).firstOrNull;

  /// Trusts the key the forge publishes for the host, then asks again whether work can start.
  Future<void> trustThePublishedKey() async {
    final offer = publishedOffer;
    final host = readiness?.host ?? '';
    final machine = _machine;
    if (offer == null || host.isEmpty || machine == null) return;
    final opening = _opening;
    try {
      final trusted = await machine.trustHostKey(host, offer.fingerprint);
      if (opening != _opening) return;
      if (!trusted.recorded) problem = trusted.detail.isEmpty ? 'Nothing was recorded.' : saidShown(trusted.detail);
    } on DaemonRefusal catch (refusal) {
      if (opening != _opening) return;
      problem = _refused(refusal, 'trusting $host’s key');
    }
    readiness = null;
    notifyListeners();
    await _askWhetherItCanStart(machine);
  }

  /// Whether an allowance is on its way to the machine, so that it is not sent twice.
  bool allowing = false;

  /// Allows what the repository's `porelo.yml` sets, exactly as in the answer [shown] to the person - one that arrived
  /// since may ask for something else - then asks again whether work can start.
  Future<void> allowTheSettings(Readiness shown) async {
    final repository = this.repository;
    final machine = _machine;
    if (allowing) return;
    if (shown.settingsHash.isEmpty || repository == null || machine == null) return;
    allowing = true;
    _settingsAnswered = shown;
    problem = null;
    notifyListeners();
    final opening = _opening;
    try {
      final allowed = await machine.allowSettings(repository, shown.settingsHash);
      if (opening != _opening) return;
      if (!allowed.allowed) {
        problem = allowed.outcome == 'CHANGED'
            ? 'porelo.yml changed after it was shown, so nothing was allowed. Read what it sets now.'
            : (allowed.detail.isEmpty
                  ? 'Nothing was allowed (${saidShown(allowed.outcome)}).'
                  : saidShown(allowed.detail));
      }
    } on DaemonRefusal catch (refusal) {
      if (opening != _opening) return;
      problem = _refused(refusal, "allowing $repository's settings");
    } on Disconnected catch (lost) {
      if (opening != _opening) return;
      problem = lostContact(lost);
    } finally {
      if (opening == _opening) {
        readiness = null;
        notifyListeners();
        try {
          await _askWhetherItCanStart(machine);
        } finally {
          if (opening == _opening) {
            allowing = false;
            _settingsAnswered = null;
            notifyListeners();
          }
        }
      }
    }
  }

  /// The machine's answer that asks to allow a repository's settings, or null where it asks nothing of them. It stays
  /// until the machine has answered anew after an allowance, so that the question does not go and come back.
  Readiness? get settingsQuestion => switch (readiness) {
    final answer? when answer.outcome == StartOutcome.settingsNotAllowed && answer.settingsToAllow.isNotEmpty => answer,
    null => _settingsAnswered,
    _ => null,
  };

  Readiness? _settingsAnswered;

  /// Whether the agent list is being read.
  bool busy = false;

  /// Why it could not be read or started, in words.
  String? problem;

  /// What [problem] says of a failed question whether work can start, taken back once the machine answers it.
  String? _askProblem;

  /// Whether work can start here, as the daemon answers it. Null until it has been asked.
  ///
  /// Asked when the dialog opens and again when the agent changes, never cached for the session:
  /// what it answers turns on what the vault holds, and that changes without anything else
  /// changing.
  Readiness? readiness;

  /// Whether a prompt belongs with the chosen mode.
  ///
  /// Only with `UNATTENDED`. The backend accepts `SHELL` with a prompt and records `SHELL`, which
  /// would say a person is driving a run nobody is attached to — so the combination is not
  /// offered rather than sent and regretted.
  bool get takesAPrompt => mode == Mode.unattended;

  /// Whether there is enough to start with: nothing is left to say of the repository, the task or its chat.
  bool get ready => repositoryProblem == null && taskProblem == null && chatProblem == null;

  /// Why the choice of repository holds the start, or null when it does not.
  String? get repositoryProblem => inANewCheckout
      ? _sourcesProblem ?? _refusedSources ?? refusedOnStarting
      : needsARepository && repository == null && reviewing == null
      ? 'Choose which repository the work starts in.'
      // A review refused for its class is asked anew by its next start: once told, that holds nothing.
      : subtreesProblem?.call() ?? (reviewRefused == null ? refusedOnStarting : null);

  /// Why what is said of the task holds the start, or null when nothing does: first what is still to give, then what
  /// the machine answers.
  ///
  /// An unattended run with no prompt is the one combination that would start something and then
  /// have nothing for it to do.
  String? get taskProblem => givenProblem ?? machineProblem;

  /// Why what the person gives for the task holds the start, or null when nothing of it does.
  String? get givenProblem {
    if (project == null) return 'No project is selected.';
    if (busy) return 'Wait for the machine to say which agents it has.';
    // Its name, its mode and its task are the machine's.
    if (reviewing != null) return reviewNeedsAnAgent ? 'Choose the agent that reviews it.' : null;
    if (nameProblem case final problem?) return problem;
    if (name.isEmpty) return 'Give this run a name.';
    if (mode == null) return 'Choose how you take part.';
    if (takesAPrompt && prompt.trim().isEmpty) return 'Say what to ask it to do.';
    return minutesProblem;
  }

  /// Why the machine's answers hold the start, or null when they do not.
  String? get machineProblem {
    if (_asking || _typing != null) return 'Wait for the machine to say whether work can start.';
    // The machine judges the repository last, which a review names by its checkout alone: that one missing is no
    // refusal of it.
    if (reviewing != null) {
      if (agents.isEmpty) return 'No agent is known on this machine to run it.';
      return _signInProblem ??
          (_canStartFailed ? 'The machine did not say whether work can start. Ask it again.' : null) ??
          (reviewCannotBeOnline ? changeTheClass : null) ??
          (refusedForADestination ? saidShown(readiness!.whatToDo) : null);
    }
    if (inANewCheckout && _sourcesProblem == null && (readiness == null || _canStartFailed)) {
      return 'The machine did not say whether work can start. Ask it again.';
    }
    if (agentToRun == null && !(_heldBeforeTheAgent && agents.isNotEmpty)) {
      return agents.isEmpty ? 'No agent is known on this machine to run it.' : 'Choose the agent that runs it.';
    }
    if (refusedOutright) {
      // Said on the steps after the one that holds the rows.
      return const <String>{_onItsRow, _saidAbove}.contains(_refusedSources)
          ? changeTheRepositories
          : _refusedSources ?? saidShown(readiness!.whatToDo);
    }
    // Nothing is asked of the machine yet, which the repositories' own step says.
    if (inANewCheckout && _sourcesProblem != null) return null;
    if (inANewCheckout && !(readiness?.readyFor(sources) ?? false)) {
      return 'The machine did not check every repository chosen, so nothing starts. Ask it again.';
    }
    return _signInProblem ??
        (mayAskWhetherAgain ? 'The machine did not say whether work can start. Ask it again.' : null);
  }

  /// Why the sign-in of the agent that would run holds the start, or null when it does not.
  String? get _signInProblem {
    if (needsASignIn) return 'Sign in to $agentShown first.';
    if (signIn.holdsTheStart) {
      if (signIn.asking) return 'Wait for the machine to say whether $agentShown is signed in.';
      return signIn.state == 'NOT_SIGNED_IN' || signIn.heldByCanStart
          ? 'Sign in to $agentShown first.'
          : 'The machine does not say that $agentShown is signed in, and nothing starts before it does.';
    }
    return null;
  }

  /// What the agent that would run is called for a person, *the agent* while none is known.
  String get agentShown => chosenAgent?.label.isNotEmpty ?? false ? chosenAgent!.label : agentToRun ?? 'the agent';

  /// Whether the machine failed to say whether work can start, and that holds the start until it is asked again.
  bool get mayAskWhetherAgain =>
      _canStartFailed && signIn.served != false ||
      inANewCheckout &&
          _sourcesProblem == null &&
          !_asking &&
          _typing == null &&
          (_canStartFailed || readiness == null || readiness!.ready && !readiness!.readyFor(sources));

  /// Asks the machine once more whether work can start with what the form holds now, right before the start.
  ///
  /// Completes when it answered, and [ready] then says whether it may start. Throws [StartHeld] where no answer about
  /// these choices came, or where it says a cost or a place its work goes to that the
  /// person has not seen: **nothing starts on an earlier answer**.
  ///
  /// Where it throws, the person's word for a folder of the machine is used up.
  Future<void> confirm() async {
    try {
      await _confirm();
      final on = _machine;
      final given = _given;
      if (on == null || given == null || !givesHostFolder || given.isOf(on)) return;
      _dropTheHostFolder();
      hostFolderOpen = true;
      notifyListeners();
      throw const StartHeld(
        'this machine was exchanged since the folder was chosen on it, so the task is not given that one. Choose a '
        'folder again under More options, or start without one.',
      );
    } on Object {
      dropTheAcceptance();
      rethrow;
    }
  }

  Future<void> _confirm() async {
    final on = _machine;
    if (on == null) throw const StartHeld('the machine this form was opened on is gone.');
    if (reviewing != null) {
      switch (await _askWhetherItCanStart(on)) {
        case _Asked.answered || _Asked.notServed:
          return;
        case _Asked.failed:
          throw StartHeld(_askProblem ?? 'the machine did not say whether work can start.');
        case _Asked.superseded:
          throw const StartHeld('the machine was asked about other choices meanwhile. Press again.');
      }
    }
    final costBefore = _costShown;
    final targetBefore = readiness?.target;
    final noticeBefore = runtimeNotice?.id;
    switch (await _askWhetherItCanStart(on)) {
      case _Asked.answered:
        if (ready && _costShown != null && _costShown != costBefore) {
          throw StartHeld('${saidShown(readiness!.whatToDo)} Press again to start it all the same.');
        }
        // Agreed to is the place that was on screen: another one is read first.
        if (ready && readiness!.target != targetBefore) {
          throw const StartHeld('where its work goes changed meanwhile. Read it above, and press again to start it.');
        }
        // Said before anything is sent: one that came or changed since is read first.
        if (ready && runtimeNotice != null && runtimeNotice!.id != noticeBefore) {
          throw const StartHeld(
            'what protects the task changed meanwhile. Read it above, and press again to start it.',
          );
        }
      case _Asked.notServed:
        // A machine older than the question is started on as before, but for what it would have to check first.
        if (inANewCheckout) throw const StartHeld('this machine cannot check several repositories before a start.');
      case _Asked.failed:
        throw StartHeld(_askProblem ?? 'the machine did not say whether work can start.');
      case _Asked.superseded:
        throw const StartHeld('the machine was asked about other choices meanwhile. Press again.');
    }
  }

  /// What is still to be said of the runtime before this start, or null where nothing is. A review says nothing of it.
  RuntimeNotice? get runtimeNotice => reviewing == null ? readiness?.runtimeNotice : null;

  /// Which cost of starting anyway is on screen, or null where none is.
  (String, String)? get _costShown => whatItWouldCost == null ? null : (readiness!.outcome.name, readiness!.credential);

  /// Whether the machine's answer to whether work can start says what the agent signs in with is missing, for an
  /// agent of the machine's own sign-in or not: that answer wins for a start.
  bool get _canStartWantsASignIn =>
      readiness != null &&
      const <String>{'CREDENTIAL_MISSING', 'CREDENTIAL_UNUSABLE'}.contains(readiness!.outcome.name) &&
      !readinessIsAboutTheName &&
      !readinessIsAboutTheRepository;

  /// Keeps the sign-in on the agent that would run, on the machine the form was opened on: asked again whenever
  /// that agent changes, and dropped while none is known.
  Future<void> _followTheAgent() async {
    final who = agentToRun;
    final on = _machine;
    if (who == null || on == null) {
      if (signIn.agent != null) signIn.forget();
      return;
    }
    if (signIn.agent != who || !identical(signIn.on, on)) {
      final listed = agents.where((each) => each.name == who).firstOrNull;
      await signIn.ask(on, agent: who, label: listed?.label ?? '');
    }
    // After the asking, which drops what was held before: the machine's answer for a start wins.
    if (signIn.agent == who && identical(signIn.on, on)) {
      signIn
        ..heldByCanStart = _canStartWantsASignIn
        ..startSaysReady =
            (readiness?.ready == true || reviewing != null && readinessIsAboutTheRepository) && !_canStartFailed;
    }
  }

  /// Whether the agent chosen has nothing to sign in with yet, and can sign in from here.
  ///
  /// **Then no start of any kind**: a shell is the one start Porelo lets
  /// through without a credential, and a new person who pressed "Start it" landed in a container
  /// where the agent said "Not logged in". The sign-in comes first.
  bool get needsASignIn =>
      (chosenAgent?.canLogIn ?? false) &&
      readiness != null &&
      const <String>{'CREDENTIAL_MISSING', 'CREDENTIAL_UNUSABLE'}.contains(readiness!.outcome.name) &&
      !readinessIsAboutTheName &&
      !readinessIsAboutTheRepository;

  /// Why the name cannot be a task's, or null when it can or none was typed: [taskNameProblem],
  /// then the machine's own refusal.
  String? get nameProblem => _localNameProblem ?? _refusedName;

  /// The machine's own refusal of the name, when it answered for the name on screen.
  ///
  /// **Its words, not ours**: they carry the rule as it is on that machine and a name that would do.
  String? get _refusedName {
    final answer = readiness;
    if (name.isEmpty || answer == null || _readinessName != name) return null;
    if (answer.outcome != StartOutcome.badTaskName) return null;
    return answer.detail.isEmpty ? 'This is not a name a task can have.' : saidShown(answer.detail);
  }

  /// Whether what the machine last said is about the name rather than about starting at all.
  bool get readinessIsAboutTheName => readiness?.outcome == StartOutcome.badTaskName;

  // A start under a name the project has means *that* work again, so new work never takes one
  // (walk 9: said at once, not only when it is started).
  String? get _localNameProblem => taskNameProblem(name, project: startsIn, taken: _taken);

  /// Whether starting would be refused before anything was created.
  ///
  /// **Only for an unattended run.** One that cannot authenticate is certain to be wasted and
  /// nobody is watching it, so the daemon refuses it outright — and a button that is going to be
  /// refused is better not offered. The interactive modes are offered anyway: a person is right
  /// there, may know something this does not, and the cost is said rather than hidden.
  ///
  /// Nor is a start in a new checkout offered around anything the machine refuses: nothing would come up.
  bool get refusedOutright =>
      refusedForADestination ||
      inANewCheckout && readiness != null && !readiness!.ready ||
      takesAPrompt &&
          readiness != null &&
          !readiness!.ready &&
          !readinessIsAboutTheName &&
          !readinessIsAboutTheRepository;

  /// Whether a credential is for a destination the machine does not declare. **Refused in every
  /// mode**: `Start` answers it with `NoSuchDestination` before anything exists, so there is
  /// nothing to offer anyway, unlike a credential missing from the vault.
  ///
  /// So are settings of the repository's `porelo.yml` this machine has not allowed, or that nobody who may sign
  /// signed: the allowance or the signature is the decision, and a start around it would be one nobody made. And so is
  /// a machine whose host settings cannot be read, where `Start` refuses whatever is asked, a repository of the
  /// checkout that cannot take part, a project with services of the host where the work has no gate, too little
  /// memory free for one more task, a runtime the project asks for that cannot run here, a task that cannot be online,
  /// and a missing credential for its forge or key to sign with.
  bool get refusedForADestination => switch (readiness?.outcome) {
    StartOutcome.unknownDestination ||
    StartOutcome.settingsNotAllowed ||
    StartOutcome.settingsUnsigned ||
    StartOutcome.sourcesRefused ||
    StartOutcome.hostServicesNeedAGate ||
    StartOutcome.hostUnread ||
    StartOutcome.memoryShort ||
    StartOutcome.runtimeUnavailable ||
    StartOutcome.onlineRefused ||
    StartOutcome.forgeCredentialMissing ||
    StartOutcome.signingKeyMissing => true,
    _ => false,
  };

  /// Whether the machine holds an online start for what it looks at before it settles the agent, so that an answer
  /// without an agent is no reason to ask for one.
  bool get _heldBeforeTheAgent => const <StartOutcome>[
    StartOutcome.onlineRefused,
    StartOutcome.forgeCredentialMissing,
    StartOutcome.signingKeyMissing,
  ].contains(readiness?.outcome);

  /// Whether the machine's answer is only that a repository has to be chosen — **the dialog's own
  /// required choice**, never a refusal, and never a reason to warn about what starting costs.
  ///
  /// The machine asks for it last, so nothing else is in the way; a review names its checkout instead.
  bool get readinessIsAboutTheRepository =>
      readiness?.outcome == StartOutcome.noRepositoryChosen && (needsARepository || reviewing != null);

  /// What starting would cost when it is offered in spite of a problem.
  ///
  /// Measured on the Porelo side rather than guessed: a missing credential does not stop a launch.
  /// It prints one line and starts anyway, the agent fails to authenticate from inside, and a
  /// failed run is **kept** — so what is left is a container and a workspace to clear up by hand.
  String? get whatItWouldCost {
    final answer = readiness;
    if (answer == null || answer.ready) return null;
    // The machine cannot fetch from there before; the agent's own sign-in is no part of it, watched or not.
    if (answer.outcome.name == 'UNKNOWN_HOST_KEY') {
      return 'The key of ${answer.host.isEmpty ? 'the repository’s server' : answer.host} is not confirmed yet.';
    }
    if (refusedOutright || takesAPrompt || readinessIsAboutTheName || readinessIsAboutTheRepository) {
      return null;
    }
    // A shell starts without the grant: the person driving it is there, and what cannot be reached
    // yet is all it costs. Not a failed run to clear up.
    if (answer.outcome == StartOutcome.authorizationNeeded) {
      return 'It starts, and ${answer.credential} is not granted, so nothing in it can use that '
          'until somebody grants it.';
    }
    if (reviewing != null) {
      return 'The agent cannot sign in, so the review would fail, and its task would stay until you remove it.';
    }
    return 'This will start a container you will have to clear up: the agent cannot '
        'authenticate, and a run that fails is kept rather than removed.';
  }

  /// Why no work starts in [project] on a machine that offers no gate, or null where it can: there Default takes no
  /// repository from the form.
  static String? whyNotWithoutAGate(Project project) => project.name == defaultProject && !project.canStartWork
      ? 'this machine offers no gate, and its Default project holds no repository, so no work can start in it'
      : null;

  /// Why work cannot be started in this project, or null when it can.
  static String? whyNot(Project? project) {
    if (project == null) return 'no project is selected';
    if (project.carried) return null;
    if (!project.canStartWork) {
      return '${project.name} is not on this machine';
    }
    return null;
  }

  /// Opens it on a project, and reads what agents the machine has.
  ///
  /// With [namesFirst] the repository is named on the first step, and none is taken before.
  Future<void> open(FleetBackend backend, Project project, {String? repository, bool namesFirst = false}) async {
    _takeWhatItOffers(backend);
    this.project = project;
    _dropTheHostFolder();
    this.namesFirst = namesFirst && putsTogether;
    _defaultRepository = this.namesFirst && repository != null ? (machine: backend, name: repository) : null;
    _forgetTheWay();
    _offerEvery();
    openedForRepository = withoutAGate || this.namesFirst ? null : _carried(repository);
    checkout = null;
    this.repository = openedForRepository;
    agent = null;
    // The agent attached, with the person in its session: a first start
    // lands in Claude Code, not in a shell to type it into. A shell is a choice somebody makes.
    mode = Mode.agent;
    prompt = '';
    name = '';
    _named = false;
    chat = '';
    _taken = const <String>{};
    _listed = const <Task>[];
    problem = null;
    _forgetTheModel();
    _forgetReadiness();
    _suggestAName();
    notifyListeners();
    await _reading(backend);
    // A project with one repository to work in has nothing to choose: asked anyway, right after
    // the person chose it in the dialog before, it read as asked twice.
    if (!this.namesFirst && this.project == project && offeredRepositories.length == 1 && this.repository == null) {
      _takeRepository(offeredRepositories.single);
    }
  }

  /// Whether the repository is named on the form's first step, so none is taken before: a start in Default, whose only
  /// repository may be another than the person wants.
  bool namesFirst = false;

  ({FleetBackend machine, String name})? _defaultRepository;

  /// Whether this machine still has the repository choice the form opened with.
  bool hasDefaultRepository(FleetBackend machine) =>
      _defaultRepository?.machine == machine && openedOn == machine && namesFirst && !givenByThePerson;

  /// Takes the opening choice once, after Default was read, without replacing a person's choice.
  String? takeDefaultRepository(FleetBackend machine) {
    if (openedOn != machine) return null;
    final chosen = hasDefaultRepository(machine) ? _defaultRepository?.name : null;
    _defaultRepository = null;
    return chosen;
  }

  /// Starts in Default, as [project] lists it now, on [repository], asked from [checkout] where there is one.
  void takeInDefault(Project project, String repository, {CheckoutHere? checkout}) {
    final before = startsIn;
    this.project = project;
    this.checkout = checkout;
    _leaveTheChatUnlessIn(before);
    _takeRepository(repository);
  }

  /// Leaves the start without a repository until one is named again.
  void dropTheRepository() {
    repository = null;
    checkout = null;
    _theRepositoriesChanged();
    // What an online review needs is said beside the choice, not only before the start.
    if ((reviewing, _machine) case (_?, final machine?) when online) unawaited(_askWhetherItCanStart(machine));
  }

  /// Whether the form is on screen, with nothing chosen yet too.
  bool get beingChosen => _beingChosen;
  bool _beingChosen = false;
  set beingChosen(bool chosen) {
    _beingChosen = chosen;
    // Shown before a machine was chosen, it says nothing of what one opened earlier offers.
    if (chosen && _machine == null) _offered = null;
  }

  /// Whether a machine was left, so what the person gave is theirs and goes to the next one.
  bool _leftAMachine = false;

  /// Leaves the machine it was opened on, with its project and all that hangs on them; what the person gave stays.
  void leaveTheMachine() {
    _defaultRepository = null;
    // Only a form opened before has anything of the person's: what an earlier one held is not this one's.
    if (openedOn == null) return;
    _leftAMachine = true;
    _forgetReadiness();
    givenByThePerson = true;
    _machine = null;
    project = null;
    _dropTheHostFolder();
    chat = '';
    _listed = const <Task>[];
    namesFirst = false;
    repository = null;
    openedForRepository = null;
    checkout = null;
    problem = null;
    _forgetTheWay();
    _offerEvery();
    notifyListeners();
  }

  /// Opens it on [project] of [backend], or goes on there with what the person gave on the machine before.
  Future<void> openOrGoOn(FleetBackend backend, Project project) async {
    final inDefault = project.name == defaultProject;
    if (!_leftAMachine) return open(backend, project, namesFirst: inDefault);
    _takeWhatItOffers(backend);
    final minutes = minutesText;
    moveTo(project);
    final reading = _reading(backend);
    minutesText = minutes;
    notifyListeners();
    await reading;
    if (!namesFirst && this.project == project && offeredRepositories.length == 1 && repository == null) {
      _takeRepository(offeredRepositories.single);
    }
  }

  /// Moves the start to [project]: the repositories are chosen anew, and what does not hang on them stays.
  void moveTo(Project project) {
    _defaultRepository = null;
    givenByThePerson = true;
    final before = startsIn;
    if (project.name != this.project?.name) chat = '';
    this.project = project;
    namesFirst = project.name == defaultProject && putsTogether;
    openedForRepository = null;
    repository = null;
    checkout = null;
    _forgetTheWay();
    _leaveTheChatUnlessIn(before);
    _offerEvery();
    // What the project gives its work anyway cannot be pointed elsewhere.
    credentials = <String, String>{
      for (final given in credentials.entries)
        if (!project.credentials.containsKey(given.key)) given.key: given.value,
    };
    _theRepositoriesChanged();
    if (!namesFirst && offeredRepositories.length == 1) _takeRepository(offeredRepositories.single);
  }

  /// Closes it.
  void close() {
    _defaultRepository = null;
    namesFirst = false;
    beingChosen = false;
    _leftAMachine = false;
    // Whatever is still out for this form lands nowhere, and nothing more is asked of its machine.
    _forgetReadiness();
    _machine = null;
    project = null;
    _dropTheHostFolder();
    repository = null;
    openedForRepository = null;
    checkout = null;
    _forgetTheWay();
    _offerEvery();
    notifyListeners();
  }

  /// Chooses the agent, or leaves it to the machine, and asks again whether work can start.
  ///
  /// Asked again rather than kept: what `CanStart` answers turns on which agent was chosen, and
  /// an answer from the previous one is worse than none.
  void chooseAgent(String? name) {
    givenByThePerson = true;
    agent = name;
    _agentIsGone = false;
    readiness = null;
    // A default went with the agent before; one typed stays, tied to the agent it was typed for.
    if (!_modelChosen) {
      model = '';
      _modelFor = '';
    }
    unawaited(_followTheAgent());
    notifyListeners();
    final machine = _machine;
    if (machine != null) unawaited(_askWhetherItCanStart(machine));
  }

  /// Chooses the repository the work starts in, as the person does.
  void chooseRepository(String name) {
    givenByThePerson = true;
    if (name != repository) online = false;
    _takeRepository(name);
  }

  void _takeRepository(String name) {
    // What the machine said late of one repository never joins several chosen since.
    if (_notCarried.contains(name) || inANewCheckout || withoutAGate) return;
    repository = name;
    _suggestAName();
    readiness = null;
    // A default was the repository before's: none until the machine says this one's.
    if (!_modelChosen) {
      model = '';
      _modelFor = '';
    }
    notifyListeners();
    // Asked again: what the machine answers turns on which repository was chosen.
    final machine = _machine;
    if (machine != null) {
      unawaited(_askTheModels(machine));
      unawaited(_askWhetherItCanStart(machine));
    }
  }

  /// Chooses how somebody is involved.
  void chooseMode(Mode chosen) {
    givenByThePerson = true;
    mode = chosen;
    notifyListeners();
  }

  /// Takes what was typed as the name, and asks the machine about it once nothing here objects.
  void callIt(String typed) {
    givenByThePerson = true;
    name = typed.trim();
    // Typed by the person: no longer replaced by a suggestion when the repository changes.
    _named = name.isNotEmpty;
    notifyListeners();
    final machine = _machine;
    if (machine != null && _localNameProblem == null) unawaited(_askWhetherItCanStart(machine));
  }

  @override
  bool get takesNoChat => startsIn == project?.name && project?.securityClass == 'offline';

  @override
  String? get chatsOf => startsIn;

  @override
  Iterable<Task> get tasksListed => _listed;

  @override
  String? get chatNamed => reviewing != null ? null : super.chatNamed;

  @override
  void talkIn(String name) {
    givenByThePerson = true;
    super.talkIn(name);
  }

  /// Empties the chat where the start is no longer in the project [before]: the same name elsewhere is another chat.
  void _leaveTheChatUnlessIn(String? before) {
    if (startsIn != before) chat = '';
  }

  /// Takes what was typed as the thing to ask for.
  void ask(String typed) {
    givenByThePerson = true;
    prompt = typed;
    notifyListeners();
  }

  /// What to call the operation this starts, for somebody reading the list an hour later.
  String get title => switch (mode) {
    _ when reviewing != null => 'Review pull request #${reviewing!.number}',
    Mode.unattended => 'Run ${agentToRun ?? 'an agent'} in ${startsIn ?? ''}',
    _ => 'Start work in ${startsIn ?? ''}',
  };

  /// The stream the operation is built on. Empty when there is not enough to start with, the person's word for a folder
  /// of the machine included.
  Stream<StartEvent> begin(FleetBackend backend) {
    final accepted = _takeTheAcceptance();
    final send = ready ? _startOn(backend, accepted) : null;
    return send?.call() ?? const Stream<StartEvent>.empty();
  }

  /// The start as the form holds it at the press, on the machine it was opened on; null when there is not enough to
  /// start with.
  ///
  /// **Taken at the press**: the form closes as Start is pressed, and a question put before the start (the
  /// machine's proposal for a first task) is answered after that, so what is sent then is what was pressed, and
  /// never to the machine chosen meanwhile.
  ///
  /// With a folder of the machine it takes the person's word for it, whatever comes of the press: null without one, and
  /// what it answers sends one start.
  StartPress? press() {
    final accepted = _takeTheAcceptance();
    final on = _machine;
    final where = project;
    if (!ready || on == null || where == null) return null;
    final send = _startOn(on, accepted);
    if (send == null) return null;
    return StartPress(
      on: on,
      title: title,
      project: startsIn!,
      sources: sources,
      // The machine names a new review, and until it does no task is taken for it.
      named: reviewing == null ? name.trim() : reviewing!.reviewedBy ?? '',
      // Its agent runs by itself, as an unattended one does.
      mode: reviewing == null ? mode! : Mode.unattended,
      repository: reviewing == null ? repository : null,
      agent: agentToRun,
      signsIn: signIn.served == true,
      send: _labelled(send),
      choices: StartChoices._(this),
      givesHostFolder: givesHostFolder,
    );
  }

  /// [send], its refusal for a missing sign-in calling the agent as the machine's `Agents` labels it.
  Stream<StartEvent> Function() _labelled(Stream<StartEvent> Function() send) {
    final labels = {for (final each in agents) each.name: each.label};
    return () => send().transform(
      StreamTransformer<StartEvent, StartEvent>.fromHandlers(
        handleError: (error, stack, sink) =>
            sink.addError(error is SignInNeeded ? error.labelled(labels[error.agent] ?? '') : error, stack),
      ),
    );
  }

  /// The `Start` of what the form holds now, sent to [backend] when called; null where it gives a folder that [accepted]
  /// is not the person's word for, or one of another machine.
  Stream<StartEvent> Function()? _startOn(FleetBackend backend, _HostFolder? accepted) {
    if ((reviewing, _review) case (_?, (:final pullRequest, :final checkout))) {
      final added = this.prompt.trim();
      final agent = this.agent;
      final online = this.online;
      return () => backend.startReview(
        checkout: checkout.path,
        url: pullRequest.url,
        agent: agent,
        text: added.isEmpty ? null : added,
        online: online,
      );
    }
    final task = name.isEmpty ? null : name;
    final project = startsIn!;
    final sources = inANewCheckout ? this.sources : null;
    final newCheckout = this.newCheckout;
    final agent = this.agent;
    final mode = this.mode;
    // Only with `UNATTENDED`, and trimmed: a prompt of spaces is not a prompt.
    final prompt = takesAPrompt ? this.prompt.trim() : null;
    final minutes = this.minutes;
    final repository = this.repository;
    final credentials = this.credentials;
    final from = checkoutBranch;
    final noGate = withoutAGate;
    final online = _sendsOnline;
    final chat = chatNamed;
    final noticeShown = runtimeNotice?.id;
    final given = _given;
    if (given != null && !(identical(given, accepted) && given.isOf(backend))) return null;
    // Only when there is one: absent, the machine takes the provider's default or the agent's own.
    final model = this.model.isEmpty ? null : this.model;
    Stream<StartEvent> start() => backend.startTask(
      task: task,
      project: project,
      agent: agent,
      mode: mode,
      prompt: prompt,
      minutes: minutes,
      repository: repository,
      credentials: credentials,
      from: from,
      model: model,
      sources: sources,
      newCheckout: newCheckout,
      noGate: noGate,
      online: online,
      conversation: chat,
      hostFolder: given?.path,
      insecureAccepted: given != null,
      runtimeNoticeShown: noticeShown,
    );
    var taken = false;
    // The person's word is for one start: what was pressed is sent once.
    Stream<StartEvent> once() {
      if (taken) return Stream.error(const StartHeld('it was sent already, and each start with a folder is its own.'));
      taken = true;
      return start();
    }

    final send = given == null ? start : once;
    if (chat == null) return send;
    return () => send().transform(
      StreamTransformer<StartEvent, StartEvent>.fromHandlers(
        handleError: (error, stack, sink) =>
            sink.addError(error is OperationFailed ? error.ofANamedChat() : error, stack),
      ),
    );
  }

  /// The machine the form was opened on, by the backend it asks, or null before it was opened.
  FleetBackend? get openedOn => _machine;

  /// The machine this was opened against, so choosing an agent can ask it again.
  FleetBackend? _machine;

  /// The name the last answer was about, or null when none was sent.
  String? _readinessName;

  /// Drops the answer about what was open before, and any question about it still out: an answer
  /// about another project, or one this machine is too old to give, is worse than none.
  void _forgetReadiness() {
    _opening++;
    allowing = false;
    _settingsAnswered = null;
    _agentIsGone = false;
    givenByThePerson = false;
    _askProblem = null;
    readiness = null;
    _readinessName = null;
    _canStartFailed = false;
    _dropTheQuestion();
    _modelsAsked++;
    _models = null;
    // A sign-in of the start before goes on on its machine; only its wait is dropped.
    signIn.forget();
  }

  /// Counts the questions, so an answer to an earlier one never overwrites a later one.
  int _asked = 0;

  /// Completes once nobody waits for the answer to the last question any more.
  Completer<void>? _left;

  /// Drops the answer to the last question and ends it on the machine, which would go on asking the forges beside the
  /// next one. Answers the number of the next.
  int _dropTheQuestion() {
    if (_left case final left? when !left.isCompleted) left.complete();
    _left = null;
    return ++_asked;
  }

  /// Counts the openings and closings, so an answer for a form opened earlier lands nowhere.
  int _opening = 0;

  /// The questions still out. **Nothing starts on them**: a start in that moment skips what the answer
  /// was about to say, a missing sign-in among it, and with no agent picked it would have no choice to show.
  int _questionsOut = 0;

  bool get _asking => _questionsOut > 0;

  /// Whether the machine failed to say whether work can start, the last it was asked. On a machine with sign-ins of
  /// its own that answer wins for a start, so **a failed one holds it**, whatever an earlier answer or the sign-in
  /// says.
  bool _canStartFailed = false;

  /// The agent chosen, the person's or the machine's, as the machine listed it, or null.
  Agent? get chosenAgent => agents.where((each) => each.name == agentToRun).firstOrNull;

  /// Whether the machine settled the agent, with nobody having picked one.
  ///
  /// **Only where it says how it chose**: a machine older than `agentSource` may name an agent it did not
  /// choose this way, and there the person picks, rather than this guessing.
  ///
  /// A missing carried-over agent stays the person's to replace until they explicitly return the choice to the machine.
  bool get machineChose =>
      agent == null && !_agentIsGone && (readiness?.agent.isNotEmpty ?? false) && readiness!.agentSource.isNotEmpty;

  /// Whether the field may say that the machine chooses: until the machine has answered about it, and then if it did.
  bool get machineMayChoose =>
      agent == null && !_agentIsGone && (readiness == null || _heldBeforeTheAgent || machineChose);

  /// Whether the agent carried over from a finished run is no longer installed, so the person picks another.
  bool _agentIsGone = false;

  /// The agent that would run: the one picked, else the one the machine chose, else none yet.
  String? get agentToRun => agent ?? _onlyReviewer?.name ?? (machineChose ? readiness!.agent : null);

  /// The one agent installed, which a review nobody named an agent for is given: asked about no repository, the
  /// machine does not say how it chose.
  Agent? get _onlyReviewer =>
      reviewing != null && agent == null && !_agentIsGone && agents.length == 1 ? agents.single : null;

  /// The agents a start found signed in on this machine. It names them only while several could run, so they are kept
  /// once one of them is chosen.
  final Set<String> _foundSignedIn = <String>{};

  /// Whether a start found [each] signed in, which holds over what the machine's list says of it: the list asks after
  /// less than the start does.
  bool foundSignedIn(Agent each) => _foundSignedIn.contains(each.name);

  void _keepWhoIsSignedIn(Readiness answer) {
    if (answer.outcome == StartOutcome.severalAgents) {
      _foundSignedIn
        ..clear()
        ..addAll(answer.signedIn);
    }
    if (answer.outcome == StartOutcome.credentialMissing) _foundSignedIn.remove(answer.agent);
  }

  /// How many answers about sign-ins the machine had given when [agents] were asked for.
  int _listedAt = 0;

  /// The agents to pick from, as the machine last said of their sign-ins, the ones signed in first and otherwise in
  /// the machine's order.
  List<Agent> get agentsInOrder {
    final on = _machine;
    final agents = on == null
        ? this.agents
        : <Agent>[for (final each in this.agents) SignInsSaid.by(on).of(each, since: _listedAt)];
    bool first(Agent each) => each.found == 'SIGNED_IN' || foundSignedIn(each);
    return <Agent>[...agents.where(first), ...agents.where((each) => !first(each))];
  }

  /// Which agent the machine chose and why, in words, or null when it chose none.
  String? get machineChoice {
    if (_onlyReviewer case final only?) {
      return 'The machine chooses ${only.label.isEmpty ? only.name : only.label}: it is the only one installed.';
    }
    if (!machineChose) return null;
    final answer = readiness!;
    final who = chosenAgent?.label.isNotEmpty ?? false ? chosenAgent!.label : answer.agent;
    return switch (answer.agentSource) {
      'SIGNED_IN' =>
        'The machine chooses $who: it was found signed in'
            '${answer.provider.isEmpty ? '' : ' to ${answer.provider}'}'
            '${answer.agentFoundIn.isEmpty ? '' : ', in ${answer.agentFoundIn}'}.',
      'PROJECT' => 'The machine chooses $who: the ${withoutAGate ? 'project' : 'repository'} names it.',
      'ONLY_ONE' => 'The machine chooses $who: it is the only one installed.',
      final other => 'The machine chooses $who ($other).',
    };
  }

  /// Asks the machine again whether work can start — after something was done about why not.
  Future<void> askAgain() async {
    final machine = _machine;
    // The sign-in is asked again with it, signed in or not: a vault shut since reads shut. One that runs or starts
    // is kept.
    if (!signIn.running && !signIn.starting) signIn.forget();
    if (machine != null) await _askWhetherItCanStart(machine);
  }

  /// Asks the daemon whether work can start, without starting anything.
  ///
  /// **The name goes with it only when nothing here objects to it**: a name refused on this side is
  /// already said, and asking about it would only put the machine's copy of the same sentence
  /// beside it.
  Future<_Asked> _askWhetherItCanStart(FleetBackend backend) async {
    final where = project;
    if (where == null || (!where.canStartWork && way != StartWay.myForges && reviewing == null)) return _Asked.failed;
    // Nothing is asked about a checkout still to be named: no answer could be about it.
    if (inANewCheckout && _sourcesProblem != null) return _Asked.failed;
    final asking = _dropTheQuestion();
    final left = _left = Completer<void>();
    final about = name.isEmpty || _localNameProblem != null || reviewing != null ? null : name;
    _questionsOut++;
    try {
      final review = _sendsOnline ? reviewing : null;
      final entry = review == null ? null : await _entryOfTheReviewed(backend);
      if (asking != _asked) return _Asked.superseded;
      Future<Readiness> ask(String? entry) => backend.canStart(
        project: startsIn,
        agent: agent,
        task: about,
        repository: entry ?? repository,
        // A review is given none of what was chosen for work.
        credentials: reviewing == null ? credentials : const <String, String>{},
        sources: inANewCheckout ? sources : null,
        newCheckout: newCheckout,
        noGate: withoutAGate,
        online: reviewing == null ? _sendsOnline : entry != null,
        from: reviewing == null ? checkoutBranch : null,
        reviewOf: entry == null ? null : review?.url,
        abandoned: left.future,
      );
      var answer = await ask(entry);
      // A task that is there is asked about as a new one: of that answer only the missing key holds for it too.
      if (entry != null && review?.reviewedBy != null && answer.outcome != StartOutcome.signingKeyMissing) {
        if (asking != _asked) return _Asked.superseded;
        answer = await ask(null);
      }
      // It is over, so there is nothing to end.
      if (identical(_left, left)) _left = null;
      // Typing moves faster than a machine answers.
      if (asking != _asked) return _Asked.superseded;
      // Refused for an agent the machine lists as installed: measured on the test machine while another task
      // was starting, and gone when asked again. Asked again once, a moment later, rather than
      // leaving *Start it* off over an answer the machine itself contradicts.
      if (answer.outcome.name == 'UNKNOWN_AGENT' && !_askedAgain && agents.any((each) => each.name == agent)) {
        _askedAgain = true;
        await Future<void>.delayed(pollEvery(askAgainAfter));
        if (asking != _asked) return _Asked.superseded;
        return await _askWhetherItCanStart(backend);
      }
      _askedAgain = false;
      if (_numbersTheNameOn(answer)) return _Asked.superseded;
      readiness = answer.naming(agent);
      _keepWhoIsSignedIn(answer);
      _readinessName = about;
      _canStartFailed = false;
      _takeBackTheAskProblem();
      _fitTheModel();
      // Asked before the question counts as answered: nothing starts while the sign-in is not read.
      await _followTheAgent();
      return asking == _asked ? _Asked.answered : _Asked.superseded;
    } on UnreadableAnswer catch (unread) {
      if (asking != _asked) return _Asked.superseded;
      return await _notSaid(unread.message);
    } on Disconnected {
      // Nothing to say: the dialog already shows what it could not read, and a second sentence
      // about the same lost connection is noise at the moment somebody is trying to work.
      if (asking != _asked) return _Asked.superseded;
      _canStartFailed = true;
      _takeBackTheAskProblem();
      _fitTheModel();
      await _followTheAgent();
      return _Asked.failed;
    } on FeatureNotSupported {
      // A backend older than `CanStart`. Nothing is claimed either way, which is what leaving it
      // null means — better than asserting readiness nobody measured. The sign-in is still read.
      if (asking != _asked) return _Asked.superseded;
      _canStartFailed = false;
      _takeBackTheAskProblem();
      _fitTheModel();
      await _followTheAgent();
      return asking == _asked ? _Asked.notServed : _Asked.superseded;
    } on DaemonRefusal catch (refusal) {
      // The machine could not answer the question: said, never left to escape. This is asked from
      // an open dialog nobody awaits, so an error let through here reaches nobody at all.
      if (asking != _asked) return _Asked.superseded;
      problem = _askProblem = _refused(refusal, 'whether work can start');
      _canStartFailed = true;
      _fitTheModel();
      await _followTheAgent();
      return _Asked.failed;
    } on Exception catch (error) {
      // An answer that cannot be read, or none in time, is no answer.
      if (asking != _asked) return _Asked.superseded;
      return await _notSaid('$error');
    } finally {
      _questionsOut--;
      notifyListeners();
    }
  }

  /// The name in Default of the checkout whose pull request is reviewed, or null where Default does not hold it. **The
  /// machine judges online on a repository of Default alone**, and enters the checkout only as the review starts, so
  /// until then what an online one lacks is said by its refused start.
  Future<String?> _entryOfTheReviewed(FleetBackend backend) async {
    final at = reviewedCheckout?.path;
    return (await backend.defaultRepositories())
        .where((each) => each.checkout == at || each.source == 'CHECKOUT' && each.upstream == at)
        .firstOrNull
        ?.name;
  }

  /// Says that the machine gave no answer to whether work can start, for [why].
  Future<_Asked> _notSaid(String why) async {
    problem = _askProblem = 'The machine could not say whether work can start: ${saidShown(why)}';
    _canStartFailed = true;
    _fitTheModel();
    await _followTheAgent();
    return _Asked.failed;
  }

  void _takeBackTheAskProblem() {
    if (_askProblem != null && problem == _askProblem) problem = null;
    _askProblem = null;
  }

  static String _refused(DaemonRefusal refusal, String what) {
    final said = refusal.parameters['message'] ?? refusal.parameters['detail'];
    return said is String && said.isNotEmpty
        ? 'The machine could not say ${saidShown(what)}: ${saidShown(said)}'
        : 'The machine could not say ${saidShown(what)} (${saidShown(refusal.name)}).';
  }

  /// Reads the vault's entries and the machine's destinations, for giving the work more than its
  /// project names. **Either may be missing without anything else failing**: a locked vault or an
  /// older machine only means no more can be given here, which the dialog says.
  Future<void> _readingWhatCanBeGiven(FleetBackend backend, int opening) async {
    var vault = const <Credential>[];
    try {
      if (givesCredentials) {
        final read = await backend.credentials();
        vault = read.readable ? read.credentials : const <Credential>[];
      }
    } on FeatureNotSupported {
      // Nothing more can be given here.
    } on DaemonRefusal {
      // Nothing more can be given here.
    }
    if (opening != _opening) return;
    vaultEntries = vault;
    try {
      final declared = _offers(PoreloFunction.agents) ? (await backend.providers()).providers : const <Provider>[];
      if (opening != _opening) return;
      providers = declared;
    } on FeatureNotSupported {
      if (opening == _opening) providers = const <Provider>[];
    } on DaemonRefusal {
      if (opening == _opening) providers = const <Provider>[];
    }
    if (opening != _opening) return;
    try {
      final declared = givesCredentials ? await backend.destinations() : null;
      if (opening == _opening) destinations = declared;
    } on FeatureNotSupported {
      if (opening == _opening) destinations = null;
    } on DaemonRefusal {
      if (opening == _opening) destinations = null;
    }
  }

  /// Reads the agents again on the machine the form was opened on, as after one was installed.
  Future<void> readTheAgentsAgain() async {
    if (_machine case final backend? when !busy) await _reading(backend);
  }

  Future<void> _reading(FleetBackend backend) async {
    _machine = backend;
    if (_given case final given? when !given.isOf(backend)) _dropTheHostFolder();
    final opening = _opening;
    // Every opening comes through here: what was given belongs to the work it was given to, and
    // is never carried into the next.
    credentials = const <String, String>{};
    busy = true;
    minutesText = '30';
    notifyListeners();
    try {
      final since = SignInsSaid.by(backend).turn;
      final answered = await backend.agentsOn();
      if (opening != _opening) return;
      _listedAt = since;
      final installed = answered.agents;
      final couldNotBeRead = answered.failures;
      // `Agents` answers one entry per name — they are keyed by name on the daemon side — so
      // this fold is never used. Three lines to keep a broken promise from becoming a crash:
      // `DropdownButtonFormField` asserts on two items sharing a value, which would take the
      // whole dialog down rather than shorten a list.
      final seen = <String>{};
      _foundSignedIn.clear();
      agents = <Agent>[
        for (final agent in installed)
          if (seen.add(agent.name)) agent,
      ];
      failures = couldNotBeRead;
      // Carried over from a finished run, and the agent may since have been removed. Saying so
      // beats a start that is refused by a name nobody can see is missing.
      if (agent != null && !installed.any((each) => each.name == agent)) {
        problem = '$agent is not installed on this machine any more.';
        agent = null;
        _agentIsGone = true;
      }
      // The names already in use in the project, as a person types them (`Task.task`, not the
      // container's name): a suggestion never reuses one, and a typed one is refused at once.
      try {
        final listed = await backend.tasks();
        if (opening != _opening) return;
        _listed = listed;
      } on Object {
        if (opening != _opening) return;
        _listed = const <Task>[];
      }
      _keepTheReviewersClass();
      _readTheNamesTaken();
      _suggestAName();
      await _readingWhatCanBeGiven(backend, opening);
      if (opening != _opening) return;
      unawaited(_askTheModels(backend));
      await _askWhetherItCanStart(backend);
    } on Disconnected catch (ex) {
      if (opening == _opening) problem = lostContact(ex);
    } on FeatureNotSupported catch (ex) {
      if (opening == _opening) problem = '$ex';
    } on DaemonRefusal catch (refusal) {
      if (opening == _opening) problem = _refused(refusal, 'which agents it has');
    } finally {
      if (opening == _opening) {
        busy = false;
        notifyListeners();
      }
    }
  }
}

/// What became of one question whether work can start.
enum _Asked {
  /// The machine answered it.
  answered,

  /// The machine is older than the question.
  notServed,

  /// No answer came.
  failed,

  /// A later question took its place, so its answer says nothing of the form as it is now.
  superseded,
}

/// Why a start that was pressed did not go out, in words that follow "The start failed: ".
class StartHeld implements Exception {
  /// Constructor taking the words.
  const StartHeld(this.words);

  /// Why, for a person.
  final String words;

  @override
  String toString() => words;
}

/// A start as pressed: what was on the form, and the machine it was opened on.
class StartPress {
  /// Constructor taking what was pressed.
  const StartPress({
    required this.on,
    required this.title,
    required this.project,
    required this.named,
    required this.mode,
    required this.repository,
    required this.send,
    required this.choices,
    this.agent,
    this.signsIn = false,
    this.sources = const <ChosenSource>[],
    this.givesHostFolder = false,
  });

  /// Whether it gives the task a folder of the machine, and so goes to [on] alone, never to what took its place.
  final bool givesHostFolder;

  /// Everything chosen, to open the form on it again.
  final StartChoices choices;

  /// The repositories put together in a new checkout; empty for a start in one repository.
  final List<ChosenSource> sources;

  /// The agent that runs, the person's or the machine's choice, or null where none was known.
  final String? agent;

  /// Whether the machine has sign-ins of its own, so a start refused for a missing one can offer it.
  final bool signsIn;

  /// The machine the form was opened on, by the backend it asks.
  final FleetBackend on;

  /// What to call the operation.
  final String title;

  /// The project it starts in.
  final String project;

  /// The name typed or taken, trimmed; empty where the machine names it.
  final String named;

  /// How somebody is involved.
  final Mode mode;

  /// The repository it starts in, or null.
  final String? repository;

  /// Sends the `Start`, to [on].
  final Stream<StartEvent> Function() send;

  /// Whether [error] is one the choices have to be changed for, or what it names put right, before they start.
  bool isRefusedBy(Object error) =>
      error is SourcesRefused || error is CheckoutRefused || choices._refusedForItsClass(error) != null;
}

/// What a form held when its start was pressed, kept while the start runs: the form itself closes with the press.
class StartChoices {
  StartChoices._(StartWork form)
    : project = form.project!,
      _checkout = form.checkout,
      _online = form.online,
      _classIsTheReviewers = form._classIsTheReviewers,
      _chosenOnline = form._chosenOnline,
      _review = form.reviewing == null ? null : form._review,
      _way = form.way,
      _sources = form.sources,
      _newCheckout = form.newCheckout,
      _repository = form.repository,
      _agent = form.agent,
      _mode = form.mode,
      _prompt = form.prompt,
      _minutesText = form.minutesText,
      _name = form.name,
      _chat = form.chat,
      _model = form.model,
      _modelChosen = form._modelChosen,
      _modelFor = form._modelFor,
      _credentials = form.credentials,
      _hostFolder = form._given;

  /// The project the form was opened in.
  final Project project;

  final CheckoutHere? _checkout;
  final bool _online;
  final bool _classIsTheReviewers;
  final bool _chosenOnline;
  final ({OpenPullRequest pullRequest, CheckoutHere checkout})? _review;
  final StartWay _way;
  final List<ChosenSource> _sources;
  final NewCheckout? _newCheckout;
  final String? _repository;
  final String? _agent;
  final Mode? _mode;
  final String _prompt;
  final String _minutesText;
  final String _name;
  final String _chat;
  final String _model;
  final bool _modelChosen;
  final String _modelFor;
  final Map<String, String> _credentials;

  /// The folder alone: the person's word for it is never kept.
  final _HostFolder? _hostFolder;

  String? _refusedForItsClass(Object error) => _review == null ? null : reviewClassRefusalWords(error, online: _online);
}

/// A folder chosen on one machine. Each choice is its own, also of the same path.
class _HostFolder {
  _HostFolder(this.path, {required this._on, required this._offered});

  /// Its whole path, exactly as the machine said it.
  final String path;

  final FleetBackend _on;

  /// What the machine offered when it was chosen; null while it did not say.
  final ContractCapabilities? _offered;

  /// Whether [backend] still is the machine it was chosen on: one that offers other functions than then was exchanged.
  bool isOf(FleetBackend backend) {
    if (!identical(backend, _on)) return false;
    return switch ((StartWork._offeredNow(backend), _offered)) {
      (final now?, final then?) => setEquals(now.functions, then.functions),
      _ => true,
    };
  }
}

/// What the machine refused of [choices] while it started them.
class _Refusal {
  const _Refusal(this.error, this.choices);

  final Object error;
  final StartChoices choices;
}

/// A checkout on the machine that work was asked to start from: the branch it is on, null where it is detached,
/// and the address of its origin.
class CheckoutHere {
  /// Constructor taking what was read of it.
  const CheckoutHere({required this.branch, required this.origin, this.central = '', this.path = '', this.repository});

  /// The branch the checkout is on, or null where it is on none.
  final String? branch;

  /// Its origin's address, as git names it, or empty where it names none.
  final String origin;

  /// Where online work from it goes, as the machine names it, or empty where there is no such address.
  final String central;

  /// Its folder.
  final String path;

  /// The repository it was put in as, by name, or null where it was not put in from here.
  final String? repository;

  /// The same checkout, put in as [name].
  CheckoutHere putInAs(String name) =>
      CheckoutHere(branch: branch, origin: origin, central: central, path: path, repository: name);
}

/// Whether two addresses name one repository, as the machine's own `RepositoryAddress.sameUpstream` judges it: host,
/// port and the whole path agree, whatever the scheme, the user, a port that is its scheme's own, a trailing `.git` or
/// `/` and the host's case; a path on this computer only ever matches the same path.
bool sameAddress(String one, String other) {
  final left = _upstreamKey(one);
  return left != null && left == _upstreamKey(other);
}

String? _upstreamKey(String address) {
  final trimmed = address.trim();
  if (trimmed.isEmpty) return null;
  String path(String raw) =>
      raw.replaceFirst(RegExp(r'^/+'), '').replaceFirst(RegExp(r'/+$'), '').replaceFirst(RegExp(r'\.git$'), '');
  final scheme = trimmed.indexOf('://');
  if (scheme >= 0 && !trimmed.startsWith('file://')) {
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return null;
    const own = <String, int>{'ssh': 22, 'https': 443, 'http': 80, 'git': 9418};
    final port = uri.hasPort && uri.port != own[uri.scheme.toLowerCase()] ? ':${uri.port}' : '';
    return 'remote ${uri.host.toLowerCase()}$port/${path(uri.path)}';
  }
  final scp = RegExp(r'^[^/@]+@([^/:]+):(.*)$').firstMatch(trimmed);
  if (scp != null) return 'remote ${scp.group(1)!.toLowerCase()}/${path(scp.group(2)!)}';
  final local = trimmed.startsWith('file://') ? trimmed.substring('file://'.length) : trimmed;
  return 'local ${local.startsWith('/') ? '/' : ''}${path(local)}';
}
