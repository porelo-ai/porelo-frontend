import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_backend.dart';
import '../app/lost_contact.dart';
import 'field_column.dart';
import 'dialog_scroll.dart';
import 'expandable_list_row.dart';
import 'filtered_list_section.dart';
import 'reading.dart';
import 'tokens.dart';

/// Shows the machine's destinations, and lets a person add, change and remove their own.
Future<void> showDestinations(BuildContext context, FleetBackend backend) => showDialog<void>(
  context: context,
  builder: (_) => DestinationsDialog(backend: backend),
);

/// The services a credential can be for, as the machine declares them.
///
/// **What a console can do, this can**: a destination is a file at the
/// machine, and here it is listed, written with a preview the machine answers first, and removed.
/// A packaged one cannot be changed or removed; one of the user's own can take its place.
class DestinationsDialog extends StatefulWidget {
  /// Constructor taking the machine to ask.
  const DestinationsDialog({
    required this.backend,
    this.embedded = false,
    this.answering = true,
    this.readAgain = 0,
    this.filter,
    super.key,
  });

  /// The page's filter, which narrows these rows as it narrows the page's others; embedded only.
  final TextEditingController? filter;

  /// The machine whose destinations these are.
  final FleetBackend backend;

  /// Shows the existing destination editor as a card in Credentials.
  final bool embedded;

  /// Whether its daemon connection is ready for calls.
  final bool answering;

  /// Changes when the containing page explicitly asks to read both credential cards again.
  final int readAgain;

  @override
  State<DestinationsDialog> createState() => _DestinationsDialogState();
}

class _DestinationsDialogState extends State<DestinationsDialog> {
  List<Destination>? _destinations;
  String? _problem;
  String? _said;

  /// The destination being written, or null while none is.
  _Draft? _draft;

  /// Puts [next] in place of the draft, disposing the one it replaces once the frame that still
  /// shows it is drawn.
  void _setDraft(_Draft? next) {
    final before = _draft;
    _draft = next;
    if (before != null && before != next) WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  @override
  void dispose() {
    _draft?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.answering) unawaited(_read());
  }

