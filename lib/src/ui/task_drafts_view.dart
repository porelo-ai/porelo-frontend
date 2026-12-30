import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/desk.dart';
import '../app/drafts.dart';
import '../app/fleet_backend.dart';
import '../app/hand_in.dart' show HandingIn;
import '../app/shown_text.dart';
import 'draft_picture.dart';
import 'tokens.dart';

/// The side of a draft's preview.
const draftPreviewExtent = 72.0;

/// The most characters of the name a task gave a draft shown: it is display text, never a path.
const _mostNameCharacters = 128;

/// The section Drafts of a task's page: what the task showed its person, newest first, each opened with one click in
/// the person's own image viewer. **Not there until a draft has arrived**, nor on a machine that hands none out.
class TaskDraftsView extends StatefulWidget {
  /// Takes the task's machine and name; [desk] is the computer's unless a test gives its own.
  const TaskDraftsView({required this.backend, required this.machine, required this.task, this.desk, super.key});

  /// The machine's connection.
  final FleetBackend backend;

  /// The machine's name, as the window shows it.
  final String machine;

  /// The task's name.
  final String task;

  /// Where copies are kept and how they are opened.
  final Desk? desk;

  @override
  State<TaskDraftsView> createState() => _TaskDraftsViewState();
}

class _TaskDraftsViewState extends State<TaskDraftsView> {
  late TaskDrafts _drafts;

  @override
  void initState() {
    super.initState();
    _drafts = _follow();
  }

  TaskDrafts _follow() => TaskDrafts(
    backend: widget.backend,
    machine: widget.machine,
    task: widget.task,
    onDesk: widget.desk,
    drawingAsPng: svgAsPng,
  )..start();

  @override
  void didUpdateWidget(TaskDraftsView old) {
    super.didUpdateWidget(old);
    if (old.backend != widget.backend || old.machine != widget.machine || old.task != widget.task) {
      _drafts.dispose();
      _drafts = _follow();
    }
  }

  @override
  void dispose() {
    _drafts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _drafts, builder: (context, _) => _section());

  Widget _section() {
    final drafts = _drafts.drafts;
    final stopped = _drafts.stopped;
    if (_drafts.unsupported || (drafts.isEmpty && stopped == null)) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: const Key('task-drafts'),
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('Drafts', style: text.labelLarge),
          if (stopped != null) ...<Widget>[
            Text(
              stopped,
              key: const Key('drafts-stopped'),
              style: text.bodySmall?.copyWith(color: scheme.error),
            ),
            TextButton(key: const Key('drafts-again'), onPressed: _drafts.start, child: const Text('Try again')),
          ],
          for (final draft in drafts) _row(draft),
        ],
      ),
    );
  }

  Widget _row(ShownDraft draft) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final copy = _drafts.copyOf(draft.number);
    // A small draft is read once for its preview, and a click takes the same; a large one is read when it is opened.
    if (copy == null && TaskDrafts.previewed(draft) && !_drafts.readingOf(draft.number)) {
      unawaited(_drafts.fetch(draft));
    }
    final problem = _drafts.openingProblemOf(draft.number) ?? copy?.problem;
    // A row whose read or opening failed reads its draft again when it is clicked.
    final opens = draft.known;
    final name = oneLineShown(draft.name, most: _mostNameCharacters);
    return Padding(
      key: ValueKey<String>('draft ${draft.number}'),
      padding: const EdgeInsets.only(top: Space.tight),
      child: InkWell(
        onTap: opens ? () => unawaited(_drafts.open(draft)) : null,
        child: Padding(
          padding: const EdgeInsets.all(Space.tight),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox.square(dimension: draftPreviewExtent, child: _preview(draft, copy)),
              const SizedBox(width: Space.small),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      draftFacts(draft),
                      key: ValueKey<String>('draft-facts ${draft.number}'),
                      style: text.bodyMedium,
                    ),
                    if (name.trim().isNotEmpty)
                      Text(name, key: ValueKey<String>('draft-name ${draft.number}'), style: text.bodySmall),
                    if (problem != null) ...<Widget>[
                      Text(
                        problem,
                        key: ValueKey<String>('draft-problem ${draft.number}'),
                        style: text.bodySmall?.copyWith(color: scheme.error),
                      ),
                      if (opens) Text('Click to read it again.', style: text.bodySmall),
                    ] else if (opens)
                      Text('Click to open it in your image viewer.', style: text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview(ShownDraft draft, DraftCopy? copy) {
    final bytes = copy?.bytes;
    if (!draft.known || copy?.problem != null) return const Icon(Icons.broken_image_outlined);
    if (bytes == null && !TaskDrafts.previewed(draft)) return const Icon(Icons.image_outlined);
    if (bytes == null) {
      return const Center(
        child: SizedBox.square(
          dimension: Sizes.operationSpinner,
          child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
        ),
      );
    }
    return DraftPicture(
      kind: draft.kind,
      bytes: bytes,
      width: draft.width,
      height: draft.height,
      extent: draftPreviewExtent,
    );
  }
}

/// A draft's number, kind, size, pixels and time on one line.
String draftFacts(ShownDraft draft) => <String>[
  '#${draft.number}',
  draft.known ? draft.kind.toUpperCase() : 'a kind this window does not know (${oneLineShown(draft.kind, most: 20)})',
  HandingIn.inWords(draft.size),
  if ((draft.width, draft.height) case (final width?, final height?)) '$width × $height',
  _whenShown(draft.at),
].join(' · ');

/// When the machine kept it, as this computer's local time, or that it did not say.
String _whenShown(String at) {
  final when = DateTime.tryParse(at)?.toLocal();
  if (when == null) return 'time not given';
  String two(int value) => value.toString().padLeft(2, '0');
  return '${when.year}-${two(when.month)}-${two(when.day)} ${two(when.hour)}:${two(when.minute)}';
}
