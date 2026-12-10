import 'package:flutter/material.dart';

/// Where an action lives on screen, so the finder can go there and show it.
enum Home {
  /// Run where it was chosen: no single place on screen is its own.
  none,

  /// The title bar at the top of the window.
  appBar,

  /// A button of its own in the machine's title.
  machineTitle,

  /// The menu in the machine's title.
  machineMenu,

  /// The banner of a hold on the machine's page.
  machineHold,

  /// The menu on the selected project's card.
  projectMenu,

  /// The start button and menu on a repository's row on its project page.
  repositoryRow,

  /// The tile that starts work.
  startTile,

  /// A named job's own tile.
  templateTile,

  /// The menu on the selected work's tile.
  tileMenu,

  /// An action on a machine or a server in preparation.
  machineRow,

  /// Navigation from a project row on the Projects page.
  projectRow,

  /// An action on a forge row.
  forgeRow,

  /// An action in a row or a section of the organization's page.
  organizationRow,

  /// An action on a Needs you row.
  attentionRow,

  /// An action in the project's Messages dialog.
  messagesDialog,

  /// The machine's status line.
  statusLine,

  /// Actions in the view open over the frame.
  openedView,
}

/// One action in the product, by name.
///
/// Everything the interface can do is declared here rather than only wired to a widget, for two
/// reasons that are the same reason: the command finder can then name an action belonging to a
/// screen that is not open, and a keyboard shortcut cannot drift from the menu entry beside it.
@immutable
class Command {
  /// Constructor taking everything the finder and the keyboard need.
  const Command({
    required this.id,
    required this.label,
    required this.group,
    required this.run,
    this.shortcut,
    String? unavailable,
    this.unavailableNow,
    this.home = Home.none,
    this.checked,
    this.hidden = false,
    this.danger = false,
    this.submenu,
    // The public named argument remains compatible with existing const commands.
    // ignore: prefer_initializing_formals
  }) : _unavailable = unavailable;

  /// The submenu of its menu it stands in, or null for the menu itself.
  ///
  /// A menu with many entries is read by its groups: the entries a person reaches for most stand at the top, the
  /// rest one step further, under the name of what they do.
  final String? submenu;

  /// Stable identifier, used to route a keystroke to this command.
  final String id;

  /// What it is called, in the words the person would search for.
  final String label;

  /// What it belongs to, so a long list stays readable.
  final String group;

  /// Whether this person is not offered it at all, as they hold nothing it could do.
  final bool hidden;

  /// Whether it takes something away, which its entry in a menu shows by its color.
  final bool danger;

  /// Whether this person is offered it.
  bool get visible => !hidden;

  /// What it does.
  final VoidCallback run;

  /// The key that runs it, when it has one.
  final SingleActivator? shortcut;

  /// Why it cannot be run now, or null when it can.
  ///
  /// An unavailable command is still listed. Hiding it would make the finder answer "there is
  /// no such action" when the truth is "not yet, and here is what is missing".
  String? get unavailable => unavailableNow?.call() ?? _unavailable;
  final String? _unavailable;

  /// Rechecks an action whose controller can change after this command is built.
  final String? Function()? unavailableNow;

  /// Where it lives on screen.
  final Home home;

  /// For one of several choices, whether it is the one made; null for an action.
  final bool? checked;

  /// Whether it can be run now.
  bool get available => unavailable == null;

  /// The same command, unavailable for [reason] unless it already is for another.
  Command unless(String? reason) => reason == null || unavailable != null
      ? this
      : Command(
          id: id,
          hidden: hidden,
          label: label,
          group: group,
          shortcut: shortcut,
          unavailable: reason,
          unavailableNow: unavailableNow,
          home: home,
          checked: checked,
          danger: danger,
          submenu: submenu,
          run: run,
        );

  /// The same command, standing in the submenu [name] of its menu, or in the menu itself for null.
  Command inSubmenu(String? name) => Command(
    id: id,
    hidden: hidden,
    label: label,
    group: group,
    shortcut: shortcut,
    unavailable: _unavailable,
    unavailableNow: unavailableNow,
    home: home,
    checked: checked,
    danger: danger,
    submenu: name,
    run: run,
  );

  /// The same command, doing [first] before it runs.
  Command after(VoidCallback first) => Command(
    id: id,
    hidden: hidden,
    label: label,
    group: group,
    shortcut: shortcut,
    unavailable: _unavailable,
    unavailableNow: unavailableNow,
    home: home,
    checked: checked,
    danger: danger,
    submenu: submenu,
    run: () {
      first();
      run();
    },
  );
}
