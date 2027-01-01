import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import '../app/diff.dart';
import '../app/fetch_here.dart' show pushTrust;
import '../app/fleet_model.dart';
import '../app/gate.dart';
import '../app/makers.dart';
import '../app/protections.dart';
import '../app/push_trial.dart' show PushTrial, isFullCommit;
import '../app/shown_address.dart' show saidShown;
import '../app/target_words.dart';
import '../telemetry/press_binding.dart';
import 'field_column.dart';
import 'panes.dart';
import 'protected_words.dart';
import 'protection_mark.dart';
import 'reading.dart';
import 'refused_key.dart';
import 'release_notices.dart';
import 'selection_list.dart';
import 'tokens.dart';
import 'dialog_scroll.dart';
import 'expandable_list_row.dart' show StateChip;
import 'fact_rows.dart';

/// What is waiting at a project's gate.
///
/// Work an agent finished and pushed, which has not left the machine and will not until somebody
/// decides. This is the one screen in the product where the decision is taken.
class GateView extends StatelessWidget {
  /// Constructor taking the gate, the keyboard and what a row opens.
  const GateView({
    required this.gate,
    required this.focusNode,
    required this.onOpen,
    required this.onClose,
    this.fleet,
    this.machine = '',
    super.key,
  });

  /// The machine's model, which lists its tasks and says what protection it lacks; null where it is not watched.
  final FleetModel? fleet;

  /// The machine's name, as the window shows it.
  final String machine;

  /// What is waiting, and what is being made of it.
  final Gate gate;

  /// This view's keyboard focus.
  final FocusNode focusNode;

  /// Opens one waiting push.
  final void Function(PendingPush push) onOpen;

