import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show defaultProject;

import '../lift_stop_button.dart';
import '../../app/commands.dart';
import '../../app/machine_functions.dart';
import '../../app/machines.dart';
import '../../app/fleet_model.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../block_shell.dart';
import '../organization_page.dart';
import '../shell_services.dart';
import '../tokens.dart';
import '../window_size.dart';
import 'options_menu.dart';

/// Where you are, and what belongs to no machine: the finder, another machine, options, about.
class ShellAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Constructor taking what the bar reads and the actions it offers.
  const ShellAppBar({
    required this.size,
    required this.commands,
    required this.services,
    required this.fleet,
    required this.organization,
    required this.blocks,
    required this.hasMachineAdmins,
    required this.menuFocus,
    required this.optionsFocus,
    required this.firstChoiceFocus,
    required this.onOpenMenu,
    required this.onOpenFinder,
    required this.onAddMachine,
    required this.onShowAbout,
    super.key,
  });

  /// How wide the window is, which decides what the bar shows beside the title.
  final WindowSize size;

  /// Every visible command; the bar shows those homed in it.
  final List<Command> commands;

  /// What the bar renders: the place, the machines, the settings, the walk.
  final ShellServices services;

  /// What is on the machine being acted on, for the title of a project's page; null while it is not watched.
  final FleetModel? fleet;

  /// The organization this computer reads, or null where there is none.
  final Organization? organization;

  /// The building blocks' pages, which title their own places.
  final BlockShell? blocks;

  /// Whether a machine is one an organization's card names, so it has Machine Admins.
  final bool Function(Machine machine) hasMachineAdmins;

  /// Held by the window, so the keyboard returns to the menu button when the drawer closes.
  final FocusNode menuFocus;

  /// The settings menu's button's focus.
  final FocusNode optionsFocus;

  /// The settings menu's first entry's focus.
  final FocusNode firstChoiceFocus;

  /// Opens the drawer the rail is in, when the window is narrow.
  final VoidCallback onOpenMenu;

  /// Opens the command finder.
  final VoidCallback onOpenFinder;

  /// Asks which machine to watch next.
  final VoidCallback onAddMachine;

  /// Shows what this build is.
  final VoidCallback onShowAbout;

  /// Whether [on] has the page [section]; a place kept of one it does not have shows the machine itself.
  bool _isThere(MachineSection section, Machine on) =>
      (section != MachineSection.managing || hasMachineAdmins(on)) &&
      !services.machines.lacksPorelo(on) &&
      hasSection(services.machines.all.contains(on) ? services.machines.watching(on) : null, section);

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final machine = services.machines.current;
    final project = fleet?.selectedProject;
    final title = switch (services.shell.section) {
      Section.machine => switch (services.shell.place.machineSection) {
        null => (services.shell.itemMachine ?? machine).name,
        final section when !_isThere(section, services.shell.place.machine ?? machine) =>
          (services.shell.itemMachine ?? machine).name,
        final section => section.label,
      },
      Section.organization =>
        services.shell.place.project ??
            services.shell.place.organizationSection?.label ??
            services.shell.place.organization ??
            organization?.view?.name ??
            'Organization',
      Section.project =>
        services.shell.itemProject == defaultProject ? 'Default' : services.shell.itemProject ?? project?.label ?? '',
      Section.block => blocks?.title(services.shell.place) ?? '',
      final section => section.label,
    };
    return AppBar(
      // Keyed, so a walk can point at it when a narrow window keeps the rail behind it.
      leading: size.showsTreeBeside
          ? null
          : IconButton(
              key: const Key('open-rail'),
              focusNode: menuFocus,
              tooltip: 'Open navigation menu',
              icon: const Icon(Icons.menu),
              onPressed: onOpenMenu,
            ),
      // On the phone the menu button and the actions leave the title little room: no gap beside the menu button, so a
      // short page name such as Board or Plan stands whole at 390 wide.
      titleSpacing: size == WindowSize.compact ? 0 : null,
      title: Text(title, key: const Key('app-title'), overflow: TextOverflow.ellipsis),
      actions: <Widget>[
        // Left of the actions from tablet width up, as on the desktop; on the phone after the ⋮.
        if (size != WindowSize.compact) _OrganizationButton(size: size, organization: organization),
        IconButton(
          key: const Key('stop-everywhere-bar'),
          tooltip: 'Stop everything on every machine',
          icon: Icon(Icons.pan_tool_outlined, color: Theme.of(context).colorScheme.error),
          onPressed: commands
              .where((command) => command.id == 'everywhere.panic' && command.available)
              .firstOrNull
              ?.run,
        ),
        LiftStopButton(machines: services.machines),
        if (!size.showsBarActions) ...[
          BarOverflow(
            commands: commands,
            services: services,
            onOpenFinder: onOpenFinder,
            onAddMachine: onAddMachine,
            onShowAbout: onShowAbout,
          ),
          // A stop in force is told before the organization, and leaves the title its place.
          if (size == WindowSize.compact && !heldMachines(services.machines).any((each) => each.hold.isEmergency))
            _OrganizationButton(size: size, organization: organization),
        ],
        if (size.showsBarActions) ...[
          IconButton(tooltip: 'Find a command (Ctrl+K)', icon: const Icon(Icons.search), onPressed: onOpenFinder),
          IconButton(
            key: const Key('watch-another-machine'),
            tooltip: 'Add a machine…',
            icon: const Icon(Icons.add_to_queue),
            onPressed: onAddMachine,
          ),
          // The rest of the title bar's Machines group beside watching one, which has its own button above; held back
          // unless the host admin's role is held.
          for (final command in commands)
            if (command.home == Home.appBar && command.group == 'Machines' && command.id != 'machines.add')
              IconButton(
                key: Key(command.id),
                tooltip: command.available ? command.label : '${command.label} - ${command.unavailable}',
                icon: const Icon(Icons.dns_outlined),
                onPressed: command.available ? command.run : null,
              ),
          OptionsMenu(
            commands: commands,
            settings: services.settings,
            optionsFocus: optionsFocus,
            firstChoiceFocus: firstChoiceFocus,
          ),
          if (services.walk case final walk?)
            ListenableBuilder(
              listenable: walk,
              builder: (context, _) => walk.hidden
                  ? IconButton(
                      key: const Key('walk-show'),
                      tooltip: 'Show the guided walk${walk.title.isEmpty ? '' : ': ${walk.title}'}',
                      icon: const Icon(Icons.assistant_direction_outlined),
                      onPressed: walk.show,
                    )
                  : const SizedBox.shrink(),
            ),
          IconButton(
            key: const Key('about'),
            tooltip: 'About Porelo',
            icon: const Icon(Icons.info_outline),
            onPressed: onShowAbout,
          ),
        ],
      ],
    );
  }
}

