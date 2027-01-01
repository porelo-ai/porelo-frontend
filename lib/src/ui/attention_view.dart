import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show BlockSlot;
import 'package:porelo_frontend/client.dart';

import '../app/agent_sign_in.dart';
import '../app/held_message_words.dart';
import '../app/held_reason.dart';
import '../app/protections.dart';
import '../app/shown_text.dart' show lineWhole;
import '../app/shown_address.dart' show withoutAddressSecrets;
import '../app/builds.dart';
import '../app/granting.dart';
import '../app/host_runs.dart';
import '../app/task_certifying.dart';
import '../app/vault_devices.dart' show clockTime;
import '../app/attention.dart';
import '../app/block_panels.dart';
import '../app/block_tasks.dart';
import '../app/commands.dart';
import '../app/settings.dart' show RanOutQuestion, Settings;
import '../app/fleet_model.dart';
import '../app/host_forge_token.dart';
import '../app/host_hold_words.dart';
import '../app/host_pull_requests.dart';
import '../app/machine_functions.dart';
import '../app/machines.dart';
import '../app/operations.dart';
import 'block_element.dart';
import 'block_task_elements.dart';
import 'command_menu.dart';
import 'command_to_copy.dart';
import 'task_view_acts.dart';
import 'expandable_list_row.dart';
import 'grant_view.dart';
import 'held_message_view.dart';
import 'host_held_notice.dart';
import 'how_long.dart';
import 'operations.dart';
import 'needs_machine.dart';
import 'organization_token_words.dart';
import 'filtered_list_section.dart';
import 'gate_view.dart' show WhoMadeIt;
import 'page_explanation.dart';
import 'protected_words.dart';
import 'protection_mark.dart';
import 'sign_in_panel.dart';
import 'task_reports_view.dart';
import 'tokens.dart';
import 'window_size.dart';
import '../wire/limit_factors.dart';

/// What needs a person, from every machine at once. The window opens here.
///
/// **A landing surface, not a second view.** The rail is for going somewhere to change something;
/// this is for finding out whether anything needs you, and answering it where it is.
class AttentionView extends StatefulWidget {
  /// Called once it is opened, so what is on it is asked for then, and not only when a machine says.
  final VoidCallback? onOpened;

  /// Constructor taking what to show and what the tiles can do.
  const AttentionView({
    this.onOpened,
    required this.attention,
    required this.onDecide,
    required this.actionsFor,
    required this.onReview,
    this.unlockFor,
    this.forgeTokens,
    this.openVaultFor,
    this.onSelect,
    this.onOpenOperation,
    this.onOpenHost,
    this.onGiveToken,
    this.onCreateRepository,
    this.onReadLog,
    this.onKeepIdentity,
    this.lead,
    super.key,
  });

  /// The row a building block leads to, by its id; taken back to null once it was followed.
  final ValueNotifier<String?>? lead;

  /// Opens what work that ended wrote, which is what puts its end away.
  final void Function(Tile tile)? onReadLog;

  /// Keeps a server's identity in KeePassXC again, or null where this window cannot.
  final void Function(String host)? onKeepIdentity;

  /// The same machine-specific unlock path used by work.unlock, or null when unavailable.
  final VoidCallback? Function(Machine machine)? unlockFor;

  /// Stores a missing forge token on its host, or null where this window stores none.
  final HostForgeTokens? forgeTokens;

  /// Opens the vault a machine's read of its pull requests found shut, and asks for them again; null where nothing
  /// here opens it.
  final VoidCallback? Function(Machine machine)? openVaultFor;

  /// Every tile, most urgent first.
  final Attention attention;

  /// Goes to a tile's work where it lives.
  final void Function(Tile tile)? onSelect;

  /// Answers a question, on the machine that asked it.
  final void Function(Tile tile, Prompt prompt, {required bool allow}) onDecide;

  /// What the work on a tile can be told to do, on the tile's own machine.
  final List<Command> Function(Tile tile) actionsFor;

  /// Opens the gate for the work's project.
  final void Function(Tile tile) onReview;

  /// Opens the retained host stop and its terminal before a daemon exists.
  final void Function(String project)? onOpenHost;

  /// Leads to where a machine's first token is given.
  final void Function(String host)? onGiveToken;

  /// Asks to create a project's Git repository.
  final void Function(String project)? onCreateRepository;

  /// Opens what a failed operation printed, which is what puts it away.
  final void Function(Operation operation)? onOpenOperation;

  @override
  State<AttentionView> createState() => _AttentionViewState();
}

class _AttentionViewState extends State<AttentionView> {
  final _filter = TextEditingController();
  final _filterFocus = FocusNode(debugLabel: 'needs-you filter');

  bool _matches(Widget row) {
    final words = switch (row) {
      ExpandableListRow() => '${row.title} ${row.subtitle ?? ''} ${row.state}',
      _BlockPanelEntry(:final row) => '${row.title} ${row.machine}',
      _ => '',
    };
    return words.toLowerCase().contains(_filter.text.trim().toLowerCase());
  }

  /// Whether [row], drawn as [drawn], answers the filter: a panel answers it itself, and one that cannot is found by
  /// its title.
  bool _shows(AttentionRow row, Widget drawn) {
    final query = _filter.text.trim();
    final blocks = widget.attention.blockPanels?.blocks;
    if (row.value case final BlockPanelRow panel when blocks != null && query.isNotEmpty) {
      return blocks.ask<bool?>(panel.block, 'matches', null, () => panel.panel.matches(query)) ?? _matches(drawn);
    }
    return _matches(drawn);
  }

  /// Where each panel is drawn, kept as long as it is open: its state stays with it as its place changes.
  final _panels = <String, GlobalKey>{};

  void _followLead() {
    final id = widget.lead?.value;
    if (id == null) return;
    widget.lead!.value = null;
    final found = widget.attention.openRows.any((row) => row.id == id);
    if (found && _filter.text.isNotEmpty) setState(_filter.clear);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final there = found ? _panels[id]?.currentContext : null;
      if (there == null || !there.mounted) {
        _filterFocus.requestFocus();
        return;
      }
      unawaited(Scrollable.ensureVisible(there));
      _focusIn(there);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Puts the keyboard focus on the first thing in [row] that takes it in reading order, on the row itself where
  /// nothing in it does, and on the filter where there is no row.
  void _focusIn(BuildContext row) {
    FocusNode? own;
    void find(Element element) {
      if (own != null) return;
      if (element is StatefulElement && element.state is _RowFocusState) {
        own = (element.state as _RowFocusState).node;
        return;
      }
      element.visitChildren(find);
    }

    (row as Element).visitChildren(find);
    final node = own;
    if (node == null) {
      _filterFocus.requestFocus();
      return;
    }
    final inside = [
      for (final each in node.traversalDescendants)
        if (each.canRequestFocus && each.context != null && each.rect.isFinite) each,
    ]..sort((a, b) => a.rect.top != b.rect.top ? a.rect.top.compareTo(b.rect.top) : a.rect.left.compareTo(b.rect.left));
    (inside.isEmpty ? node : inside.first).requestFocus();
  }

  @override
  void initState() {
    super.initState();
    widget.lead?.addListener(_followLead);
    _followLead();
    widget.onOpened?.call();
  }

  @override
  void didUpdateWidget(AttentionView old) {
    super.didUpdateWidget(old);
    if (old.lead == widget.lead) return;
    old.lead?.removeListener(_followLead);
    widget.lead?.addListener(_followLead);
  }

  // A countdown that does not move overstates the time left, so it ticks while one is on screen.
  Timer? _ticker;

  void _keepTicking(bool wanted) {
    if (wanted && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() {});
      });
    } else if (!wanted && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    widget.lead?.removeListener(_followLead);
    _filter.dispose();
    _filterFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.attention, ?widget.forgeTokens]),
    builder: (context, _) {
      final rows = widget.attention.openRows;
      final ids = {for (final row in rows) row.id};
      _panels.removeWhere((id, _) => !ids.contains(id));
      final resolved = widget.attention.recentlyResolved;
      final drawn = {for (final row in rows) row: _row(context, row)};
      final drawnResolved = {for (final each in resolved) each: _row(context, each.row, resolved: true)};
      final shown = rows.where((row) => _shows(row, drawn[row]!)).toList();
      final shownResolved = resolved.where((each) => _matches(drawnResolved[each]!)).toList();
      final scope = PageExplanationScope.of(context);
      final count = widget.attention.needingCount;
      final countKnown = count != null;
      _keepTicking(
        widget.attention.causes.any((cause) => cause.questions.any((question) => question.expiresAt != null)),
      );
      return SingleChildScrollView(
        padding: const EdgeInsets.all(Space.normal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHead(
              title: 'Needs you',
              id: scope?.id,
              settings: scope?.settings,
              subtitle: !countKnown
                  ? widget.attention.machinesRead
                        ? 'Not read: ${widget.attention.blocksUnread.join(', ')}'
                        : 'Not read: waiting for a machine'
                  : count == 0
                  ? 'Nothing waits on you'
                  : [
                      '$count need you',
                      if (!widget.attention.machinesRead) 'some machines not read',
                      for (final block in widget.attention.blocksUnread) '$block not read whole',
                    ].join(' · '),
              subtitleKey: const Key('needs-you-subtitle'),
              controls: FilterWidth(
                hint: 'Filter what needs you',
                child: Focus(
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.escape &&
                        _filter.text.isNotEmpty) {
                      setState(_filter.clear);
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    key: const Key('needs-you-filter'),
                    controller: _filter,
                    focusNode: _filterFocus,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Filter what needs you',
                      prefixIcon: const Icon(Icons.search, size: Sizes.rowIcon),
                      suffixIcon: IconButton(
                        tooltip: 'Clear the filter',
                        onPressed: () => setState(_filter.clear),
                        icon: const Icon(Icons.close, size: Sizes.rowIcon),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (scope != null && scope.parts.isNotEmpty)
              PageExplanation(id: scope.id, settings: scope.settings, parts: scope.parts),
            if (rows.isEmpty && countKnown) const Text('Nothing waits on you', key: Key('nothing-needs-you')),
            if (shown.isEmpty && shownResolved.isEmpty && _filter.text.trim().isNotEmpty) ...[
              const Text('Nothing matches the filter.'),
              TextButton(onPressed: () => setState(_filter.clear), child: const Text('Clear the filter')),
            ],
            Column(
              key: const Key('open-attention'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final group in NeedsGroup.values)
                  if (shown.where((row) => NeedsGroup.of(row) == group).toList() case final inIt when inIt.isNotEmpty)
                    _GroupCard(group: group, count: inIt.length, children: [for (final row in inIt) drawn[row]!]),
              ],
            ),
            if (shownResolved.isNotEmpty)
              Column(
                key: const Key('recently-resolved'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(padding: EdgeInsets.all(Space.normal), child: Text('Recently resolved')),
                  _RowsCard(
                    children: [
                      for (final each in shownResolved)
                        _ResolvedRow(child: Builder(builder: (context) => _row(context, each.row, resolved: true))),
                    ],
                  ),
                ],
              ),
          ],
        ),
      );
    },
  );
}