  /// Closes the view.
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[
      PaneHeader(
        page: true,
        title: 'Waiting at the gate · ${gate.project?.name ?? ''}',
        trailing: IconButton(icon: const Icon(Icons.close), tooltip: 'Close (Esc)', onPressed: onClose),
      ),
      if (gate.reading > 0)
        Reading(
          words: gate.waiting.isNotEmpty
              ? null
              : gate.reading == 1
              ? 'Reading the gate of ${gate.project?.name ?? ''}…'
              : 'Reading the gate of ${gate.project?.name ?? ''}, ${gate.reading} repositories…',
          inset: true,
        ),
      if (gate.unread.isNotEmpty) _Unread(unread: gate.unread),
      if (gate.otherProblem != null) GateProblem(words: gate.otherProblem!),
      for (final rejected in gate.rejectedByTasks)
        RejectedNotice(
          rejected: rejected,
          onDismiss: () => gate.dismissRejection(rejected),
          protection: _protectionOf(fleet, machine, gate.project?.name ?? '', rejected.task),
        ),
      if (gate.mode.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
          child: Row(children: <Widget>[Text('Gate is ${gate.mode}', style: Theme.of(context).textTheme.labelMedium)]),
        ),
      Expanded(
        child: SelectionList<PendingPush>(
          items: gate.waiting,
          idOf: (push) => push.id,
          selected: gate.looking?.id,
          onSelect: (id) => onOpen(gate.waiting.firstWhere((push) => push.id == id)),
          onActivate: (id) => onOpen(gate.waiting.firstWhere((push) => push.id == id)),
          focusNode: focusNode,
          // Said only once answered: while the gate is read, an empty list is no answer yet.
          emptyMessage: gate.reading > 0
              ? ''
              : gate.problem != null
              ? 'Nothing could be read.'
              : 'Nothing is waiting. Everything this project pushed has been decided.',
          rowOf: (context, push, selected) => _WaitingRow(
            fleet: fleet,
            machine: machine,
            push: push,
            checks: gate.checksOf(push),
            // Named where there is more than one to tell apart: each repository has a gate of
            // its own, and a push is forwarded from the one it waits in.
            repository: gate.repositories.length > 1 ? push.repository : null,
          ),
        ),
      ),
      // **What the gate does not see, said where somebody would otherwise assume it is a
      // wall.** Agent work can still be pushed straight upstream by hand, past this screen
      // entirely. Porelo's guard against that is a pre-push hook, and it is installed **per
      // clone, on the machine somebody pushes from** — which is very often not the machine
      // this interface is talking to, and over a forwarded socket is not reachable from here
      // at all. So this says where it happens rather than offering a control that would only
      // ever protect one machine.
      Padding(
        padding: const EdgeInsets.all(Space.normal),
        child: Text(
          'This is what reached the gate. Work can also be pushed straight upstream by hand, '
          'past it — `porelo gate protect` installs a guard against that, per clone, on the '
          'machine you push from.',
          key: const Key('what-the-gate-does-not-see'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}

class _WaitingRow extends StatelessWidget {
  const _WaitingRow({
    required this.push,
    required this.checks,
    required this.fleet,
    required this.machine,
    this.repository,
  });

  final FleetModel? fleet;

  final String machine;

  final PendingPush push;

  /// Its summary at the commit it names; null where it names none, which shows no counts.
  final ChecksRead? checks;

  final String? repository;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      const Icon(Icons.outbox_outlined, size: Sizes.rowIcon),
      const SizedBox(width: Space.small),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(push.subject, style: Theme.of(context).textTheme.bodyLarge),
            Text(
              <String>[
                if (repository != null) 'in $repository',
                // Porelo names it in full, for Approve; seven characters say which it is here.
                if (push.commit.isNotEmpty) push.commit.length > 7 ? push.commit.substring(0, 7) : push.commit,
                'waiting ${push.waiting}',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (checks case final checks?)
              Text(
                switch (checks) {
                  ChecksRead(:final summary?) => ChecksRead.lineWords(summary),
                  ChecksRead(:final words?) => words,
                  _ => 'Reading the checks…',
                },
                key: ValueKey<String>('waiting-checks ${push.id}'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ProtectionMark(
              key: ValueKey<String>('waiting-protection ${push.id}'),
              fleet: fleet,
              machine: machine,
              own: OwnProtection.recorded(push.protection),
              padding: const EdgeInsets.only(top: Space.small),
            ),
          ],
        ),
      ),
      const Icon(Icons.chevron_right, size: Sizes.rowIcon),
    ],
  );
}

/// The `git fetch` that brings a waiting push into the person's own clone, to read in their IDE: copied, or run here
/// into a clone the person chooses when they ask, and said to be the agent's, not reviewed. Its source level and risk
/// class stand above it, and a warning where either is untrusted, high or not named.
class _OwnClone extends StatefulWidget {
  const _OwnClone({required this.fetch, required this.push, this.onFetchHere, super.key});

  final String fetch;
  final PendingPush push;

  /// Fetches it into a clone of this computer and answers what came of it, null where nothing was asked; null where
  /// it is not run here.
  final Future<String?> Function()? onFetchHere;

  @override
  State<_OwnClone> createState() => _OwnCloneState();
}

/// What the warning says: fetching is harmless, what follows it on this computer may not be.
const String _ownCloneWarning =
    'Take care with this push: its source is not trusted, its risk class is high, or the machine does not say. '
    'Fetching brings its objects only; checking it out or opening the worktree in an IDE here can run repository '
    'hooks, build scripts or IDE auto-tasks on this computer, with your rights.';

class _OwnCloneState extends State<_OwnClone> {
  bool _copied = false;
  bool _fetching = false;

  /// What came of the last fetch here, or null before one.
  String? _fetched;

  /// Asks again where the push warns, then fetches it here and says what came of it.
  Future<void> _fetchHere() async {
    if (pushTrust(widget.push).warn) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('fetch-here-warning'),
          title: const Text('Fetch it here?'),
          content: const SizedBox(width: Sizes.dialog, child: Text(_ownCloneWarning)),
          actions: <Widget>[
            TextButton(
              key: const Key('fetch-here-not-now'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Not now'),
            ),
            FilledButton(
              key: const Key('fetch-here-anyway'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Fetch it'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    setState(() => _fetching = true);
    String? said;
    try {
      said = await widget.onFetchHere!();
    } on PlatformException catch (failed) {
      // The folder dialog or the terminal could not be opened: said where the outcome stands, never lost.
      said = 'The fetch here could not start: ${failed.message ?? failed.code}';
    } on Exception catch (failed) {
      said = 'The fetch here could not start: $failed';
    } finally {
      if (mounted) {
        setState(() {
          _fetching = false;
          if (said != null) _fetched = said;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final trust = pushTrust(widget.push);
    return Padding(
      key: const Key('review-own-clone'),
      padding: const EdgeInsets.fromLTRB(Space.normal, Space.small, Space.normal, Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Read it in your own clone', style: text.titleSmall),
          const SizedBox(height: Space.tight),
          Text('Source level ${trust.source} · risk class ${trust.risk}', key: const Key('review-trust')),
          if (trust.warn) ...<Widget>[
            const SizedBox(height: Space.tight),
            Text(
              _ownCloneWarning,
              key: const Key('review-fetch-warning'),
              style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: Space.tight),
          Text(
            'Run this in your clone of the repository, or fetch it here into a clone you choose, then open it in '
            'your IDE in its safe mode. It is the agent\'s work, not reviewed yet: never build or test it on this '
            'computer, where it would run with your rights.',
            style: text.bodySmall,
          ),
          const SizedBox(height: Space.tight),
          SelectableText(
            widget.fetch,
            key: const Key('review-fetch'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
          Wrap(
            spacing: Space.small,
            children: <Widget>[
              TextButton.icon(
                key: const Key('review-fetch-copy'),
                icon: const Icon(Icons.copy, size: Sizes.rowIcon),
                label: Text(_copied ? 'Copied' : 'Copy'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: widget.fetch));
                  if (mounted) setState(() => _copied = true);
                },
              ),
              if (widget.onFetchHere != null)
                TextButton.icon(
                  key: const Key('review-fetch-here'),
                  icon: const Icon(Icons.download, size: Sizes.rowIcon),
                  label: const Text('Fetch it into a clone here…'),
                  onPressed: _fetching ? null : () => unawaited(_fetchHere()),
                ),
            ],
          ),
          if (_fetching) const Reading(words: 'Fetching it here…'),
          if (_fetched case final said? when !_fetching) Text(said, key: const Key('review-fetch-outcome')),
        ],
      ),
    );
  }
}

/// One waiting push, file by file, and the decision about it.
class ReviewView extends StatelessWidget {
  /// Constructor taking the gate and the ways out of it.
  const ReviewView({
    required this.gate,
    required this.onBack,
    required this.onClose,
    required this.onApprove,
    required this.onReject,
    this.fleet,
    this.onApproveAgain,
    this.login,
    this.sshConfig,
    this.machine = '',
    this.onRefreshKeys,
    this.onTryKey,
    this.onKeepKey,
    this.onKeyTerminal,
    this.onWithoutLineEndings,
    this.onReadMoreDiff,
    this.onFetchHere,
    this.onTry,
    this.onOpenTrial,
    this.onEndTrial,
    this.trialCalled,
    super.key,
  });

  /// The machine's model, which lists its tasks and says what protection it lacks; null where it is not watched.
  final FleetModel? fleet;

  /// What a person calls the task of a trial; null where its machine is not watched.
  final String Function(PushTrial trial)? trialCalled;

  /// Fetches a waiting push into a clone of this computer, answering what came of it; null where it is not run here.
  final Future<String?> Function(PendingPush push)? onFetchHere;

  /// Starts a trial of the push in a container of its own, after asking; null where none is offered from here.
  final VoidCallback? onTry;

  /// Opens the shell of the trial standing for this push again.
  final VoidCallback? onOpenTrial;

  /// Stops and removes the trial standing for this push.
  final VoidCallback? onEndTrial;

  /// What reads the review again with or without what changed at line ends.
  final ValueChanged<bool>? onWithoutLineEndings;

  /// What reads the next part of the diff, where it is not whole.
  final VoidCallback? onReadMoreDiff;

  /// The machine's name, as the window shows it.
  final String machine;

  /// Reads the account's keys again, once a forward was refused for its key.
  final VoidCallback? onRefreshKeys;

  /// Tries a forward with one key alone, writing nothing.
  final void Function(SshKey key)? onTryKey;

  /// Keeps one key for the refused address and forwards again.
  final void Function(SshKey key)? onKeepKey;

  /// Opens a terminal on the machine with what the refusal names to run; null where it names nothing.
  final VoidCallback? onKeyTerminal;

  /// How this computer reaches the machine over ssh (`user@host`, or a `Host` of its own), put in
  /// the fetch in place of the name the machine gives itself; null where it is reached otherwise.
  final String? login;

  /// The SSH config used by this window on a POSIX desktop, when one applies.
  final String? sshConfig;

  /// What is being looked at.
  final Gate gate;

  /// Back to what is waiting.
  final VoidCallback onBack;

  /// Closes the view.
  final VoidCallback onClose;

  /// Forwards it, after asking which branch.
  final VoidCallback onApprove;

  /// Approves the same commit again after it did not reach every repository.
  final VoidCallback? onApproveAgain;

  /// Drops the request.
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final push = gate.looking;
    if (push == null) return const SizedBox.shrink();
    final files = gate.changed;

    return Column(
      children: <Widget>[
        PaneHeader(
          page: true,
          title: push.subject,
          leading: BackButton(onPressed: onBack),
          trailing: IconButton(icon: const Icon(Icons.close), tooltip: 'Close (Esc)', onPressed: onClose),
        ),
        if (gate.problem != null) GateProblem(words: gate.problem!),
        Expanded(
          child: gate.busy && !gate.listsWhole
              ? const Align(
                  alignment: Alignment.topCenter,
                  child: Reading(words: 'Reading what this push changes…', inset: true),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: Space.small),
                  children: !gate.listsWhole
                      // Nothing of a list that is not whole is drawn: a part of it would be taken for all of it.
                      ? <Widget>[
                          ..._notices(),
                          // First: whether its checks finished decides how the rest is read.
                          if (gate.checks case final checks?) _Checks(checks: checks, push: push, gate: gate),
                          Padding(
                            padding: const EdgeInsets.all(Space.normal),
                            child: Text(
                              gate.tooLarge != null
                                  ? '${gate.tooLarge!.words} No part of it is shown. It still waits'
                                        '${isFullCommit(gate.droppable) ? '; drop the request to reject it.' : ', and the machine did not name the commit shown here, so it cannot be dropped from here.'}'
                                  : gate.reviewHeld
                                  ? '${Gate.notWholeWords}, so no file and no commit of it is shown.'
                                  : 'What this push changes could not be read.',
                              key: const Key('review-not-whole'),
                            ),
                          ),
                          _protectionMark(),
                          if (push.fetch.isNotEmpty) _ownClone(push),
                        ]
                      : gate.ranked.isEmpty
                      ? <Widget>[
                          ..._notices(),
                          // First: whether its checks finished decides how the rest is read.
                          if (gate.checks case final checks?) _Checks(checks: checks, push: push, gate: gate),
                          _protectionMark(),
                          WhoMadeIt(push: push, commits: gate.commits),
                          for (final (place, file) in files.indexed)
                            _File(file: file, inPart: place == files.length - 1 && gate.diffContinues),
                          if (files.isEmpty && gate.diffWhole)
                            const Padding(
                              padding: EdgeInsets.all(Space.loose),
                              child: Text('This push changes no files.'),
                            ),
                          if (!gate.diffWhole) _DiffRead(gate: gate, onReadMore: onReadMoreDiff),
                          // After what it touched: reading it elsewhere is the second way, not the first.
                          if (push.fetch.isNotEmpty) _ownClone(push),
                        ]
                      : <Widget>[
                          ..._notices(),
                          // First: whether its checks finished decides how the rest is read.
                          if (gate.checks case final checks?) _Checks(checks: checks, push: push, gate: gate),
                          _protectionMark(),
                          WhoMadeIt(push: push, commits: gate.commits),
                          ..._ranked(context, gate, files, onWithoutLineEndings),
                          if (!gate.diffWhole) _DiffRead(gate: gate, onReadMore: onReadMoreDiff),
                          if (push.fetch.isNotEmpty) _ownClone(push),
                        ],
                ),
        ),
        _Decision(
          trialCalled: trialCalled,
          trialProtection: switch (gate.trialOf(machine, gate.project?.name ?? '', push.id)) {
            final trial? => _protectionOf(fleet, machine, trial.project, trial.task),
            null => null,
          },
          gate: gate,
          onApprove: onApprove,
          onReject: onReject,
          onTry: onTry,
          trial: gate.trialOf(machine, gate.project?.name ?? '', push.id),
          onOpenTrial: onOpenTrial,
          onEndTrial: onEndTrial,
        ),
      ],
    );
  }
}

extension on ReviewView {
  /// The way to read [push] in a clone of the person's own.
  Widget _ownClone(PendingPush push) => _OwnClone(
    // One per push: what came of one push's fetch is never shown under another.
    key: ValueKey<String>('review-own-clone ${push.id}'),
    fetch: push.fetchFrom(login, sshConfig: sshConfig),
    push: push,
    onFetchHere: onFetchHere == null ? null : () => onFetchHere!(push),
  );

  /// How the task that made the push was protected, read before who made it.
  Widget _protectionMark() => ProtectionMark(
    key: const Key('review-protection'),
    fleet: fleet,
    machine: machine,
    own: switch (gate.protection) {
      final said? => OwnProtection.recorded(said),
      null => const OwnProtection.unknown(),
    },
    padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
  );

  /// What must be read before anything else: files no repository gets, an approval that did not reach every repository,
  /// and the way through a forward refused for its key.
  List<Widget> _notices() => <Widget>[
    if (gate.outsideSources.isNotEmpty) OutsideEveryRepository(files: gate.outsideSources),
    if (gate.sourcesHeld case final held?)
      NotEverywhere(held: held, busy: gate.busy, onApproveAgain: onApproveAgain ?? () {}),
    if (gate.keyRefused != null)
      RefusedKey(
        gate: gate,
        machine: machine,
        onRefresh: onRefreshKeys ?? () {},
        onTry: onTryKey ?? (_) {},
        onKeep: onKeepKey ?? (_) {},
        onTerminal: gate.keyRefused!.refused.command.isEmpty ? null : onKeyTerminal,
      ),
  ];
}

/// What the push's checks counted, at the head of its page: the open findings and threads, each run with how far it
/// got, and where they are read and answered, which is never here.
class _Checks extends StatelessWidget {
  const _Checks({required this.checks, required this.push, required this.gate});

  final ChecksRead checks;
  final PendingPush push;
  final Gate gate;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final summary = checks.summary;
    return Padding(
      key: const Key('review-checks'),
      padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.tight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (checks.reading)
            const Reading(words: 'Reading the checks…', key: Key('reading-checks'))
          else if (summary == null)
            Text(checks.words ?? ChecksRead.notReported, key: const Key('review-checks-unread'))
          else ...<Widget>[
            Text('Checks · ${ChecksRead.countsWords(summary)}', key: const Key('review-checks-counts')),
            if (summary.runs.isEmpty) const Text(ChecksRead.noRun),
            for (final run in summary.runs) Text(ChecksRead.runWords(run)),
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  const TextSpan(text: 'Read and answer them in the IntelliJ plugin, or with '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: SelectableText(
                      reviewCommentsCommand(
                        name: push.name,
                        project: gate.project?.name ?? '',
                        repository: push.repository,
                      ),
                      key: const Key('review-checks-command'),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                ],
              ),
              style: text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Each commit, who wrote and committed it, and its trailer: what says whether an agent made it,
/// read before what it touched.
///
/// **Shown as the machine reports them**: the review's commits, newest first, where it lists them,
/// else the head commit as the waiting push names it. What it does not report is said to be not
/// reported, never left out, and the trailer check is then one that cannot be made here, never drawn
/// as passed.
class WhoMadeIt extends StatelessWidget {
  /// Constructor taking the push and, where the machine lists them, its commits.
  const WhoMadeIt({required this.push, required this.commits, super.key});

  /// The push whose head commit is shown where [commits] lists none.
  final PendingPush push;

  /// The review's commits; null where the machine does not list them.
  final List<ReviewCommit>? commits;

  static const _notReported = 'not reported by the machine';

  /// What the card shows: the review's commits, or the head commit as the waiting push names it.
  List<ReviewCommit> get _made {
    final listed = commits;
    if (listed != null && listed.isNotEmpty) return listed;
    return <ReviewCommit>[
      ReviewCommit(
        commit: push.commit,
        subject: push.subject,
        author: push.author,
        committer: push.committer,
        trailers: push.trailers,
        message: push.message,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final made = _made;
    return Card(
      key: const Key('review-who'),
      margin: const EdgeInsets.fromLTRB(Space.normal, Space.small, Space.normal, Space.small),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
        child: FactRows(
          labelWidth: Sizes.label,
          facts: <Fact>[
            for (final (place, commit) in made.indexed) ..._facts(context, commit, place, several: made.length > 1),
          ],
        ),
      ),
    );
  }

  /// One commit's facts; those of the head commit keyed by their label alone, the others by their place too.
  List<Fact> _facts(BuildContext context, ReviewCommit commit, int place, {required bool several}) {
    final text = Theme.of(context).textTheme;
    final code = codeText.copyWith(color: text.bodyMedium?.color);
    final suffix = place == 0 ? '' : ' ${place + 1}';
    Widget said(String? value) => value == null ? const Text(_notReported) : SelectableText(value);
    final trailers = commit.trailers;
    final check = TrailerCheck.of(trailers, message: commit.message);
    return <Fact>[
      Fact(
        'Commit',
        commit.commit.isEmpty
            ? const Text(_notReported)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SelectableText(commit.commit, style: code),
                  // One commit is the push's own, named in the header; of several, each says which it is.
                  if (several && commit.subject.isNotEmpty) Text(commit.subject),
                ],
              ),
        key: Key('review-fact Commit$suffix'),
        dividedAbove: place > 0,
      ),
      Fact('Author', said(commit.author), key: Key('review-fact Author$suffix')),
      Fact('Committer', said(commit.committer), key: Key('review-fact Committer$suffix')),
      Fact(
        'Trailer',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (trailers == null)
              const Text(_notReported)
            else if (trailers.isEmpty)
              const Text('none')
            else
              for (final line in trailers) SelectableText(line),
            const SizedBox(height: Space.tight),
            KeyedSubtree(
              key: ValueKey<String>('review-trailer-check ${check.state.name}$suffix'),
              child: StateChip(
                check.words,
                toneWords: switch (check.state) {
                  TrailerState.passed => 'ok',
                  TrailerState.wrong => 'failed',
                  TrailerState.unknown => null,
                },
              ),
            ),
          ],
        ),
        key: Key('review-fact Trailer$suffix'),
      ),
    ];
  }
}

/// The review as the machine ranked it: what the task was asked, apart from what it touched, then
/// every file in the machine's order, the volume that is almost never a finding last.
List<Widget> _ranked(
  BuildContext context,
  Gate gate,
  List<ChangedFile> hunks,
  ValueChanged<bool>? onWithoutLineEndings,
) {
  final text = Theme.of(context).textTheme;
  final byPath = <String, ChangedFile>{for (final each in hunks) each.path: each};
  final lastRead = hunks.isEmpty ? null : hunks.last.path;
  final leftOut = <String>{...?gate.cut?.omitted};
  // Decided from what the machine said of the diff alone: a patch absent from what is read is further on
  // while the diff goes on, and the last one read may stop in its middle.
  _Patch patchOf(ReviewFile file) {
    final hunks = byPath[file.path];
    if (hunks != null) return gate.diffContinues && file.path == lastRead ? _Patch.inPart : _Patch.read;
    if (leftOut.contains(file.path)) return _Patch.leftOut;
    if (gate.diffNext != null) return _Patch.notReadYet;
    if (gate.diffStopped != null) return _Patch.notGiven;
    return _Patch.read;
  }

  final read = <ReviewFile>[
    for (final file in gate.ranked)
      if (!file.volume) file,
  ];
  final volume = <ReviewFile>[
    for (final file in gate.ranked)
      if (file.volume) file,
  ];
  final asked = gate.asked;
  return <Widget>[
    // Kept apart from what it touched, and never compared with it: a person reads both.
    Padding(
      padding: const EdgeInsets.fromLTRB(Space.normal, Space.small, Space.normal, Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('What the task was asked', style: text.labelMedium),
          const SizedBox(height: Space.tight),
          if (asked == null)
            const Text(
              'Its task is gone from this machine, so what it was asked is not known here.',
              key: Key('review-asked-unknown'),
            )
          else if (asked.isEmpty)
            const Text('It was started without an instruction.', key: Key('review-asked-nothing'))
          else
            SelectableText(asked, key: const Key('review-asked')),
        ],
      ),
    ),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.normal),
      child: Text(
        'What it touched, in the order that matters: what is dangerous by kind first, however small, '
        'and the volume that is almost never a finding last. The order is the machine\'s. It changes '
        'what you read first, and detects nothing: no file here is judged safe or injected.',
        key: const Key('review-not-a-verdict'),
        style: text.bodySmall,
      ),
    ),
    ..._lineEndings(context, gate, onWithoutLineEndings),
    const SizedBox(height: Space.small),
    for (final file in read)
      _RankedFile(file: file, hunks: byPath[file.path], without: gate.withoutLineEndings, patch: patchOf(file)),
    if (volume.isNotEmpty) ...<Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.normal, Space.normal, Space.normal, Space.tight),
        child: Text(
          'Almost never a finding: generated, or reformatting only',
          key: const Key('review-volume'),
          style: text.labelMedium,
        ),
      ),
      for (final file in volume)
        _RankedFile(file: file, hunks: byPath[file.path], without: gate.withoutLineEndings, patch: patchOf(file)),
    ],
  ];
}

/// Whether leaving line ends out changes [file]'s count, where the machine counts both.
bool _countsDiffer(ReviewFile file) =>
    file.addedIgnoringLineEndings != null &&
    file.removedIgnoringLineEndings != null &&
    file.added >= 0 &&
    (file.addedIgnoringLineEndings != file.added || file.removedIgnoringLineEndings != file.removed);

/// What changed at line ends, said rather than hidden: which diff is shown, and the other where the
/// machine can give it.
List<Widget> _lineEndings(BuildContext context, Gate gate, ValueChanged<bool>? onWithoutLineEndings) {
  final mostly = gate.ranked.any((file) => file.mostlyLineEndings);
  if (!mostly && !gate.withoutLineEndings) return const <Widget>[];
  final offered = onWithoutLineEndings != null;
  final said = switch ((gate.withoutLineEndings, offered)) {
    (true, _) =>
      'The diff below leaves out what changed at line ends, and spaces there. Where that changes a '
          "file's count, both counts stand beside it.",
    (false, true) =>
      'Some files changed mostly at their line ends, such as CRLF to LF. The diff below holds every '
          'such line; it can be shown without them.',
    (false, false) =>
      'Some files changed mostly at their line ends, such as CRLF to LF. The diff below holds every '
          'such line, and this machine cannot leave them out.',
  };
  return <Widget>[
    Padding(
      padding: const EdgeInsets.fromLTRB(Space.normal, Space.small, Space.normal, 0),
      child: Text(said, key: const Key('review-line-endings')),
    ),
    if (offered)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.small),
        child: CheckboxListTile(
          key: const Key('review-without-line-endings'),
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: gate.withoutLineEndings,
          onChanged: gate.busy ? null : (value) => onWithoutLineEndings(value ?? false),
          title: const Text('Show the diff without line endings'),
        ),
      ),
  ];
}

/// How much of a file's patch is in the diff read.
enum _Patch {
  /// All of it, or it has none.
  read,

