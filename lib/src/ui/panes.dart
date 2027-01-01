import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show BlockSlot, BlockTask;
import 'package:porelo_frontend/client.dart';

import '../app/block_tasks.dart';
import '../app/builds.dart';
import '../app/fleet_backend.dart';
import '../app/commands.dart';
import '../app/fleet_model.dart';
import '../app/folder_choice.dart' show folderShown;
import '../app/hand_in.dart';
import '../app/protections.dart';
import '../app/take_out.dart';
import '../app/machine_functions.dart';
import '../app/task_parts.dart';
import '../app/work_held.dart';
import '../app/missing_credentials.dart' show MissingCredentialWords;
import '../telemetry/press_binding.dart';
import 'explanation_dialog.dart';
import 'field_column.dart';
import 'block_task_elements.dart';
import 'how_long.dart';
import 'missing_credentials_view.dart';
import 'page_explanation.dart';
import 'project_part_row.dart' show ProjectPartsSection;
import 'protected_words.dart';
import 'protection_mark.dart';
import 'task_drafts_view.dart';
import 'task_sources_view.dart';
import 'told_parts.dart' show PotentiallyInsecureSign;
import 'tokens.dart';

/// The heading over a pane, so a pane is identifiable when it is the only one on screen.
class PaneHeader extends StatelessWidget {
  /// Constructor taking what the pane is called and anything to show beside it.
  const PaneHeader({required this.title, this.titleTask, this.trailing, this.leading, this.page = false, super.key});

  /// Whether this is the head of a page opened over the frame, which draws that page's `i` and its words.
  final bool page;

  /// What the pane is.
  final String title;

  /// The task [title] names, by its words there, whose sign stands beside them; null where it names none.
  final ({TaskProtection protection, String named})? titleTask;

  /// Shown at the end of the header, usually a count.
  final Widget? trailing;