extension on _AttentionViewState {
  Widget _row(BuildContext context, AttentionRow row, {bool resolved = false}) {
    if (row.value case final BlockPanelRow panel) {
      return _BlockPanelEntry(
        key: resolved ? ValueKey('attention-row ${row.id}') : _panels.putIfAbsent(row.id, GlobalKey.new),
        row: panel,
        panels: widget.attention.blockPanels,
        resolved: resolved,
      );
    }
    final attention = widget.attention;
    final reason = resolved ? 'this row is resolved' : null;
    void details() {
      var shown = row;
      var over = resolved;
      Widget? last;
      // Only what is listed decides: a machine leaves the open rows at each new try, too, without being reached. The
      // dialog then stays as it is.
      Widget now(BuildContext context) {
        if (!mounted) return last ?? const SizedBox.shrink();
        final ended = attention.recentlyResolved.where((each) => each.row.id == row.id).firstOrNull;
        if (ended != null) {
          shown = ended.row;
          over = true;
        } else if (attention.openRows.any((each) => each.id == row.id)) {
          shown = row;
          over = false;
        } else if (last case final unchanged?) {
          return unchanged;
        }
        return last = _details(context, shown, resolved: over);
      }

      unawaited(
        showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(row.machine),
            content: SizedBox(
              width: Sizes.dialogMedium,
              child: SingleChildScrollView(
                child: ListenableBuilder(listenable: attention, builder: (context, _) => now(context)),
              ),
            ),
            actions: [
              TextButton(
                onPressed: closeListDetailsCommand(() => Navigator.pop(context)).run,
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      );
    }

    var title = row.machine;
    String? subtitle;
    Widget? sign;
    var state = resolved ? 'Resolved' : 'Needs you';
    var resolvedState = 'Resolved';
    var icon = Icons.info_outline;
    VoidCallback open = details;
    Command? primary;
    Key? primaryKey;
    var steps = const <Widget>[];
    Widget? held;
    switch (row.kind) {
      case AttentionKind.block:
        break;
      case AttentionKind.host:
        final stop = row.value as HostStop;
        final runs = attention.hostRuns;
        final run = runs?.of(stop.project);
        title = '${stop.project} server';
        state = stop.interrupted ? 'Interrupted' : 'Needs you';
        icon = Icons.dns_outlined;
        primary = stop.interrupted
            ? continueHostPreparationCommand(
                project: stop.project,
                resolved: resolved,
                goOn: () {
                  if (runs != null && run != null) unawaited(runs.resume(run));
                },
              ).unless(run == null || runs == null ? 'machine setup is unavailable here' : null)
            : hostPreparationCommand(
                project: stop.project,
                resolved: resolved,
                open: () => widget.onOpenHost?.call(stop.project),
              ).unless(widget.onOpenHost == null ? 'machine setup is unavailable here' : null);
        open = !primary.visible || resolved || widget.onOpenHost == null
            ? details
            : () => widget.onOpenHost!(stop.project);
      case AttentionKind.silent:
        final each = row.value as ({Machine machine, String words});
        state = attention.notConnectedYet(each.machine) ? 'Not connected yet' : 'Not answering';
        icon = Icons.cloud_off_outlined;
        primary = retrySilentMachine(each.machine, attention.fleetOf(each.machine)).unless(reason);
      case AttentionKind.hostRestarted:
        final each = row.value as ({Machine machine, FleetModel fleet});
        title = heldTitle(each.fleet.startsHeld ?? const []);
        state = 'Waits for you';
        icon = Icons.restart_alt;
        if (!resolved) held = HostHeldNotice(fleet: each.fleet, host: each.machine.name);
      case AttentionKind.afterRestart:
        final tile = row.value as Tile;
        title = tile.task?.shown ?? row.machine;
        subtitle = tile.task == null ? null : afterRestartWords(tile.task!);
        state = 'Waits for you';
        icon = Icons.restart_alt;
        final session = widget.actionsFor(tile).where((command) => command.id == 'work.session').firstOrNull;
        if (!resolved && tile.task?.afterRestart == AfterRestart.person && session != null && session.available) {
          steps = [
            OutlinedButton(
              key: const Key('after-restart-open-terminal'),
              onPressed: session.run,
              child: const Text('Open terminal'),
            ),
          ];
        }
      case AttentionKind.repository:
        final project = row.value as String;
        title = '$project has no Git repository yet';
        state = 'Waits for you';
        icon = Icons.create_new_folder_outlined;
        primary = createRepositoryCommand(
          run: () => widget.onCreateRepository?.call(project),
          unavailable: reason ?? (widget.onCreateRepository == null ? 'it cannot be created from here' : null),
        );
      case AttentionKind.token:
        final host = row.value as String;
        title = '$host waits for your token';
        state = 'Waits for your token';
        icon = Icons.key_outlined;
        primary = giveMachineTokenCommand(
          run: () => widget.onGiveToken?.call(host),
          unavailable: reason ?? (widget.onGiveToken == null ? 'its page is not available here' : null),
        );
      case AttentionKind.forward:
        final each = row.value as ({String machine, String words});
        final machine = attention.machineNamed(each.machine);
        title = 'The homeserver of ${each.machine}';
        state = 'Homeserver unreachable';
        icon = Icons.link_off;
        primary = retryAttentionForwardCommand(
          run: () {
            if (machine != null) unawaited(attention.homeservers?.retry(machine));
          },
          unavailable: reason ?? (machine == null ? 'the machine is no longer watched' : null),
        );
      case AttentionKind.forwardMoved:
        final each = row.value as ({String machine, String words});
        title = 'The homeserver of ${each.machine}';
        state = 'Local address changed';
        icon = Icons.link;
        primary = machineNoticeSeenCommand(run: () => attention.forwardMovedSeen(each.machine), unavailable: reason);
        primaryKey = ValueKey('homeserver-moved-seen ${each.machine}');
      case AttentionKind.waiting:
        final each = row.value as WaitingMessages;
        title = _chatPaused;
        state = 'Vault locked';
        icon = Icons.mail_outline;
        primary = unlockWaitingMessages(
          each.machine,
          attention.fleetOf(each.machine),
          widget.unlockFor?.call(each.machine),
        ).unless(reason);
      case AttentionKind.unlisted:
        final each = row.value as ({Machine machine, String problem});
        title = 'Held messages';
        state = 'Cannot list';
        icon = Icons.mail_outline;
        primary = askForHeldMessages(each.machine, attention.fleetOf(each.machine)).unless(reason);
      case AttentionKind.message:
        final each = row.value as ({Machine machine, HeldMessage message});
        title = attention.messageHeadline(each.machine, each.message);
        subtitle = attention.messageReason(each.message);
        state = lineWhole(
          withoutAddressSecrets(
            heldMessageChoice(
              standing: each.message.standing,
              cause: heldReasonForMessage(each.message).cause,
              direction: each.message.direction,
            ).state,
          ),
        );
        primaryKey = ValueKey<String>('read-message ${each.message.task}/${each.message.handle}');
        icon = Icons.mail_outline;
        // A machine reconnecting has no fleet to read the message from: the row opens its details until it answers.
        final fleet = attention.fleetOf(each.machine);
        if (fleet != null) {
          open = () => unawaited(
            showDialog<void>(
              context: context,
              builder: (_) => HeldMessageDialog(
                fleet: fleet,
                message: each.message,
                agents: attention.agentsFor?.call(each.machine) ?? const [],
                readOnly: resolved,
                initialRead: row.read,
                onRead: resolved ? null : (read) => attention.messageRead(each.machine, each.message, read),
              ),
            ),
          );
        }
        primary = readAttentionMessageCommand(
          message: each.message,
          run: open,
          unavailable: reason ?? (fleet == null ? notWatchedYet : null),
        );
      case AttentionKind.authorization:
        final each = row.value as ({Machine machine, AuthorizationNeeded needed});
        title = AuthorizationRow.headline(each.needed, attention.fleetOf(each.machine));
        state = 'Grant needed';
        icon = Icons.verified_user_outlined;
        final fleet = attention.fleetOf(each.machine);
        primary = grantAttentionCommand(
          run: () {
            if (fleet == null) return;
            unawaited(
              showGranting(
                context,
                Granting(fleet.backend, each.machine, each.needed.credential),
                neededBy: AuthorizationRow.taskOf(each.needed, fleet, each.machine.name)?.protection,
              ),
            );
          },
          unavailable: reason ?? (fleet == null ? notWatchedYet : null),
        );
      case AttentionKind.pullRequest:
        final each = row.value as PullRequestRow;
        title = each.action;
        subtitle = '${each.request.title} · ${each.project.name}';
        state = each.stale ? 'May be out of date' : 'Waits for your merge';
        resolvedState = switch (each.ended) {
          'merged' => 'Merged',
          'closed' => 'Closed',
          null || '' => 'No longer open on the forge',
          final other => 'Ended: $other',
        };
        icon = Icons.merge_type;
        sign = switch (OwnProtection.ofTrailers(each.request.trailers)) {
          // Of the task alone: what the machine lacks now says nothing of a pull request on its forge.
          final own? => ProtectionMark.sign(fleet: null, machine: row.machine, own: own),
          null => null,
        };
        primary = _openPullRequest(each, reason);
      case AttentionKind.pullRequestsRefused:
        final each = row.value as PullRequestsRefusedRow;
        title = switch (each.repository) {
          null => 'Pull requests of ${each.project} cannot be read',
          final repository => 'Pull requests of $repository in ${each.project} cannot be read',
        };
        state = switch (each.refusal) {
          MissingHostForgeToken() => 'Forge token missing',
          HostPullRequestsRefused(reason: 'forge-token') => 'Forge token refused',
          _ when each.answered => 'Refused',
          _ => 'Not answered',
        };
        subtitle = each.action;
        icon = each.repository == null ? Icons.key_off_outlined : Icons.folder_off_outlined;
        final on = each.machine;
        switch (each.refusal) {
          case final MissingHostForgeToken missing when widget.forgeTokens != null:
            final tokens = widget.forgeTokens!;
            final running = tokens.running(on.name);
            final failed = tokens.failed(on.name);
            if (running) {
              state = 'Storing the token';
              subtitle =
                  'Storing your forge token on ${on.name} now; the pull requests are asked for once it is stored.';
            } else if (failed != null) {
              subtitle = 'Storing your forge token on ${on.name} failed: $failed';
            }
            primary = storeForgeTokenCommand(
              machine: on.name,
              run: () => unawaited(tokens.store(on, missing)),
              unavailable:
                  reason ??
                  (running
                      ? 'it is being stored on ${on.name} now'
                      : missing.storeCommand.isEmpty
                      ? '${on.name} named no command for it that can be run from here'
                      : HostForgeTokens.commandFor(on, missing) == null
                      ? "this window does not reach ${on.name}'s own login"
                      : null),
            );
          case HostPullRequestsRefused(reason: 'vault-unreadable'):
            final unlock = widget.openVaultFor?.call(on);
            primary = unlockForPullRequestsCommand(
              machine: on.name,
              run: () => unlock?.call(),
              unavailable: reason ?? (unlock == null ? 'this vault cannot be unlocked from here' : null),
            );
        }
      case AttentionKind.signIn:
        final signingIn = row.value as SigningIn;
        title = 'Sign in to ${signingIn.who} on ${signingIn.machine}';
        state = signingIn.waiting ? 'Signing in' : 'Not signed in';
        resolvedState = 'Signed in';
        subtitle = 'A start was refused for it. Sign in on ${signingIn.machine}, then start again.';
        icon = Icons.login;
        primary = signInFromNeedsYouCommand(
          machine: signingIn.machine,
          run: () => unawaited(signingIn.signIn()),
          unavailable: reason ?? signingIn.whySignInCannot,
        );
        primaryKey = const Key('needs-you-sign-in');
      case AttentionKind.operation:
        final operation = row.value as Operation;
        title = operation.title;
        state = 'Failed';
        icon = Icons.error_outline;
        open = widget.onOpenOperation == null || resolved ? details : () => widget.onOpenOperation!(operation);
        primary = openAttentionOperationCommand(
          run: open,
          unavailable: reason ?? (widget.onOpenOperation == null ? 'operation details are unavailable here' : null),
        );
        primaryKey = const Key('failed-operation-open');
      case AttentionKind.tile:
        // One cause of one piece of work: the row offers what that cause asks, and nothing of the rest.
        final tile = row.value as Tile;
        // By the task it is of: one started later in a container of that name is another.
        title =
            tile.task?.shown ??
            switch (tile.questions.firstOrNull?.task ?? tile.settled?.task) {
              final name? => tile.fleet.shownOf(name),
              null => 'Unknown work',
            };
        // A row kept only for how its question came out says that, not how its work stands.
        state = tile.settled != null && tile.questions.isEmpty
            ? TileWords._settledWords(tile.settled!)
            : TileWords._headline(tile);
        // What came out of a question stays readable on its row, also folded.
        if (tile.settled != null && tile.questions.isEmpty) resolvedState = TileWords._settledWords(tile.settled!);
        icon = Icons.work_outline;
        // Opening how work ended is seeing it: the row has done its work.
        // A question whose work the list does not name yet has nowhere in Work to go to.
        open = resolved || tile.task == null || widget.onSelect == null
            ? details
            : () {
                if (tile.demand == Demand.ended) attention.putAwayTheEnd(tile);
                widget.onSelect!(tile);
              };
        if (tile.demand == Demand.gate) {
          primary = reviewAttentionWorkCommand(
            run: () => widget.onReview(tile),
            unavailable:
                reason ?? (tile.fleet.reachability == Reachability.connected ? null : 'the machine is not answering'),
          );
          primaryKey = const Key('gate-review');
        }
        if (!resolved) steps = _stepsOf(tile);
      case AttentionKind.identity when row.value is OlderIdentity:
        final host = (row.value as OlderIdentity).host;
        final keep = widget.onKeepIdentity;
        title = '$host: its kept identity is older than the server';
        state = 'Needs you';
        subtitle = 'Repositories were added since. The entry in KeePassXC still brings the server back.';
        icon = Icons.vpn_key_outlined;
        if (!resolved) {
          final again = keepOlderIdentityCommand(
            host: host,
            run: () => keep?.call(host),
            unavailable: keep == null ? 'it cannot be kept from here' : null,
          );
          steps = [
            TextButton(
              key: ValueKey('identity-older $host'),
              onPressed: again.available ? again.run : null,
              child: Text(again.label),
            ),
          ];
        }
      case AttentionKind.identity:
        final keeping = row.value as IdentityKeeping;
        final runs = attention.hostRuns;
        final busy = runs?.keepingIdentities.contains(keeping.host) == true;
        final unavailable = reason ?? (runs == null ? 'it cannot be kept from here' : null);
        title = identityNotKeptWords(keeping.host);
        state = busy
            ? 'Being kept'
            : keeping.state == IdentityKeepingState.conflict
            ? 'Another is kept'
            : 'Not kept';
        icon = Icons.key_off_outlined;
        if (!resolved) {
          final again = keepHostIdentityAgainCommand(
            host: keeping.host,
            run: () => unawaited(runs?.keepIdentity(keeping.host)),
            unavailable: unavailable ?? (busy ? 'it is being kept now' : null),
          );
          final replace = replaceHostIdentityCommand(
            host: keeping.host,
            run: () => unawaited(_replaceIdentity(keeping.host)),
            unavailable: unavailable ?? (busy ? 'it is being kept now' : null),
          );
          steps = [
            OutlinedButton(
              key: ValueKey('identity-keep ${keeping.host}'),
              onPressed: again.available ? again.run : null,
              child: Text(again.label),
            ),
            if (keeping.state == IdentityKeepingState.conflict)
              TextButton(
                key: ValueKey('identity-replace ${keeping.host}'),
                onPressed: replace.available ? replace.run : null,
                child: Text(replace.label),
              ),
          ];
        }
      case AttentionKind.setAside:
        title = 'Saved machines not watched';
        state = 'Set aside';
        icon = Icons.inventory_2_outlined;
        primary = machineNoticeSeenCommand(run: attention.setAsideSeen, unavailable: reason);
        primaryKey = const Key('set-aside-seen');
      case AttentionKind.ranOut:
        final each = row.value as RanOutQuestion;
        title = '${attention.calledOn(each.machine, each.task)} asked to reach ${each.shown}';
        state = 'It ran out, and it stays blocked';
        icon = Icons.timer_off_outlined;
        primary = putAwayQuestionCommand(run: () => attention.ranOutSeen(each), unavailable: reason);
        primaryKey = const Key('ran-out-seen');
      case AttentionKind.missed:
        final each = row.value as ({Machine machine, int count});
        title = 'Dropped questions';
        state = '${each.count} unseen';
        icon = Icons.help_outline;
        final fleet = attention.fleetOf(each.machine);
        primary = missedQuestionsSeenCommand(
          run: () => fleet?.clearance.missedSeen(),
          unavailable: reason ?? (fleet == null ? notWatchedYet : null),
        );
    }
    final navigation = listOpenCommand(label: 'Open details', home: Home.attentionRow, open: open);
    final blockTask = switch (row.value) {
      Tile(:final machine, :final task?) when !resolved => BlockTasks.named(machine, task),
      _ => null,
    };
    final said = !resolved && row.kind == AttentionKind.tile ? TileWords.saidOnItsRow(row.value as Tile) : null;
    final endedForMemory = switch (row.value) {
      Tile(demand: Demand.ended, :final task?) => !resolved && task.endedForMemory,
      _ => false,
    };
    return ExpandableListRow(
      key: ValueKey('attention-row ${row.id}'),
      leading: row.kind == AttentionKind.tile
          ? _StateMark((row.value as Tile).demand, Theme.of(context).colorScheme)
          : Icon(icon),
      title:
          said?.title ??
          NeedsYouTitle.of(
            row.kind,
            title,
            row.kind == AttentionKind.message ? lineWhole(withoutAddressSecrets(row.machine)) : row.machine,
          ),
      titleTask: switch (row.value) {
        (:final Machine machine, :final HeldMessage message) => _senderOf(machine, message),
        (:final Machine machine, :final AuthorizationNeeded needed) => AuthorizationRow.taskOf(
          needed,
          attention.fleetOf(machine),
          machine.name,
        ),
        // A question that ran out keeps what its task lacked then: the task may be gone.
        final RanOutQuestion question => (
          protection: TaskProtection.recorded(
            question.protection,
            fleet: attention.fleetNamed(question.machine),
            machine: question.machine,
          ),
          named: attention.calledOn(question.machine, question.task),
        ),
        // A resolved row draws no sentences, so its task's name says it.
        final Tile tile when resolved => (
          protection: TaskProtection.recorded(
            RecordedProtection.ofListed(tile.task),
            fleet: tile.fleet,
            machine: tile.machine.name,
          ),
          named: title,
        ),
        _ => null,
      },
      wrapTitle: row.kind == AttentionKind.forwardMoved || row.kind == AttentionKind.message,
      subtitle: said?.under ?? subtitle,
      // Which limit was reached, and on which machine, stand at its end.
      subtitleMaxLines: endedForMemory ? null : 2,
      primaryFilled: row.kind == AttentionKind.tile,
      state: resolved ? resolvedState : state,
      sign: sign,
      onOpen: navigation.run,
      primary: resolved || steps.isNotEmpty ? null : primary ?? navigation,
      primaryKey: primaryKey,
      steps: steps,
      lines: [
        ...blockTaskElements(attention.blockTasks, blockTask, BlockSlot.rowLine),
        if (row.value case final Tile tile when !resolved)
          ProtectionMark(
            fleet: tile.fleet,
            machine: tile.machine.name,
            // One its machine does not list yet is not known, which never reads as protected.
            own: OwnProtection.ofListed(tile.task),
            padding: const EdgeInsets.fromLTRB(Space.normal, 0, Space.normal, Space.small),
          ),
        if (held != null)
          Padding(padding: const EdgeInsets.fromLTRB(Space.normal, 0, Space.normal, Space.small), child: held),
      ],
      trailing: blockTaskTrailing(attention.blockTasks, blockTask),
      details: _details(context, row, resolved: resolved, includePrimary: resolved),
    );
  }

  /// The task of [machine] that wrote [message], for the sign beside its name; null where none of its tasks did.
  ({TaskProtection protection, String named})? _senderOf(Machine machine, HeldMessage message) {
    // A resolved one stays while its machine is connected again, and keeps what it said of its sender.
    final fleet = widget.attention.fleetOf(machine);
    final sender = heldMessageSender(
      message,
      tasks: fleet?.tasks ?? const <Task>[],
      called: fleet?.shownOf(message.task),
    );
    final recorded = message.sender;
    if (sender == null || recorded == null) return null;
    return (protection: TaskProtection.recorded(recorded, fleet: fleet, machine: machine.name), named: sender);
  }

  /// What a row of work offers on itself, where it has more than one next step: a question its
  /// terminal and both answers, an end its log and putting it away. A push at the gate is a row of its own.
  List<Widget> _stepsOf(Tile tile) {
    final first = tile.questions.firstOrNull;
    final session = widget.actionsFor(tile).where((command) => command.id == 'work.session').firstOrNull;
    if (tile.demand == Demand.question) {
      final answers = tile.fleet.reachability == Reachability.connected;
      final answering = first != null && tile.fleet.clearance.answering(first);
      return <Widget>[
        if (session != null && session.available)
          OutlinedButton(
            key: const Key('tile-see-terminal'),
            onPressed: session.run,
            child: const Text('See its terminal'),
          ),
        if (first != null) ...<Widget>[
          OutlinedButton(
            key: const Key('tile-keep-blocked'),
            onPressed: answering || !answers
                ? null
                : questionDecisionCommand(allow: false, run: () => widget.onDecide(tile, first, allow: false)).run,
            child: const Text('Keep it blocked'),
          ),
          FilledButton(
            key: const Key('tile-let-through'),
            onPressed: answering || !answers
                ? null
                : questionDecisionCommand(allow: true, run: () => widget.onDecide(tile, first, allow: true)).run,
            child: const Text('Let it through'),
          ),
        ],
      ];
    }
    if (tile.demand != Demand.ended) return const <Widget>[];
    return <Widget>[
      if (widget.onReadLog != null)
        OutlinedButton(
          key: const Key('ended-read-log'),
          onPressed: () => widget.onReadLog!(tile),
          child: const Text('Read its log'),
        ),
      // Seen only where nothing is owed: files that never reached the gate still are.
      if ((tile.task?.agentEnded?.unpushed ?? 0) == 0)
        TextButton(
          key: const Key('ended-put-away'),
          onPressed: () => widget.attention.putAwayTheEnd(tile),
          child: const Text('Seen'),
        ),
    ];
  }

  /// Replaces the identity the vault keeps for [host] once the person confirmed it; Cancel holds the focus first.
  Future<void> _replaceIdentity(String host) async {
    final runs = widget.attention.hostRuns;
    if (runs == null) return;
    final error = Theme.of(context).colorScheme.error;
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Replace the identity of $host?'),
        content: SizedBox(
          width: Sizes.dialogSmall,
          child: Text(
            'Your Porelo-Vault keeps another identity for $host. Replacing it keeps the one $host holds now, and the '
            'stored one is gone from the vault for good: keys of it the central forge still knows can then only be '
            'removed there by hand.',
          ),
        ),
        actions: [
          TextButton(autofocus: true, onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          Semantics(
            label: 'Replace the stored identity of $host, for good',
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Replace it'),
            ),
          ),
        ],
      ),
    );
    if (replace == true) await runs.keepIdentity(host, replace: true);
  }