  /// Its start: the diff read ends inside it.
  inPart,

  /// None of it yet: it is further on in the diff.
  notReadYet,

  /// None of it: it is further on in a diff whose rest could not be read.
  notGiven,

  /// None of it: the machine cut the diff before it.
  leftOut,
}

/// What a file's row says of its patch, where not all of it is read; null where it is.
String? _patchWords(_Patch patch) => switch (patch) {
  _Patch.read => null,
  _Patch.inPart => 'Read in part: the rest of its patch is further on in the diff.',
  _Patch.notReadYet => 'Its patch is further on in the diff, not read yet.',
  _Patch.notGiven => 'Its patch is further on in the diff, which could not be read.',
  _Patch.leftOut => 'Left out by the machine: its patch did not fit one answer.',
};

/// One file as the machine ranked it: its rank and reason beside its name, its hunks on opening.
class _RankedFile extends StatefulWidget {
  const _RankedFile({required this.file, this.hunks, this.without = false, this.patch = _Patch.read});

  final ReviewFile file;
  final ChangedFile? hunks;

  /// How much of its patch is read.
  final _Patch patch;

  /// Whether the diff shown leaves out line ends, so every count that changes with that is given twice.
  final bool without;

  @override
  State<_RankedFile> createState() => _RankedFileState();
}

class _RankedFileState extends State<_RankedFile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hunks = widget.hunks;
    return Container(
      key: ValueKey<String>('review-file ${file.path}'),
      color: file.dangerous ? scheme.errorContainer : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: hunks == null ? null : () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(_open ? Icons.expand_more : Icons.chevron_right, size: Sizes.rowIcon),
                      const SizedBox(width: Space.small),
                      Expanded(
                        child: Text(file.path, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                      ),
                      Text(
                        _rankWords(file.rank),
                        key: ValueKey<String>('review-rank ${file.path}'),
                        style: text.labelSmall?.copyWith(
                          fontWeight: file.dangerous ? FontWeight.bold : null,
                          color: file.dangerous ? scheme.onErrorContainer : null,
                        ),
                      ),
                      const SizedBox(width: Space.small),
                      Text('+${file.added}', style: TextStyle(color: scheme.primary, fontSize: 12)),
                      const SizedBox(width: Space.tight),
                      Text(
                        file.removed < 0 ? 'binary' : '−${file.removed}',
                        style: TextStyle(color: scheme.error, fontSize: 12),
                      ),
                    ],
                  ),
                  if (file.reason.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: Space.loose),
                      child: Text(
                        file.reason,
                        key: ValueKey<String>('review-reason ${file.path}'),
                        style: text.bodySmall,
                      ),
                    ),
                  if (file.mostlyLineEndings || (widget.without && _countsDiffer(file)))
                    Padding(
                      padding: const EdgeInsets.only(left: Space.loose),
                      child: Text(
                        '${file.mostlyLineEndings ? 'Mostly line endings' : 'Without line endings'}: '
                        '+${file.addedIgnoringLineEndings} −${file.removedIgnoringLineEndings} without them, '
                        '+${file.added} −${file.removed} with them.',
                        key: ValueKey<String>('review-line-endings ${file.path}'),
                        style: text.bodySmall,
                      ),
                    ),
                  if (_patchWords(widget.patch) case final words?)
                    Padding(
                      padding: const EdgeInsets.only(left: Space.loose),
                      child: Text(
                        words,
                        key: ValueKey<String>('review-patch ${widget.patch.name} ${file.path}'),
                        style: text.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_open && hunks != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(Space.loose, 0, Space.normal, Space.small),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[for (final line in hunks.lines) _Line(line: line)],
              ),
            ),
        ],
      ),
    );
  }

  static String _rankWords(String rank) => switch (rank) {
    'DANGEROUS' => 'dangerous by kind',
    'ORDINARY' => 'ordinary',
    'GENERATED' => 'generated',
    'REFORMATTING' => 'reformatting only',
    _ => rank.toLowerCase(),
  };
}

