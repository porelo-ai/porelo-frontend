import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show Task, defaultProject;
import 'package:porelo_host/porelo_host.dart' show checkedEd25519, isUsableHostAddress;

import '../app/commands.dart';
import '../app/fleet_model.dart' show FleetModel;
import '../app/hidden_values.dart';
import '../app/host_page_token.dart';
import '../app/host_progress.dart';
import '../app/host_runs.dart' show HostPreparation;
import '../app/key_recovery.dart' show BackupScope;
import '../app/machine_page.dart';
import '../app/organization_source.dart';
import '../app/settings.dart';
import '../app/shell_model.dart' show MachineSection;
import '../app/tunnel.dart' show Tunnel;
import 'asking_button.dart';
import 'command_menu.dart';
import 'expandable_list_row.dart';
import 'field_column.dart';
import 'filtered_list_section.dart';
import 'hidden_text.dart';
import 'key_recovery_dialog.dart';
import 'machine_page.dart';
import 'machines_page.dart' show HostPreparationMark, hostPreparationWords;
import 'organization_dialogs.dart';
import 'organization_token_words.dart';
import 'page_explanation.dart';
import 'placing_project_dialog.dart' show GiveHostToken;
import 'tokens.dart';

/// How often a machine's page says anew how long ago a token being taken was given; null stops it, as a test does.
@visibleForTesting
Duration? handOnTickEvery = const Duration(seconds: 20);

/// What a preparation running for a machine says on the organization's row: its state, since when, and where.
String _preparingWords(HostPreparation run) {
  final started = run.record.startedAt?.toLocal();
  final since = started == null
      ? ''
      : ' since ${started.hour.toString().padLeft(2, '0')}:${started.minute.toString().padLeft(2, '0')}';
  final address = run.record.givenAddress;
  final problem = run.problem ?? run.session.fix;
  return [
    '${hostPreparationWords(run)}$since${address.isEmpty ? '' : ' on $address'}',
    if (problem != null && problem.isNotEmpty) problem,
  ].join(' · ');
}

String _reach(OrganizationHost host) {
  final address = host.address;
  if (address == null) return 'no address yet';
  if (host.port == null) return address;
  return address.contains(':') ? '[$address]:${host.port}' : '$address:${host.port}';
}

class _Problem extends StatelessWidget {
  const _Problem(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.small),
    child: Text(words, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

/// Why [host] cannot be connected to now, or null where it can.
String? _whyNotConnect(OrganizationHost host, HostConnections? connections) => connections == null
    ? 'This computer has no way to connect yet.'
    : host.address == null
    ? 'Its Machine Admin has not entered its address yet.'
    : null;

/// One machine of the organization under its heading *Machines*: what it is, *Connect* for a person with an account
/// there while not connected, and its one menu.
class OrganizationMachineRow extends StatefulWidget {
  /// Shows [host] to the person [view] reads for.
  const OrganizationMachineRow({
    required this.view,
    required this.host,
    required this.connections,
    required this.onOpen,
    this.commands = const [],
    this.words,
    this.onPrepare,
    this.preparation,
    this.onProtocol,
    this.onGiveToken,
    super.key,
  });

  /// Opens the token's page for this machine; its page where null.
  final VoidCallback? onGiveToken;

  /// *Set up this machine…*, absent where this computer offers none.
  final VoidCallback? onPrepare;

  /// The preparation running for it on this computer, null where none runs: the row says so, and offers its
  /// protocol rather than a second start.
  final HostPreparation? preparation;

  /// Opens [preparation]'s protocol.
  final void Function(HostPreparation run)? onProtocol;

  /// What the organization says now.
  final OrganizationView view;

  /// The machine.
  final OrganizationHost host;

  /// This person's connections, absent where this computer has none to make.
  final HostConnections? connections;

  /// Opens its page.
  final VoidCallback onOpen;

  /// What its ⋮ holds for this person.
  final List<Command> commands;

  /// What the organization says of it, ahead of the person's own standing there.
  final String? words;

  @override
  State<OrganizationMachineRow> createState() => _OrganizationMachineRowState();
}

class _OrganizationMachineRowState extends State<OrganizationMachineRow> {
  bool _connecting = false;
  String? _refusal;

  Future<void> _connect() async {
    setState(() {
      _connecting = true;
      _refusal = null;
    });
    String? refusal;
    try {
      await widget.connections!.connect(widget.host.name);
    } on OrganizationRefused catch (refused) {
      // The connections say this one themselves, for as long as it stands.
      if (refused.reason != anotherHostKey) refusal = refused.words;
    }
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _refusal = refusal;
    });
  }

  /// While a preparation runs, its protocol alone, as the row's button: a removal or a change of its address would race
  /// the setup on the server. porelo-host has no clean stop of a running `up`, so none is offered.
  List<Command> get _menu => switch (widget.preparation) {
    final run? when run.running => [
      if (widget.onProtocol case final open?) hostProtocolCommand(project: run.project, open: () => open(run)),
    ],
    _ => widget.commands,
  };

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final view = widget.view;
    final connected = widget.connections?.up(host.name) ?? false;
    final why = _whyNotConnect(host, widget.connections);
    final waiting = !connected && (widget.connections?.waitsForToken(host.name) ?? false);
    // Prepared moments ago, it makes the person's account on its first follow: a turn-away until then is no refusal.
    final admitting = !connected && !waiting && (widget.connections?.waitsForAdmission(host.name) ?? false);
    final keyRefusal = widget.connections?.hostKeyRefusal(host.name);
    final connect = why != null || _connecting ? null : () => unawaited(_connect());
    final givesIt = host.admins.contains(view.me);
    // The right to connect is an account there, and that is what the person's own list of machines says.
    final hasAccount = view.myHosts.any((each) => each.name == host.name);
    final mine = [
      for (final project in view.projects)
        // A project carried in part may be on this machine and another, and the store names one host for it.
        if ((project.host == host.name || host.projects.contains(project.name)) &&
            !view.saysNoRepository(project) &&
            (project.admins.contains(view.me) || project.members.contains(view.me)))
          project.name,
    ];
    // What the machine said last of each: one it waits for the token for is never ready to work on.
    final forge = organizationForgeName(view);
    final waits = {
      for (final project in mine)
        project: ?heardWaitingWords(
          widget.connections,
          host.name,
          widget.connections?.heard(host.name)?.of(project),
          forge,
        ),
    };
    // One the machine has taken some of is ready to work on there, while it waits for the rest.
    final ready = [
      for (final project in mine)
        if (!waits.containsKey(project) ||
            (widget.connections?.heard(host.name)?.of(project)?.taken.isNotEmpty ?? false))
          project,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LeafListRow(
          key: ValueKey('my-host ${host.name}'),
          chipFirst: true,
          state: widget.preparation != null
              ? hostPreparationWords(widget.preparation!)
              : connected
              ? 'Connected'
              : _connecting
              ? 'Connecting'
              : waiting
              ? 'Needs you'
              : admitting
              ? 'Waiting'
              : host.address == null
              ? 'not set up'
              : 'not connected yet',
          leading: switch (widget.preparation) {
            final run? => HostPreparationMark(run),
            null => const Icon(Icons.dns_outlined),
          },
          title: host.name,
          subtitle: Text(
            [
              if (widget.preparation case final run?) _preparingWords(run) else ?widget.words,
              if (host.admins.contains(view.me)) 'you administer it',
              if (mine.isNotEmpty) 'your projects: ${mine.join(', ')}',
              if (widget.preparation != null)
                ...const <String>[]
              else if (waiting)
                'waits for a first token'
              else if (admitting)
                Tunnel.admissionWords
              else if (connected)
                ready.isEmpty ? 'connected' : 'connected, ready to work on ${ready.join(', ')}'
              else if (host.address == null)
                '${host.name} is listed, not set up yet.${givesIt ? '' : ' It waits for ${host.admins.join(' or ')}.'}'
              else
                ?why,
              for (final MapEntry(key: project, value: words) in waits.entries) '$project $words',
            ].join(' · '),
          ),
          trailing: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.small,
            children: [
              // While it is prepared, never a second start: its protocol, where this computer can open it.
              if (widget.preparation case final run?) ...[
                if (widget.onProtocol case final open?)
                  FilledButton(
                    key: ValueKey('organization.protocol/${host.name}'),
                    onPressed: () => open(run),
                    child: const Text('Open the protocol'),
                  ),
              ] else if (host.address == null && givesIt && widget.onPrepare != null && view.holdsRoles)
                FilledButton(
                  key: ValueKey('organization.prepare/${host.name}'),
                  onPressed: widget.onPrepare,
                  child: const Text('Set up this machine…'),
                ),
              if (waiting && givesIt)
                FilledButton(
                  key: ValueKey('organization.toToken/${host.name}'),
                  onPressed: widget.onGiveToken ?? widget.onOpen,
                  child: const Text('Give it your token…'),
                ),
              // Only the Machine Admin has another way on: anyone else connects again once it is given.
              if (hasAccount && !connected && !(waiting && givesIt))
                if (keyRefusal == null)
                  FilledButton(
                    key: ValueKey('organization.connect/${host.name}'),
                    onPressed: connect,
                    child: const Text('Connect'),
                  )
                else
                  // Plain beside words that say not to connect.
                  OutlinedButton(
                    key: ValueKey('organization.connect/${host.name}'),
                    onPressed: connect,
                    child: const Text('Connect'),
                  ),
              if (_menu case final commands when commands.isNotEmpty)
                CommandMenu(commands: commands, tooltip: 'What can be done with ${host.name}'),
            ],
          ),
          onTap: widget.onOpen,
        ),
        if (waiting)
          _Problem(
            givesIt
                ? organizationTokenWords(view, host.name)
                : '${host.name} waits for its Machine Admin (${host.admins.join(', ')}) to give it a first token. '
                      'Connect again after that.',
          ),
        if (_refusal ?? (_connecting ? null : keyRefusal) case final refusal?) _Problem(refusal),
        if (!connected && !_connecting)
          if (widget.connections case final connections?)
            Align(alignment: Alignment.centerLeft, child: LastConnectAttempt(connections, host.name)),
      ],
    );
  }
}

