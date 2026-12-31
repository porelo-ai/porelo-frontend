import 'package:material_ui/material_ui.dart';

/// Where an action lives on screen, so the finder can go there and show it.
enum Home {
  /// Run where it was chosen: no single place on screen is its own.
  none,

  /// The title bar at the top of the window.
  appBar,

  /// A button of its own on the machine's page.
  machineTitle,

  /// The menu beside the machine's name on its page.
  machineMenu,

  /// The head of the machine's Projects page.
  machineProjects,

  /// The machine's *Vault* page.
  machineVault,

  /// The banner of a hold on the machine's page.
  machineHold,

  /// The menu on the selected project's card.
  projectMenu,

  /// The start button and menu on a repository's row on its project page.
  repositoryRow,

  /// The tile that starts work.
  startTile,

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
    this.insecure = false,
    this.submenu,
    this.detail,
    // The public named argument remains compatible with existing const commands.
    // ignore: prefer_initializing_formals
  }) : _unavailable = unavailable;

  /// The submenu of its menu it stands in, or null for the menu itself.
  ///
  /// A menu with many entries is read by its groups: the entries a person reaches for most stand at the top, the
  /// rest one step further, under the name of what they do.
  final String? submenu;

  /// What it does, in one line under its label in a menu, where the label alone does not say it.
  final String? detail;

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

  /// Whether what it brings may be insecure, which its entry in a menu and its button show by a sign.
  final bool insecure;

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
  Command unless(String? reason) => reason == null || unavailable != null ? this : _copy(unavailable: reason);

  /// The same command, doing [first] before it runs.
  Command after(VoidCallback first) => _copy(
    run: () {
      first();
      run();
    },
  );

  /// The same command under the words of the place that offers it.
  Command saying({String? label, String? detail}) => _copy(label: label, detail: detail);

  Command _copy({String? label, String? detail, String? unavailable, VoidCallback? run}) => Command(
    id: id,
    hidden: hidden,
    label: label ?? this.label,
    detail: detail ?? this.detail,
    group: group,
    shortcut: shortcut,
    unavailable: unavailable ?? _unavailable,
    unavailableNow: unavailableNow,
    home: home,
    checked: checked,
    danger: danger,
    insecure: insecure,
    submenu: submenu,
    run: run ?? this.run,
  );
}
