import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_host/porelo_host.dart' show HostMembership, rootStillClosed;

import '../app/attention.dart' show identityNotKeptWords;
import '../app/host_runs.dart';
import '../app/host_give_up.dart';
import '../app/host_access.dart';
import '../app/host_session.dart';
import '../app/machines.dart';
import '../app/host_progress.dart';
import '../app/organization_source.dart' show OrganizationRefused;
import '../app/session.dart';
import '../app/settings.dart';
import 'command_to_copy.dart';
import 'following_output.dart';
import 'host_preparation_settings.dart' show hostFeaturesInWords;
import 'tokens.dart';
import 'dialog_scroll.dart';
import 'machine_tree.dart' show centralWords;
import '../wire/limit_factors.dart';

/// This computer's vault, as the place an identity is kept in.
const _inYourVault = 'your Porelo-Vault';

/// Opens the dialog that takes Porelo off a machine.
Future<void> openHostTakeDownDialog(
  BuildContext context, {
  required String project,
  required Machines machines,
  required Settings settings,
  StartHostCommand? start,
  HostRuns? hostRuns,
  HostAccess? hostAccess,
  HostUpRecord? fromTheCard,
  Future<HostProgress> Function(String host)? readHostProgress,
  OpenTerminal? openTerminal,
  bool? linux,
  Future<String?> Function(String host)? removeFromOrganization,
  Future<IdentityKeeping?> Function(String host)? keepIdentity,
  String identityPlace = _inYourVault,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => HostDialog(
    project: project,
    removeFromOrganization: removeFromOrganization,
    machines: machines,
    settings: settings,
    hostRuns: hostRuns,
    hostAccess: hostAccess,
    fromTheCard: fromTheCard,
    readHostProgress: readHostProgress,
    keepIdentity: keepIdentity,
    identityPlace: identityPlace,
    start: start,
    takeDownOnly: true,
  ),
);

/// Opens the retained public setup protocol; [onEnterKeyAgain] gives a run refused for its key to the setup wizard.
Future<void> openHostRunDialog(
  BuildContext context, {
  required HostPreparation run,
  required HostRuns hostRuns,
  required Machines machines,
  Settings? settings,
  OpenTerminal? openTerminal,
  void Function(HostPreparation run)? onEnterKeyAgain,
}) => showDialog<void>(
  context: context,
  builder: (_) => HostDialog(
    project: run.project,
    machines: machines,
    settings: settings,
    hostRuns: hostRuns,
    existingRun: run,
    onEnterKeyAgain: onEnterKeyAgain,
  ),
);

/// A preparation's protocol, opened from its row, or a machine's explicit take-down.
class HostDialog extends StatefulWidget {
  /// Uses the owner of setup and an injectable host process for take-down tests.
  const HostDialog({
    required this.project,
    required this.machines,
    this.settings,
    this.hostRuns,
    this.hostAccess,
    this.existingRun,
    this.start,
    this.takeDownOnly = false,
    this.removeFromOrganization,
    this.fromTheCard,
    this.readHostProgress,
    this.onEnterKeyAgain,
    this.keepIdentity,
    this.identityPlace = _inYourVault,
    super.key,
  }) : assert(takeDownOnly || existingRun != null, 'a protocol is of a run');

  /// Opens the setup wizard at the key for a run refused for its key; this dialog closes first. Null offers nothing.
  final void Function(HostPreparation run)? onEnterKeyAgain;

  /// The key the machine's setup is kept under.
  final String project;

  /// The watched machine list.
  final Machines machines;

  /// The store of kept setups.
  final Settings? settings;

  /// The setup owner, retained when this dialog closes.
  final HostRuns? hostRuns;

  /// Who may prepare a host, for a dialog with no setup owner.
  final HostAccess? hostAccess;

  /// The public protocol opened from its row.
  final HostPreparation? existingRun;

  /// The host process boundary.
  final StartHostCommand? start;

  /// Whether the dialog confirms a take-down.
  final bool takeDownOnly;

  /// Removes the machine from the organization's list once it is confirmed down; answers a refusal's words, or null.
  final Future<String?> Function(String host)? removeFromOrganization;

  /// What to take down with on a computer that kept nothing from setting it up.
  final HostUpRecord? fromTheCard;

  /// The function that reads the connected host's organization status afresh before a take-down.
  final Future<HostProgress> Function(String host)? readHostProgress;

  /// Keeps the server's identity in this computer's vault before a take-down; by default through [hostRuns]. Null, or an
  /// answer of null, where this window keeps no identities.
  final Future<IdentityKeeping?> Function(String host)? keepIdentity;

  /// Where [keepIdentity] keeps the identity, in a person's words.
  final String identityPlace;

  @override
  State<HostDialog> createState() => _HostDialogState();
}

class _HostDialogState extends State<HostDialog> {
  HostSession? _down;

  /// What earlier tries said stays on the machine: a later one, cut short, says it no more.
  Set<String> _notesBefore = const {};
  HostSession? _membershipSession;
  List<HostMembership>? _holders;
  bool _checkingMemberships = false;
  String? _membershipProblem;
  List<String>? _centralBlockers;
  bool _checkingCentral = false;
  bool get _centralReady => _centralBlockers?.isEmpty == true;
  final _scroll = ScrollController();
  bool _busy = false;
  bool _off = false;

  /// Whether a take-down here was confirmed: Porelo is off, whatever this window then managed to forget.
  bool _poreloIsOff = false;

  /// Whether the organization let go of the machine: a second try does not ask it again.
  bool _offTheOrganization = false;

  /// What the last try went with: forgetting the machine can be tried again once its setup is forgotten.
  HostUpRecord? _tried;

  /// Whether the dialog still asks to take Porelo off.
  bool get _asksToTakeDown => widget.takeDownOnly && !_off && !_poreloIsOff;
  String? _problem;
  final _problemShown = GlobalKey();
  String? _problemBroughtIntoView;
  Settings get _settings => widget.settings ?? widget.machines.settings;
  HostUpRecord? get _record => _settings.hostUp(widget.project) ?? widget.fromTheCard;

  String _setTo(HostUpRecord record) => hostFeaturesInWords(record.preparationSettings);

  @override
  void initState() {
    super.initState();
    if (widget.takeDownOnly) {
      unawaited(_readHolders());
      unawaited(_readCentral());
      // After the first frame: keeping it may open a terminal, and no dialog opens while this one is being built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_keepIdentity());
      });
      return;
    }
    // Root's bootstrap line names the card key, so it is shown only once the identity was read again.
    final access = widget.hostAccess ?? widget.hostRuns?.hostAccess;
    if (access != null) {
      _readingAccess = true;
      unawaited(_readAccess(access));
    }
  }

  bool _proven = false;
  bool _readingAccess = false;

  Future<void> _readAccess(HostAccess access) async {
    try {
      await access.readAgain();
      if (mounted) setState(() => _proven = true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _problem = 'Your identity and the Porelo organization could not be read. Close this dialog and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _readingAccess = false);
    }
  }

  /// The command to open root, where the last run stopped for want of it and this person may see it.
  String? _rootCommandAgain(HostAccess? access, HostPreparation? run) {
    if (access == null || _readingAccess || !_proven) return null;
    if (!(run?.problem ?? _problem ?? '').contains(rootStillClosed)) return null;
    try {
      return access.bootstrapCommand();
    } on HostAccessRefused {
      return null;
    }
  }

  Future<void> _readHolders() async {
    final record = _record;
    if (record == null || _checkingMemberships) return;
    final session = HostSession(executable: poreloHost(), arguments: record.takeDownArguments(), start: widget.start);
    setState(() {
      _holders = null;
      _membershipProblem = null;
      _checkingMemberships = true;
      _membershipSession?.dispose();
      _membershipSession = session;
    });
    try {
      final holders = await session.readMemberships();
      if (mounted) setState(() => _holders = holders);
    } catch (error) {
      final reason = switch (error) {
        StateError() => error.message,
        FormatException() => error.message,
        _ => error.toString(),
      };
      // Nothing is purged then, and the play's own check still refuses while anyone holds a membership: a server
      // whose setup stopped early has nobody to read and Porelo still goes off it as before.
      if (mounted) {
        setState(() {
          _holders = const [];
          _membershipProblem = 'The membership holders could not be read: $reason';
        });
      }
    } finally {
      if (mounted) setState(() => _checkingMemberships = false);
    }
  }

  /// The project states that say nothing of unpushed work; any other, a later host's word too, cannot say.
  static const _knownProjectStates = {'carried', 'pending', 'waiting-for-token', 'refused', 'held'};

  /// The repositories the daemon of the machine called [host] says stand otherwise than at central, as it last listed
  /// them: ahead, moved on, cannot say (but for a repository with no central forge), a later word, or commits ahead.
  /// A repository it says it does not carry, or of whose central it says nothing, adds nothing here.
  List<({String project, String repository, String words})> _daemonCentralBlockers(String host) => [
    for (final machine in widget.machines.all)
      if (machine.hostCard?.name == host)
        for (final project in widget.machines.watching(machine)?.projects ?? const <Never>[])
          for (final repository in project.project.repositoryStates)
            if (repository.carriedHere != false &&
                repository.central != null &&
                ((repository.ahead ?? 0) > 0 ||
                    HostRepositoryCentral(state: repository.central!, why: repository.centralWhy).blocksTakeDown))
              (
                project: project.name,
                repository: repository.name,
                words: centralWords(repository) ?? 'cannot say: the machine did not report its central state',
              ),
  ];

  Future<void> _readCentral() async {
    if (_checkingCentral) return;
    final host = _record?.hostName.isNotEmpty == true ? _record!.hostName : widget.project;
    // The last answer stands while the host is asked again: a stalling host must not hide the way to force it.
    setState(() => _checkingCentral = true);
    try {
      final read = widget.readHostProgress;
      if (read == null) throw const OrganizationRefused('The machine is not connected.');
      final progress = await read(host).timeout(serviceWait(const Duration(seconds: 30)));
      if (!mounted) return;
      setState(() {
        _centralBlockers = [
          if (!progress.hasRepositoryStatus) '$host: cannot say: the machine did not report a complete repository list',
          if (progress.waitsForToken) '$host: cannot say: the machine is waiting for its first token',
          for (final project in progress.projects)
            if (project.state == 'held')
              '${project.project}: holds commits not yet pushed${project.why == null ? '' : ' (${project.why})'}'
            else if (!_knownProjectStates.contains(project.state))
              '${project.project}: cannot say: the machine says "${project.state}"',
          for (final project in progress.projects)
            for (final row in project.repositories)
              if (row.state == 'taken' && (row.central ?? const HostRepositoryCentral()).blocksTakeDown)
                '${project.project}/${row.repository}: ${(row.central ?? const HostRepositoryCentral()).words}',
          // What the machine's own Porelo last said blocks too: one of the two may be older, and up to date from one
          // never lets the other's loss through.
          for (final (:project, :repository, :words) in _daemonCentralBlockers(host))
            if (!progress.projects.any(
              (each) =>
                  each.project == project &&
                  each.repositories.any(
                    (row) =>
                        row.repository == repository &&
                        row.state == 'taken' &&
                        (row.central ?? const HostRepositoryCentral()).blocksTakeDown,
                  ),
            ))
              '$project/$repository: $words',
        ];
      });
    } catch (error) {
      final why = switch (error) {
        OrganizationRefused() => error.words,
        TimeoutException() => 'The machine did not answer within 30 seconds.',
        _ => 'The machine could not be asked: $error',
      };
      if (mounted) setState(() => _centralBlockers = ['$host: cannot say: $why']);
    } finally {
      if (mounted) setState(() => _checkingCentral = false);
    }
  }

  String get _hostName => _record?.hostName.isNotEmpty == true ? _record!.hostName : widget.project;

  bool _keepingIdentity = false;
  IdentityKeeping? _identity;
  final _keepAgain = FocusNode(debugLabel: 'keep the identity again');

  /// Whether the ordinary take-down may go as far as the server's identity goes: kept, kept by no vault here, or given
  /// up by the person, who chose no file for it.
  bool get _identityReady =>
      !_keepingIdentity && (_identity == null || _identity!.state == IdentityKeepingState.kept || _choseNoFile);

  /// Whether the person was asked for the file to keep the server's identity in and chose none.
  bool get _choseNoFile => _identity?.state == IdentityKeepingState.noFile;

  bool get _keptInAVault => widget.identityPlace == _inYourVault;

  /// The way to keep the identity after all: nobody keeps it *again* that was never kept.
  String get _keepWords => _keptInAVault
      ? 'Keep it again'
      : (widget.hostRuns?.identityFile(_hostName) ?? '').isEmpty
      ? 'Keep it in KeePassXC…'
      : 'Keep it again…';

  /// Why the server's identity is not kept, where it is not.
  String? get _identityProblem => switch (_identity) {
    IdentityKeeping(state: IdentityKeepingState.conflict || IdentityKeepingState.refused, :final why) =>
      '${identityNotKeptWords(_hostName, place: widget.identityPlace)}: ${why ?? 'it could not be kept.'}',
    _ => null,
  };

  /// Keeps the server's identity in [HostDialog.identityPlace] before it goes: once it is gone, so are its keys.
  Future<void> _keepIdentity() async {
    final keep = widget.keepIdentity ?? widget.hostRuns?.keepIdentity;
    if (keep == null || _keepingIdentity) return;
    setState(() => _keepingIdentity = true);
    IdentityKeeping? kept;
    try {
      kept = await keep(_hostName);
    } catch (error) {
      // A fault too: left keeping, the dialog would never offer a way on again.
      kept = IdentityKeeping(_hostName, IdentityKeepingState.refused, why: '$error');
    }
    if (!mounted) return;
    setState(() {
      _identity = kept;
      _keepingIdentity = false;
    });
    if (!_choseNoFile) return;
    // Enter must not take Porelo off right after the words that say what is lost.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keepAgain.requestFocus();
    });
  }

  VoidCallback? get _keepAgainNow => _busy || _keepingIdentity ? null : () => unawaited(_keepIdentity());

  /// Takes Porelo off; drawn as a danger beside the way to keep the identity, where that is the safe one.
  Widget _takeOffButton(BuildContext context, {required List<HostMembership>? holders, required HostUpRecord? record}) {
    const key = Key('host-confirm-down');
    final onPressed =
        _busy ||
            !_centralReady ||
            _checkingCentral ||
            _checkingMemberships ||
            holders == null ||
            record == null ||
            !_identityReady ||
            widget.hostRuns?.of(widget.project)?.running == true
        ? null
        : () => _takeDown(holders: holders);
    final words = Text(
      holders != null && _purged(holders).isNotEmpty ? 'Delete these accounts and take Porelo off' : 'Take Porelo off',
    );
    if (!_choseNoFile) return FilledButton(key: key, onPressed: onPressed, child: words);
    final danger = Theme.of(context).colorScheme.error;
    return OutlinedButton(
      key: key,
      style: OutlinedButton.styleFrom(
        foregroundColor: danger,
        side: BorderSide(color: danger),
      ),
      onPressed: onPressed,
      child: words,
    );
  }

  /// Today on the machine's calendar, as its purge day is written.
  static String _today() => DateTime.now().toUtc().toIso8601String().substring(0, 10);

  /// The holders the machine purges: the take-down offers only those.
  static List<HostMembership> _purged(List<HostMembership> holders) => hostHoldersToPurge(holders, today: _today());

  /// What [holder] holds here, in words.
  static String _holds(HostMembership holder) => [
    if (holder.hostAdmin) 'Machine Admin',
    for (final project in holder.projects) '${project.project} (${project.role})',
    if (!holder.hostAdmin && holder.projects.isEmpty) holder.state,
  ].join(', ');

  Future<void> _takeDown({bool listsOnly = false, List<HostMembership>? holders}) async {
    final record = _record ?? _tried;
    if (_busy || _off || record == null || _keepingIdentity) return;
    if (!listsOnly) {
      if (_poreloIsOff || !_centralReady || !_identityReady) return;
      if (holders == null || !identical(holders, _holders) || _checkingMemberships) return;
    }
    if (widget.hostRuns?.of(widget.project)?.running == true) return;
    _tried = record;
    final remove = widget.removeFromOrganization;
    await const HostTakeDown().takeDown(
      project: widget.project,
      record: record,
      machines: widget.machines,
      settings: _settings,
      owner: widget.hostRuns,
      access: widget.hostAccess,
      start: widget.start,
      listsOnly: listsOnly,
      alreadyOff: _poreloIsOff,
      holders: holders ?? const [],
      removeFromOrganization: remove == null
          ? null
          : (host) async {
              if (_offTheOrganization) return null;
              final refused = await remove(host);
              if (refused == null) _offTheOrganization = true;
              return refused;
            },
      stillThere: () => mounted,
      showSession: (session) => setState(() {
        _busy = true;
        _problem = null;
        _notesBefore = {..._notesBefore, ...?_down?.notes};
        _down?.dispose();
        _down = session;
      }),
      onConfirmed: () {
        if (!listsOnly) _poreloIsOff = true;
      },
      answered: (answer) => setState(() {
        _busy = false;
        if (answer.takenOff) _off = true;
        _problem = answer.problem;
      }),
      readHolders: _readHolders,
      readCentral: _readCentral,
    );
  }

  @override
  void dispose() {
    _down?.dispose();
    _membershipSession?.stopReading();
    _membershipSession?.dispose();
    _scroll.dispose();
    _keepAgain.dispose();
    super.dispose();
  }

  /// A refusal can stand below the dialog's fold, where nothing else says the button was answered.
  void _bringProblemIntoView() {
    if (_problem == _problemBroughtIntoView) return;
    _problemBroughtIntoView = _problem;
    if (_problem == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_problemShown.currentContext case final shown? when mounted) {
        unawaited(Scrollable.ensureVisible(shown));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.existingRun;
    final record = _record ?? (run == null ? null : _settings.hostUp(run.project)) ?? run?.record;
    final access = widget.hostAccess ?? widget.hostRuns?.hostAccess;
    final holders = _holders;
    // A machine that cannot be reached or taken down safely must still have a way off the lists.
    final offersListsOnly =
        widget.takeDownOnly &&
        !_off &&
        (_centralBlockers?.isNotEmpty == true || _identityProblem != null || _problem != null);
    _bringProblemIntoView();
    return AlertDialog(
      // Anchored above, so a form or a list growing below moves nothing a person is reading or about to click.
      alignment: Alignment.topCenter,
      title: Text(widget.takeDownOnly ? 'Take Porelo off this machine…' : run!.name),
      content: SizedBox(
        width: Sizes.dialog,
        // A long list of holders or blockers scrolls, with a sign that more stands below, in a short window.
        child: DialogScroll(
          controller: _scroll,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_asksToTakeDown)
                if (access?.projectsOn(record?.hostName.isNotEmpty == true ? record!.hostName : widget.project)
                    case final projects? when projects.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.small),
                    child: Text(
                      'Still on this machine: ${projects.join(', ')}. Only what has reached the central forge is safe: work '
                      'only on the machine’s own forge goes with it.',
                      key: const Key('host-projects-left'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
              if (_asksToTakeDown)
                const Text(
                  'Delete the accounts named below and everything they hold here, and remove this machine from the '
                  'organization’s list? The machine itself stays yours. End any contract with its provider yourself.',
                ),
              // A host set up already: what it was set to, which this dialog changes no more.
              if (record?.preparedHost case final _?) Text(key: const Key('host-choices'), _setTo(record!)),
              // The run stopped on the very command it asked for: it is shown again, above the words that say so.
              if (_rootCommandAgain(access, run) case final command?) ...[
                const Text('Run it on the server, logged in with your provider’s first login, not on this computer:'),
                CommandToCopy(command: command, textKey: const Key('preparation-root-command')),
                if (_problem == null && run?.problem != null) Text(run!.problem!),
              ],
              if (_problem != null) Text(_problem!, key: _problemShown),
              // Reopened from its row: what stopped it stands above the protocol, with ssh's own line.
              if (_problem == null && run != null && (widget.hostRuns?.mayStartOver(run) ?? false))
                Text(run.problem!, key: const Key('preparation-key-refused')),
              // Any other stop, a start refused before its command ran among them, says itself above the protocol.
              if (_problem == null &&
                  run != null &&
                  run.problem != null &&
                  !run.running &&
                  _rootCommandAgain(access, run) == null &&
                  !(widget.hostRuns?.mayStartOver(run) ?? false))
                Text(run.problem!, key: const Key('preparation-problem')),
              if (_asksToTakeDown) ...[
                if (_keepingIdentity) Text('Keeping the identity of $_hostName in ${widget.identityPlace}…'),
                if (_choseNoFile && !_keepingIdentity)
                  Text(
                    '${identityNotKeptWords(_hostName, place: widget.identityPlace)}: no file was chosen. Once Porelo '
                    'is off, its keys are gone from the server. If you wrote down its recovery code, a new server can '
                    'still be set up as $_hostName with it; the keys for its repositories are then made anew, with your '
                    'forge token. Without it, a new server gets a new key and a new card.',
                    key: const Key('host-identity-no-file'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                if (_identityProblem ??
                        (_keepingIdentity
                            ? '${identityNotKeptWords(_hostName, place: widget.identityPlace)} yet.'
                            : null)
                    case final problem?)
                  Text(
                    '$problem Porelo is taken off only once the identity is kept: the server\'s keys go with Porelo, and '
                    'those the central forge knows stay there until they are removed by hand.',
                    key: const Key('host-identity-not-kept'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                if (_checkingCentral) const Text('Checking the repositories against central…'),
                if (_centralBlockers case final blockers? when blockers.isNotEmpty) ...[
                  const Text('Porelo cannot be taken off safely:'),
                  for (final blocker in blockers) Text(blocker),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: Space.small),
                    child: Text(
                      'Taking it off would lose work that has not reached the central forge, including work in the '
                      'repositories named above.',
                    ),
                  ),
                ],
                if (_checkingMemberships) const Text('Reading membership holders…'),
                if (_membershipProblem != null) Text(_membershipProblem!),
                if (holders != null && holders.isNotEmpty) ...[
                  for (final holder in holders)
                    Text(
                      '${holder.login}: ${_holds(holder)}'
                      '${switch (holder.whyNotPurged(_today())) {
                        final why? => '; not offered: the machine purges only an account locked, listed in no project '
                            'and past its purge day, and $why.',
                        null => '',
                      }}',
                    ),
                  if (_purged(holders).isNotEmpty)
                    Text(
                      '${_purged(holders).map((holder) => holder.login).join(', ')} and everything '
                      '${_purged(holders).length == 1 ? 'it holds' : 'they hold'} here are permanently deleted. '
                      'This cannot be undone.',
                    ),
                ],
              ],
              if (offersListsOnly && !_poreloIsOff)
                const Text(
                  'Remove it from the lists only takes this machine off your list and the organization’s. Porelo, '
                  'the accounts and all work stay on the machine.',
                  key: Key('host-lists-only-words'),
                ),
              if (!widget.takeDownOnly)
                if (record?.preparedHost != null) const PreparedHostPanel(),
              if (_off) Text(hostTakeDownWords(listsOnly: !_poreloIsOff, everywhere: _problem == null)),
              if (run != null)
                ListenableBuilder(
                  listenable: widget.hostRuns ?? run.session,
                  builder: (_, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (run.running)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.small),
                          child: Text(
                            'Preparing machine ${run.name}. This can take minutes. Preparation continues if you close '
                            'this dialog; its machine row opens the protocol again.',
                          ),
                        ),
                      FollowingOutput(text: run.session.protocolText, waitingForFirstLine: run.waitsForFirstLine),
                    ],
                  ),
                ),
              if (_down case final session?)
                ListenableBuilder(
                  listenable: session,
                  builder: (_, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final note in {..._notesBefore, ...session.notes})
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.small),
                          child: SelectableText('The machine says: $note'),
                        ),
                      FollowingOutput(text: session.protocolText),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy && widget.takeDownOnly ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (!widget.takeDownOnly && run != null && (widget.hostRuns?.mayStartOver(run) ?? false))
          FilledButton(
            key: const Key('preparation-another-key'),
            onPressed: widget.onEnterKeyAgain == null
                ? null
                : () {
                    // The wizard takes it from here; this run stays as it is until a new one starts.
                    Navigator.pop(context);
                    widget.onEnterKeyAgain!(run);
                  },
            child: const Text('Enter the key again'),
          )
        else if (!widget.takeDownOnly && run != null && !run.ready && !run.running)
          FilledButton(
            onPressed: () async {
              setState(() => _problem = null);
              await widget.hostRuns?.resume(run);
              if (mounted) setState(() => _problem = run.problem);
            },
            child: const Text('Prepare the machine again'),
          ),
        if (_asksToTakeDown) _takeOffButton(context, holders: holders, record: record),
        if (_asksToTakeDown && _choseNoFile)
          FilledButton(
            key: const Key('host-keep-identity-again'),
            focusNode: _keepAgain,
            onPressed: _keepAgainNow,
            child: Text(_keepWords),
          )
        else if (_asksToTakeDown && _identityProblem != null)
          TextButton(
            key: const Key('host-keep-identity-again'),
            focusNode: _keepAgain,
            onPressed: _keepAgainNow,
            child: Text(_keepWords),
          ),
        if (offersListsOnly)
          OutlinedButton(
            key: const Key('host-lists-only'),
            // Not while the identity is being kept or its setup runs: forgetting the machine would cut either off.
            onPressed: _busy || _keepingIdentity || widget.hostRuns?.of(widget.project)?.running == true
                ? null
                : () => _takeDown(listsOnly: true),
            child: const Text('Remove it from the lists only'),
          ),
      ],
    );
  }
}

/// Says that the checked completion reached the organization.
class PreparedHostPanel extends StatelessWidget {
  /// Shown once the host's card holds its real address, host key and ports.
  const PreparedHostPanel({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    "The machine is ready, and its address, SSH host key and ports stand on its card in the organization.",
  );
}