/// *Show the last attempt*, where a *Connect* to [host] in this run has ended; nothing otherwise.
class LastConnectAttempt extends StatelessWidget {
  /// Reads the attempt from [connections].
  const LastConnectAttempt(this.connections, this.host, {super.key});

  /// Who kept it.
  final HostConnections connections;

  /// The machine.
  final String host;

  @override
  Widget build(BuildContext context) {
    final attempt = connections.lastAttempt(host);
    if (attempt == null) return const SizedBox.shrink();
    return TextButton(
      key: ValueKey('organization.attempt/$host'),
      onPressed: () => showLastAttempt(context, host: host, attempt: attempt),
      child: const Text('Show the last attempt'),
    );
  }
}

/// Shows what the last *Connect* to [host] said, line by line.
void showLastAttempt(BuildContext context, {required String host, required ConnectAttempt attempt}) => unawaited(
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('The last Connect to $host'),
      content: SingleChildScrollView(
        child: SelectableText(
          key: const Key('organization-attempt-lines'),
          ['Began ${TimeOfDay.fromDateTime(attempt.at).format(context)}.', ...attempt.lines].join('\n'),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
    ),
  ),
);

/// What the window that watches a machine adds to its organization's page of it.
class WatchedMachine {
  /// Constructor taking the machine's own page, its model and what leads away from it.
  const WatchedMachine({
    required this.page,
    required this.fleet,
    required this.projects,
    required this.busy,
    required this.onOpen,
    required this.onOpenTask,
    this.highlight,
    this.onShown,
    this.waiting = const [],
  });

  /// What waits for the person at the machine, known to this window alone.
  final List<Widget> waiting;

  /// The machine's page as the window alone knows it.
  final MachinePageModel page;

  /// The machine's model, or null while it is not watched.
  final FleetModel? fleet;

  /// The projects the machine itself lists, by name.
  final Set<String> projects;

  /// Whether the machine is being asked right now.
  final bool busy;

  /// Opens one of the machine's sections.
  final void Function(MachineSection section) onOpen;

  /// Opens one of its tasks.
  final void Function(Task task) onOpenTask;

  /// The command the finder went to.
  final String? highlight;

  /// Told once the finder's command is on screen.
  final VoidCallback? onShown;
}

/// One host: how it is reached, the projects it carries and its host admins, changed by its host admins alone, and the
/// person's own connection to it.
class OrganizationHostPage extends StatefulWidget {
  /// Reads [host] from [organization].
  const OrganizationHostPage({
    required this.organization,
    required this.host,
    this.refresh = 0,
    required this.onBack,
    this.path = const [],
    this.connections,
    this.onGiveToken,
    this.onStartWork,
    this.keys,
    this.watched,
    this.onPrepare,
    this.takeOff,
    this.preparing,
    this.preparationCommands,
    this.onlyAdmins = false,
    this.settings,
    this.explanationId,
    this.explanation = const [],
    super.key,
  });

  /// Where the page's explanation is kept, or null for a page that draws none.
  final Settings? settings;

  /// The name the page's explanation is kept under, or null for a page that draws none, as where it is part of
  /// another page that draws its own.
  final String? explanationId;

  /// What the page is and what a person does there, under its `i`.
  final List<({String title, String words})> explanation;

  /// Whether the page is the machine's *Machine Admins* leaf: their list and its two actions, nothing of the machine's
  /// own page again.
  final bool onlyAdmins;

  /// *Set up this machine…*, absent where this computer offers none.
  final void Function(String host)? onPrepare;

  /// Takes Porelo off a host; null where nothing here can.
  final Command Function(OrganizationHost host)? takeOff;

  /// The preparation running for a machine on this computer; null where none runs.
  final HostPreparation? Function(String host)? preparing;

  /// What can be done with a preparation.
  final List<Command> Function(HostPreparation run)? preparationCommands;

  /// The organization.
  final Organization organization;

  /// This person's connections, absent where this computer has none to make.
  final HostConnections? connections;

  /// Runs the person's key commands in a terminal, absent where this computer offers none.
  final KeyCommands? keys;

  /// Gives the host admin's central token to the host; answers the words to show beside the button, if any.
  final GiveHostToken? onGiveToken;

  /// The machine as this window watches it, null where it is on nobody's list here: its projects and Machine Admins have
  /// no page of their own then, and stand on this one.
  final WatchedMachine? watched;

  /// Starts work on the machine, absent where this computer cannot.
  final Future<String?> Function(String host, String? project)? onStartWork;

  /// The host's name.
  final String host;

  /// Changes when the rail asks the page to read the machine again.
  final int refresh;

  /// The full ancestry when opened from the organization tree.
  final List<LeafPathStep> path;

  /// Returns to the list.
  final VoidCallback onBack;

  @override
  State<OrganizationHostPage> createState() => _OrganizationHostPageState();
}

class _OrganizationHostPageState extends State<OrganizationHostPage> {
  /// How many asks of the machine run now: the page is busy while any does, and one ending does not free it while
  /// another still runs.
  int _working = 0;
  bool get _acting => _working > 0;
  String? _refusal;

  /// What the host last said of itself, asked only of a host admin who is connected to it.
  HostProgress? _progress;
  bool _askedProgress = false;
  int _progressReads = 0;

  /// The ends of the machine's wait for its token this page has taken in.
  late int _waitEndsSeen = widget.connections?.tokenWaitEnds(widget.host) ?? 0;

  /// Whether this page gives the machine its token now: its press reads the machine after, so the page asks nothing of
  /// its own meanwhile.
  bool _givingToken = false;

  /// The machine the organization named this page's host when the page last looked, as its address, port and host key.
  ({String? address, int? port, String? hostKey})? _machineSeen;

  /// The machine the organization names this page's host now, as [_machineSeen] says it.
  ({String? address, int? port, String? hostKey})? get _machineNow {
    final entry = widget.organization.view?.hosts.where((host) => host.name == widget.host).firstOrNull;
    return entry == null ? null : (address: entry.address, port: entry.port, hostKey: entry.hostKey);
  }

  /// What the machine said last, wherever it was asked, as this page last took it.
  HostProgress? _heardSeen;
  DateTime? _answeredAt;

  /// Whether the machine's forge last answered through this computer's forward; null where it was not asked.
  bool? _forgeAnswers;

  /// Whether the forward was raised anew and the forge still gave no answer: its cause is then on the host.
  bool _raisedInVain = false;
  bool _askedForge = false;
  int _forgeReads = 0;