class _OrganizationButton extends StatelessWidget {
  const _OrganizationButton({required this.size, required this.organization});

  final WindowSize size;
  final Organization? organization;

  @override
  Widget build(BuildContext context) {
    final name = organization?.view?.name ?? 'No organization';
    final command = organizationAddressCommands(context, organization).first;
    return Tooltip(
      message: command.unavailable == null ? name : '$name — ${command.unavailable}',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: size.organizationButtonWidth),
        child: TextButton(
          key: const Key('organization-choice'),
          onPressed: command.available ? command.run : null,
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}

/// The title bar's menu behind the ⋮, where a narrow window has no room for its buttons.
class BarOverflow extends StatelessWidget {
  /// Constructor taking the commands the menu lists and what its fixed entries do.
  const BarOverflow({
    required this.commands,
    required this.services,
    required this.onOpenFinder,
    required this.onAddMachine,
    required this.onShowAbout,
    super.key,
  });

  /// Every visible command; the menu keeps those homed in the title bar.
  final List<Command> commands;

  /// What the menu's dialog and walk entry read.
  final ShellServices services;

  /// Opens the command finder.
  final VoidCallback onOpenFinder;

  /// Asks which machine to watch next.
  final VoidCallback onAddMachine;

  /// Shows what this build is.
  final VoidCallback onShowAbout;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    key: const Key('bar-overflow'),
    tooltip: 'More actions',
    onSelected: (id) {
      if (id == 'finder') {
        onOpenFinder();
        return;
      }
      if (id == 'machines.add') {
        onAddMachine();
        return;
      }
      if (id == 'about') {
        onShowAbout();
        return;
      }
      if (id == 'walk') {
        services.walk?.show();
        return;
      }
      if (id == 'options') {
        unawaited(
          showDialog<void>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Options'),
              children: [
                ZoomRow(settings: services.settings),
                for (final group in const ['Options', logsGroup]) ...[
                  if (group == logsGroup)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.wide, Space.normal, Space.wide, Space.tight),
                      child: Text(logsGroup, style: Theme.of(context).textTheme.titleSmall),
                    ),
                  for (final command in commands)
                    if (command.home == Home.appBar && command.group == group)
                      SimpleDialogOption(
                        key: Key(command.id),
                        onPressed: command.available
                            ? () {
                                Navigator.pop(context);
                                command.run();
                              }
                            : null,
                        // As in the menu: a log by its file alone, and the choice in force marked.
                        child: Row(
                          children: [
                            Icon(command.checked ?? false ? Icons.check : null),
                            const SizedBox(width: Space.small),
                            Expanded(
                              child: Text(
                                group == logsGroup &&
                                        command.id.startsWith('log.') &&
                                        !command.id.startsWith('log.level')
                                    ? logFileWords(command)
                                    : command.label,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ],
            ),
          ),
        );
        return;
      }
      final command = commands.where((command) => command.id == id && command.available).firstOrNull;
      command?.run();
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'finder', child: Text('Find a command (Ctrl+K)')),
      const PopupMenuItem(value: 'machines.add', child: Text('Add a machine…')),
      for (final command in commands)
        if (command.home == Home.appBar && command.group == 'Machines' && command.id != 'machines.add')
          PopupMenuItem(
            value: command.id,
            enabled: command.available,
            child: Text(command.unavailable == null ? command.label : '${command.label} — ${command.unavailable}'),
          ),
      const PopupMenuItem(value: 'options', child: Text('Options')),
      if (services.walk?.hidden ?? false) const PopupMenuItem(value: 'walk', child: Text('Show the guided walk')),
      const PopupMenuItem(value: 'about', child: Text('About Porelo')),
    ],
  );
}