/// One changed file and its hunks.
///
/// Collapsed to its name until it is opened: a review of thirty files that opens them all is one
/// nobody reads to the end.
class _File extends StatefulWidget {
  const _File({required this.file, this.inPart = false});

  final ChangedFile file;

  /// Whether the diff read ends inside its patch.
  final bool inPart;

  @override
  State<_File> createState() => _FileState();
}

class _FileState extends State<_File> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
            child: Row(
              children: <Widget>[
                Icon(_open ? Icons.expand_more : Icons.chevron_right, size: Sizes.rowIcon),
                const SizedBox(width: Space.small),
                Expanded(
                  child: Text(
                    file.wasAt == null ? file.path : '${file.wasAt} → ${file.path}',
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                Text(file.what, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(width: Space.small),
                Text('+${file.insertions}', style: TextStyle(color: scheme.primary, fontSize: 12)),
                const SizedBox(width: Space.tight),
                Text('−${file.deletions}', style: TextStyle(color: scheme.error, fontSize: 12)),
              ],
            ),
          ),
        ),
        if (widget.inPart)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.loose, 0, Space.normal, Space.small),
            child: Text(
              _patchWords(_Patch.inPart)!,
              key: ValueKey<String>('review-patch inPart ${file.path}'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (_open)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(Space.loose, 0, Space.normal, Space.small),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[for (final line in file.lines) _Line(line: line)],
            ),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line});

  final DiffLine line;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color? background, Color? ink, String marker) = switch (line.kind) {
      DiffLineKind.added => (scheme.primaryContainer, scheme.onPrimaryContainer, '+'),
      DiffLineKind.removed => (scheme.errorContainer, scheme.onErrorContainer, '−'),
      DiffLineKind.hunk => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant, ''),
      DiffLineKind.context => (null, null, ' '),
    };
    return Container(
      width: double.infinity,
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: Space.small, vertical: Space.hairline),
      child: SelectableText(
        '$marker${line.text}',
        style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: ink),
      ),
    );
  }
}