  @override
  void initState() {
    super.initState();
    if (widget.organization.view == null) unawaited(widget.organization.refresh());
    widget.connections?.addListener(_askProgress);
    widget.organization.addListener(_askProgress);
    widget.connections?.addListener(_askForge);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _askProgress();
        _askForge();
      }
    });
  }

  @override
  void dispose() {
    widget.connections?.removeListener(_askProgress);
    widget.organization.removeListener(_askProgress);
    widget.connections?.removeListener(_askForge);
    _ticker?.cancel();
    super.dispose();
  }

  /// Asks once per connection that is up whether the machine's forge answers through the forward; a connection that
  /// goes down forgets the answer, as it no longer says anything of the forward.
  void _askForge() {
    final connections = widget.connections;
    if (widget.onlyAdmins || connections == null || !connections.up(widget.host)) {
      _askedForge = false;
      if (_forgeAnswers != null && mounted) setState(() => _forgeAnswers = null);
      return;
    }
    if (_askedForge) return;
    _askedForge = true;
    unawaited(_readForge());
  }

  Future<void> _readForge() async {
    final read = ++_forgeReads;
    final answers = await widget.connections?.forgeAnswers(widget.host);
    if (!mounted || read != _forgeReads) return;
    setState(() {
      _forgeAnswers = answers;
      if (answers != false) _raisedInVain = false;
    });
  }

  /// Opens the forge, its forward raised anew first where it gave no answer, then asks the forge again.
  Future<String?> _openForge() async {
    final wasDead = _forgeAnswers == false;
    final refused = await openHostForge(host: widget.host, connections: widget.connections);
    if (!mounted) return refused;
    await _readForge();
    if (mounted && wasDead && refused == null) setState(() => _raisedInVain = _forgeAnswers == false);
    return refused;
  }

  @override
  void didUpdateWidget(covariant OrganizationHostPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) {
      // The refresh asks every machine its Machine Admin may ask again, once: its answer is taken as it comes, and
      // only a machine nothing was heard of yet is asked from here.
      _askedProgress = false;
      _askProgress();
      _askedForge = false;
      _askForge();
    }
  }

  bool get _isAdminHere {
    final view = widget.organization.view;
    final host = view?.hosts.where((host) => host.name == widget.host).firstOrNull;
    return view != null && host != null && view.holdsRoles && host.admins.contains(view.me);
  }

  /// Asks the machine how far it has come, once per connection: what it said already, wherever it was asked, is taken
  /// rather than asked again as root. What it says later from anywhere, as after its token was given or a refresh, is
  /// taken too.
  void _askProgress() {
    final connections = widget.connections;
    // Another machine under this name, as one moved or taken out and added again: what the one before said is not
    // its word.
    final machine = _machineNow;
    if (machine != _machineSeen) {
      final before = _machineSeen;
      _machineSeen = machine;
      // The machine named now is asked anew, though a read of the one before is still on its way.
      if (before != null) _askedProgress = false;
      if (before != null && _progress != null) {
        setState(() {
          _progress = null;
          _heardSeen = null;
        });
      }
    }
    // The wait ended other than by a read, as once the token was taken: what this page read of it is no longer so, and
    // the machine is read again where it can be, as a read refused before is.
    final ends = connections?.tokenWaitEnds(widget.host) ?? 0;
    if (ends != _waitEndsSeen) {
      _waitEndsSeen = ends;
      if (_progress?.waitsForToken ?? false) {
        setState(() {
          _progress = null;
          _heardSeen = null;
        });
      }
      _askedProgress = false;
    }
    if (connections == null ||
        !connections.connected(widget.host) ||
        !_isAdminHere ||
        connections.hostKeyRefusal(widget.host) != null) {
      _askedProgress = false;
      // Losing contact keeps the last word read; one no longer theirs to read is no word of theirs now.
      if (!_isAdminHere && _progress != null) {
        setState(() {
          _progress = null;
          _heardSeen = null;
        });
      }
      return;
    }
    final heard = connections.heard(widget.host);
    if (_askedProgress || heard != null) {
      _askedProgress = true;
      // Its own read in flight answers for itself, and the newest of it stands.
      if (heard != null && !identical(heard, _heardSeen) && !_acting) {
        _heardSeen = heard;
        if (!identical(heard, _progress)) setState(() => _progress = heard);
      }
      return;
    }
    // While this page gives the token, its press reads the machine after, taking what the token's step heard.
    if (_givingToken) return;
    _askedProgress = true;
    unawaited(_read(() => connections.ask(widget.host)));
  }

  /// Takes what the host says; a refusal is shown on the page, never read as a state. Asked by a button, the refusal
  /// is answered to it, to stand beside it, and the page's head keeps none.
  Future<String?> _read(Future<HostProgress> Function() ask, {bool byAButton = false}) async {
    final read = ++_progressReads;
    final machine = _machineNow;
    setState(() {
      _working++;
      _refusal = null;
    });
    HostProgress? progress;
    String? refusal;
    try {
      progress = await ask();
    } on OrganizationRefused catch (refused) {
      refusal = refused.words;
    }
    if (!mounted) return refusal;
    // An earlier status answer must not replace the result of a later fetch. Asked before the Machine Admin role was
    // taken, or of a machine moved since, it is no word to this person now.
    final stands = read == _progressReads && _isAdminHere && machine == _machineNow;
    setState(() {
      _working--;
      if (stands && progress != null) {
        _progress = progress;
        _answeredAt = DateTime.now();
      }
      if (stands && !byAButton) _refusal = refusal;
    });
    // A refusal that no longer stands is said nowhere, beside a button neither.
    return stands ? refusal : null;
  }

  /// Gives the host the token, then reads it again; answers why it was not given, or why the reading failed. Asked
  /// from a project's row rather than [AskingButton], the answer stands at the page's head.
  Future<String?> _giveToken({bool byTheButton = true}) async {
    // The page is busy while the token is given, as for any other ask of the machine.
    setState(() {
      _working++;
      _givingToken = true;
    });
    final result = await const HostPageToken().giveToken(
      host: widget.host,
      connections: () => widget.connections,
      give: () async {
        try {
          return await widget.onGiveToken?.call(widget.host);
        } finally {
          _givingToken = false;
          if (mounted) setState(() => _working--);
        }
      },
      stillThere: () => mounted,
      waitsForToken: () => _waitsForItsToken(widget.host),
      machine: () => _machineNow,
      isAdmin: () => _isAdminHere,
      askedProgress: () => _askedProgress,
      markAsked: () => _askedProgress = true,
      read: (ask) => _read(ask, byAButton: true),
      act: (action) => _act(action, byAButton: true),
    );
    final answer = result.words;
    final connections = widget.connections;
    if (!mounted || connections == null) return answer;
    // The button goes once the machine wants no token, or the connection a project's token needs went: its answer
    // then stands at the page's head, not nowhere.
    final connected = connections.connected(widget.host);
    final buttonStays = (connected && _wantsToken) || _waitsForItsToken(widget.host);
    if (mounted && answer != null && (!buttonStays || !byTheButton)) setState(() => _refusal = answer);
    return answer;
  }

  void _show(Widget dialog) => unawaited(showDialog<void>(context: context, builder: (_) => dialog));

  /// Whether [said], the machine's word on a project, asks for the token: not while it takes one handed on for it.
  bool _asks(HostProjectProgress? said) =>
      said != null && (widget.connections?.asksForToken(widget.host, said) ?? said.waitsForToken);

  /// Whether the machine's word asks for the token: its first one, or that of a project not handed one.
  bool get _wantsToken => widget.connections?.wantsToken(widget.host, _progress) ?? (_progress?.wantsToken ?? false);

  /// The token handed on for [said]'s project while the machine takes it, though it still says it waits; null else.
  TokenHandOn? _taking(HostProjectProgress? said) {
    if (said == null || !said.waitsForToken) return null;
    final handed = widget.connections?.handedOn(widget.host, said.project);
    return handed != null && handed.taking ? handed : null;
  }

  /// How long ago [handed] was given, by the connections' clock.
  String _since(TokenHandOn handed) {
    final now = widget.connections?.clock() ?? DateTime.now();
    final minutes = now.difference(handed.at).inMinutes;
    return switch (minutes) {
      < 1 => 'less than a minute ago',
      1 => '1 minute ago',
      _ => '$minutes minutes ago',
    };
  }

  /// Rebuilds the page while a token handed on is taken, so its time since follows; stopped once none is.
  Timer? _ticker;

  void _tickWhile(bool taking) {
    final every = handOnTickEvery;
    if (!taking || every == null) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    _ticker ??= Timer.periodic(every, (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _makeBackupKey(OrganizationView view) async {
    await widget.keys!.makeBackup(context, scope: BackupScope.host(widget.host), base: view.revision);
    await widget.organization.refresh();
  }

  /// Runs one thing of the connection's, its refusal shown on the page, or answered to the button that asked;
  /// nothing is shown as done before its answer.
  Future<String?> _act(Future<void> Function() action, {bool byAButton = false}) async {
    setState(() {
      _working++;
      _refusal = null;
    });
    String? refusal;
    try {
      await action();
    } on OrganizationRefused catch (refused) {
      refusal = refused.words;
    }
    if (!mounted) return refusal;
    setState(() {
      _working--;
      if (!byAButton) _refusal = refusal;
    });
    return refusal;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.organization, ?widget.connections]),
    builder: (context, _) {
      final view = widget.organization.view;
      final host = view?.hosts.where((host) => host.name == widget.host).firstOrNull;
      final isAdmin = view != null && host != null && view.holdsRoles && host.admins.contains(view.me);
      _tickWhile(isAdmin && (_progress?.projects.any((each) => _taking(each) != null) ?? false) && !widget.onlyAdmins);
      final path = widget.path.isEmpty ? <LeafPathStep>[(label: 'My machines', go: widget.onBack)] : widget.path;
      if (!widget.onlyAdmins) return _page(view, host, isAdmin, path);
      final problems = [
        if (widget.organization.problem case final problem?) _Problem(problem),
        if (_refusal case final refusal?) _Problem(refusal),
        if (view != null && host == null) Text('${view.name} has no machine ${widget.host}.'),
      ];
      final settings = widget.settings;
      final id = settings == null ? null : widget.explanationId;
      final explained = id == null || settings == null || widget.explanation.isEmpty
          ? null
          : PageExplanation(id: id, settings: settings, parts: widget.explanation);
      return ListView(
        key: ValueKey('organization-host-admins ${widget.host}'),
        padding: const EdgeInsets.all(Space.normal),
        children: [
          OrganizationChangeMark(widget.organization),
          if (view == null || host == null) ...[
            PageHead(
              title: 'Machine Admins',
              titleInAppBar: false,
              path: path,
              subtitle: 'not read',
              id: id,
              settings: settings,
            ),
            ?explained,
            ...problems,
          ] else if (id == null || settings == null)
            _admins(view, host, isAdmin, path: path, beforeRows: problems)
          else
            // The list is the page: its head draws the page's i and its words.
            PageExplanationScope(
              title: 'Machine Admins',
              id: id,
              settings: settings,
              parts: widget.explanation,
              child: _admins(view, host, isAdmin, path: path, beforeRows: problems),
            ),
        ],
      );
    },
  );

  /// The machine's page: what its organization and this person's connection say joined to what this window reads of it.
  Widget _page(OrganizationView? view, OrganizationHost? host, bool isAdmin, List<LeafPathStep> path) {
    final watched = widget.watched;
    final run = widget.preparing?.call(widget.host);
    final commands = run == null ? null : widget.preparationCommands?.call(run);
    final page = run != null && commands != null
        ? preparationPage(run, commands: commands, organization: view?.name, address: run.record.givenAddress)
        : (watched?.page ?? _unwatched(view, host)).withOrganization(
            signal: _signal(view, host, isAdmin),
            first: [if (host != null) _readNowCommand(host)],
            connection: host == null ? null : _connectionCommand(view!, host),
            last: host == null ? const [] : _moreCommands(host, isAdmin),
            details: host == null || view == null ? const [] : _details(view, host),
          );
    final connections = widget.connections;
    final ready =
        host != null &&
        (connections?.connected(host.name) ?? false) &&
        connections!.up(host.name) &&
        !_waitsForItsToken(host.name);
    return MachinePage(
      page: page,
      path: path,
      settings: widget.settings,
      fleet: watched?.fleet,
      onOpen: watched?.onOpen ?? (_) {},
      onOpenTask: watched?.onOpenTask,
      highlight: watched?.highlight,
      onShown: watched?.onShown,
      busy: _acting || (watched?.busy ?? false),
      waiting: run != null ? const [] : [..._waits(view, host, isAdmin), ...?watched?.waiting],
      answer: _answerLine(),
      startWork: !ready || widget.onStartWork == null
          ? null
          : ({required filled}) => AskingButton(
              key: const ValueKey('asking startWork'),
              buttonKey: ValueKey('organization.startWork/${host.name}'),
              answerKey: const ValueKey('organization.startWhy'),
              filled: filled,
              waiting: 'Starting work on ${host.name}, which can take a minute while it takes the project…',
              first: () => _chooseWhereToStart(_readyProjects(view!, host).mine),
              onAsk: _acting ? null : () => _startWork(host.name),
              label: const Text('Start work…'),
            ),
      beneath: [
        OrganizationChangeMark(widget.organization),
        if (view != null && host != null)
          if (watched == null) ...[
            _projects(view, host, isAdmin),
            if (!isAdmin)
              const Text(
                "Where a project comes from the organization, that is the organization's word; only a connected "
                'Machine Admin can read what the machine still carries.',
              ),
            _admins(view, host, isAdmin),
          ] else
            ?_onItsWay(view, host, isAdmin, watched.projects),
      ],
    );
  }

  /// What a page says of a machine nothing here watches: its name and whose host it is, and nothing read of it.
  MachinePageModel _unwatched(OrganizationView? view, OrganizationHost? host) => MachinePageModel(
    name: widget.host,
    kind: view == null ? 'A host of your organization' : 'Host of ${view.name}',
    signal: MachineSignal(
      MachineStanding.connected,
      title: 'Connected',
      words: host == null || view == null ? 'It was not read yet.' : _connectedWords(view, host),
      action: _checkAgain,
    ),
    dangers: [
      if (host != null && !host.hasNoReach)
        if (widget.takeOff case final takeOff?) machineDanger(takeOff(host), host.name),
    ],
    details: const [(label: 'Reached by', value: 'ssh', at: null, code: false)],
  );

  Command get _checkAgain => Command(
    id: 'signal.check',
    label: 'Check again',
    group: 'Organization',
    run: () {
      unawaited(widget.organization.refresh());
      final connections = widget.connections;
      if (_isAdminHere && connections != null && connections.connected(widget.host)) {
        unawaited(_read(() => connections.ask(widget.host)));
      }
    },
  );

  /// What stands between this person and work on the machine, as their connection to it says; null where nothing does,
  /// and what the window reads of the machine is the word.
  MachineSignal? _signal(OrganizationView? view, OrganizationHost? host, bool isAdmin) {
    if (view == null || host == null) {
      return MachineSignal(
        MachineStanding.notRead,
        title: view == null ? 'Not read yet' : 'Not a machine of ${view.name}',
        words: view == null
            ? 'The organization was not read, so nothing is known of it here.'
            : '${view.name} has no machine ${widget.host}.',
        action: _checkAgain,
      );
    }
    final name = host.name;
    final connections = widget.connections;
    if (host.hasNoReach && !(connections?.connected(name) ?? false)) {
      return MachineSignal(
        MachineStanding.notSetUp,
        title: 'Not set up yet',
        words: isAdmin
            ? '$name is on the list of ${view.name}, and nothing was set up there.'
            : 'Its Machine Admin has not entered its address yet: ${host.admins.join(', ')}.',
        action: !isAdmin
            ? _checkAgain
            : widget.onPrepare == null
            ? _addressCommand(host)
            : _prepareCommand(host),
        filled: isAdmin,
      );
    }
    if (connections == null) return widget.watched == null ? _notConnected(view, host, null) : null;
    final connected = connections.connected(name);
    if (connected && connections.up(name) && !_waitsForItsToken(name)) return null;
    return _notConnected(view, host, connections);
  }

  MachineSignal _notConnected(OrganizationView view, OrganizationHost host, HostConnections? connections) {
    final name = host.name;
    final connected = connections?.connected(name) ?? false;
    final waits = _waitsForItsToken(name);
    final down = connected && !(connections?.up(name) ?? false) && !waits;
    final connect = !connected || down ? _connect(view, host) : null;
    if (connections?.hostKeyRefusal(name) case final refusal?) {
      return MachineSignal(
        MachineStanding.notAnswering,
        title: 'Another host key',
        words: refusal,
        action: connect ?? _checkAgain,
      );
    }
    return MachineSignal(
      MachineStanding.notConnected,
      title: waits
          ? 'Waits for your token'
          : down
          ? 'Connection down'
          : 'Not connected',
      words: down
          ? 'The connection to $name is down. Connect brings it back.'
          : connected || waits
          ? '$name makes your account once it has read the organization, up to five minutes after your project is on '
                'it, and only once its admin has given it the token.'
          : _whyNotConnect(host, connections) ??
                'This computer has no connection to $name yet. You need one to work there; it is set up once, whatever '
                    'number of projects the machine carries.',
      action: connect ?? _checkAgain,
      // Giving the token is what moves it on then, and stands above.
      filled: connect != null && !waits,
    );
  }

  Command _menuCommand({
    required String id,
    required String label,
    String? detail,
    String? unavailable,
    required VoidCallback run,
  }) => Command(
    id: id,
    label: label,
    detail: detail,
    group: 'Organization',
    home: Home.machineMenu,
    unavailable: unavailable,
    run: run,
  );

  /// *Connect*, where this person has an account there to connect to; null otherwise.
  Command? _connect(OrganizationView view, OrganizationHost host) =>
      !view.myHosts.contains(host) || _whyNotConnect(host, widget.connections) != null
      ? null
      : _menuCommand(
          id: 'organization.connect/${host.name}',
          label: 'Connect',
          detail: 'This window watches it again',
          run: () => _ask(const Key('organization.connectWhy'), 'Connecting to ${host.name}…', () async {
            final said = await _act(() => widget.connections!.connect(host.name), byAButton: true);
            // The signal says this one itself, for as long as it stands.
            return said == widget.connections?.hostKeyRefusal(host.name) ? null : said;
          }),
        );

  Command? _connectionCommand(OrganizationView view, OrganizationHost host) {
    final connections = widget.connections;
    if (connections == null) return null;
    // Not connected, Connect is what the signal offers, once.
    if (!connections.connected(host.name)) return null;
    return _menuCommand(
      id: 'organization.disconnect/${host.name}',
      label: 'Disconnect',
      detail: 'This window stops watching it; its work goes on',
      run: () => _ask(
        const Key('organization.connectWhy'),
        'Disconnecting from ${host.name}…',
        () => _act(() => connections.disconnect(host.name), byAButton: true),
      ),
    );
  }

  Command _readNowCommand(OrganizationHost host) => _menuCommand(
    id: 'organization.readNow/${host.name}',
    label: 'Read the organization now',
    detail: 'Takes over changes of ${widget.organization.view?.name ?? 'the organization'} at once',
    unavailable: !(widget.connections?.connected(host.name) ?? false)
        ? 'it is not connected'
        : readOrganizationNowCommand(host: host.name, connections: widget.connections).unavailable,
    run: () => _ask(
      const Key('organization.readNowWhy'),
      '${host.name} reads the organization, which can take some minutes…',
      () => _readNow(host.name),
    ),
  );

  Command _prepareCommand(OrganizationHost host) => _menuCommand(
    id: 'organization.prepareHost',
    label: 'Set up this machine…',
    detail: 'Puts Porelo on it from this window',
    run: () => widget.onPrepare!(host.name),
  );

  Command _addressCommand(OrganizationHost host) => _menuCommand(
    id: 'organization.changeHost',
    label: host.hasNoReach ? 'Enter address and key…' : 'Change address and key…',
    detail: 'How everyone in the organization reaches it',
    run: () => _show(HostAddressDialog(widget.organization, host)),
  );

  List<Command> _moreCommands(OrganizationHost host, bool isAdmin) {
    final connections = widget.connections;
    final connected = connections?.connected(host.name) ?? false;
    final attempt = connected && connections!.up(host.name) ? null : connections?.lastAttempt(host.name);
    return [
      if (isAdmin && connected)
        _menuCommand(
          id: 'organization.refreshHost',
          label: 'Fetch now',
          detail: 'Fetches and applies the organization, and says what came of it',
          run: () => _ask(
            const Key('organization.refreshWhy'),
            '${host.name} fetches and applies the organization…',
            () => _fetchNow(host),
          ),
        ),
      if (isAdmin) ...[if (host.hasNoReach && widget.onPrepare != null) _prepareCommand(host), _addressCommand(host)],
      if (attempt != null)
        _menuCommand(
          id: 'organization.attempt/${host.name}',
          label: 'Show the last attempt',
          detail: 'What the last Connect said',
          run: () => showLastAttempt(context, host: host.name, attempt: attempt),
        ),
    ];
  }

  Future<String?> _fetchNow(OrganizationHost host) async {
    // Said of this fetch's own answer, not of whatever the page last read.
    HostProgress? fetched;
    final refusal = await _read(() async => fetched = await widget.connections!.refresh(host.name), byAButton: true);
    return refusal ?? _fetchedWords(host.name, fetched);
  }

  List<MachineDetail> _details(OrganizationView view, OrganizationHost host) => [
    (label: 'Organization', value: view.name, at: null, code: false),
    (label: 'On its card', value: _reach(host), at: null, code: true),
    (label: 'SSH host key', value: host.hostKey ?? 'not entered yet', at: null, code: true),
    if (widget.connections?.up(host.name) ?? false)
      (label: 'Your account', value: _connectedWords(view, host), at: null, code: false),
  ];

  /// What an action from the menu waits for, or what came of it, where the person looks next.
  ({Key key, String words, bool waiting})? _answer;

  /// Asks the machine something from the menu, one thing at a time, and says what it waits for and what came of it.
  void _ask(Key key, String waiting, Future<String?> Function() ask) {
    if (_acting) return;
    setState(() => _answer = (key: key, words: waiting, waiting: true));
    unawaited(() async {
      String? words;
      try {
        words = await ask();
      } finally {
        if (mounted) setState(() => _answer = words == null ? null : (key: key, words: words, waiting: false));
      }
    }());
  }

  Widget? _answerLine() {
    final answer = _answer;
    if (answer == null) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: Row(
        children: [
          if (answer.waiting) ...[
            const SizedBox.square(
              dimension: Sizes.mark,
              child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
            ),
            const SizedBox(width: Space.small),
          ],
          Expanded(
            child: Semantics(liveRegion: true, child: Text(answer.words, key: answer.waiting ? null : answer.key)),
          ),
        ],
      ),
    );
  }

  /// Whether the last word this window has of [host] is that it waits for its first token: the page's own read, the
  /// last *Connect*, or a wait heard elsewhere, as by the setup that prepared it. Kept while not connected; a wait
  /// ended since, as by the token taken, has cleared the page's read of it.
  bool _waitsForItsToken(String host) {
    // A wait is said to its Machine Admin alone, who can give it the token.
    if (!_isAdminHere) return false;
    final connections = widget.connections;
    final progress = _progress;
    if (progress?.waitsForToken ?? false) return true;
    if (connections == null) return false;
    final at = connections.tokenWaitHeard(host);
    // A read of the page's own that said otherwise stands, unless the wait was heard after it.
    if (at != null) return progress == null || _answeredAt == null || at.isAfter(_answeredAt!);
    // What the last Connect heard, which a read that says otherwise ends.
    return connections.connected(host) && connections.waitsForToken(host);
  }

  /// When the wait was heard, and what giving the token does from here.
  String _waitHeardWords(String host, String forge) {
    final at = widget.connections?.tokenWaitHeard(host) ?? _answeredAt;
    final when = at == null ? '' : ' at ${TimeOfDay.fromDateTime(at.toLocal()).format(context)}';
    final connected = widget.connections?.connected(host) ?? false;
    return 'Last heard$when: $host waits for your $forge token. '
        '${connected ? 'This page has not read it since.' : 'This window is not connected to it now; giving the token connects first.'}';
  }

  /// What waits for the person at this machine beside its work: the token it asks for, and what was refused or broke.
  List<Widget> _waits(OrganizationView? view, OrganizationHost? host, bool isAdmin) {
    final problem = widget.organization.problem;
    return [
      if (problem != null)
        WaitingCard(
          key: const ValueKey('organization.problem'),
          title: 'The organization could not be read',
          words: problem,
          action: OutlinedButton(
            key: const ValueKey('organization.readAgain'),
            onPressed: () => unawaited(widget.organization.refresh()),
            child: const Text('Read it again'),
          ),
        ),
      if (_refusal case final refusal?)
        WaitingCard(
          key: const ValueKey('organization.refusal'),
          title: '${widget.host} did not do what was asked',
          words: refusal,
        ),
      if (view != null && host != null) ...[
        if (isAdmin) ..._adminWaits(view, host),
        if (_forgeAnswers == false) _deadForge(host),
      ],
    ];
  }

  /// What only a Machine Admin reads of the machine, and can do something about.
  List<Widget> _adminWaits(OrganizationView view, OrganizationHost host) {
    final name = host.name;
    final connected = widget.connections?.connected(name) ?? false;
    final progress = _progress;
    final waits = _waitsForItsToken(name);
    final said = progress?.projects ?? const <HostProjectProgress>[];
    final asking = connected
        ? [
            for (final each in said)
              if (_asks(each)) each,
          ]
        : const <HostProjectProgress>[];
    final forge = organizationForgeName(view);
    final named = [for (final each in asking) each.project];
    final scheme = Theme.of(context).colorScheme;
    return [
      if (waits || (connected && _wantsToken))
        WaitingCard(
          key: const ValueKey('organization.needsToken'),
          title: '$name needs your $forge token',
          words: waits
              ? 'Without it, it cannot read ${view.name}, so it makes no account and takes no project.'
              : 'Without it, the ${named.length == 1 ? 'project' : 'projects'} ${_listed(named)} '
                    '${named.length == 1 ? 'gets' : 'get'} no new repositories.',
          more: [
            // Said of a word this page did not just read: when it was heard, and how the token reaches the machine.
            if (waits && (!connected || !(progress?.waitsForToken ?? false)))
              Text(key: const ValueKey('organization.tokenWaitHeard'), _waitHeardWords(name, forge)),
            for (final each in asking)
              // Said once as it comes, to a screen reader too: the token given was not enough.
              if (widget.connections?.handedOn(name, each.project)?.notHelped case final why?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    why,
                    key: ValueKey('organization.notHelped/${each.project}'),
                    style: TextStyle(color: scheme.error),
                  ),
                ),
          ],
          action: AskingButton(
            buttonKey: const ValueKey('organization.giveToken'),
            answerKey: const ValueKey('organization.tokenWhy'),
            waiting: 'Giving $name your token, then asking how it stands…',
            onAsk: _acting || widget.onGiveToken == null ? null : _giveToken,
            label: const Text('Give it your token…'),
          ),
        ),
      if (connected) ...[
        if (progress?.refused case final refused?)
          WaitingCard(
            key: const ValueKey('organization.refused'),
            title: '$name refused its last fetch',
            words:
                'It stays on what it took before: $refused. That can be a removal or a commit nobody allowed: look at '
                'which, it does not say.',
            action: OutlinedButton(
              key: const ValueKey('organization.fetchAgain'),
              onPressed: _acting
                  ? null
                  : () => _ask(
                      const Key('organization.refreshWhy'),
                      '$name fetches and applies the organization…',
                      () => _fetchNow(host),
                    ),
              child: const Text('Fetch now'),
            ),
          ),
        for (final person in progress?.locked ?? const <HostLockedPerson>[])
          WaitingCard(
            key: ValueKey('organization.locked/${person.login}'),
            title: 'The account of ${person.login} is locked',
            words: '${person.login}: locked, account deleted on ${person.purgeOn}',
          ),
        // On a machine watched here its projects stand on a page of their own, which says nothing of these.
        if (widget.watched != null)
          for (final each in said)
            if (each.hasNoAddress || each.state == 'refused' || each.state == 'held')
              WaitingCard(
                key: ValueKey('organization.projectStuck/${each.project}'),
                title: each.state == 'held' ? '${each.project} stays on $name' : '${each.project} is not on $name',
                words: '${sentence(_progressWords(view, host, each.project) ?? each.state)}.',
              ),
      ],
    ];
  }

  static String _listed(List<String> names) =>
      names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

  Widget _deadForge(OrganizationHost host) {
    final forge = openHostForgeCommand(
      host: host.name,
      connections: widget.connections,
      hasForge: host.webPort != null,
    );
    return WaitingCard(
      key: const ValueKey('organization.forgeDead'),
      title: 'The forge of ${host.name} does not answer',
      words: _raisedInVain
          ? "It still gives no answer through this computer's forward, raised anew: its cause is on the host."
          : "It gives no answer through this computer's forward. Open its forge raises the forward anew before it opens.",
      action: AskingButton(
        key: const ValueKey('asking openForge'),
        buttonKey: ValueKey('organization.openForge/${host.name}'),
        answerKey: const ValueKey('organization.forgeWhy'),
        waiting: "Raising this computer's forward to ${host.name} anew, then opening its forge…",
        onAsk: _acting || !forge.available ? null : _openForge,
        label: Text(forge.label),
      ),
    );
  }

  /// The projects the organization puts on the machine and the machine does not list yet, with how far each is; null
  /// where there is none.
  Widget? _onItsWay(OrganizationView view, OrganizationHost host, bool isAdmin, Set<String> there) {
    final missing = [
      for (final name in host.projects)
        if (!there.contains(name)) name,
    ];
    if (missing.isEmpty && _pendingProjects(host).isEmpty) return null;
    return _projects(view, host, isAdmin, only: missing);
  }

  /// A project put on this machine or taken off it, or one repository of it, asked from here or elsewhere: its refusal
  /// stands here too, or the dialog that asked closed on nothing.
  List<Widget> _pendingProjects(OrganizationHost host) => [
    for (final change in widget.organization.rowChanges)
      if (change.input['host'] == host.name &&
          (change.change == OrganizationChange.addProjectToHost ||
              change.change == OrganizationChange.removeProjectFromHost))
        OrganizationPendingRow(widget.organization, change, key: ObjectKey(change)),
  ];

  /// The organization's projects on the machine, or of them [only] those named.
  Widget _projects(OrganizationView view, OrganizationHost host, bool isAdmin, {List<String>? only}) {
    final readsMachine = isAdmin && (widget.connections?.connected(host.name) ?? false);
    final names =
        only?.toSet() ??
        {
          ...host.projects,
          if (readsMachine)
            for (final project in _progress?.projects ?? const <HostProjectProgress>[]) project.project,
        };
    // The organization's word on a project, and the machine's own where its Machine Admin reads it.
    String organizationWords(String name) => [
      _projectWords(view, name),
      if (readsMachine) ...[
        if (!host.projects.contains(name)) 'being taken off, which can take up to five minutes',
        ?_progressWords(view, host, name),
      ],
    ].join(' · ');
    final pending = _pendingProjects(host);
    final list = FilteredListSection(
      title: only == null ? 'Projects' : 'On their way to ${host.name}',
      leaf: true,
      subtitle: counted(names.length, 'project', 'projects'),
      storageId: 'host-projects ${host.name}',
      emptyWords: 'No projects on this machine yet. A project goes on a machine once the machine is prepared.',
      rows: [
        for (final name in names)
          (
            words: name,
            child: Column(
              key: ValueKey('host-project $name'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ItemListRow(
                  leading: const Icon(Icons.folder_outlined),
                  title: name,
                  subtitleMaxLines: null,
                  state: _progressChip(_progress?.of(name)),
                  onOpen: null,
                  menu: switch (_giveTokenFor(view, host, name)) {
                    final give? => CommandMenu(commands: [give], tooltip: 'What can be done with $name'),
                    null => null,
                  },
                  subtitleKey: ValueKey('organization.projectSource/$name'),
                  subtitle: 'From the organization: ${organizationWords(name)}',
                ),
                ..._carriedPart(host, name, isAdmin: isAdmin),
                if (readsMachine) ..._repositoryProgress(host, name),
              ],
            ),
          ),
      ],
    );
    // One shape with and without pending rows, so a menu open on a project stays as the last of them ends.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...pending,
        KeyedSubtree(key: const ValueKey('host-projects'), child: list),
      ],
    );
  }

  /// The host's word on a project for its chip: never its raw word where this build knows what it means, and never
  /// waiting for a token where the host has no address for it, which a token cannot help.
  String _progressChip(HostProjectProgress? said) => switch (said) {
    null => 'not read',
    HostProjectProgress(hasNoAddress: true) => 'Waiting for its repository',
    _ when _taking(said) != null => 'Token given, being taken',
    HostProjectProgress(waitsForToken: true) => 'Waiting for your token',
    HostProjectProgress(state: 'carried') => 'Carried',
    HostProjectProgress(state: 'pending') => 'Being put on',
    HostProjectProgress(state: 'held') => 'Held',
    HostProjectProgress(state: 'refused') => 'Refused',
    // A word of a later host, shown as it comes.
    HostProjectProgress(:final state) => state,
  };

  /// *Give it my … token…* beside [name]'s row, where [host] waits for it for [name]; given as the page's own button
  /// gives it, and offered to its Machine Admin alone.
  Command? _giveTokenFor(OrganizationView view, OrganizationHost host, String name) {
    if (!_asks(_progress?.of(name))) return null;
    return giveTokenCommand(
      host: host.name,
      project: name,
      forge: organizationForgeName(view),
      give: widget.onGiveToken == null ? null : (_) => unawaited(_giveToken(byTheButton: false)),
      busy: () => _acting ? 'Waiting for the machine…' : null,
      hidden: !view.holdsRoles || !host.admins.contains(view.me),
    );
  }

  /// The repositories of [name] that [host] carries, where it carries only some: each named, and taken off alone by
  /// its Machine Admin.
  List<Widget> _carriedPart(OrganizationHost host, String name, {required bool isAdmin}) => [
    if (host.repositories[name] case final repositories?)
      for (final repository in repositories)
        ListTile(
          key: ValueKey('organization.carried/$name/$repository'),
          dense: true,
          contentPadding: const EdgeInsets.only(left: Space.loose, right: Space.normal),
          leading: const Icon(Icons.source_outlined),
          title: Text(repository),
          subtitle: Text(
            [
              // Put here alone, it is carried only once the machine stops waiting for the token for it; one it has
              // taken already stays carried while it waits for another.
              switch (_takenRow(name, repository) == null
                  ? heardWaitingWords(
                      widget.connections,
                      widget.host,
                      _progress?.of(name),
                      organizationForgeName(widget.organization.view),
                    )
                  : null) {
                final waits? => 'Of $name, put here alone; the machine $waits',
                null => 'Of $name, carried here alone',
              },
              if (_takenRow(name, repository)?.central case final central?) central.words,
            ].join(' · '),
          ),
          trailing: !isAdmin
              ? null
              : TextButton(
                  key: ValueKey('organization.takeOffRepository/$name/$repository'),
                  onPressed: () => unawaited(
                    showDialog<void>(
                      context: context,
                      builder: (_) => takeProjectOffTheMachine(
                        widget.organization,
                        project: name,
                        machine: host.name,
                        repository: repository,
                      ),
                    ),
                  ),
                  child: const Text('Take it off this machine…'),
                ),
        ),
  ];

  HostRepositoryProgress? _takenRow(String name, String repository) => _progress
      ?.of(name)
      ?.repositories
      .where((row) => row.repository == repository && row.state == 'taken')
      .firstOrNull;

  /// Each taken repository's central state, and the ones not taken by reason; a repository carried here alone says its
  /// central state on its own row.
  List<Widget> _repositoryProgress(OrganizationHost host, String name) {
    final carriedAlone = host.repositories[name] ?? const <String>[];
    final byState = <String, List<HostRepositoryProgress>>{};
    final progress = _progress?.of(name);
    if (progress == null) return const [];
    for (final each in progress.repositories) {
      if (progress.state == 'carried' && each.state != 'taken') (byState[each.state] ??= []).add(each);
    }
    return [
      for (final row in progress.repositories)
        if (row.state == 'taken' && !carriedAlone.contains(row.repository))
          ListTile(
            key: ValueKey('organization.central/$name/${row.repository}'),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: Space.normal),
            title: Text(row.repository),
            subtitle: Text((row.central ?? const HostRepositoryCentral()).words),
          ),
      for (final MapEntry(key: state, value: rows) in byState.entries)
        ExpansionTile(
          key: ValueKey('organization.notTaken/$name/$state'),
          dense: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: Space.normal),
          childrenPadding: const EdgeInsets.fromLTRB(Space.normal, 0, Space.normal, Space.small),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(switch (state) {
            'no-central' =>
              '${_count(rows.length)} ${rows.length == 1 ? 'names' : 'name'} no central address, so the machine does not take ${rows.length == 1 ? 'it' : 'them'}',
            'waiting' => '${_count(rows.length)} still to be taken',
            _ => '${_count(rows.length)}: $state',
          }),
          children: [
            Text(rows.map((each) => each.repository).join(', ')),
            for (final why in {for (final each in rows) ?each.why})
              Text(why, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
    ];
  }

  /// What a fetch that was not refused came to, in the machine's own answer.
  String _fetchedWords(String name, HostProgress? fetched) {
    // Still saying it waits while it takes a token given: not applied yet, and no token wanted either.
    final taking = fetched?.projects.map(_taking).nonNulls.firstOrNull;
    return switch (fetched) {
      HostProgress(refused: final refused?) => '$name did not apply the organization: $refused',
      final fetched? when widget.connections?.wantsToken(name, fetched) ?? fetched.wantsToken =>
        '$name fetched the organization and waits for your token.',
      _ when taking != null =>
        '$name fetched the organization; it is still taking the token you gave ${_since(taking)}.',
      _ => '$name fetched and applied the organization.',
    };
  }

  String _count(int n) => n == 1 ? '1 repository' : '$n repositories';

  /// The host's own word on [name], which only a host admin reads: the organization's word is carried or not.
  String? _progressWords(OrganizationView view, OrganizationHost host, String name) {
    final progress = _progress?.of(name);
    if (progress == null) return null;
    if (progress.hasNoAddress) {
      return "the machine has no address for it: a token cannot help until the project's admin creates its Git repository or files its "
          'address anew, and it then needs your token once more';
    }
    // Where it says each repository, the ones on the machine are named first; the rest are its own lines below.
    if (progress.state == 'carried' && progress.repositories.isNotEmpty) {
      return progress.taken.isEmpty
          ? 'on the machine, none of its repositories taken yet'
          : 'on the machine: ${progress.taken.join(', ')}';
    }
    if (_taking(progress) case final handed?) {
      return ['token given ${_since(handed)}, being taken', ?handed.countWords].join(' · ');
    }
    return switch (progress.state) {
      'carried' => switch (progress.why) {
        final why? => 'on the machine: $why',
        null => 'on the machine',
      },
      // The host says this of a project going either way; one leaving is already said on its row.
      'pending' when !host.projects.contains(name) => progress.why,
      'pending' => switch (progress.why) {
        final why? => 'not on the machine yet: $why',
        null => 'being put on, which can take up to five minutes',
      },
      'waiting-for-token' => switch (progress.why) {
        final why? => 'waits for your ${organizationForgeName(view)} token: $why',
        null => 'waits for your ${organizationForgeName(view)} token',
      },
      'held' => 'held: ${progress.why ?? 'it has unpushed work'}',
      'refused' => switch (progress.why) {
        final why? => 'refused by the machine: $why',
        null => 'refused by the machine',
      },
      final word => word,
    };
  }

  String _projectWords(OrganizationView view, String name) {
    final project = view.projects.where((project) => project.name == name).firstOrNull;
    if (project == null) return 'not in the organization';
    return peopleOf(project);
  }

  Widget _admins(
    OrganizationView view,
    OrganizationHost host,
    bool isAdmin, {
    List<LeafPathStep> path = const [],
    List<Widget> beforeRows = const [],
  }) {
    final candidates = [
      for (final person in view.holdingRoles)
        if (!host.admins.contains(person.login)) person.login,
    ];
    return FilteredListSection(
      title: 'Machine Admins',
      leaf: true,
      path: path,
      beforeRows: beforeRows,
      subtitle: counted(host.admins.length, 'Machine Admin', 'Machine Admins'),
      storageId: 'host-admins ${host.name}',
      greyWords: [
        if (view.mayNameAdminsOf(host) && candidates.isEmpty)
          'Add a Machine Admin: everyone holding a role in the organization is one already.',
      ],
      actions: [
        if (view.mayNameAdminsOf(host))
          OutlinedButton.icon(
            key: const ValueKey('organization.addHostAdmin'),
            onPressed: candidates.isEmpty
                ? null
                : () => _show(
                    OrganizationPersonDialog(
                      widget.organization,
                      people: candidates,
                      title: 'Another Machine Admin of ${host.name}',
                      personLabel: 'Machine Admin',
                      words: 'They may put projects on it, take them off, and name its Machine Admins, as you may.',
                      confirm: 'Name them',
                      change: OrganizationChange.addHostAdmin,
                      input: (_, person) => {'host': host.name, 'login': person},
                    ),
                  ),
            icon: const Icon(Icons.add),
            label: const Text('Add a Machine Admin'),
          ),
        if (isAdmin && widget.keys != null)
          OutlinedButton(
            key: const ValueKey('organization.makeBackupKey'),
            onPressed: () => unawaited(_makeBackupKey(view)),
            child: const Text('Make a backup key…'),
          ),
      ],
      rows: [
        for (final admin in host.admins)
          (
            words: admin,
            child: ItemListRow(
              leading: const Icon(Icons.shield_outlined),
              title: admin == view.me ? '$admin (you)' : admin,
              subtitleMaxLines: null,
              state: _standing(view, admin),
              onOpen: null,
              subtitle: [
                _standing(view, admin),
                if (host.adminKeys.any((key) => key.login == admin && key.backup)) 'has a backup key',
              ].join(' · '),
              // The last host admin cannot be removed, so nothing offers it.
              menu: view.mayNameAdminsOf(host) && host.admins.length > 1
                  ? CommandMenu(
                      commands: [
                        organizationCommand(
                          id: 'removeHostAdmin/$admin',
                          label: 'Remove…',
                          danger: true,
                          run: () => _show(
                            OrganizationConfirmDialog(
                              widget.organization,
                              title: 'Remove $admin as a Machine Admin of ${host.name}?',
                              words: 'They no longer manage this machine.',
                              confirm: 'Remove',
                              change: OrganizationChange.removeHostAdmin,
                              input: {'host': host.name, 'login': admin},
                            ),
                          ),
                        ),
                      ],
                      tooltip: 'What can be done with $admin',
                    )
                  : null,
            ),
          ),
      ],
    ).withOrganizationChanges(widget.organization, names: host.admins);
  }

  String _standing(OrganizationView view, String login) {
    final person = view.persons.where((person) => person.login == login).firstOrNull;
    return switch (person?.standing) {
      null => 'no card',
      CardStanding.trusted => 'trusted',
      CardStanding.notYet => 'not yet vouched for',
      CardStanding.refused => 'refused',
      CardStanding.revoked => 'revoked',
    };
  }

  /// The person's projects on the machine by how they stand there: ready to work on, waiting for a token or an address,
  /// and being taken with a token just given.
  ({List<String> mine, Set<String> waiting, Set<String> taking}) _readyProjects(
    OrganizationView view,
    OrganizationHost host,
  ) {
    // A project the machine waits for a token for, with nothing of it taken, is never ready to work on, whatever is
    // listed; one with some of it taken is, while it waits for the rest.
    final waiting = {
      for (final said in _progress?.projects ?? const <HostProjectProgress>[])
        if ((_asks(said) || said.hasNoAddress) && said.taken.isEmpty) said.project,
    };
    // One whose token was handed on is neither waiting nor ready until the machine took some of it.
    final taking = {
      for (final said in _progress?.projects ?? const <HostProjectProgress>[])
        if (_taking(said) != null && said.taken.isEmpty) said.project,
    };
    return (
      mine: [
        for (final project in view.projects)
          // A project carried in part may be on this machine and another, and the store names one host for it.
          if ((project.host == host.name || host.projects.contains(project.name)) &&
              !view.saysNoRepository(project) &&
              !waiting.contains(project.name) &&
              !taking.contains(project.name) &&
              (project.admins.contains(view.me) || project.members.contains(view.me)))
            project.name,
      ],
      waiting: waiting,
      taking: taking,
    );
  }

  /// As whom the person is connected, and what they can work on there.
  String _connectedWords(OrganizationView view, OrganizationHost host) {
    final (:mine, :waiting, :taking) = _readyProjects(view, host);
    return 'Connected as ${view.me}.'
        '${mine.isEmpty ? '' : ' Ready to work on: ${mine.join(', ')}.'}'
        '${waiting.isEmpty ? '' : ' Waiting before ${host.name} takes them: ${waiting.join(', ')}.'}'
        '${taking.isEmpty ? '' : ' Taking with the token you gave: ${taking.join(', ')}.'}';
  }

  /// Starts work from this page in what the person has here: the one project, or the one they choose among several.
  /// The way into `default` is taken only with no project here, or by its name.
  /// Which project a press of *Start work* starts in, chosen before the machine is asked: the one, or the one chosen
  /// among several. Answers whether to go on.
  Future<bool> _chooseWhereToStart(List<String> mine) async {
    if (mine.length > 1) {
      final chosen = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('In which project?'),
          children: [
            for (final each in [...mine, defaultProject])
              SimpleDialogOption(
                key: ValueKey('organization.startWorkIn/$each'),
                onPressed: () => Navigator.of(context).pop(each),
                child: Text(each == defaultProject ? 'Default' : each),
              ),
          ],
        ),
      );
      if (chosen == null) return false;
      _startIn = chosen == defaultProject ? null : chosen;
    } else {
      _startIn = mine.firstOrNull;
    }
    return true;
  }

  /// Has [host] read the organization now, then reads what it says of itself at once, where its Machine Admin may;
  /// answers the host's words of the read, or its refusal.
  Future<String?> _readNow(String host) async {
    final connections = widget.connections;
    if (connections == null) return null;
    String? words;
    final refused = await _act(() async => words = await connections.followNow(host), byAButton: true);
    // No longer offered, its reason is the answer: nothing else on the page says it.
    if (connections.whyNotFollowNow(host) case final why?) return why;
    if (refused != null) return refused;
    if (!mounted || !_isAdminHere || !connections.connected(host)) return words;
    final unread = await _read(() => connections.progress(host), byAButton: true);
    return unread == null ? words : '$words How it stands now could not be read: $unread';
  }

  /// Where the last choice said to start; null is Default.
  String? _startIn;

  /// Starts work, the page busy meanwhile, so nothing else is asked of the machine at once.
  Future<String?> _startWork(String host) async {
    setState(() => _working++);
    try {
      return await widget.onStartWork?.call(host, _startIn);
    } finally {
      if (mounted) setState(() => _working--);
    }
  }
}