  /// Shown before the title, usually a way back on a narrow window.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final scope = page ? PageExplanationScope.onHeadOf(context) : null;
    final head = Container(
      padding: EdgeInsets.fromLTRB(
        leading == null ? Space.normal : Space.tight,
        Space.small,
        Space.normal,
        Space.small,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        children: <Widget>[
          ?leading,
          Flexible(
            child: ProtectedWords(
              title,
              protection: titleTask?.protection,
              after: titleTask?.named,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (scope != null) PageExplanationButton(id: scope.id, settings: scope.settings),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
    if (scope == null || scope.parts.isEmpty) return head;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        head,
        PageExplanation(id: scope.id, settings: scope.settings, parts: scope.parts),
      ],
    );
  }
}

/// Gives a standalone pane its viewport, or lets a card use its page's scroll.
class PaneBody extends StatelessWidget {
  /// Chooses the containing page's scroll when embedded.
  const PaneBody({required this.embedded, required this.child, super.key});

  /// Whether the containing page supplies scrolling.
  final bool embedded;

  /// The pane's shrink-wrapped list when embedded, or its viewport otherwise.
  final Widget child;

  @override
  Widget build(BuildContext context) => embedded ? child : Expanded(child: child);
}

/// One piece of work, opened over the frame.
class WorkDetail extends StatelessWidget {
  /// Constructor taking the work and how to close it.
  const WorkDetail({
    required this.task,
    required this.held,
    required this.onClose,
    this.repository,
    this.handing,
    this.handIns,
    this.takingOut,
    this.fileCommands,
    this.machine = '',
    this.onStoreTheBuildsCredential,
    this.onOpenTheReview,
    this.backend,
    this.blockTasks,
    this.fleet,
    super.key,
  });

  /// What building blocks say of the task, or null in a window without blocks.
  final BlockTasks? blockTasks;

  /// The model of [machine], which says what it offers and what protection it lacks; null where this window does not
  /// watch it.
  final FleetModel? fleet;

  /// The name of the machine it runs on, as the window shows it.
  final String machine;

  /// Opens the review of the push the task has waiting; null where this window has none.
  final VoidCallback? onOpenTheReview;

  /// The connection to [machine], which lists the drafts the task showed; null where this window has none.
  final FleetBackend? backend;

  /// Runs on [machine] its command for the credential the task's builds wait for, in a terminal there, answering
  /// whether it ended without an error; null where this window does not reach that machine itself.
  final Future<bool> Function(MissingCredential missing)? onStoreTheBuildsCredential;

  /// A file being handed to work, or the last one, where this frame hands files in.
  final HandingIn? handing;

  /// What work of this name has been handed, asked when this opened.
  final HandInRecord? handIns;

  /// A file being taken out of work, or null where this frame takes none out.
  final TakingOut? takingOut;

  /// Handing a file to it and downloading one out of it, each a button here.
  final List<Command> Function()? fileCommands;

  /// What is open.
  final Task task;

  /// The repository it works in, or null where its machine names none.
  final String? repository;

  /// What it holds that never reached the gate, asked when this opened.
  final WorkHeld held;

  /// Closes it, leaving the selection where it was.
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge(<Listenable?>[held, handing, handIns, takingOut, blockTasks, fleet]),
    builder: (context, _) => _detail(context),
  );

  Widget _detail(BuildContext context) {
    // A container that is up with no helpers has lost its gate or its clearance watcher, and is
    // not the same thing as a healthy task. It is the one reading worth calling out here, on a
    // machine that has either.
    final ungated =
        task.running && task.helpers == 0 && (hasPart(fleet, MachinePart.gate) || hasPart(fleet, MachinePart.egress));
    final blockTask = BlockTask(machine: machine, project: task.project, name: task.name);
    final agent = fleet?.agentShown(task.agent) ?? task.agent;

    return Column(
      children: <Widget>[
        PaneHeader(
          page: true,
          title: task.shown,
          trailing: IconButton(icon: const Icon(Icons.close), tooltip: 'Close (Esc)', onPressed: onClose),
        ),
        ...blockTaskElements(blockTasks, blockTask, BlockSlot.pageHeader),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(Space.wide),
            children: <Widget>[
              // It scrolls with the page: a machine that lacks everything has more words than a low window has room for.
              ProtectionMark(
                key: const Key('work-protection'),
                fleet: fleet,
                machine: machine,
                own: OwnProtection.of(task),
                padding: const EdgeInsets.only(bottom: Space.wide),
              ),
              if (_files(context) case final rows when rows.isNotEmpty)
                ProjectPartsSection(key: const Key('task-files'), title: 'Files', rows: rows),
              // The container's name, here and only here: the heading is what a person calls it, and
              // the identity has to be somewhere — it is what every other call takes.
              if (task.shown != task.name) _Field(name: 'Its name', value: task.name),
              _Field(name: 'Project', value: task.project.isEmpty ? '—' : task.project),
              if (repository != null) _Field(name: 'Repository', value: repository!),
              _Field(name: 'Security class', value: task.securityClass.isEmpty ? '—' : task.securityClass),
              if (runtimeWords(task) case final words?)
                _Field(key: const Key('task-runtime'), name: 'Container runtime', value: words),
              _Field(name: 'Agent', value: task.agent.isEmpty ? '—' : agent),
              // Where its model traffic went, from the task's own record: what a person asks
              // afterwards, and the machine answers once rather than this end guessing.
              _Field(name: 'Provider', value: task.provider.isEmpty ? '—' : task.provider),
              // Absent from a machine that does not say, which is not the agent's own default.
              if (task.model case final model?)
                _Field(
                  name: 'Model',
                  value: model.isEmpty
                      ? 'its own default model'
                      : (task.modelLabel?.isNotEmpty ?? false)
                      ? '${task.modelLabel} ($model)'
                      : model,
                ),
              _Field(name: 'Mode', value: task.mode.wordsWith(task.agent.isEmpty ? 'the agent' : agent)),
              _Field(name: 'Branch', value: task.branch.isEmpty ? '—' : task.branch),
              // **Answered by the task, never joined.** `Task.name` is a container name and a
              // pending push carries a task name, and several containers over time share one
              // ref — so a client lining the two up would be right for at most one of them.
              //
              // An `online` task answers `0` and that is not a smaller number: nothing is ever
              // reviewed there, so it is a question the class does not have, and saying *nothing
              // is waiting* would imply somebody could be.
              // Only a task holding the right to push has a gate that takes anything; one whose machine did not say
              // its rights keeps the line, which is the machine's own count.
              if (hasPart(fleet, MachinePart.gate) && (task.mayPush ?? blockTasks?.mayPush(blockTask) ?? true))
                _Field(name: 'At the gate', value: task.atTheGate),
              ...blockTaskElements(blockTasks, blockTask, BlockSlot.detailFields),
              // What it was started with, as the machine recorded it: never derived here.
              _Field(
                key: const Key('task-workspace'),
                name: 'Workspace',
                value: workspaceWords(task, called: fleet?.calledIn(task.project)),
              ),
              _Field(key: const Key('task-equipment'), name: 'Equipment', value: equipmentWords(task)),
              _Field(key: const Key('task-rights'), name: 'Rights', value: rightsWords(task)),
              // **The other half of the same question, and it costs a call.** What is waiting at
              // the gate comes free with the task; what never reached it runs git inside the
              // container, so it is asked when this opens and never while drawing a list.
              //
              // Three answers rather than two: *holds nothing* and *nobody could look* are
              // different, and only one of them makes it safe to remove a task without asking.
              if (held.words(task.name).isNotEmpty) _Field(name: 'Never pushed', value: held.words(task.name)),
              _Field(name: 'Doing', value: task.endedForMemory ? task.endWords : task.activity.label),
              if (TaskSourcesView.shows(task))
                TaskSourcesView(
                  task: task,
                  machine: machine,
                  onStoreTheBuildsCredential: onStoreTheBuildsCredential,
                  onOpenTheReview: onOpenTheReview,
                ),
              // A checkout Porelo made is pushed nowhere itself, so without builds it has none to wait for.
              if (BuildsSaid.inTheDetail(task) case final lines
                  when lines.isNotEmpty && (task.checkoutMade == null || (task.builds?.isNotEmpty ?? false)))
                _Field(key: const Key('builds'), name: 'Builds', value: lines.join('\n')),
              // The sentence stands in the builds above; here the host's command for what they wait for.
              if (task.buildsCredential case final missing?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: Sizes.fieldName, bottom: Space.tight),
                  child: StoreTheBuildsCredential(
                    // Its own for each task, machine and need: what the command did for one is never another's.
                    key: ValueKey<(String, String, (String, String))>((machine, task.name, missing.identity)),
                    missing: missing,
                    machine: machine.isEmpty ? 'the machine' : machine,
                    onStore: onStoreTheBuildsCredential,
                  ),
                ),
              // Its own for each machine and task: a draft of one is never listed as another's.
              if (backend case final backend? when hasPart(fleet, MachinePart.drafts))
                TaskDraftsView(
                  key: ValueKey<(String, String)>((machine, task.name)),
                  backend: backend,
                  machine: machine,
                  task: task.name,
                ),
              if (task.takenDownByARestart) _Field(name: 'Why it is down', value: task.startDetail),
              // By name and destination, as the machine keeps them: never a token.
              if (task.credentials.isNotEmpty)
                _Field(
                  name: 'Credentials',
                  value: <String>[
                    for (final given in task.credentials.entries)
                      '${given.key} for ${given.value}, as PORELO_TOKEN_${Credential.variableOf(given.key)}'
                          '${_grantedBy(task.grants[given.key])}',
                  ].join('\n'),
                ),
              if (hasPart(fleet, MachinePart.egress))
                _Field(
                  name: 'Egress',
                  value: switch (task.clearance) {
                    'off' => 'nothing is enforcing it',
                    'prompt' => 'asks before letting anything new through',
                    'allow' => 'lets anything new through',
                    'deny' => 'refuses anything new without asking',
                    _ => 'not recorded',
                  },
                ),
              if (task.waitsForAnAnswer && task.waitingFor.isNotEmpty)
                _Field(name: 'Waiting on', value: task.waitingFor),
              _Field(name: 'For', value: howLong(task) ?? 'not recorded'),
              _Field(name: 'Runtime says', value: task.state),
              _Field(name: 'Helpers alive', value: '${task.helpers}'),
              if (task.helpersEndedWords case final said?) _Field(name: 'Helpers ended', value: said),
              if (task.prompt.isNotEmpty) _Field(name: 'Asked to', value: task.prompt),
              // **Where somebody asks what this agent was told, and the honest answer is "not
              // here".** Standing instructions live in the repository, checked in or not, and
              // Porelo does not know what they are called — `CLAUDE.md`, `AGENTS.md`, whatever an
              // agent invents next year — nor how a given agent combines several of them.
              //
              // A screen that guessed a set of filenames would answer *"no instructions"* with
              // confidence for a task that had them, which is worse than saying nothing.
              const _Field(name: 'Standing instructions', value: 'in the repository — nothing here has a view of them'),
              if (ungated) ...<Widget>[
                const SizedBox(height: Space.wide),
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: const Padding(
                    padding: EdgeInsets.all(Space.normal),
                    child: Text(
                      'This container is up with no helpers alive: its gate or its clearance '
                      'watcher is gone.',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

extension on WorkDetail {
  /// What was handed to the task, what is being downloaded out of it, and the buttons for both.
  List<Widget> _files(BuildContext context) => <Widget>[
    // Only of a task that has one, as the line of its repository.
    if (task.hostFolder case final folder? when folder.isNotEmpty)
      _Field(
        key: const Key('task-host-folder'),
        space: Space.small,
        name: 'Machine folder',
        value: folderShown(folder),
      ),
    // Absent from a machine without hand-in, rather than *nothing*: it cannot say.
    if (hasPart(fleet, MachinePart.handedIn) && (task.files != null || _sending(task) != null))
      _Field(
        key: const Key('handed-in'),
        space: Space.small,
        name: 'Handed in',
        value: <String>[
          ?_sending(task),
          if (task.files case final files?)
            if (files.isEmpty)
              'nothing, under /porelo/files'
            else
              for (final file in files) '${file.name}, ${HandingIn.inWords(file.bytes)}, ${handedInHow(file)}',
        ].join('\n'),
      ),
    if (handIns?.lines(task.name) case final lines? when lines.isNotEmpty)
      _Field(key: const Key('hand-in-record'), space: Space.small, name: 'Hand-in record', value: lines.join('\n')),
    if (takingOut?.comingFrom(task, backend) case final out?)
      _Field(
        key: const Key('taking-out'),
        space: Space.small,
        name: 'Downloading',
        value: '${out.name}: ${HandingIn.inWords(out.received)} of ${HandingIn.inWords(out.bytes)}',
      ),
    if (fileCommands?.call() case final commands? when commands.isNotEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.small),
        child: LayoutBuilder(
          builder: (context, room) => Wrap(
            spacing: Space.normal,
            runSpacing: Space.small,
            children: <Widget>[
              for (final command in commands) _fileButton(context, command, alone: room.maxWidth < Sizes.dialogMedium),
            ],
          ),
        ),
      ),
  ];

  /// The button of [command], with its sign and the `i` that explains it, and under it why it cannot be pressed: as wide
  /// as the button, so that the next one keeps its place, or as the card where it stands [alone] in its line.
  Widget _fileButton(BuildContext context, Command command, {required bool alone}) {
    final press = command.available ? command.run : null;
    final key = ValueKey<String>('detail ${command.id}');
    final why = switch (command.unavailable) {
      final why? => Padding(
        padding: const EdgeInsets.only(top: Space.tight),
        child: Text('Unavailable: $why', style: Theme.of(context).textTheme.bodySmall),
      ),
      null => null,
    };
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // Large letters wrap in the button rather than leave the card.
            Flexible(
              child: command.insecure
                  ? OutlinedButton.icon(
                      key: key,
                      onPressed: press,
                      icon: const PotentiallyInsecureSign(),
                      label: Text(command.label),
                    )
                  : OutlinedButton(key: key, onPressed: press, child: Text(command.label)),
            ),
            if (command.insecure)
              IconButton(
                key: const Key('task-download-why'),
                tooltip: 'Why this is potentially insecure',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.info_outline, size: Sizes.pageInfo),
                onPressed: () => unawaited(
                  showDialog<void>(context: context, builder: (context) => const _WhyADownloadIsInsecure()),
                ),
              ),
          ],
        ),
        if (why != null) alone ? why : _AsWideAsTheRest(child: why),
      ],
    );
    return alone ? column : IntrinsicWidth(child: column);
  }

  /// The file on its way to [task], as a line, or null when none is.
  String? _sending(Task task) {
    final going = handing;
    if (going == null || !going.busy || going.task != task.name) return null;
    return 'sending ${going.name}: ${HandingIn.inWords(going.received)} of '
        '${HandingIn.inWords(going.bytes)}';
  }
}

/// Who the task acts as for one credential, where a person granted it: as it stood at its start.
String _grantedBy(Authorization? grant) => grant == null
    ? ''
    : ', granted by ${grant.grantedBy.isEmpty ? 'an account not recorded' : grant.grantedBy}'
          '${grant.grantedAt.isEmpty ? '' : ' at ${grant.grantedAt}'}';

/// Asks for no width of its own, so that what stands above it says how wide both are.
class _AsWideAsTheRest extends SingleChildRenderObjectWidget {
  const _AsWideAsTheRest({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAsWideAsTheRest();
}

class _RenderAsWideAsTheRest extends RenderProxyBox {
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;
}

class _WhyADownloadIsInsecure extends StatelessWidget {
  const _WhyADownloadIsInsecure();

  @override
  Widget build(BuildContext context) => const ExplanationDialog(
    key: Key('task-download-explanation'),
    title: 'Why a file out of a task is potentially insecure',
    closeKey: Key('task-download-explanation-close'),
    parts: <({String title, String words})>[
      (
        title: 'Where it comes from',
        words:
            'The file comes out of the task, and nobody has reviewed it. It does not pass the gate, where work is '
            'otherwise reviewed before it leaves.',
      ),
      (
        title: 'What it can do',
        words:
            'The agent, or anything it loaded, may have made it to harm this computer. Saving it does not run it, but '
            'opening it may. Open it only if you trust it.',
      ),
      (title: 'Secrets in the file', words: 'It may hold secrets, such as keys, tokens or passwords.'),
    ],
  );
}

class _Field extends StatelessWidget {
  const _Field({required this.name, required this.value, this.space = Space.tight, super.key});

  /// The space above and below it, more between the lines of a card.
  final double space;

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: space),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: Sizes.fieldName,
          child: Text(name, style: Theme.of(context).textTheme.labelLarge),
        ),
        Expanded(child: SelectableText(value)),
      ],
    ),
  );
}