/// How much of the diff is read, where it is not whole, and the way to read its next part.
class _DiffRead extends StatelessWidget {
  const _DiffRead({required this.gate, required this.onReadMore});

  final Gate gate;
  final VoidCallback? onReadMore;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cut = gate.cut;
    final stopped = gate.diffStopped;
    return Padding(
      key: const Key('review-diff-read'),
      padding: const EdgeInsets.all(Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('${gate.diffReadWords}.', key: const Key('review-diff-read-words')),
          if (cut != null && cut.command.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.tight),
            Text('On the machine, this prints the whole review:', style: text.bodySmall),
            SelectableText(cut.command.map(quoteForAShell).join(' '), style: codeText),
          ],
          if (stopped != null) ...<Widget>[
            const SizedBox(height: Space.tight),
            Text('The rest is not read: $stopped', style: text.bodySmall),
          ],
          if (gate.diffNext != null) ...<Widget>[
            const SizedBox(height: Space.small),
            OutlinedButton(
              key: const Key('review-read-more'),
              onPressed: gate.readingDiff || onReadMore == null ? null : onReadMore,
              child: const Text('Read the next part of the diff'),
            ),
            if (gate.readingDiff)
              Padding(
                padding: const EdgeInsets.only(top: Space.tight),
                child: Text('The next part is being read.', style: text.bodySmall),
              ),
          ],
        ],
      ),
    );
  }
}