  @override
  void didUpdateWidget(DestinationsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.answering && (!oldWidget.answering || oldWidget.readAgain != widget.readAgain)) {
      unawaited(_read());
    }
  }

  Future<void> _read() => _asking(() async {
    final read = await widget.backend.destinations();
    if (mounted) setState(() => _destinations = read);
  });

  Future<void> _asking(Future<void> Function() action) async {
    if (!mounted) return;
    setState(() => _problem = null);
    try {
      await action();
    } on FeatureNotSupported {
      if (mounted) setState(() => _problem = 'This machine cannot list its destinations.');
    } on DaemonRefusal catch (refusal) {
      if (mounted) {
        setState(
          () => _problem = switch (refusal.name) {
            'DestinationRefused' => '${refusal.parameters['message'] ?? 'The machine refused it.'}',
            'NoSuchDestination' => 'There is no destination ${refusal.parameters['name'] ?? ''} on this machine.',
            _ => 'The machine refused it: ${refusal.name}.',
          },
        );
      }
    } on Disconnected catch (ex) {
      if (mounted) setState(() => _problem = lostContact(ex));
    } on Object catch (fault) {
      // Whatever went wrong ends the asking and is said, never a reading that does not stop.
      if (mounted) setState(() => _problem = 'It could not be asked: $fault');
    }
  }

  Future<void> _remove(Destination destination) => _asking(() async {
    final done = await widget.backend.removeDestination(destination.name);
    if (mounted) {
      setState(
        () => _said = done.removed
            ? 'Removed ${destination.name}: ${done.file} is gone.'
            : 'Nothing of your own was there to remove for ${destination.name}.',
      );
    }
    await _read();
  });

  @override
  Widget build(BuildContext context) {
    final destinations = _destinations;
    final text = Theme.of(context).textTheme;
    final draft = _draft;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'The services a credential can be for, beside the model providers: where requests go, '
          'and where the key goes in them. Each is a file on the machine.',
          style: text.bodySmall,
        ),
        const SizedBox(height: Space.small),
        if (_problem != null)
          Text(
            _problem!,
            key: const Key('destinations-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_said != null) Text(_said!, key: const Key('destinations-said')),
        if (_problem != null) TextButton(onPressed: () => unawaited(_read()), child: const Text('Try again')),
        if (destinations == null && _problem == null)
          widget.answering
              ? const Reading(words: 'Asking the machine which destinations this machine declares…')
              : const Text('The machine has not answered.'),
        if (destinations != null && destinations.isEmpty)
          const Text('No destination is declared on this machine.', key: Key('no-destinations')),
        for (final each in destinations ?? const <Destination>[]) _row(context, each),
        SizedBox(height: draft == null ? Space.small : Space.fieldGroup),
        if (draft == null)
          OutlinedButton.icon(
            key: const Key('add-destination'),
            onPressed: () => setState(() => _setDraft(_Draft())),
            icon: const Icon(Icons.add, size: Sizes.rowIcon),
            label: const Text('Add a destination'),
          )
        else
          _form(draft),
      ],
    );
    if (widget.embedded) {
      final filter = widget.filter;
      return ListenableBuilder(
        key: const Key('destinations-dialog'),
        listenable: filter ?? const AlwaysStoppedAnimation<double>(0),
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (destinations == null && _problem == null && widget.answering)
              const Reading(words: 'Asking the machine which destinations this machine declares…'),
            LeafRowsCard(
              title: 'Destinations',
              count: destinations == null ? 'not read' : '${destinations.length}',
              empty: Text(
                _problem != null || destinations == null
                    ? 'not read'
                    : destinations.isEmpty
                    ? 'No destination is declared on this machine.'
                    : 'Nothing matches.',
                key: destinations != null && destinations.isEmpty ? const Key('no-destinations') : null,
                style: text.bodySmall,
              ),
              children: <Widget>[
                for (final each in destinations ?? const <Destination>[])
                  if (filter == null || passesFilter(filter, '${each.name} ${each.label} ${each.upstream}'))
                    _leafRow(context, each),
              ],
            ),
            const SizedBox(height: Space.small),
            Text(
              'The services a credential can be for, beside the model providers: where requests go, '
              'and where the key goes in them. Each is a file on the machine.',
              style: text.bodySmall,
            ),
            if (_problem != null)
              Text(
                _problem!,
                key: const Key('destinations-problem'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_said != null) Text(_said!, key: const Key('destinations-said')),
            if (_problem != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => unawaited(_read()), child: const Text('Try again')),
              ),
            SizedBox(height: draft == null ? Space.small : Space.fieldGroup),
            if (draft == null)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('add-destination'),
                  onPressed: () => setState(() => _setDraft(_Draft())),
                  icon: const Icon(Icons.add, size: Sizes.rowIcon),
                  label: const Text('Add a destination'),
                ),
              )
            else
              _form(draft),
          ],
        ),
      );
    }
    return AlertDialog(
      key: const Key('destinations-dialog'),
      title: const Text('Destinations'),
      content: SizedBox(
        width: Sizes.dialog,
        child: DialogScroll(child: content),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('destinations-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }

  Widget _form(_Draft draft) => _DraftForm(
    draft: draft,
    backend: widget.backend,
    onWritten: (written) async {
      setState(() {
        _setDraft(null);
        _said = 'Written: ${written.name}, in ${written.file}.';
      });
      await _read();
    },
    onLeave: () => setState(() => _setDraft(null)),
  );

  /// What can be done with [each]; [onlyAsWide] for its width alone, with no key and nothing to press.
  Widget _acts(Destination each, {bool onlyAsWide = false}) => Wrap(
    spacing: Space.small,
    children: <Widget>[
      if (each.inForce)
        TextButton(
          key: onlyAsWide ? null : ValueKey<String>('change-destination ${each.name}'),
          onPressed: onlyAsWide ? null : () => setState(() => _setDraft(_Draft.of(each))),
          child: Text(each.packaged ? 'Put your own in its place' : 'Change it'),
        ),
      if (!each.packaged)
        TextButton(
          key: onlyAsWide ? null : ValueKey<String>('remove-destination ${each.name}'),
          onPressed: onlyAsWide ? null : () => unawaited(_remove(each)),
          child: const Text('Remove it'),
        ),
    ],
  );

  static String _stateOf(Destination each) => each.inForce ? 'in force' : 'not in force';

  /// One destination as a row of the page's list, its state as a chip.
  Widget _leafRow(BuildContext context, Destination each) {
    final text = Theme.of(context).textTheme;
    return LeafListRow(
      key: ValueKey<String>('destination ${each.name} ${each.packaged ? 'packaged' : 'own'}'),
      leading: const Icon(Icons.dns_outlined, size: Sizes.mark),
      title: each.label.isEmpty || each.label == each.name ? each.name : '${each.label} (${each.name})',
      state: _stateOf(each),
      ends: RowEnds(
        states: [for (final one in _destinations ?? const <Destination>[]) _stateOf(one)],
        actions: [for (final one in _destinations ?? const <Destination>[]) _acts(one, onlyAsWide: true)],
      ),
      subtitleMaxLines: null,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SelectableText(each.upstream, style: text.bodySmall),
          Text('The key goes ${each.keyGoes}.', style: text.bodySmall),
          SelectableText(each.file, style: text.bodySmall),
          if (each.packaged)
            Text(
              each.inForce
                  ? 'Installed by a package: it cannot be changed or removed here, only have one of '
                        'your own put in its place.'
                  : 'Installed by a package, and not in force: one of your own of the same name takes '
                        'its place.',
              key: ValueKey<String>('destination-packaged ${each.name}'),
              style: text.bodySmall,
            ),
        ],
      ),
      trailing: _acts(each),
    );
  }

  Widget _row(BuildContext context, Destination each) {
    final text = Theme.of(context).textTheme;
    return Card(
      key: ValueKey<String>('destination ${each.name} ${each.packaged ? 'packaged' : 'own'}'),
      child: Padding(
        padding: const EdgeInsets.all(Space.small),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              each.label.isEmpty || each.label == each.name ? each.name : '${each.label} (${each.name})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            SelectableText(each.upstream, style: text.bodySmall),
            Text('The key goes ${each.keyGoes}.', style: text.bodySmall),
            SelectableText(each.file, style: text.bodySmall),
            if (each.packaged)
              Text(
                each.inForce
                    ? 'Installed by a package: it cannot be changed or removed here, only have one of '
                          'your own put in its place.'
                    : 'Installed by a package, and not in force: one of your own of the same name takes '
                          'its place.',
                key: ValueKey<String>('destination-packaged ${each.name}'),
                style: text.bodySmall,
              ),
            Wrap(
              spacing: Space.small,
              children: <Widget>[
                if (each.inForce)
                  TextButton(
                    key: ValueKey<String>('change-destination ${each.name}'),
                    onPressed: () => setState(() => _setDraft(_Draft.of(each))),
                    child: Text(each.packaged ? 'Put your own in its place' : 'Change it'),
                  ),
                if (!each.packaged)
                  TextButton(
                    key: ValueKey<String>('remove-destination ${each.name}'),
                    onPressed: () => unawaited(_remove(each)),
                    child: const Text('Remove it'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What is being typed for a destination.
class _Draft {
  _Draft()
    : name = TextEditingController(),
      label = TextEditingController(),
      upstream = TextEditingController(),
      header = TextEditingController(text: 'Authorization'),
      prefix = TextEditingController(),
      query = TextEditingController();

  _Draft.of(Destination each)
    : name = TextEditingController(text: each.name),
      label = TextEditingController(text: each.label),
      upstream = TextEditingController(text: each.upstream),
      header = TextEditingController(text: each.authHeader),
      prefix = TextEditingController(text: each.authPrefix),
      query = TextEditingController(text: each.authQuery);

  final TextEditingController name;
  final TextEditingController label;
  final TextEditingController upstream;
  final TextEditingController header;
  final TextEditingController prefix;
  final TextEditingController query;

  /// Lets go of every field's controller.
  void dispose() {
    for (final field in <TextEditingController>[name, label, upstream, header, prefix, query]) {
      field.dispose();
    }
  }

  /// Everything typed, as one comparable value: a preview holds only for what it was asked about.
  String get typed =>
      <TextEditingController>[name, label, upstream, header, prefix, query].map((each) => each.text).join('\u0000');
}

/// Typing a destination, checked by the machine before anything is written.
class _DraftForm extends StatefulWidget {
  const _DraftForm({required this.draft, required this.backend, required this.onWritten, required this.onLeave});

  final _Draft draft;

  /// The machine whose destinations these are.
  final FleetBackend backend;
  final Future<void> Function(Destination written) onWritten;
  final VoidCallback onLeave;

  @override
  State<_DraftForm> createState() => _DraftFormState();
}

class _DraftFormState extends State<_DraftForm> {
  /// What the machine said to the last check, and for what was typed then.
  Destination? _previewed;
  String? _previewedFor;
  String? _refused;
  bool _busy = false;

  String? _or(TextEditingController field) => field.text.trim().isEmpty ? null : field.text.trim();

  Future<void> _write({required bool dryRun}) async {
    final draft = widget.draft;
    setState(() {
      _busy = true;
      _refused = null;
    });
    try {
      final done = await widget.backend.writeDestination(
        name: draft.name.text.trim(),
        upstream: draft.upstream.text.trim(),
        label: _or(draft.label),
        authHeader: _or(draft.header),
        // Never trimmed: the space after "Bearer" is part of what goes before the key.
        authPrefix: draft.prefix.text.isEmpty ? null : draft.prefix.text,
        authQuery: _or(draft.query),
        dryRun: dryRun,
      );
      if (dryRun) {
        if (mounted) {
          setState(() {
            _previewed = done.destination;
            _previewedFor = draft.typed;
          });
        }
      } else {
        await widget.onWritten(done.destination);
      }
    } on DaemonRefusal catch (refusal) {
      if (mounted) {
        setState(() {
          _previewed = null;
          _refused = refusal.name == 'DestinationRefused'
              ? '${refusal.parameters['message'] ?? 'The machine refused it.'}'
              : 'The machine refused it: ${refusal.name}.';
        });
      }
    } on Disconnected catch (ex) {
      if (mounted) setState(() => _refused = lostContact(ex));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final previewed = _previewed;
    // Written only what the machine read back just now, and nothing typed since.
    final current = previewed != null && _previewedFor == draft.typed;
    Widget field(Key key, String label, TextEditingController controller) => TextField(
      key: key,
      controller: controller,
      decoration: InputDecoration(labelText: label),
      onChanged: (_) => setState(() {}),
    );
    return FieldColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        field(const Key('destination-name'), 'Name', draft.name),
        field(const Key('destination-label'), 'What to call it (optional)', draft.label),
        field(const Key('destination-upstream'), 'Where requests go, https://…', draft.upstream),
        field(const Key('destination-header'), 'The header the key goes in', draft.header),
        field(const Key('destination-prefix'), 'Text before the key in it (optional)', draft.prefix),
        field(const Key('destination-query'), 'Or the URL parameter it goes in instead (optional)', draft.query),
        if (_busy) const Text('Asking the machine to check or write this destination… Any failure will appear here.'),
        if (_refused != null)
          Text(
            _refused!,
            key: const Key('destination-refused'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (current)
          Text(
            'The machine would read it back as ${previewed.upstream}, the key ${previewed.keyGoes}.',
            key: const Key('destination-previewed'),
          ),
        Wrap(
          spacing: Space.small,
          children: <Widget>[
            OutlinedButton(
              key: const Key('check-destination'),
              onPressed: _busy ? null : () => unawaited(_write(dryRun: true)),
              child: const Text('Check it'),
            ),
            FilledButton(
              key: const Key('write-destination'),
              onPressed: _busy || !current ? null : () => unawaited(_write(dryRun: false)),
              child: const Text('Write it'),
            ),
            TextButton(key: const Key('leave-destination'), onPressed: widget.onLeave, child: const Text('Leave it')),
          ],
        ),
      ],
    );
  }
}
