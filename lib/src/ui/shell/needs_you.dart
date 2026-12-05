import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/attention.dart';
import '../../app/commands.dart';
import '../../app/machines.dart';
import '../../app/host_forge_token.dart';
import '../../app/organization_source.dart';
import '../attention_view.dart';
import '../organization_dialogs.dart';
import '../shell_services.dart';
import 'explained.dart';

/// What needs a person. A tile leads to where its work lives.
class NeedsYouPage extends StatelessWidget {
  /// Constructor taking what the page reads and the places and actions its tiles lead to.
  const NeedsYouPage({
    required this.services,
    required this.attention,
    required this.organization,
    required this.lead,
    required this.listFocus,
    required this.forgeTokens,
    required this.opened,
    required this.unlockFor,
    required this.openVaultFor,
    required this.whyNoRemoval,
    required this.tileActions,
    required this.onGiveToken,
    required this.onOpenHost,
    required this.onRemoveProject,
    required this.onGoToWork,
    required this.onReadLog,
    required this.onReview,
    super.key,
  });

  /// What the page renders: the machines, the place, the operations.
  final ShellServices services;

  /// What waits on a person.
  final Attention attention;

  /// The organization this computer reads, or null where there is none.
  final Organization? organization;

  /// The row a block asked the page to bring to the top.
  final ValueNotifier<String?> lead;

  /// What the list's focus is held by, so the keyboard can be given back to it.
  final FocusNode listFocus;

  /// Stores a forge token a host says is missing.
  final HostForgeTokens forgeTokens;

  /// What is open over the frame, or null when nothing is.
  final Widget? Function() opened;

  /// What unlocks the vault of a machine, or null where nothing here can.
  final VoidCallback? Function(Machine machine) unlockFor;

  /// What opens the vault a machine's read of its pull requests found shut, or null.
  final VoidCallback? Function(Machine machine) openVaultFor;

  /// Why a project cannot be removed, or null where it can.
  final String? Function(Machine machine, String project) whyNoRemoval;

  /// The actions of a tile.
  final List<Command> Function(Tile tile) tileActions;

  /// Gives a host the token it waits for, from the page of that machine.
  final void Function(String host) onGiveToken;

  /// Opens the run preparing a project's host.
  final void Function(String project) onOpenHost;

  /// Asks what removing a project would take.
  final void Function(Machine machine, Project project) onRemoveProject;

  /// Goes to where a tile's work lives.
  final void Function(Tile tile) onGoToWork;

  /// Opens a log of a tile's work.
  final void Function(Tile tile) onReadLog;

  /// Opens the gate of a tile's work.
  final void Function(Tile tile) onReview;

  @override
  Widget build(BuildContext context) {
    final opened = this.opened();
    if (opened != null) return opened;
    return ExplainedPage(
      id: 'needs-you',
      title: 'Needs you',
      settings: services.settings,
      parts: const <({String title, String words})>[
        (
          title: 'What is Needs you?',
          words: 'What waits for a person: questions, reviews and work that stopped. Nothing else asks for your attention.',
        ),
      ],
      page: Focus(
        focusNode: listFocus,
        child: AttentionView(
          onOpened: () {
            for (final machine in services.machines.all) {
              services.machines.watching(machine)?.mailboxes.askAgain();
              services.machines.watching(machine)?.pullRequests.askAgain();
            }
          },
          attention: attention,
          lead: lead,
          onCreateRepository: (project) {
            if (organization case final organization?) {
              unawaited(
                showDialog<void>(context: context, builder: (_) => CreateRepositoryDialog(organization, project)),
              );
            }
          },
          onGiveToken: onGiveToken,
          onOpenHost: onOpenHost,
          unlockFor: unlockFor,
          forgeTokens: forgeTokens,
          openVaultFor: openVaultFor,
          onRemoveProject: onRemoveProject,
          whyNoRemoval: whyNoRemoval,
          onDecide: (tile, prompt, {required allow}) =>
              tile.fleet.clearance.decide(tile.fleet.backend, prompt, allow: allow),
          onOpenOperation: (operation) => services.shell.openOperation(operation.id),
          actionsFor: tileActions,
          onSelect: onGoToWork,
          onReadLog: onReadLog,
          onReview: onReview,
        ),
      ),
    );
  }
}