/// The decision, and the way to take the diff elsewhere.
class _Decision extends StatelessWidget {
  const _Decision({
    required this.gate,
    required this.onApprove,
    required this.onReject,
    this.onTry,
    this.trial,
    this.onOpenTrial,
    this.onEndTrial,
    this.trialCalled,
    this.trialProtection,
  });

  /// What the sign of the trial's task reads; null where there is no trial.
  final TaskProtection? trialProtection;

  final Gate gate;
  final String Function(PushTrial trial)? trialCalled;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback? onTry;

  /// The trial standing for the push looked at, on its own machine; null where none does.
  final PushTrial? trial;
  final VoidCallback? onOpenTrial;
  final VoidCallback? onEndTrial;

  @override
  Widget build(BuildContext context) {
    final refused = gate.looking == null ? null : gate.forwardRefused;
    final partly = gate.diffReadWords;
    final small = Theme.of(context).textTheme.bodySmall;
    final called = switch (trial) {
      final trial? => trialCalled?.call(trial) ?? taskNameShown([trial.task]),
      null => '',
    };
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      padding: const EdgeInsets.all(Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: Space.small,
            runSpacing: Space.small,
            children: <Widget>[
              // First and plain: the common case is somebody wanting the diff in the tool they
              // review in, immediately. Nothing about it sends anything anywhere.
              OutlinedButton.icon(
                key: const Key('review-copy'),
                icon: const Icon(Icons.copy_outlined, size: Sizes.rowIcon),
                label: Text(gate.diffWhole ? 'Copy the diff' : 'Copy the diff read so far'),
                onPressed: gate.diff.isEmpty ? null : () => Clipboard.setData(ClipboardData(text: gate.diff)),
              ),
              // Only once the review names the full commit: the trial is pinned to what was read, nothing else.
              if (onTry != null)
                // An icon with its words as tooltip, so the decision row keeps its one line beside the review.
                IconButton(
                  key: const Key('review-try'),
                  icon: const Icon(Icons.science_outlined, size: Sizes.rowIcon),
                  tooltip: 'Run its tests in a container of its own…',
                  // One trial at a time per push: a second would take the first one's place unseen.
                  onPressed: gate.looking == null || !isFullCommit(gate.reviewed) || gate.busy || trial != null
                      ? null
                      : onTry,
                ),
              // Only once the machine names the full commit: it drops a push only for the commit named.
              OutlinedButton(
                key: const Key('review-drop'),
                onPressed: gate.looking == null || !isFullCommit(gate.droppable) ? null : onReject,
                child: const Text('Drop the request'),
              ),
              FilledButton(
                key: const Key('review-forward'),
                onPressed: gate.looking == null || refused != null ? null : onApprove,
                child: Text(switch (gate.looking?.target) {
                  null => 'Approve it…',
                  final target when target.intoACheckout => 'Put it into the checkout ${TargetWords.place(target)}…',
                  final target => 'Forward it to ${TargetWords.place(target)}…',
                }),
              ),
            ],
          ),
          if (trial case final trial?)
            Padding(
              padding: const EdgeInsets.only(top: Space.tight),
              child: Wrap(
                spacing: Space.small,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ProtectedWords(
                    'Its trial $called'
                    '${!trial.usable ? ' did not start as asked, and is only stopped.' : ' holds ${trial.commit.length > 7 ? trial.commit.substring(0, 7) : trial.commit}'
                              '${trial.commit == gate.reviewed ? ', the commit reviewed here' : ', not the commit reviewed here now'}.'}',
                    protection: trialProtection,
                    after: 'Its trial $called',
                    key: const Key('review-trial'),
                    style: small,
                  ),
                  // Its shell only while it holds what is reviewed now: work in it would be taken for this review's.
                  if (onOpenTrial != null && trial.usable && trial.commit == gate.reviewed)
                    TextButton(
                      key: const Key('review-trial-shell'),
                      onPressed: onOpenTrial,
                      child: const Text('Open its shell'),
                    ),
                  if (onEndTrial != null)
                    TextButton(
                      key: const Key('review-trial-end'),
                      onPressed: onEndTrial,
                      child: const Text('Stop and remove it'),
                    ),
                ],
              ),
            ),
          if (refused != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.tight),
              child: Text(refused, key: const Key('review-forward-refused'), style: small),
            ),
          // Forwarding sends the whole push: what was not read is said here, never hidden.
          if (refused == null && partly != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.tight),
              child: Text(
                '$partly. Forwarding sends all of it, read or not.',
                key: const Key('review-forward-partly-read'),
                style: small,
              ),
            ),
        ],
      ),
    );
  }
}