/// Asks for a host's address, port and host key, which its host admin enters.
/// Enters a machine's address and SSH host key by hand, or changes them.
class HostAddressDialog extends StatefulWidget {
  /// Asks [organization] to file them for [host].
  const HostAddressDialog(this.organization, this.host, {super.key});

  /// The organization the change is asked of.
  final Organization organization;

  /// The machine.
  final OrganizationHost host;

  @override
  State<HostAddressDialog> createState() => _HostAddressDialogState();
}

class _HostAddressDialogState extends State<HostAddressDialog> {
  late final _address = TextEditingController(text: widget.host.address);
  late final void Function() _letGoOfTheAddress;
  late final _port = TextEditingController(text: '${widget.host.port ?? 22}');
  late final _key = TextEditingController(text: widget.host.hostKey);
  late final _web = TextEditingController(text: widget.host.webPort?.toString() ?? '');
  late final _git = TextEditingController(text: widget.host.gitPort?.toString() ?? '');
  late final _matrix = TextEditingController(text: widget.host.matrixPort?.toString() ?? '');

  @override
  void initState() {
    super.initState();
    _letGoOfTheAddress = hiddenValues.follow(() => [_address.text]);
  }

  @override
  void dispose() {
    _letGoOfTheAddress();
    _address.dispose();
    _port.dispose();
    _key.dispose();
    _web.dispose();
    _git.dispose();
    _matrix.dispose();
    super.dispose();
  }

