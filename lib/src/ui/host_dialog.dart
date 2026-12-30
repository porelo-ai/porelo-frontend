import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_host/porelo_host.dart' show rootStillClosed;

import '../app/host_runs.dart';
import '../app/host_access.dart';
import '../app/machines.dart';
import '../app/session.dart';
import '../app/settings.dart';
import 'command_to_copy.dart';
import 'following_output.dart';
import 'host_preparation_settings.dart' show hostFeaturesInWords;
import 'tokens.dart';
import 'dialog_scroll.dart';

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
    machines: machines,
    settings: settings,
    hostRuns: hostRuns,
    existingRun: run,
    onEnterKeyAgain: onEnterKeyAgain,
  ),
);

/// A preparation's protocol, opened from its row.
class HostDialog extends StatefulWidget {
  /// Shows [existingRun], whose owner goes on when this closes.
  const HostDialog({
    required this.machines,
    required this.existingRun,
    this.settings,
    this.hostRuns,
    this.onEnterKeyAgain,
    super.key,
  });

  /// Opens the setup wizard at the key for a run refused for its key; this dialog closes first. Null offers nothing.
  final void Function(HostPreparation run)? onEnterKeyAgain;

  /// The watched machine list.
  final Machines machines;

  /// The store of kept setups.
  final Settings? settings;

  /// The setup owner, retained when this dialog closes.
  final HostRuns? hostRuns;

  /// The public protocol opened from its row.
  final HostPreparation existingRun;

  @override
  State<HostDialog> createState() => _HostDialogState();
}

class _HostDialogState extends State<HostDialog> {
  final _scroll = ScrollController();
  String? _problem;
  final _problemShown = GlobalKey();
  String? _problemBroughtIntoView;
  Settings get _settings => widget.settings ?? widget.machines.settings;

  String _setTo(HostUpRecord record) => hostFeaturesInWords(record.preparationSettings);

  @override
  void initState() {
    super.initState();
    // Root's bootstrap line names the card key, so it is shown only once the identity was read again.
    final access = widget.hostRuns?.hostAccess;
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
  String? _rootCommandAgain(HostAccess? access, HostPreparation run) {
    if (access == null || _readingAccess || !_proven) return null;
    if (!(run.problem ?? _problem ?? '').contains(rootStillClosed)) return null;
    try {
      return access.bootstrapCommand();
    } on HostAccessRefused {
      return null;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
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
    final record = _settings.hostUp(run.project) ?? run.record;
    final access = widget.hostRuns?.hostAccess;
    _bringProblemIntoView();
    return AlertDialog(
      // Anchored above, so a form or a list growing below moves nothing a person is reading or about to click.
      alignment: Alignment.topCenter,
      title: Text(run.name),
      content: SizedBox(
        width: Sizes.dialog,
        // A long list of holders or blockers scrolls, with a sign that more stands below, in a short window.
        child: DialogScroll(
          controller: _scroll,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A host set up already: what it was set to, which this dialog changes no more.
              if (record.preparedHost != null) Text(key: const Key('host-choices'), _setTo(record)),
              // The run stopped on the very command it asked for: it is shown again, above the words that say so.
              if (_rootCommandAgain(access, run) case final command?) ...[
                const Text('Run it on the server, logged in with your provider’s first login, not on this computer:'),
                CommandToCopy(command: command, textKey: const Key('preparation-root-command')),
                if (_problem == null && run.problem != null) Text(run.problem!),
              ],
              if (_problem != null) Text(_problem!, key: _problemShown),
              // Reopened from its row: what stopped it stands above the protocol, with ssh's own line.
              if (_problem == null && (widget.hostRuns?.mayStartOver(run) ?? false))
                Text(run.problem!, key: const Key('preparation-key-refused')),
              // Any other stop, a start refused before its command ran among them, says itself above the protocol.
              if (_problem == null &&
                  run.problem != null &&
                  !run.running &&
                  _rootCommandAgain(access, run) == null &&
                  !(widget.hostRuns?.mayStartOver(run) ?? false))
                Text(run.problem!, key: const Key('preparation-problem')),
              if (record.preparedHost != null) const PreparedHostPanel(),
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
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        if (widget.hostRuns?.mayStartOver(run) ?? false)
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
        else if (!run.ready && !run.running)
          FilledButton(
            onPressed: () async {
              setState(() => _problem = null);
              await widget.hostRuns?.resume(run);
              if (mounted) setState(() => _problem = run.problem);
            },
            child: const Text('Prepare the machine again'),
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