/// What the sign of the task [task] of [project] reads, from [fleet]'s list.
TaskProtection _protectionOf(FleetModel? fleet, String machine, String project, String task) => TaskProtection(
  fleet: fleet,
  machine: machine,
  isIt: (each) => each.project == project && (each.task == task || each.name == task),
);

/// One line saying a task rejected a push that waited here, with a way to dismiss it.
class RejectedNotice extends StatelessWidget {
  /// Constructor taking the notice and what dismisses it.
  const RejectedNotice({required this.rejected, required this.onDismiss, this.protection, super.key});

  /// What the sign beside the task's name reads; null where none is to stand there.
  final TaskProtection? protection;

  /// Which push, which task and when.
  final PushRejected rejected;

  /// Takes the line away.
  final VoidCallback onDismiss;

  /// What the line says; the day and time only where the machine gave them.
  static String wordsOf(PushRejected rejected) => '${_taskOf(rejected)}${_didOf(rejected)}';

  static String _taskOf(PushRejected rejected) => 'The task ${rejected.shown}';

  static String _didOf(PushRejected rejected) {
    final day = switch (rejected.when) {
      final day? => ' on $day',
      null => '',
    };
    // A push is named after its task: a key's own name says nothing to a person.
    final push = taskNameShown([rejected.name]) == taskWithoutAName ? '' : ' (${rejected.name})';
    return ' rejected ${rejected.subject}$push$day.';
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.only(left: Space.normal),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Sizes.divider),
    ),
    child: Row(
      children: <Widget>[
        Expanded(
          child: ProtectedWords(
            wordsOf(rejected),
            protection: protection,
            after: _taskOf(rejected),
            key: Key('gate-rejected ${rejected.id}'),
          ),
        ),
        IconButton(
          key: Key('gate-rejected-dismiss ${rejected.id}'),
          icon: const Icon(Icons.close),
          tooltip: 'Dismiss',
          onPressed: onDismiss,
        ),
      ],
    ),
  );
}

/// Why the gate could not be read or acted on.
class GateProblem extends StatelessWidget {
  /// Constructor taking what to say.
  const GateProblem({required this.words, super.key});

  /// What went wrong, in words.
  final String words;

  @override
  Widget build(BuildContext context) => _ProblemBox(
    child: Padding(
      padding: const EdgeInsets.all(Space.normal),
      child: Text(words, key: const Key('gate-problem')),
    ),
  );
}

/// A box for what went wrong, a few lines high at most and scrolling beyond them, so what waits
/// below it stays on screen whatever it says.
class _ProblemBox extends StatefulWidget {
  const _ProblemBox({required this.child});

  final Widget child;

  @override
  State<_ProblemBox> createState() => _ProblemBoxState();
}

class _ProblemBoxState extends State<_ProblemBox> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(maxHeight: Sizes.problemBox),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Sizes.divider),
    ),
    // Its own surface, so a row that opens inside it draws on the box rather than under it.
    child: Material(
      type: MaterialType.transparency,
      child: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: SingleChildScrollView(controller: _scroll, child: widget.child),
      ),
    ),
  );
}

/// Why [repository]'s gate could not be read, from [words] with what names it alone left out: its name, and every
/// address and path, each said as "…".
String unreadReason(String repository, String words) => words
    .replaceAll(RegExp(r"'[^']*'"), '…')
    .replaceAll(RegExp(r'\S*[/@]\S*'), '…')
    .replaceAll(
      // Only where it stands as a name, before punctuation or at the end, never as a word of the message: a
      // repository called "key" leaves "Host key verification" alone.
      RegExp('(?<![\\w.-])${RegExp.escape(repository)}(?=[:;,)\\]]|\\.git\\b|\\s*\$)', multiLine: true),
      '…',
    )
    .trim();

/// The repositories whose gate could not be read, one line per reason, opened on demand.
class _Unread extends StatelessWidget {
  const _Unread({required this.unread});

  final List<({String name, String words})> unread;

  @override
  Widget build(BuildContext context) {
    // By reason, not by exact words: each refusal names its own repository, address and mirror, so sixteen of the same
    // reason would otherwise stand as sixteen lines.
    final byWords = <String, List<String>>{};
    for (final each in unread) {
      (byWords[unreadReason(each.name, each.words)] ??= <String>[]).add(each.name);
    }
    return _ProblemBox(
      child: Column(
        key: const Key('gate-unread'),
        children: <Widget>[
          for (final MapEntry(key: words, value: names) in byWords.entries) _UnreadReason(words: words, names: names),
        ],
      ),
    );
  }
}

class _UnreadReason extends StatelessWidget {
  const _UnreadReason({required this.words, required this.names});

  final String words;
  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final first = words.trim().split('\n').first;
    final which = names.length == 1 ? names.single : '${names.length} repositories';
    return ExpansionTile(
      dense: true,
      tilePadding: const EdgeInsets.symmetric(horizontal: Space.normal),
      childrenPadding: const EdgeInsets.fromLTRB(Space.normal, 0, Space.normal, Space.small),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text('$which could not be read: $first', maxLines: 1, overflow: TextOverflow.ellipsis),
      children: <Widget>[
        if (names.length > 1) SelectableText(names.join(', '), style: text.labelMedium),
        const SizedBox(height: Space.tight),
        SelectableText(words, style: text.bodySmall),
      ],
    );
  }
}

/// Asks whether the work goes to [target], and onto which branch.
///
/// At a forge the branch is named, never inferred: a push forwarded onto a guess is one nobody decided about. Into a
/// checkout the machine's own is taken, answered as an empty name, unless it [refused] one: then another is named.
Future<String?> askWhichBranch(
  BuildContext context, {
  required String subject,
  WorkTarget? target,
  String? refused,
  List<String> branches = const <String>[],
  String? defaultBranch,
  String initialBranch = '',
  String branchSource = '',
  String? partlyRead,
}) => showDialog<String>(
  context: context,
  builder: (context) => _WhichBranch(
    subject: subject,
    target: target,
    refused: refused,
    branches: branches,
    defaultBranch: defaultBranch,
    initialBranch: initialBranch,
    branchSource: branchSource,
    partlyRead: partlyRead,
  ),
);

