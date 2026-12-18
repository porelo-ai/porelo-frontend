import 'dart:async';

import 'package:flutter/material.dart';

import '../app/machine_page.dart';
import '../app/settings.dart';
import 'dialog_scroll.dart';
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

/// Asks before a ready host's setup runs again, which changes what is installed there, then runs it.
Future<void> askToRunSetupAgain(BuildContext context, {required String host, required VoidCallback run}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('setup-again-question'),
      title: Text('Run the setup of $host again?'),
      content: const SizedBox(
        width: Sizes.dialogMedium,
        child: Text(
          'It goes through every step of its setup once more and brings the host to it as it is now. Its projects, '
          'its work and its vault stay. It goes on if you leave the page.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
        FilledButton(
          key: const Key('setup-again-yes'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Run it again'),
        ),
      ],
    ),
  );
  if (yes ?? false) run();
}