  Widget _details(BuildContext context, AttentionRow row, {bool resolved = false, bool includePrimary = true}) {
    final attention = widget.attention;
    final reason = resolved ? 'this row is resolved' : null;
    switch (row.kind) {
      case AttentionKind.block:
        return const SizedBox.shrink();
      case AttentionKind.host:
        final stop = row.value as HostStop;
        final runs = attention.hostRuns;
        final run = runs?.of(stop.project);
        final command = stop.interrupted
            ? continueHostPreparationCommand(
                project: stop.project,
                resolved: resolved,
                goOn: () {
                  if (runs != null && run != null) unawaited(runs.resume(run));
                },
              ).unless(run == null || runs == null ? 'machine setup is unavailable here' : null)
            : hostPreparationCommand(
                project: stop.project,
                resolved: resolved,
                open: () => widget.onOpenHost?.call(stop.project),
              ).unless(widget.onOpenHost == null ? 'machine setup is unavailable here' : null);
        return Card(
          key: ValueKey('host-needs ${stop.project}'),
          child: Padding(
            padding: const EdgeInsets.all(Space.normal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NeedsMachine(row.machine),
                Text(stop.text),
                for (final need in stop.needs) Text(need),
                if (run != null && run.identityWaits) ...[
                  const Text('The identity brought back for it waits on the server.'),
                  if (run.identityStays case final why?)
                    Text(
                      why,
                      key: ValueKey('identity-stays ${stop.project}'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  if (!resolved)
                    TextButton(
                      key: ValueKey('identity-remove ${stop.project}'),
                      onPressed: run.running ? null : () => unawaited(runs?.removeWaitingIdentity(run)),
                      child: const Text('Remove it from the server'),
                    ),
                ],
                if (includePrimary) _RowCommand(command),
              ],
            ),
          ),
        );
      case AttentionKind.silent:
        final each = row.value as ({Machine machine, String words});
        return _MachineNotice(
          machine: each.machine,
          // A row put away with Seen is resolved as well, while its machine may still be away.
          words: resolved && attention.fleetOf(each.machine)?.reachability == Reachability.connected
              ? '${each.machine.name} is reached again.'
              : each.words,
          retry: retrySilentMachine(each.machine, attention.fleetOf(each.machine)).unless(reason),
          onSeen: resolved ? null : () => attention.markSeen(each.machine),
        );
      case AttentionKind.hostRestarted:
        final each = row.value as ({Machine machine, FleetModel fleet});
        return ListTile(
          key: ValueKey<String>('host-restarted-details ${each.machine.name}'),
          title: Text(
            heldDetails(
              each.machine.name,
              each.fleet.startsHeld ?? const [],
              restartedAt: each.fleet.holds?.restartedAt,
            ),
          ),
        );
      case AttentionKind.afterRestart:
        final tile = row.value as Tile;
        return ListTile(
          key: ValueKey<String>('after-restart-details ${row.machine}/${tile.task?.name}'),
          title: Text(tile.task == null ? '' : afterRestartWords(tile.task!) ?? ''),
        );
      case AttentionKind.repository:
        final project = row.value as String;
        return ListTile(
          key: ValueKey<String>('repository-details $project'),
          title: Text('$project has no Git repository yet. You are its Project Admin, so it waits for you.'),
        );
      case AttentionKind.token:
        final host = row.value as String;
        final view = attention.tokenView;
        return ListTile(
          key: ValueKey<String>('token-details $host'),
          title: Text(view == null ? '$host waits for your token' : organizationTokenWords(view, host)),
        );
      case AttentionKind.forward:
        final each = row.value as ({String machine, String words});
        final machine = attention.machineNamed(each.machine);
        return Card(
          key: ValueKey('homeserver-unforwarded ${each.machine}'),
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: ListTile(
            leading: const Icon(Icons.link_off),
            title: Text('The homeserver of ${each.machine} is not reachable from here'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NeedsMachine(each.machine),
                Text('${each.words}\nA Matrix client on this computer cannot reach it until it is.'),
              ],
            ),
            trailing: TextButton(
              key: ValueKey('homeserver-retry ${each.machine}'),
              onPressed: resolved || machine == null
                  ? null
                  : retryAttentionForwardCommand(run: () => unawaited(attention.homeservers?.retry(machine))).run,
              child: const Text('Try again'),
            ),
          ),
        );
      case AttentionKind.forwardMoved:
        final each = row.value as ({String machine, String words});
        return Card(
          key: ValueKey('homeserver-moved ${each.machine}'),
          child: Padding(
            padding: const EdgeInsets.all(Space.normal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NeedsMachine(each.machine),
                Text(each.words),
                if (includePrimary)
                  TextButton(
                    key: ValueKey('homeserver-moved-seen ${each.machine}'),
                    onPressed: resolved ? null : () => attention.forwardMovedSeen(each.machine),
                    child: const Text('Seen'),
                  ),
              ],
            ),
          ),
        );
      case AttentionKind.waiting:
        final each = row.value as WaitingMessages;
        return Card(
          key: ValueKey('messages-wait ${each.machine.name}'),
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(Space.normal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(NeedsYouTitle.of(row.kind, _chatPaused, each.machine.name)),
                const Text(
                  'The vault is locked, so messages between you and the agents are not delivered. They go on once you '
                  'unlock it.',
                ),
                if (each.vault.isNotEmpty) Text(each.vault, style: Theme.of(context).textTheme.bodySmall),
                if (each.projects.isNotEmpty) const Text('Projects with a chat:'),
                for (final project in each.projects) Text(_heldProjectWords(project)),
                _RowCommand(
                  unlockWaitingMessages(
                    each.machine,
                    attention.fleetOf(each.machine),
                    widget.unlockFor?.call(each.machine),
                  ).unless(reason),
                ),
              ],
            ),
          ),
        );
      case AttentionKind.unlisted:
        final each = row.value as ({Machine machine, String problem});
        return Card(
          key: ValueKey('messages-unlisted ${each.machine.name}'),
          child: Padding(
            padding: const EdgeInsets.all(Space.normal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(each.problem),
                NeedsMachine(each.machine.name),
                if (includePrimary)
                  _RowCommand(askForHeldMessages(each.machine, attention.fleetOf(each.machine)).unless(reason)),
              ],
            ),
          ),
        );
      case AttentionKind.message:
        final each = row.value as ({Machine machine, HeldMessage message});
        final fleet = attention.fleetOf(each.machine);
        if (fleet == null) return _NotWatchedYet(each.machine);
        return HeldMessageRow(
          machine: each.machine,
          fleet: fleet,
          message: each.message,
          agents: attention.agentsFor?.call(each.machine) ?? const [],
          resolved: resolved,
          read: row.read,
          onRead: resolved ? null : (read) => attention.messageRead(each.machine, each.message, read),
        );
      case AttentionKind.authorization:
        final each = row.value as ({Machine machine, AuthorizationNeeded needed});
        final fleet = attention.fleetOf(each.machine);
        if (fleet == null) return _NotWatchedYet(each.machine);
        return AuthorizationRow(machine: each.machine, fleet: fleet, needed: each.needed, resolved: resolved);
      case AttentionKind.pullRequest:
        final each = row.value as PullRequestRow;
        final request = each.request;
        return Column(
          key: ValueKey<String>('pull-request ${row.id}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ListTile(
              title: SelectableText(request.title),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  NeedsMachine(row.machine),
                  Text(
                    '${each.project.name} · ${request.repository} · approved and merged on the forge of '
                    '${row.machine}, never from here',
                  ),
                  if (each.stale) const Text('What it says may be out of date: the machine is asked again.'),
                ],
              ),
            ),
            if (OwnProtection.ofTrailers(request.trailers) case final own?)
              ProtectionMark(
                key: const Key('pull-request-protection'),
                fleet: null,
                machine: row.machine,
                own: own,
                padding: const EdgeInsets.fromLTRB(Space.normal, 0, Space.normal, Space.small),
              ),
            // The head commit's makers as the machine reads them, judged as a push's at the gate is.
            WhoMadeIt(
              push: PendingPush(
                name: '',
                commit: request.head,
                subject: request.title,
                waiting: '',
                at: '',
                author: request.author,
                committer: request.committer,
                trailers: request.trailers,
              ),
              commits: null,
            ),
            if (includePrimary) _RowCommand(_openPullRequest(each, reason)),
          ],
        );
      case AttentionKind.pullRequestsRefused:
        final each = row.value as PullRequestsRefusedRow;
        return Card(
          key: ValueKey<String>('pull-requests-refused ${row.id}'),
          child: Padding(
            padding: const EdgeInsets.all(Space.normal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                NeedsMachine(row.machine),
                Text(each.words),
                if (each.storeCommand case final command?) ...<Widget>[
                  const SizedBox(height: Space.small),
                  CommandToCopy(command: command),
                ],
              ],
            ),
          ),
        );
      case AttentionKind.signIn:
        final signingIn = row.value as SigningIn;
        return Card(
          key: ValueKey<String>('sign-in-needed ${row.id}'),
          child: Padding(
            padding: const EdgeInsets.all(Space.normal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.small,
              children: <Widget>[
                NeedsMachine(row.machine),
                Text(
                  resolved
                      ? '${signingIn.machine} says ${signingIn.who} is signed in there.'
                      : '${signingIn.who} is not signed in on ${signingIn.machine}, so a start there was refused. '
                            'Sign it in there, then start again.',
                ),
                // A login whose reply comes back to the machine itself cannot be made from here over ssh.
                if (signingIn.refusal == 'LOOPBACK_OVER_SSH')
                  Text(
                    'This sign-in is made at ${signingIn.machine} itself.',
                    key: ValueKey<String>('sign-in-at-the-host ${row.id}'),
                  ),
                if (!resolved) SignInPanel(signingIn: signingIn, keyed: 'needs-you'),
              ],
            ),
          ),
        );
      case AttentionKind.operation:
        final operation = row.value as Operation;
        return _FailedOperation(
          operation: operation,
          onOpen: resolved || widget.onOpenOperation == null ? null : () => widget.onOpenOperation!(operation),
          onSeen: resolved ? null : () => attention.operationSeen(operation),
        );
      case AttentionKind.tile:
        return _CauseFacts(tile: row.value as Tile, id: row.id);
      case AttentionKind.setAside:
        return Text(row.value as String);
      case AttentionKind.identity when row.value is OlderIdentity:
        final older = row.value as OlderIdentity;
        return Text(
          'It is kept in ${older.file}. A server brought back from it lacks the read keys added since; they come with '
          'your forge token.',
          key: ValueKey('identity-details ${older.host}'),
        );
      case AttentionKind.identity:
        final keeping = row.value as IdentityKeeping;
        return Text(
          '${keeping.why ?? 'It could not be kept.'} Until it is kept, its keys live only on ${keeping.host}: '
          'with Porelo taken off, they are lost, and those the central forge knows stay there until removed by hand.',
          key: ValueKey('identity-details ${keeping.host}'),
        );
      case AttentionKind.ranOut:
        final each = row.value as RanOutQuestion;
        return Text('Nobody answered in time, so ${each.shown} stays blocked.');
      case AttentionKind.missed:
        final each = row.value as ({Machine machine, int count});
        return _MissedQuestions(
          machine: each.machine,
          count: each.count,
          onSeen: resolved ? null : attention.fleetOf(each.machine)?.clearance.missedSeen,
          unavailable: !resolved && attention.fleetOf(each.machine) == null ? notWatchedYet : null,
        );
    }
  }

  /// Opens [each] on its host's forge, through this computer's forward to it; said why not where its address is not
  /// known.
  Command _openPullRequest(PullRequestRow each, String? reason) {
    final address = each.address;
    final host = each.machine.hostCard?.name;
    final connections = widget.attention.hostConnections;
    return openPullRequestCommand(
      run: () {
        if (address == null || host == null) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        unawaited(
          openOnHostForge(address, host: host, connections: connections).then((refused) {
            if (refused != null) messenger?.showSnackBar(SnackBar(content: Text(refused)));
          }),
        );
      },
      unavailable: reason ?? whyPullRequestCannotOpen(each, connections),
    );
  }

  String _heldProjectWords(Project project) {
    final lastUsed = project.lastUsed;
    if (lastUsed == null) return project.name;
    if (lastUsed.isEmpty) return '${project.name} — never used here';
    final ago = howLongSince(DateTime.tryParse(lastUsed), now: widget.attention.now);
    return '${project.name} — ${ago == null ? 'last use unknown' : 'last used $ago ago'}';
  }
}