/// Why git would refuse [name] as a branch, in words, or null where it takes it: said before
/// anything is sent, since a forge refused a commit's subject typed as a branch.
String? whyNotABranch(String name) {
  if (name.isEmpty) return null;
  if (RegExp(r'\s').hasMatch(name)) return 'A branch name has no spaces.';
  if (RegExp(r'[~^:?*\[\\\x00-\x1f\x7f]').hasMatch(name)) return 'A branch name has none of ~ ^ : ? * [ \\.';
  if (name.contains('..') || name.contains('@{') || name.contains('//')) {
    return 'A branch name has no "..", "@{" or "//".';
  }
  if (name.startsWith('-') ||
      name.startsWith('/') ||
      name.endsWith('/') ||
      name.endsWith('.') ||
      name.endsWith('.lock')) {
    return 'A branch name does not start with "-" or "/", nor end with "/", "." or ".lock".';
  }
  if (name.split('/').any((part) => part.startsWith('.'))) return 'No part of a branch name starts with ".".';
  return null;
}

class _WhichBranch extends StatefulWidget {
  const _WhichBranch({
    required this.subject,
    this.target,
    this.refused,
    this.branches = const <String>[],
    this.defaultBranch,
    this.initialBranch = '',
    this.branchSource = '',
    this.partlyRead,
  });

  final String subject;

  /// How much of the diff was read, where it was not all of it; null where it was.
  final String? partlyRead;

  /// The repository's branches, as its forge lists them; empty where no forge here could be asked.
  final List<String> branches;

  /// Its default branch, offered first and chosen.
  final String? defaultBranch;

  /// Where it goes; null in an offline project.
  final WorkTarget? target;

  /// The branch the machine did not write into the checkout; null while none was refused.
  final String? refused;

  /// The task's branch or its last confirmed forward, empty when neither exists.
  final String initialBranch;

  /// Why the initial branch is offered.
  final String branchSource;

  @override
  State<_WhichBranch> createState() => _WhichBranchState();
}

class _WhichBranchState extends State<_WhichBranch> {
  final _branch = TextEditingController();

  /// The branch chosen from the list, or null for a new one typed below it.
  String? _chosen;

  /// The branches offered, the default first.
  late final List<String> _offered = <String>[
    if (widget.defaultBranch != null && widget.branches.contains(widget.defaultBranch)) widget.defaultBranch!,
    ...widget.branches.where((each) => each != widget.defaultBranch),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialBranch.isNotEmpty) {
      _chosen = _offered.contains(widget.initialBranch) ? widget.initialBranch : null;
      _branch.text = widget.initialBranch;
    } else {
      _chosen = _offered.isEmpty ? null : _offered.first;
    }
  }

  String get _named => _chosen ?? _branch.text.trim();

  bool get _intoACheckout => widget.target?.intoACheckout ?? false;

  /// Whether the branch is the machine's own, so that none is asked.
  bool get _asksNoBranch => _intoACheckout && widget.refused == null;

  String get _destination => switch (widget.target) {
    null => 'This project is offline, so nothing leaves the machine.',
    final target when target.intoACheckout && widget.refused != null =>
      'Into the checkout ${TargetWords.place(target)}. Nothing is pushed: you push it from there.',
    final target when target.intoACheckout =>
      'Into the checkout ${TargetWords.place(target)}'
          '${target.branch.isEmpty ? '' : ' as ${saidShown(target.branch)}'}. Nothing is pushed: you push it from there.',
    final target => 'To ${TargetWords.place(target)}',
  };

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_intoACheckout ? 'Put it into the checkout' : 'Forward it upstream'),
    content: SizedBox(
      width: Sizes.dialogSmall,
      child: DialogScroll(
        child: FieldColumn(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_destination),
                const SizedBox(height: Space.small),
                Text(widget.subject, style: Theme.of(context).textTheme.bodyMedium),
                if (widget.partlyRead case final partly?) ...<Widget>[
                  const SizedBox(height: Space.small),
                  Text(
                    '$partly. ${_intoACheckout ? 'All of it goes in' : 'Forwarding sends all of it'}, read or not.',
                    key: const Key('forward-partly-read'),
                  ),
                ],
              ],
            ),
            // Chosen from the repository's own where its forge says them, the default first.
            if (_offered.isNotEmpty) ...<Widget>[
              DropdownButtonFormField<String?>(
                key: const Key('forward-branch'),
                initialValue: _chosen,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Branch to push to',
                  border: const OutlineInputBorder(),
                  helperText: _chosen != null && _named == widget.initialBranch && widget.branchSource.isNotEmpty
                      ? widget.branchSource
                      : null,
                  helperMaxLines: 3,
                ),
                items: <DropdownMenuItem<String?>>[
                  for (final each in _offered)
                    DropdownMenuItem<String?>(
                      value: each,
                      child: Text(each == widget.defaultBranch ? '$each (its default branch)' : each),
                    ),
                  const DropdownMenuItem<String?>(value: null, child: Text('A new branch…')),
                ],
                onChanged: (chosen) => setState(() => _chosen = chosen),
              ),
            ],
            if (widget.refused case final refused?)
              Text(
                '${saidShown(refused)} was not written there. Name another branch.',
                key: const Key('forward-refused-branch'),
              ),
            if (_chosen == null && !_asksNoBranch)
              TextField(
                key: const Key('forward-new-branch'),
                controller: _branch,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: _intoACheckout
                      ? 'Branch in the checkout'
                      : _offered.isEmpty
                      ? 'Branch to push to'
                      : 'The new branch',
                  hintText: 'e.g. fix-rounding',
                  helperText: _named == widget.initialBranch && widget.branchSource.isNotEmpty
                      ? widget.branchSource
                      : null,
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                  errorText: whyNotABranch(_branch.text.trim()),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => onEnter(_submit),
              ),
            if (!_asksNoBranch)
              Text(
                'The branch is named rather than guessed.',
                key: const Key('only-thing-that-sends'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
    ),
    actions: <Widget>[
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      FilledButton(onPressed: _submit, child: Text(_intoACheckout ? 'Put it there' : 'Forward it')),
    ],
  );

  /// One answer for Return and the button, because an empty name is not a branch.
  void _submit() {
    final branch = _named;
    if (_asksNoBranch) return Navigator.of(context).pop('');
    if (branch.isEmpty || whyNotABranch(branch) != null) return;
    Navigator.of(context).pop(branch);
  }

  @override
  void dispose() {
    _branch.dispose();
    super.dispose();
  }
}
