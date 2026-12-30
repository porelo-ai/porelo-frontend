import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_host/porelo_host.dart' show HostPreparationSettings;

import '../app/machine_page.dart';
import '../app/settings.dart';
import 'field_column.dart';
import 'dialog_scroll.dart';
import 'host_preparation_settings.dart';
import 'how_long.dart';
import 'tokens.dart';

/// Shows how a machine is reached, its version and when it was read: what a page that is looked at, or shown to
/// somebody, does not say by itself.
Future<void> openMachineDetails(
  BuildContext context, {
  required MachinePageModel page,
  required Settings? settings,
}) async {
  final explain = await showDialog<bool>(
    context: context,
    builder: (context) => _MachineDetails(page, explained: settings != null),
  );
  if (explain ?? false) settings?.setExplanationOpen('machine', open: true);
}

class _MachineDetails extends StatelessWidget {
  const _MachineDetails(this.page, {required this.explained});

  final MachinePageModel page;
  final bool explained;

  static String _since(DateTime at, String otherwise) {
    final ago = howLongSince(at);
    return ago == null ? otherwise : '$ago ago';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return AlertDialog(
      key: const Key('machine-details'),
      title: Text('Details of ${page.name}'),
      content: SizedBox(
        width: Sizes.dialogMedium,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final detail in page.details)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.small),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: Sizes.detailLabel,
                        child: Text(detail.label, style: muted),
                      ),
                      const SizedBox(width: Space.normal),
                      Expanded(
                        child: SelectableText(
                          detail.at == null ? detail.value : _since(detail.at!, detail.value),
                          key: ValueKey('machine-detail ${detail.label}'),
                          style: detail.code ? const TextStyle(fontFamily: 'monospace') : null,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (explained)
          TextButton(
            key: const ValueKey('explanation-open machine'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('What this page is'),
          ),
        FilledButton(
          key: const Key('machine-details-close'),
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// Asks before a ready host's setup runs again, which changes what is installed there, then runs it for the number of
/// people given there, first the kept [people]; null leaves the number to the host.
Future<void> askToRunSetupAgain(
  BuildContext context, {
  required String host,
  required int? people,
  required ValueChanged<int?> run,
}) async {
  final given = await showDialog<({int? people})>(
    context: context,
    builder: (_) => _SetupAgainQuestion(host: host, people: people),
  );
  if (given != null) run(given.people);
}

class _SetupAgainQuestion extends StatefulWidget {
  const _SetupAgainQuestion({required this.host, required this.people});

  final String host;
  final int? people;

  @override
  State<_SetupAgainQuestion> createState() => _SetupAgainQuestionState();
}

class _SetupAgainQuestionState extends State<_SetupAgainQuestion> {
  late final _people = TextEditingController(text: widget.people?.toString() ?? '');
  String? _refused;

  void _run() {
    try {
      final read = HostPreparationSettings.read({
        if (_people.text.trim() case final typed when typed.isNotEmpty) 'people': int.tryParse(typed) ?? typed,
      });
      Navigator.of(context).pop((people: read.people));
    } on FormatException catch (error) {
      setState(() => _refused = error.message);
    }
  }

  @override
  void dispose() {
    _people.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('setup-again-question'),
    title: Text('Run the setup of ${widget.host} again?'),
    content: SizedBox(
      width: Sizes.dialogMedium,
      child: DialogScroll(
        child: FieldColumn(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'It goes through every step of its setup once more and brings the host to it as it is now. Its projects, '
              'its work and its vault stay. It goes on if you leave the page.',
            ),
            TextField(
              key: const Key('host-setting people'),
              controller: _people,
              decoration: InputDecoration(
                labelText: hostPeopleField.label,
                helperText: hostPeopleField.help,
                errorText: _refused,
              ),
              onChanged: (_) {
                // What was refused is no longer what the field holds.
                if (_refused != null) setState(() => _refused = null);
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Not now')),
      FilledButton(key: const Key('setup-again-yes'), onPressed: _run, child: const Text('Run it again')),
    ],
  );
}