/// What a row of one cause says when opened: its machine, its sentence and what is known of its work, without the
/// work's own tile, menu or buttons, which stay in *Work*.
class _CauseFacts extends StatelessWidget {
  const _CauseFacts({required this.tile, required this.id});

  final Tile tile;

  /// The row's id.
  final String id;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final task = tile.task;
    final outcome = tile.questions.isEmpty ? tile.settled : null;
    return Padding(
      key: ValueKey<String>('cause-facts $id'),
      padding: const EdgeInsets.all(Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          NeedsMachine(tile.machine.name),
          Text(
            outcome == null ? TileWords._headline(tile) : TileWords._settledWords(outcome),
            key: const Key('cause-sentence'),
          ),
          // A question can come before the list names its work; said, so nobody looks for it in Work.
          if (task == null && outcome == null)
            Text(
              "Its work is not on this machine's list yet: the question came before the list named it.",
              key: const Key('cause-no-task'),
              style: text.bodySmall,
            ),
          if (task != null)
            if (BuildsSaid.onTheTile(task, writesCode: tile.writesCode) case final said?)
              _BuildLine(said, scheme, folded: false),
          if (task != null && task.phase.isNotEmpty)
            Text(task.phase, key: const Key('tile-phase'), style: text.bodySmall),
          ...TileSaid.of(context, tile, onTheRow: false),
        ],
      ),
    );
  }
}