  /// The card's services with the ports entered here, or null where no port was changed; an emptied one comes off.
  List<HostService>? get _services {
    var services = widget.host.services;
    for (final (field, opens, onTheCard) in [
      (_web, HostService.browser, widget.host.webPort),
      (_git, HostService.git, widget.host.gitPort),
      (_matrix, HostService.messaging, widget.host.matrixPort),
    ]) {
      final port = int.tryParse(field.text.trim());
      if (port != onTheCard) services = HostService.changed(services, opens, port);
    }
    return identical(services, widget.host.services) ? null : services;
  }

  String? _invalid() {
    // A refusal may name it, also once the field says another.
    hiddenValues.keep([_address.text]);
    if (!isUsableHostAddress(_address.text.trim())) {
      return 'Give a machine name or IP address that other computers reach this server at.';
    }
    for (final port in [_port, _web, _git, _matrix]) {
      // Only the ssh port must be there: a host may run no forge and no homeserver.
      if (port != _port && port.text.trim().isEmpty) continue;
      final number = int.tryParse(port.text.trim());
      if (number == null || number < 1 || number > 65535) return 'A port is a number from 1 to 65535.';
    }
    // The card may list one of the two alone, and that never holds up a change of the address or the key.
    final forgeChanged =
        int.tryParse(_web.text.trim()) != widget.host.webPort || int.tryParse(_git.text.trim()) != widget.host.gitPort;
    if (forgeChanged && _web.text.trim().isEmpty != _git.text.trim().isEmpty) {
      return 'A forge has both a web port and a git port; leave both empty on a machine with no forge.';
    }
    if (_services case final services?) {
      final why = widget.host.whyServicesStay ?? HostService.whyNotListed(widget.host.name, services);
      if (why != null) return why;
    }
    try {
      checkedEd25519(_key.text.trim());
    } on FormatException {
      return 'The SSH key is one line starting with ssh-ed25519.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => OrganizationChangeDialog(
    organization: widget.organization,
    title: 'Address and SSH key of ${widget.host.name}',
    confirm: widget.host.hasNoReach ? 'Enter them' : 'Change them',
    body: (context, changed) => FieldColumn(
      mainAxisSize: MainAxisSize.min,
      children: [
        HidesFields(
          child: TextField(
            key: const Key('organization-host-address'),
            controller: _address,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Machine name or IP address'),
            onChanged: (_) => changed(),
          ),
        ),
        TextField(
          key: const Key('organization-host-port'),
          controller: _port,
          decoration: const InputDecoration(labelText: 'SSH port'),
          onChanged: (_) => changed(),
        ),
        HidesFields(
          child: TextField(
            key: const Key('organization-host-key'),
            controller: _key,
            decoration: const InputDecoration(
              labelText: 'SSH key',
              helperText: "The server's /etc/ssh/ssh_host_ed25519_key.pub, one line.",
            ),
            onChanged: (_) => changed(),
          ),
        ),
        for (final (key, label, controller) in [
          (const Key('organization-host-web-port'), 'Forge web port, empty with no forge', _web),
          (const Key('organization-host-git-port'), 'Forge git port, empty with no forge', _git),
          (const Key('organization-host-matrix-port'), 'Matrix port, empty with no homeserver', _matrix),
        ])
          TextField(
            key: key,
            controller: controller,
            decoration: InputDecoration(labelText: label),
            onChanged: (_) => changed(),
          ),
        const Text('Everyone connected to this machine is asked to trust the new key before reaching it again.'),
      ],
    ),
    invalid: _invalid,
    ask: () => [_address, _port, _key].any((field) => field.text.trim().isEmpty)
        ? null
        : (
            change: OrganizationChange.changeHost,
            input: {
              'host': widget.host.name,
              'address': _address.text.trim(),
              'port': _port.text.trim(),
              'hostKey': _key.text.trim(),
              if (_services case final services?) 'services': HostService.written(services),
            },
          ),
  );
}

/// What a machine an organization's card names says of itself, read for a page that shows part of it: asked only of
/// its connected Machine Admin, again as the connection comes up, and said as not read, with why, otherwise.
class HostProgressReading extends StatefulWidget {
  /// Reads [host] through [connections] for [builder].
  const HostProgressReading({
    required this.organization,
    required this.connections,
    required this.host,
    required this.builder,
    super.key,
  });

