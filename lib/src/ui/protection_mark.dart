import 'package:material_ui/material_ui.dart';

import '../app/fleet_model.dart';
import '../app/protections.dart';
import 'tokens.dart';

const _sign = Icons.gpp_maybe_outlined;

/// The mark of a task that runs with less protection, or whose machine lacks one: a sign with the missing ones in
/// words, or the sign alone where the words stand close by or there is no room, which then says them as its tooltip.
///
/// It says what the task itself lacks, as its machine recorded it, and below that what the machine lacks now, no
/// sentence twice. Draws nothing where neither lacks any, and nothing of a machine that never said.
class ProtectionMark extends StatelessWidget {
  /// The sign and its words; [color] is the words' on a ground of its own, such as a console's.
  const ProtectionMark({
    required this.fleet,
    required this.machine,
    this.own,
    this.color,
    this.padding = EdgeInsets.zero,
    super.key,
  }) : _signAlone = false;

  /// The sign alone.
  const ProtectionMark.sign({
    required this.fleet,
    required this.machine,
    this.own,
    this.padding = const EdgeInsets.only(left: Space.small),
    super.key,
  }) : color = null,
       _signAlone = true;

  /// The machine's model; null where it is not watched, of which nothing is said.
  final FleetModel? fleet;

  /// The machine's name as the window shows it.
  final String machine;

  /// What is said of the task the mark stands at; null where it stands at no one task.
  final OwnProtection? own;

  /// The color of the words, where not the window's own; the sign has its own everywhere.
  final Color? color;

  /// Around the mark, and gone with it.
  final EdgeInsetsGeometry padding;

  final bool _signAlone;

  @override
  Widget build(BuildContext context) {
    final fleet = this.fleet;
    return ListenableBuilder(
      listenable: Listenable.merge([fleet]),
      builder: (context, _) {
        final said = own?.sentences ?? const <String>{};
        final missing = [
          for (final sentence in missingProtections(fleet?.capabilities))
            if (!said.contains(sentence)) sentence,
        ];
        final words = [
          ?own?.words,
          if (missing.isNotEmpty) '${protectionMissingOn(machine)}: ${missing.join(' ')}',
        ].join('\n');
        if (words.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final sign = Icon(_sign, size: Sizes.rowIcon, color: StateColours.of(theme.colorScheme).waiting);
        return Padding(
          padding: padding,
          child: _signAlone
              ? Tooltip(key: const Key('protection-sign'), message: words, child: sign)
              : Row(
                  key: const Key('protection-mark'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(child: sign),
                    const SizedBox(width: Space.normal),
                    Expanded(
                      child: Text(
                        words,
                        style: theme.textTheme.bodySmall?.copyWith(color: color ?? theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

/// The part of a machine's page that lists what its Porelo does not protect a task with, a line each, and the words it
/// names that this window does not know. Draws nothing where there is neither.
class MachineProtections extends StatelessWidget {
  /// Constructor taking the machine's model, its name, and whether what it said is [old].
  const MachineProtections({required this.fleet, required this.machine, required this.old, super.key});

  /// The machine's model.
  final FleetModel fleet;

  /// The machine's name as the window shows it.
  final String machine;

  /// Whether the machine does not answer now.
  final bool old;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: fleet,
    builder: (context, _) {
      final missing = missingProtections(fleet.capabilities);
      final unknown = unknownProtections(fleet.capabilities);
      if (missing.isEmpty && unknown.isEmpty) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
      return Padding(
        padding: const EdgeInsets.only(top: Space.card),
        child: Container(
          key: const Key('machine-protections'),
          padding: const EdgeInsets.symmetric(horizontal: Space.card, vertical: Space.wide),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(Radii.medium),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                missing.isEmpty ? 'Protection on $machine' : protectionMissingOn(machine),
                style: theme.textTheme.titleMedium,
              ),
              if (old)
                Text('Last known. It may have changed since.', key: const Key('machine-protections-old'), style: muted),
              for (final sentence in missing)
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Icon(_sign, size: Sizes.rowIcon, color: StateColours.of(scheme).waiting),
                      ),
                      const SizedBox(width: Space.small),
                      Expanded(child: Text(sentence, style: theme.textTheme.bodyMedium)),
                    ],
                  ),
                ),
              if (missing.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  // The machine leaves out one it could not check in time too, and does not say which.
                  child: Text('A protection the machine could not check in time is listed here too.', style: muted),
                ),
              if (unknown.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  child: Text(
                    'It also names ${unknown.join(', ')}, which this window does not know.',
                    key: const Key('machine-protections-unknown'),
                    style: muted,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
