import 'package:flutter/material.dart';

import '../../app/attention.dart';
import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/organization_source.dart';
import '../../app/machines.dart';
import '../projects_page.dart';
import '../shell_services.dart';
import 'explained.dart';

/// Every project on every machine, and the ways to set one up: setting up, out of the daily way. The organization's
/// list where one is read, with the way back to it where a project is opened from there; else today's list of a
/// machine's projects.
class MyProjectsPage extends StatelessWidget {
  /// Constructor taking what the page reads and what it opens.
  const MyProjectsPage({
    required this.services,
    required this.attention,
    required this.organization,
    required this.organizationProjectOpen,
    required this.opened,
    required this.organizationProjects,
    required this.onProject,
    required this.menuFor,
    required this.waits,
    super.key,
  });

  /// What the page renders: the machines, the notifications, the settings.
  final ShellServices services;

  /// What waits on a person, which the machines' list follows.
  final Attention attention;

  /// The organization this computer reads, or null where there is none.
  final Organization? organization;

  /// Whether a project of the organization is open, so its page shows without the words about the list.
  final bool organizationProjectOpen;

  /// What is open over the frame, or null when nothing is.
  final Widget? Function() opened;

  /// The organization's projects, or the page of the one open.
  final Widget Function(Organization organization) organizationProjects;

  /// Opens the page of a machine's project.
  final void Function(Machine machine, String project) onProject;

  /// The menu of a project's row.
  final List<Command> Function(Machine machine, ProjectOnScreen project) menuFor;

  /// Why a project's work waits, or null.
  final String? Function(Machine machine, ProjectOnScreen project) waits;

  Widget _explained(Widget page) => ExplainedPage(
    id: 'projects',
    title: 'My projects',
    settings: services.settings,
    parts: const <({String title, String words})>[
      (
        title: 'What is in My projects?',
        words: 'How work runs: its repositories, who reviews what it pushes, whom it may talk to.',
      ),
    ],
    page: page,
  );

  @override
  Widget build(BuildContext context) {
    final organization = this.organization;
    return opened() ??
        (organization == null
            ? null
            : organizationProjectOpen
            ? organizationProjects(organization)
            : _explained(organizationProjects(organization))) ??
        _explained(
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              attention,
              services.notifications,
              for (final machine in services.machines.all) ?services.machines.watching(machine),
            ]),
            builder: (context, _) => ProjectsPage(
              machines: services.machines,
              muted: services.notifications.muted,
              highlight: services.shell.highlight,
              onShown: services.shell.shown,
              onProject: onProject,
              menuFor: menuFor,
              waits: waits,
            ),
          ),
        );
  }
}