  /// The organization, which says who the machine's Machine Admins are.
  final Organization organization;

  /// This person's connections, absent where this computer has none.
  final HostConnections? connections;

  /// The machine's name on its card.
  final String host;

  /// Builds from what the machine said, null where it was not read, and why it was not, where it was not.
  final Widget Function(BuildContext context, HostProgress? progress, String? why) builder;

  @override
  State<HostProgressReading> createState() => _HostProgressReadingState();
}

class _HostProgressReadingState extends State<HostProgressReading> {
  HostProgress? _progress;
  String? _refused;
  bool _asked = false;
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    widget.connections?.addListener(_heard);
    widget.organization.addListener(_ask);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ask();
    });
  }

  @override
  void dispose() {
    widget.connections?.removeListener(_heard);
    widget.organization.removeListener(_ask);
    super.dispose();
  }

  /// The connections changed, or the machine was heard again from anywhere, as after its token was given: shown here.
  void _heard() {
    _ask();
    if (mounted) setState(() {});
  }

  /// Why the machine is not asked, or null where it is.
  String? get _notAsked {
    final view = widget.organization.view;
    final host = view?.hosts.where((each) => each.name == widget.host).firstOrNull;
    if (view == null || host == null) return 'The organization has not been read, so ${widget.host} was not asked.';
    if (!view.holdsRoles || !host.admins.contains(view.me)) {
      return 'Only a connected Machine Admin of ${widget.host} reads what it carries and how it stands with central.';
    }
    if (!(widget.connections?.connected(widget.host) ?? false)) {
      return 'Connect to ${widget.host} to read what it carries and how it stands with central.';
    }
    return null;
  }

  void _ask() {
    if (_notAsked != null) {
      _asked = false;
      if (mounted) setState(() {});
      return;
    }
    if (_asked) return;
    _asked = true;
    // What the machine said already, wherever it was asked, is taken rather than asked again as root.
    if (widget.connections?.heard(widget.host) != null) return;
    unawaited(_read());
  }

  Future<void> _read() async {
    final read = ++_reads;
    HostProgress? progress;
    String? refused;
    try {
      progress = await widget.connections!.ask(widget.host);
    } on OrganizationRefused catch (refusal) {
      refused = refusal.words;
    }
    if (!mounted || read != _reads) return;
    setState(() {
      _progress = progress;
      _refused = refused;
    });
  }

  @override
  Widget build(BuildContext context) {
    final why = _notAsked ?? (_refused == null ? null : '${widget.host} did not say how it stands: $_refused');
    // What the machine said last, wherever it was asked: after its token was given, it no longer waits here either.
    final progress = why == null ? (widget.connections?.heard(widget.host) ?? _progress) : null;
    return widget.builder(
      context,
      progress,
      why ?? (progress == null ? 'Waiting for ${widget.host} to say what it carries.' : null),
    );
  }
}