/// A building block's panel, as tall as its content up to most of the window; once resolved, as the block draws it then, or its title alone.
class _BlockPanelEntry extends StatelessWidget {
  const _BlockPanelEntry({required this.row, required this.panels, required this.resolved, super.key});

  final BlockPanelRow row;
  final BlockPanels? panels;
  final bool resolved;

  @override
  Widget build(BuildContext context) {
    final title = Padding(
      padding: const EdgeInsets.all(Space.normal),
      child: Text(row.title.contains(row.machine) ? row.title : '${row.title} · ${row.machine}'),
    );
    final panels = this.panels;
    return _RowFocus(
      child: KeyedSubtree(
        key: resolved ? null : ValueKey('attention-row ${row.id}'),
        child: panels == null
            ? title
            : Semantics(
                container: true,
                explicitChildNodes: true,
                label: row.title,
                child: ConstrainedBox(
                  key: ValueKey('block-panel-box ${row.id}'),
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * Sizes.blockPanelHeightFraction,
                  ),
                  child: BlockElement(
                    blocks: panels.blocks,
                    block: row.block,
                    what: resolved ? 'a resolved panel' : 'a panel',
                    builder: (context) => resolved ? row.panel.resolved(context) ?? title : row.panel.build(context),
                  ),
                ),
              ),
      ),
    );
  }
}

class _RowCommand extends StatelessWidget {
  const _RowCommand(this.command);

  final Command command;

  @override
  Widget build(BuildContext context) => !command.visible
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton(onPressed: command.available ? command.run : null, child: Text(command.label)),
            if (command.unavailable case final reason?) Text(reason, style: Theme.of(context).textTheme.bodySmall),
          ],
        );
}

class _ResolvedRow extends StatelessWidget {
  const _ResolvedRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colour = theme.disabledColor;
    final scheme = theme.colorScheme;
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(bodyColor: colour, displayColor: colour),
        colorScheme: scheme.copyWith(onSurface: colour, onErrorContainer: colour, error: colour, primary: colour),
      ),
      child: child,
    );
  }
}

/// An operation somebody started that failed, waiting until they have opened it.
class _FailedOperation extends StatelessWidget {
  const _FailedOperation({required this.operation, required this.onOpen, required this.onSeen});

  final Operation operation;

  /// Opens what it printed.
  final VoidCallback? onOpen;

  /// Puts it away unopened: a failure only informs.
  final VoidCallback? onSeen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: Sizes.tile,
      child: Card(
        key: ValueKey<String>('failed-operation ${operation.id}'),
        color: scheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(Space.normal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  OperationMark(operation: operation),
                  const SizedBox(width: Space.small),
                  Expanded(child: Text(operation.title, style: text.bodyLarge)),
                ],
              ),
              NeedsMachine(operation.machine),
              Text(operation.summary, style: text.bodySmall),
              Wrap(
                spacing: Space.small,
                children: <Widget>[
                  TextButton(
                    onPressed: onOpen == null ? null : openAttentionOperationCommand(run: onOpen!).run,
                    child: const Text('Open what it printed'),
                  ),
                  TextButton(
                    key: const Key('failed-operation-seen'),
                    onPressed: onSeen == null ? null : operationSeenCommand(run: onSeen!).run,
                    child: const Text('Seen'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Questions about blocked connections a machine dropped before they were seen.
class _MissedQuestions extends StatelessWidget {
  const _MissedQuestions({required this.machine, required this.count, required this.onSeen, this.unavailable});

  final Machine machine;
  final int count;
  final VoidCallback? onSeen;

  /// Why *Seen* cannot be pressed now, as while the machine is being opened; null where nothing is said.
  final String? unavailable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey<String>('missed-questions ${machine.name}'),
      child: ListTile(
        leading: Icon(Icons.help_center_outlined, color: scheme.error),
        title: Text(
          'The machine dropped ${count == 1 ? 'a question' : '$count questions'} about a blocked '
          'connection before it was seen',
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NeedsMachine(machine.name),
            const Text(
              'A dropped question is not asked again: work may be waiting for an answer until it '
              'runs out. Look at its work under Work, or at the connections it is blocked on.',
            ),
            if (unavailable case final why?)
              Text('Seen is unavailable: $why.', key: ValueKey<String>('missed-questions-why ${machine.name}')),
          ],
        ),
        trailing: TextButton(
          key: ValueKey<String>('missed-questions-seen ${machine.name}'),
          onPressed: onSeen == null ? null : missedQuestionsSeenCommand(run: onSeen!).run,
          child: const Text('Seen'),
        ),
      ),
    );
  }
}

/// One group of *Needs you*, with its title above its card.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.count, required this.children});

  final NeedsGroup group;
  final int count;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: ValueKey<String>('needs-group ${group.name}'),
      padding: const EdgeInsets.only(bottom: Space.wide),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: Space.small),
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(group.title, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: Space.small),
                Text(
                  '$count',
                  key: ValueKey<String>('needs-group-count ${group.name}'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          _RowsCard(children: children),
        ],
      ),
    );
  }
}

