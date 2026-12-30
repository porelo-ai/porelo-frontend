import 'package:material_ui/material_ui.dart';

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../projects_page.dart';
import '../shell_services.dart';
import 'explained.dart';

/// The person's own projects, for everybody alike: those of an organization stand under Organizations.
class MyProjectsPage extends StatelessWidget {
  /// Constructor taking what the page reads and what it opens.
  const MyProjectsPage({
    required this.services,
    required this.organization,
    required this.opened,
    required this.onProject,
    required this.menuFor,
    super.key,
  });

  /// What the page renders: the machines, the settings.
  final ShellServices services;

  /// The organization this computer reads, or null where there is none.
  final Organization? organization;

  /// What is open over the frame, or null when nothing is.
  final Widget? Function() opened;

  /// Opens the page of a machine's project.
  final void Function(Machine machine, String project) onProject;

  /// The menu of a project's row.
  final List<Command> Function(Machine machine, ProjectOnScreen project) menuFor;

  @override
  Widget build(BuildContext context) =>
      opened() ??
      ExplainedPage(
        id: 'projects',
        title: 'My projects',
        settings: services.settings,
        parts: const <({String title, String words})>[
          (
            title: 'What is in My projects?',
            words:
                'Your own projects, in no organization, each on the one machine it lies on. The projects of an '
                'organization stand under Organizations.',
          ),
        ],
        // The machines first: which of them are watched changes too, and each one watched is then followed.
        page: ListenableBuilder(
          listenable: Listenable.merge(<Listenable?>[services.machines, organization]),
          builder: (context, _) => ListenableBuilder(
            listenable: Listenable.merge(<Listenable?>[
              for (final machine in services.machines.all) services.machines.watching(machine),
            ]),
            builder: (context, _) => ProjectsPage(
              machines: services.machines,
              organization: organization,
              onProject: onProject,
              menuFor: menuFor,
            ),
          ),
        ),
      );
}