/// What the work is doing, in the space of a dot.
///
/// **`UNKNOWN` gets its own mark and is never drawn as idle.** It is the normal answer for a task
/// somebody attached a terminal to, and a state that is silently wrong is worse than one that
/// says it cannot see.
class ActivityMark extends StatelessWidget {
  /// Constructor taking what the work is doing and whether the container is up.
  const ActivityMark({required this.activity, required this.running, super.key});

  /// What the work is doing.
  final Activity activity;

  /// Whether the runtime says the container is up.
  final bool running;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (IconData icon, Color color) = switch (activity) {
      Activity.waiting => (Icons.pan_tool_outlined, scheme.error),
      Activity.working => (Icons.play_circle_outline, scheme.primary),
      Activity.idle => (Icons.pause_circle_outline, scheme.outline),
      Activity.atRest => (Icons.bedtime_outlined, scheme.primary),
      Activity.dead => (Icons.stop_circle_outlined, scheme.outlineVariant),
      // Its agent said it is done: at rest, whether or not its container is up.
      Activity.done => (Icons.check_circle_outline, scheme.outline),
      Activity.unknown => (Icons.help_outline, scheme.outline),
      // A value from a later release, or a task older than these fields. Fall back to the one
      // thing that has always been there rather than picking a meaning.
      _ => (running ? Icons.play_circle_outline : Icons.stop_circle_outlined, scheme.outlineVariant),
    };
    return Tooltip(
      message: activity.label,
      child: Icon(icon, size: Sizes.mark, color: color),
    );
  }
}