class _RowsCard extends StatelessWidget {
  const _RowsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: listCardColour(theme.colorScheme),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: theme.colorScheme.outlineVariant, width: Space.hairline),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: Theme(
        data: theme.copyWith(
          cardTheme: theme.cardTheme.copyWith(
            color: Colors.transparent,
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: const RoundedRectangleBorder(),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (place, child) in children.indexed) ...[
              if (place > 0) const Divider(height: Space.hairline),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// A machine that is not answering, said about the machine: it is not work, so it is not a tile.
/// A row whose machine is listed and not watched yet, as while it reconnects: what the row holds is read once it
/// answers.
class _NotWatchedYet extends StatelessWidget {
  const _NotWatchedYet(this.machine);

  final Machine machine;

  @override
  Widget build(BuildContext context) => Card(
    key: ValueKey('row-not-watched-yet ${machine.name}'),
    child: Padding(
      padding: const EdgeInsets.all(Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${machine.name} is not answering yet: it is being opened. This row is read once it answers.'),
          NeedsMachine(machine.name),
        ],
      ),
    ),
  );
}

class _MachineNotice extends StatelessWidget {
  const _MachineNotice({required this.machine, required this.words, required this.retry, required this.onSeen});

  final Machine machine;
  final String words;
  final Command retry;
  final VoidCallback? onSeen;

  @override
  Widget build(BuildContext context) => Card(
    key: ValueKey('machine-notice ${machine.name}'),
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Padding(
      padding: const EdgeInsets.all(Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(words),
          NeedsMachine(machine.name),
          Wrap(
            spacing: Space.small,
            children: [
              _RowCommand(retry),
              TextButton(
                key: ValueKey('notice-seen ${machine.name}'),
                onPressed: onSeen == null ? null : machineNoticeSeenCommand(run: onSeen!).run,
                child: const Text('Seen'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Which rows below it are folded open: a page with many rows shows each by its work, where it runs
/// and its state, and the rest only when it is opened (walk 9).
class TileFolding extends InheritedWidget {
  /// Constructor taking which tiles are open and how one is opened or closed.
  const TileFolding({required this.open, required this.toggle, required super.child, super.key});

  /// The tiles opened, by machine and work.
  final Set<String> open;

  /// Opens or closes one.
  final void Function(String tile) toggle;

  /// The folding above [context], or null where tiles do not fold.
  static TileFolding? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TileFolding>();

  @override
  bool updateShouldNotify(TileFolding oldWidget) => open != oldWidget.open;
}

/// What is known of a piece of work beyond its state, in lines.
abstract final class TileSaid {
  /// The lines about [tile]; [onTheRow] leaves out what a row of *Work* says on itself.
  static List<Widget> of(BuildContext context, Tile tile, {required bool onTheRow}) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final task = tile.task;
    final first = tile.questions.isEmpty ? null : tile.questions.first;
    final aboutTheDeadline = first == null ? null : TileWords._deadlineLine(first);
    final ending = task == null ? null : certificateEnding(task);
    final where = onTheRow ? TileWords._whereOnARow(tile) : TileWords._where(tile);
    return <Widget>[
      // What an unattended run came to, under what it wrote, and where to go from here: on a row of Work, and on the
      // row of its end, never on the row of another cause of its work.
      if (onTheRow || tile.demand == Demand.ended) ...<Widget>[
        if (task case Task(runEnded: true, agentEnded: AgentEnded(lastAnswer: final answer)) when answer.isNotEmpty)
          Text(answer, key: const Key('tile-last-answer')),
        if (task case Task(runEnded: true, mode: Mode.unattended, agentEnded: final ended?))
          Text(
            TileWords._cameTo(task, ended, gate: hasPart(tile.fleet, MachinePart.gate)),
            key: const Key('tile-run-ended'),
            style: text.bodyMedium,
          ),
      ],
      // Why it is down, when a restart of its machine took it: in the machine's words.
      if (task != null && task.takenDownByARestart)
        Text(task.startDetail, key: const Key('tile-why-down'), style: text.bodySmall),
      if (tile.inferred)
        Text(
          'a guess, not a question',
          key: const Key('tile-inferred'),
          style: text.labelSmall?.copyWith(fontStyle: FontStyle.italic),
        ),
      if (aboutTheDeadline != null) Text(aboutTheDeadline, key: const Key('tile-deadline'), style: text.bodySmall),
      if (ending != null && !onTheRow) Text(ending, key: const Key('tile-certificate'), style: text.bodySmall),
      // What was attempted and which rule stopped it: a destination alone does not say
      // whose it was, and five tasks can be asking at once.
      if (first != null) ...<Widget>[
        Text(
          first.shown,
          key: const Key('blocked-destination'),
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        ),
        Text('${first.protocol}${first.prefix.isEmpty ? '' : ' · stopped by ${first.prefix}'}', style: text.bodySmall),
        if (tile.fleet.clearance.askedBefore(first))
          Text(
            'This was let through before. A decision is remembered per address, so a '
            'server that answers on several addresses asks again for each one.',
            key: const Key('asked-before'),
            style: text.bodySmall,
          ),
      ],
      const SizedBox(height: Space.small),
      // The container's name, where the heading is another: it is what every call takes.
      // Selectable where nothing else on it is: it is what somebody types into `porelo` on the machine.
      if (task != null && (!onTheRow || task.shown != task.name))
        SelectableText('Its name: ${task.name}', key: const Key('tile-name'), style: text.bodySmall),
      if (where.isNotEmpty) Text(where, key: const Key('tile-where'), style: text.bodySmall),
      // Said here as well: the status line is easy to miss from a tile.
      if (task != null && tile.fleet.saidAbout(task.name) != null)
        Text(tile.fleet.saidAbout(task.name)!, key: const Key('tile-said'), style: text.bodySmall),
      if (first == null && task != null && task.waitsForAnAnswer && task.waitingFor.isNotEmpty)
        Text(
          'waiting on ${task.waitingFor}',
          key: const Key('waiting-for'),
          style: text.bodySmall?.copyWith(color: scheme.error, fontWeight: FontWeight.w600),
        ),
      // Nothing asks and nothing is refused for this one, and somebody chose that.
      if (task != null && task.unenforced)
        Tooltip(
          message:
              'Nothing is enforcing what this work may reach. '
              'No connection will be refused and nothing will be asked.',
          child: Chip(
            key: const Key('unenforced'),
            avatar: Icon(Icons.gpp_bad_outlined, size: Sizes.rowIcon, color: scheme.error),
            label: const Text('unenforced'),
            visualDensity: VisualDensity.compact,
            backgroundColor: scheme.surfaceContainerLow,
          ),
        ),
    ];
  }
}

/// The title of a machine whose locked vault keeps its chats from going on.
const _chatPaused = 'Chat paused';

/// The title of a row of *Needs you* that is not work's own sentence.
abstract final class NeedsYouTitle {
  /// [title], with the [machine] the row is about named after it once.
  static String of(AttentionKind kind, String title, String machine) => switch (kind) {
    // A token's and a repository's sentence names its own.
    AttentionKind.token || AttentionKind.repository => title,
    // Titles that name a task: its name may hold the machine's by chance, and says nothing of where it runs then.
    AttentionKind.tile ||
    AttentionKind.afterRestart ||
    AttentionKind.ranOut ||
    AttentionKind.message ||
    AttentionKind.authorization when title != machine => '$title · $machine',
    // Any other title that holds the machine's name already says it.
    _ => title.contains(machine) ? title : '$title · $machine',
  };
}

/// What is said of a piece of work, in words: its state's sentence, a question's time and what came out of it.
abstract final class TileWords {
  /// What [task]'s unattended run came to, from what the machine says of its end and its gate; nothing of a gate on a
  /// machine without one.
  static String _cameTo(Task task, AgentEnded ended, {required bool gate}) {
    // What it wrote says nothing of memory.
    final why = task.endedForMemory ? 'memory ended it.' : 'its output above says why.';
    final finished = ended.finished && !task.endedForMemory;
    return !gate
        ? _endedWithoutAGate(ended, finished: finished, why: why)
        : switch ((finished, task.hasWorkWaiting)) {
            (true, true) => 'Finished: its work waits at the gate, to be reviewed there.',
            (false, true) => 'Stopped before its end, and its work waits at the gate: $why',
            (true, false) when ended.unpushed > 0 => 'Finished, but ${_unpushed(ended.unpushed)}.',
            (true, false) when task.online =>
              'Finished. The task is online, so nothing is reviewed: its output above '
                  'says what it did.',
            (false, false) when task.online =>
              'Stopped before its end. The task is online, so nothing is reviewed: $why',
            (true, false) => 'Finished, and nothing waits at the gate: its output above says what it did.',
            (false, false) => 'Stopped before its end, and nothing waits at the gate: $why',
          };
  }

  static String _endedWithoutAGate(AgentEnded ended, {required bool finished, required String why}) =>
      switch ((finished, ended.unpushed)) {
        (true, 0) => 'Finished: its output above says what it did.',
        (true, 1) => 'Finished, but 1 changed file was never pushed.',
        (true, final files) => 'Finished, but $files changed files were never pushed.',
        (false, _) => 'Stopped before its end: $why',
      };

  /// Files its agent changed that no push carried to the gate, which go with the task when it is removed.
  static String _unpushed(int files) => '$files changed ${files == 1 ? 'file' : 'files'} never reached the gate';

  // Kept blocked only where somebody refused it: a question the machine ended otherwise decided nothing.
  static String _settledWords(Prompt prompt) => switch (prompt.verdict) {
    'timeout' => '${prompt.shown} ran out — it stays blocked',
    'allow' => '${prompt.shown} is now reachable — the attempt that was refused is gone',
    'deny' => '${prompt.shown} was kept blocked',
    'withdrawn' => 'The question about ${prompt.shown} ended: its granted name was withdrawn, so nothing was decided',
    final other => 'The question about ${prompt.shown} ended: the machine ended the question as $other',
  };

  static String _headline(Tile tile) {
    final task = tile.task;
    final since = task == null ? null : howLong(task);
    final forHowLong = since == null ? '' : ' for $since';
    return switch (tile.demand) {
      Demand.question when tile.questions.isNotEmpty => switch (tile.fleet.clearance.notTaken(tile.questions.first)) {
        final why? => '${_question(tile.questions)} · Your answer was not taken: $why',
        null => _question(tile.questions),
      },
      Demand.question =>
        'Waiting on '
            '${(task?.waitingFor ?? '').isEmpty ? 'an answer' : task!.waitingFor}$forHowLong',
      // In the agent's or the provider's own words: what ended it is the one thing to know here.
      Demand.ended => task?.endWords ?? 'Its agent ended',
      Demand.gate => 'Its work waits for review',
      Demand.held => 'Waits for you',
      Demand.working => 'Working$forHowLong',
      // No length: the machine says it rests, never since when, and the task's own age is not its rest's.
      Demand.atRest => 'At rest',
      Demand.quiet => 'Quiet$forHowLong',
      // Only that it runs: nothing here can see what it is doing, and nothing claims to.
      Demand.unseen => 'Running$forHowLong',
      Demand.done => 'Done: its agent said its work is done',
      Demand.stopped => 'Not running',
    };
  }

  /// What a row of *Needs you* says of work: a sentence, and under it the facts of that sentence. Null
  /// where only the state's own words say what it is.
  static ({String title, String under})? saidOnItsRow(Tile tile) {
    final task = tile.task;
    final first = tile.questions.firstOrNull;
    final name =
        task?.shown ??
        switch (first?.task) {
          final name? => tile.fleet.shownOf(name),
          null => '',
        };
    final where = 'on ${tile.machine.name}';
    if (tile.demand == Demand.question && first != null) {
      final when = _question(tile.questions).split(' · ').skip(1).join(' · ');
      return (
        title: '$name asks to reach ${first.shown}',
        under: <String>[
          if (when.isNotEmpty) when,
          '${first.protocol}${first.prefix.isEmpty ? '' : ', stopped by ${first.prefix}'}',
          if (task == null) 'its work is not listed yet',
          where,
        ].join(' · '),
      );
    }
    if (tile.demand == Demand.question && task != null) {
      return (
        title: '$name waits on ${task.waitingFor.isEmpty ? 'an answer' : task.waitingFor}',
        under: <String>[WorkRow.projectOf(task), where].join(' · '),
      );
    }
    if (tile.demand == Demand.ended && task != null) {
      final unpushed = task.agentEnded?.unpushed ?? 0;
      return (
        title: '$name: read how its agent ended',
        under: <String>[task.endWords, if (unpushed > 0) _unpushed(unpushed), where].join(' · '),
      );
    }
    if (tile.demand == Demand.gate && task != null) {
      final commits = task.waiting == 1 ? '1 commit waits' : '${task.waiting} commits wait';
      return (
        title: '$name: $commits at the gate',
        under: <String>[
          WorkRow.projectOf(task),
          where,
          if (task.activity == Activity.done) 'its agent said its work is done',
        ].join(' · '),
      );
    }
    if (tile.demand == Demand.held && task != null) {
      final items = task.held == 1 ? '1 item waits' : '${task.held} items wait';
      return (
        title: '$name: $items for you',
        under: <String>[
          ?task.place?.wordsCalling(tile.fleet.calledIn(task.project)),
          'decide in the IntelliJ plugin',
          where,
        ].join(' · '),
      );
    }
    return null;
  }

  /// Time left when the machine says when it runs out; how long it has waited when it does not.
  static String _question(List<Prompt> questions) {
    final first = questions.first;
    final more = questions.length - 1;
    final ends = first.expiresAt;
    final left = howLongUntil(ends);
    final since = howLongSince(DateTime.tryParse(first.at));
    final when = ends != null
        ? (left == null ? ' · out of time' : ' · $left left')
        : (since == null ? '' : ' · blocked for $since');
    return 'Asks to reach ${first.shown}${more > 0 ? ' and $more more' : ''}$when';
  }

  /// What to say about when it runs out, or null when the headline already says how long is left.
  static String? _deadlineLine(Prompt question) {
    if (question.neverRunsOut) return 'This one does not run out.';
    final ends = question.expiresAt;
    if (ends == null) {
      return 'The machine gives up on its own timeout, and does not say when.';
    }
    return howLongUntil(ends) == null ? 'Its time is up; the machine may already have given up on it.' : null;
  }

  /// What a row of *Work* adds to the project, agent and machine it already says.
  static String _whereOnARow(Tile tile) {
    return <String>[if (tile.machine.host.isNotEmpty) tile.machine.host].join(' · ');
  }

  static String _where(Tile tile) {
    final task = tile.task;
    final project = task == null ? null : tile.fleet.projectOf(task);
    // Named once there is more than one to tell apart; a project of one repository says nothing new.
    final repository = task == null || project == null || project.repositories.length < 2
        ? null
        : project.repositoryOf(task);
    return <String>[
      if (tile.machine.host.isNotEmpty) tile.machine.host,
      if (task != null && task.project.isNotEmpty) task.project,
      if (repository != null) 'in $repository',
      if (task != null && task.agent.isNotEmpty) WorkRow._agentVia(tile, task),
    ].join(' · ');
  }
}

/// One piece of work in the list of *Work*. Its state is legible folded; unfolded it says what is
/// known and offers where to go from here. **It decides nothing**: what needs an answer is answered
/// in *Needs you*.
class WorkRow extends StatelessWidget {
  /// Constructor taking the work and where it can lead.
  const WorkRow({
    required this.tile,
    required this.actions,
    this.terminalEnded = false,
    this.selected = false,
    this.onSelect,
    this.onFollow,
    this.onNewTerminal,
    this.onReadLog,
    this.onImageSettings,
    this.onCloseView,
    this.onSeeInNeedsYou,
    this.highlight,
    this.onShown,
    this.settings,
    this.blockTasks,
    this.startFailed,
    this.startRepair,
    this.onOpenTerminal,
    this.namesMachine = true,
    super.key,
  });

  /// Why its start failed though it stands, in words; null where none did.
  final String? startFailed;

  /// What puts its failed start right: the words of its button and what it does; null where there is none.
  final (String, VoidCallback)? startRepair;

  /// Opens its terminal; null where it has none to open.
  final VoidCallback? onOpenTerminal;

  /// Whether the row names its machine: not on the page of that machine alone.
  final bool namesMachine;

  /// Closes the open view of its screen.
  final VoidCallback? onCloseView;

  /// What building blocks say of its work, or null in a window without blocks.
  final BlockTasks? blockTasks;

  /// What the row is about.
  final Tile tile;

  /// Where the reports seen of its work are kept; without it the row shows none.
  final Settings? settings;

  /// What its work can be told to do, in its menu.
  final List<Command> actions;

  /// Whether its terminal session is known to have ended while its work runs on.
  final bool terminalEnded;

  /// Whether its work is the one selected.
  final bool selected;

  /// Selects its work.
  final VoidCallback? onSelect;

  /// Goes to its tab, following what its agent writes.
  final VoidCallback? onFollow;

  /// Goes to its tab, with a terminal opened anew.
  final VoidCallback? onNewTerminal;

  /// Opens a log of it.
  final VoidCallback? onReadLog;

  /// Shows what its image was built with.
  final VoidCallback? onImageSettings;

  /// Goes to what needs a person.
  final VoidCallback? onSeeInNeedsYou;

  /// The command the finder went to.
  final String? highlight;

  /// Called once the menu opened on [highlight].
  final VoidCallback? onShown;

  /// Whether its work came up and nobody opened its terminal here since; what needs a person, or is done, says that.
  static bool isNew(Tile tile) => switch (tile.task) {
    final task? =>
      !_asksAPerson(tile) &&
          tile.demand != Demand.done &&
          tile.demand != Demand.stopped &&
          tile.fleet.isReady(task) &&
          tile.fleet.failedStartOf(task) == null,
    null => false,
  };

  /// What says its state in words: an ended terminal first, since nothing else on the row would.
  static String stateOf(Tile tile, {required bool terminalEnded}) => _terminalSays(tile, terminalEnded)
      ? 'no terminal open'
      : switch (tile.demand) {
          Demand.question when tile.questions.isNotEmpty => 'asks to reach a host',
          Demand.question => 'waits for an answer',
          Demand.ended => tile.task?.endedForMemory ?? false ? 'ended for memory' : 'its agent ended',
          Demand.gate => 'waits for review',
          Demand.held => 'waits for you',
          Demand.working => 'working',
          Demand.atRest => 'at rest',
          Demand.quiet => 'quiet',
          Demand.unseen => 'running',
          Demand.done => 'done',
          Demand.stopped => 'not running',
        };

  /// The state's whole sentence, for a row opened: what ended it, how long, what it asks for.
  static String sentenceOf(Tile tile, {required bool terminalEnded}) =>
      _terminalSays(tile, terminalEnded) ? 'No terminal is open in it' : TileWords._headline(tile);

  /// Whether an ended terminal is what its state says: not where it asks a person, nor where its work is done.
  static bool _terminalSays(Tile tile, bool terminalEnded) =>
      terminalEnded && !_asksAPerson(tile) && tile.demand != Demand.done;

  /// Whether what it waits for is a person: that comes before anything said of its terminal.
  static bool _asksAPerson(Tile tile) =>
      const {Demand.question, Demand.ended, Demand.gate, Demand.held}.contains(tile.demand);

  /// The work's project as a person calls it.
  static String projectOf(Task? task) =>
      task == null || task.project.isEmpty || task.project == defaultProject ? 'Default' : task.project;

  /// The agent, the model it runs where the machine says, and whom it was brokered to where that is known.
  static String agentOf(Tile tile) => switch (tile.task) {
    final task? when task.agent.isNotEmpty =>
      task.modelLine(tile.fleet.agentShown(task.agent)) ?? _agentVia(tile, task),
    _ => 'no agent named',
  };

  static String _agentVia(Tile tile, Task task) {
    final agent = tile.fleet.agentShown(task.agent);
    return task.provider.isEmpty ? agent : '$agent via ${task.provider}';
  }

  /// Its run's place as the machine says it, and that it reads another task's work there where the machine recorded
  /// that kind of workspace; null where it names no place.
  static String? runOf(Task? task, FleetModel fleet) =>
      switch ((task?.place?.wordsCalling(fleet.calledIn(task.project)), task?.workspace)) {
        (null, _) => null,
        (final place?, 'foreign') => "reading another task's work at $place",
        (final place?, _) => 'at $place',
      };

  /// How it works, in the words of the page.
  static String wayOf(Task? task) => task?.mode == Mode.unattended ? 'Unattended' : 'In a terminal';

  bool get _needsSomebody => _asksAPerson(tile);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final task = tile.task;
    final name = task?.name ?? tile.questions.firstOrNull?.task ?? '';
    final called = name.isEmpty ? '' : tile.fleet.shownOf(name);
    final folding = TileFolding.maybeOf(context);
    final id = '${tile.machine.name}/$name';
    final folded = folding != null && !folding.open.contains(id);
    final blockTask = task == null ? null : BlockTasks.named(tile.machine, task);
    final trailing = blockTaskTrailing(blockTasks, blockTask);
    final compact = WindowSize.fromContext(context) == WindowSize.compact;
    final open = switch ((startRepair, onOpenTerminal)) {
      ((final words, final repair), _) => OutlinedButton(
        key: ValueKey<String>('tile-start-repair $name'),
        onPressed: repair,
        child: Text(words),
      ),
      (null, final open?) => FilledButton(
        key: ValueKey<String>('tile-open-terminal $name'),
        onPressed: open,
        child: const Text('Open the terminal'),
      ),
      _ => null,
    };
    final newlyUp = isNew(tile);
    final row = CommandMenuArea(
      enabled: actions.isNotEmpty,
      child: Material(
        key: ValueKey<String>('tile ${tile.machine.name} $name'),
        color: selected ? scheme.surfaceContainer : Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: InkWell(
                    onTap: () {
                      onSelect?.call();
                      folding?.toggle(id);
                    },
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final beside = WindowSize.chipBeside(constraints.maxWidth);
                        final state = KeyedSubtree(
                          key: const Key('tile-headline'),
                          child: StateChip(
                            startFailed != null
                                ? 'Needs you'
                                : newlyUp
                                ? 'Ready'
                                : stateOf(tile, terminalEnded: terminalEnded),
                            key: ValueKey<String>('tile-state ${tile.demand.name}'),
                            toneWords: startFailed != null
                                ? 'waiting'
                                : newlyUp
                                ? 'running'
                                : _needsSomebody
                                ? 'Needs you'
                                : switch (tile.demand) {
                                    Demand.working || Demand.unseen when !terminalEnded => 'Running',
                                    Demand.quiet || Demand.atRest => 'Waiting',
                                    _ => 'Stopped',
                                  },
                          ),
                        );
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: Space.small),
                          child: Row(
                            children: <Widget>[
                              const Padding(
                                padding: EdgeInsets.only(right: Space.normal),
                                child: Icon(Icons.terminal, size: Sizes.rowIcon),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    // Selectable, so that it can be copied.
                                    Tooltip(
                                      message: called,
                                      child: SelectableText(
                                        called,
                                        key: const Key('tile-what'),
                                        maxLines: 1,
                                        onTap: () {
                                          onSelect?.call();
                                          folding?.toggle(id);
                                        },
                                        style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    Row(
                                      children: <Widget>[
                                        Flexible(
                                          child: Text(
                                            '${projectOf(task)} · ${agentOf(tile)}${newlyUp ? ' · ready' : ''}'
                                            '${namesMachine ? ' · ' : ''}',
                                            key: const Key('tile-sub'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.bodySmall,
                                          ),
                                        ),
                                        if (namesMachine)
                                          Flexible(
                                            child: KeyedSubtree(
                                              key: const Key('tile-machine'),
                                              child: NeedsMachine(tile.machine.name),
                                            ),
                                          ),
                                      ],
                                    ),
                                    if (startFailed case final why?)
                                      Text(why, key: const Key('tile-start-failed'), style: text.bodySmall),
                                    // Which run it is and where it works: two runs of one repository look alike otherwise.
                                    if (runOf(task, tile.fleet) case final run?)
                                      Text(run, key: const Key('tile-run'), style: text.bodySmall),
                                    // Its state says nothing of a lost helper, and nothing else on the row would.
                                    if (task?.helpersEndedInShort case final said?)
                                      Text(said, key: const Key('tile-helpers-ended'), style: text.bodySmall),
                                    if (!beside) state,
                                  ],
                                ),
                              ),
                              if (beside) ...[
                                const SizedBox(width: Space.small),
                                Flexible(
                                  child: Align(alignment: AlignmentDirectional.centerEnd, child: state),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                if (!compact) ?trailing,
                if (!compact)
                  SizedBox(
                    width: Sizes.rowButton,
                    child: Align(alignment: AlignmentDirectional.centerEnd, child: open),
                  ),
                if (folding != null)
                  IconButton(
                    key: ValueKey<String>('tile-fold $name'),
                    icon: Icon(folded ? Icons.expand_more : Icons.expand_less, size: Sizes.rowIcon),
                    tooltip: folded ? 'Show more' : 'Show less',
                    onPressed: () => folding.toggle(id),
                  ),
                if (actions.isNotEmpty)
                  CommandMenu(
                    // Its own per work, so a walk can point at one row's menu among several.
                    key: ValueKey<String>('tile-menu $name'),
                    commands: actions,
                    tooltip: 'What $called can be told to do',
                    highlight: highlight,
                    onShown: onShown,
                  ),
              ],
            ),
            if (compact && trailing != null) Align(alignment: AlignmentDirectional.centerStart, child: trailing),
            if (compact && open != null)
              Padding(
                padding: const EdgeInsets.only(left: Sizes.detailsStart, bottom: Space.small),
                child: Align(alignment: AlignmentDirectional.centerStart, child: open),
              ),
            ...blockTaskElements(blockTasks, blockTask, BlockSlot.rowLine),
            ProtectionMark(
              fleet: tile.fleet,
              machine: tile.machine.name,
              // One its machine does not list yet is not known, which never reads as protected.
              own: OwnProtection.ofListed(tile.task),
              padding: const EdgeInsets.only(bottom: Space.small),
            ),
            if (task != null)
              if (BuildsSaid.onTheTile(task, writesCode: tile.writesCode) case final said?)
                _BuildLine(said, scheme, folded: folded),
            if (task != null && task.phase.isNotEmpty)
              Text(task.phase, key: const Key('tile-phase'), style: text.bodySmall),
            // Folded too: the only sign that its work reported something since it was last opened.
            if ((task, settings) case (final task?, final settings?))
              ListenableBuilder(
                listenable: settings,
                builder: (context, _) => switch (newReports(settings, tile.machine.name, task)) {
                  0 => const SizedBox.shrink(),
                  final count => Text(
                    count == 1 ? '1 new report' : '$count new reports',
                    key: const Key('tile-reports-new'),
                    style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                },
              ),
            if (task != null && task.running && (task.viewOpen ?? false)) ViewOpenLine(onClose: onCloseView),
            // Folded too: what a restart of its host did to it is the one thing a person must know it by.
            if (task != null)
              if (afterRestartWords(task) case final said?)
                Text(said, key: const Key('tile-after-restart'), style: text.bodySmall),
            // Folded too: its pushes begin to be refused, and nothing else would say it is coming.
            if (task != null)
              if (certificateEnding(task) case final ending?)
                Text(ending, key: const Key('tile-certificate'), style: text.bodySmall),
            if (!folded)
              Padding(
                key: const Key('tile-details'),
                padding: const EdgeInsets.fromLTRB(Space.wide, 0, 0, Space.normal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Said here only where the sentence below says something else.
                    if (terminalEnded && !_terminalSays(tile, terminalEnded))
                      Text('No terminal is open in it.', key: const Key('tile-terminal-ended'), style: text.bodyMedium),
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.small),
                      child: Text(
                        WorkRow.sentenceOf(tile, terminalEnded: terminalEnded),
                        key: const Key('tile-sentence'),
                      ),
                    ),
                    if (task != null) _WorkFacts(tile: tile),
                    if ((task, settings) case (_?, final settings?) when hasPart(tile.fleet, MachinePart.reports))
                      TaskReportsView(tile: tile, settings: settings),
                    ...TileSaid.of(context, tile, onTheRow: true),
                    // The last answer, so a question that ran out does not quietly disappear.
                    if (tile.questions.isEmpty && tile.settled != null)
                      Text(
                        TileWords._settledWords(tile.settled!),
                        key: const Key('tile-settled'),
                        style: text.bodySmall,
                      ),
                    const SizedBox(height: Space.small),
                    if (WindowSize.fromContext(context) == WindowSize.compact)
                      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _steps())
                    else
                      Wrap(spacing: Space.small, runSpacing: Space.tight, children: _steps()),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    return selected ? KeyedSubtree(key: const Key('selected-row'), child: row) : row;
  }

  Command? _command(String id) => actions.where((command) => command.id == id).firstOrNull;

  /// Where it can go from here, never what it decides.
  List<Widget> _steps() {
    final task = tile.task;
    final session = _command('work.session');
    final canOpen = session != null && session.available;
    Widget step(Key key, String words, VoidCallback? run, {String? why}) {
      final button = OutlinedButton(key: key, onPressed: run, child: Text(words));
      return why == null ? button : Tooltip(message: why, child: button);
    }

    Widget readLog() => step(const Key('tile-read-log'), 'Read its log', onReadLog);
    return <Widget>[
      if (task != null && task.running) ...<Widget>[
        if (task.mode == Mode.unattended)
          step(const Key('tile-follow'), 'Follow its log', onFollow)
        else if (terminalEnded)
          canOpen ? step(const Key('tile-new-terminal'), 'Open a new terminal', onNewTerminal) : readLog()
        else if (canOpen)
          step(const Key('tile-attach'), 'Open its terminal', session.run)
        else
          readLog(),
      ],
      if (task != null && onImageSettings != null && hasPart(tile.fleet, MachinePart.imageSettings))
        step(const Key('tile-image-settings'), 'Image settings', onImageSettings),
      if (_needsSomebody) step(const Key('tile-see-needs'), 'See it in Needs you', onSeeInNeedsYou),
      if (task != null && !task.running) ...<Widget>[
        readLog(),
        if (_command('work.resume') case final start?)
          if (start.visible)
            step(const Key('tile-start'), start.label, start.available ? start.run : null, why: start.unavailable),
      ],
    ];
  }
}

/// A row's facts, what it used read from its machine when it is unfolded and not before.
class _WorkFacts extends StatefulWidget {
  const _WorkFacts({required this.tile});

  final Tile tile;

  @override
  State<_WorkFacts> createState() => _WorkFactsState();
}

class _WorkFactsState extends State<_WorkFacts> {
  /// How often what running work used is read again while its row is unfolded.
  static const Duration _readEvery = Duration(seconds: 30);

  /// What it used in words; null until the machine answered, and for a machine that says nothing.
  ({String used, String? beside})? _tokens;

  Timer? _reading;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
    _reading = Timer.periodic(pollEvery(_readEvery), (_) {
      if (widget.tile.task?.running ?? false) unawaited(_read());
    });
  }

  @override
  void didUpdateWidget(_WorkFacts old) {
    super.didUpdateWidget(old);
    // The machine came back, or the work changed state: what was read may no longer be what it used.
    final answers = widget.tile.fleet.reachability == Reachability.connected;
    final answered = old.tile.fleet.reachability == Reachability.connected;
    if ((answers && !answered) || widget.tile.task?.since != old.tile.task?.since) unawaited(_read());
  }

  @override
  void dispose() {
    _reading?.cancel();
    super.dispose();
  }

  Future<void> _read() async {
    final task = widget.tile.task;
    if (task == null || !hasPart(widget.tile.fleet, MachinePart.usage)) return;
    try {
      final usage = (await widget.tile.fleet.backend.usage(task.name)).read;
      final tokens = usage == null ? null : usageInWords(usage);
      if (!mounted || tokens == null) return;
      setState(() => _tokens = tokens);
    } on Object {
      // An older machine, or one not answering now: the fact stays unsaid. It is a view onto the work.
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.tile.task!;
    final text = Theme.of(context).textTheme;
    final repository = widget.tile.fleet.projectOf(task)?.repositoryOf(task) ?? task.repository;
    final started = task.startedAt;
    Widget fact(String key, String label, String value, {String? beside}) => ConstrainedBox(
      constraints: const BoxConstraints(minWidth: Sizes.workFact),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(label, style: text.labelSmall),
          Text(value, key: ValueKey<String>('tile-fact $key'), style: text.bodyMedium),
          if (beside != null) Text(beside, key: ValueKey<String>('tile-fact $key beside'), style: text.bodySmall),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.small),
      child: Wrap(
        spacing: Space.wide,
        runSpacing: Space.small,
        children: <Widget>[
          fact('repository', 'Repository', repository.isEmpty ? 'not said' : repository),
          fact('way', 'Way of working', WorkRow.wayOf(task)),
          // `since` is when its current state began: a start only while it runs.
          fact(
            'started',
            'Started',
            task.running && started != null ? clockTime(started.toIso8601String()) : 'not said',
          ),
          if (hasPart(widget.tile.fleet, MachinePart.usage))
            fact('tokens', 'Tokens used', _tokens?.used ?? 'not said', beside: _tokens?.beside),
          // Work that only reads has no gate: nothing it does can be at one.
          if (widget.tile.writesCode && hasPart(widget.tile.fleet, MachinePart.gate))
            fact(
              'gate',
              'Commits at the gate',
              task.online
                  ? task.atTheGate
                  : task.hasWorkWaiting
                  ? '${task.waiting}'
                  : (task.running ? 'none yet' : 'none'),
            ),
        ],
      ),
    );
  }
}

/// What a task used as a person judges it: its fresh input and its output, and beside them the reasoning within that
/// output and the cache apart; null where no kind was reported at all.
({String used, String? beside})? usageInWords(UsageTotals totals) {
  final input = totals.input.tokens;
  final output = totals.output.tokens;
  final read = totals.cacheRead.tokens;
  final written = totals.cacheWrite.tokens;
  if (input == null && output == null && read == null && written == null) return null;
  final reasoning = totals.reasoning.tokens;
  final cache = <String>[
    if (read != null) '${tokensInWords(read)} read',
    if (written != null) '${tokensInWords(written)} written',
  ];
  final beside = <String>[
    if (reasoning != null && reasoning > 0) 'of which ${tokensInWords(reasoning)} reasoning',
    if (cache.isNotEmpty) 'cache ${cache.join(', ')}',
  ];
  return (
    used:
        '${totals.partly ? 'at least ' : ''}'
        '${input == null ? 'input not said' : '${tokensInWords(input)} in'} · '
        '${output == null ? 'output not said' : '${tokensInWords(output)} out'}',
    beside: beside.isEmpty ? null : beside.join('; '),
  );
}

/// A count of tokens as a person reads it.
String tokensInWords(int tokens) {
  if (tokens < 1000) return '$tokens';
  if (tokens < 1000000) return '${(tokens / 1000).round()} k';
  return '${(tokens / 1000000).toStringAsFixed(1)} M';
}

/// A piece of work's state at a glance, in colour and in shape: filled where it works or needs a
/// person, a ring where it waits or is stopped. Red only for needing a person, so it never means two
/// things.
class _StateMark extends StatelessWidget {
  const _StateMark(this.demand, this.scheme);

  final Demand demand;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final states = StateColours.of(scheme);
    final (colour, filled, words) = switch (demand) {
      Demand.question || Demand.ended || Demand.gate || Demand.held => (scheme.error, true, 'Needs you'),
      Demand.working => (states.working, true, 'Working'),
      Demand.unseen => (states.working, false, 'Running'),
      Demand.done => (states.stopped, false, 'Done'),
      Demand.quiet => (states.waiting, false, 'Waiting'),
      Demand.atRest => (states.waiting, false, 'At rest'),
      Demand.stopped => (states.stopped, false, 'Stopped'),
    };
    return Tooltip(
      message: words,
      child: Container(
        key: ValueKey<String>('tile-state ${demand.name}'),
        width: Sizes.dot + Space.tight,
        height: Sizes.dot + Space.tight,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? colour : null,
          border: Border.all(color: colour, width: Sizes.selectedBorder),
        ),
      ),
    );
  }
}

/// A work's build in a word that stands out, with a mark whose shape says it without colour too.
class _BuildLine extends StatelessWidget {
  const _BuildLine(this.said, this.scheme, {required this.folded});

  /// The state words whose tone a workflow's verdict takes: a run is waited for, not working.
  static String _tone(BuildLook look) => switch (look) {
    BuildLook.passed => 'passed',
    BuildLook.failed => 'failed',
    BuildLook.running => 'waiting',
    BuildLook.none => '',
  };

  final BuildLine said;
  final ColorScheme scheme;
  final bool folded;

  /// A workflow line's key: its name, and its place among those of the same name after the first, as
  /// two runs of one workflow are two lines.
  static Key _workflowKey(List<WorkflowLine> workflows, int place) {
    final workflow = workflows[place];
    final before = workflows.take(place).where((each) => each.name == workflow.name).length;
    return Key('tile-workflow ${workflow.name}${before == 0 ? '' : ' #${before + 1}'}');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final states = StateColours.of(scheme);
    final (icon, colour) = switch (said.look) {
      BuildLook.passed => (Icons.check_circle, states.working),
      BuildLook.failed => (Icons.cancel, scheme.error),
      BuildLook.running => (Icons.timelapse, states.waiting),
      BuildLook.none => (Icons.remove_circle_outline, states.stopped),
    };
    return Padding(
      key: const Key('tile-build'),
      padding: const EdgeInsets.only(top: Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                icon,
                key: ValueKey<String>('tile-build-look ${said.look.name}'),
                color: colour,
                size: Sizes.rowIcon,
              ),
              const SizedBox(width: Space.small),
              Flexible(
                child: Text(
                  said.headline,
                  key: const Key('tile-build-headline'),
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          // One line per workflow, each with its own verdict: the commit's one verdict covers only
          // the workflows the forge has run so far.
          if (!folded)
            for (final (place, workflow) in said.workflows.indexed)
              Padding(
                key: _workflowKey(said.workflows, place),
                padding: const EdgeInsets.only(top: Space.tight),
                child: Row(
                  children: <Widget>[
                    StateChip(workflow.words, toneWords: _tone(workflow.look)),
                    const SizedBox(width: Space.small),
                    Expanded(child: Text(workflow.name, style: text.bodyMedium)),
                  ],
                ),
              ),
          if (!folded) Text(said.detail, key: const Key('tile-build-detail'), style: text.bodySmall),
        ],
      ),
    );
  }
}

/// Gives a row a place of its own to take the keyboard focus, for when nothing inside it does.
class _RowFocus extends StatefulWidget {
  const _RowFocus({required this.child});

  final Widget child;

  @override
  State<_RowFocus> createState() => _RowFocusState();
}

class _RowFocusState extends State<_RowFocus> {
  final node = FocusNode(debugLabel: 'needs-you row', skipTraversal: true);

  @override
  void dispose() {
    node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(focusNode: node, child: widget.child);
}