/// Asks what a piece of work should read as.
///
/// **A caption, never a rename.** The container name is the identity — what every other call
/// takes, and what the gate ref, the workspace and the log files are built from — so it is shown
/// here rather than edited, and emptying the box takes the caption away rather than storing
/// nothing under a name.
Future<String?> askWhatItReadsAs(BuildContext context, {required Task task}) => showDialog<String>(
  context: context,
  builder: (context) => _WhatItReadsAs(task: task),
);

class _WhatItReadsAs extends StatefulWidget {
  const _WhatItReadsAs({required this.task});

  final Task task;

  @override
  State<_WhatItReadsAs> createState() => _WhatItReadsAsState();
}

class _WhatItReadsAsState extends State<_WhatItReadsAs> {
  late final TextEditingController _caption = TextEditingController(text: widget.task.label);

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('What should this read as?'),
    content: SizedBox(
      width: Sizes.dialogSmall,
      child: FieldColumn(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'This only changes what ${widget.task.shown} is called in lists. Its own name stays: that is what every '
            'other action takes, and what you would type on the machine.',
            key: const Key('name-does-not-move'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          TextField(
            key: const Key('what-it-reads-as'),
            controller: _caption,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Reads as',
              hintText: 'schema migration, second attempt',
              helperText: 'Leave it empty to take the caption away.',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (typed) => onEnter(() => Navigator.of(context).pop(typed.trim())),
          ),
        ],
      ),
    ),
    actions: <Widget>[
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Leave it')),
      FilledButton(
        key: const Key('name-it'),
        onPressed: () => Navigator.of(context).pop(_caption.text.trim()),
        child: const Text('Use it'),
      ),
    ],
  );
}
