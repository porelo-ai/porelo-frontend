/// The numbers this interface is allowed to use.
///
/// Nothing outside this file may spell out a spacing, a width or a radius. A widget that writes
/// `EdgeInsets.all(16)` has made a decision this file was supposed to hold, and the next widget
/// makes a slightly different one — which is how an interface stops looking like one thing.
library;

import 'package:material_ui/material_ui.dart' show Brightness, Color, ColorScheme;

/// Raw values, named for what they are rather than what they are for. Only the tokens below and
/// the theme read these; a widget reads the tokens.
abstract final class Primitives {
  /// The website's ground, near black.
  static const Color ground = Color(0xFF05050C);

  /// The website's second ground, a shade lighter.
  static const Color ground2 = Color(0xFF0B0B1A);

  /// The side panel's console ground, the dark blue-grey its design draws.
  static const Color panelGround = Color(0xFF0F1A1F);

  /// The side panel's head, a shade lighter than its console.
  static const Color panelHead = Color(0xFF16242B);

  /// The website's text.
  static const Color text = Color(0xFFE8ECFF);

  /// The website's muted text.
  static const Color muted = Color(0xFF9AA3C7);

  /// The website's cyan: links, focus, the first accent.
  static const Color cyan = Color(0xFF00F0FF);

  /// The website's magenta: the second accent.
  static const Color magenta = Color(0xFFFF2BD6);

  /// The website's lime: code, and what works.
  static const Color lime = Color(0xFFB6FF3B);

  /// The website's amber: what waits.
  static const Color amber = Color(0xFFFFB020);

  /// The website's red for what failed.
  static const Color red = Color(0xFFFF5F7A);

  /// Cyan darkened until it reads on a light ground: petrol.
  static const Color petrol = Color(0xFF006872);

  /// Magenta darkened until it reads on a light ground.
  static const Color deepMagenta = Color(0xFFA3127F);

  /// Lime darkened until it reads on a light ground: olive.
  static const Color olive = Color(0xFF3B6600);

  /// Amber darkened until it reads on a light ground: brown.
  static const Color brown = Color(0xFF8A5300);

  /// Red darkened until it reads on a light ground.
  static const Color deepRed = Color(0xFFB3123A);

  /// The light mode's ground, a pale blue-grey.
  static const Color paleGround = Color(0xFFF6F7FC);

  /// The light mode's muted text.
  static const Color slate = Color(0xFF464E70);

  /// What a stopped piece of work is drawn in, and an outline, in either mode.
  static const Color steel = Color(0xFF6B7396);

  /// A deep cyan, behind cyan text in the dark mode.
  static const Color cyanContainer = Color(0xFF00474E);

  /// A pale cyan, the text on [cyanContainer].
  static const Color onCyanContainer = Color(0xFFA6F9FF);

  /// A deep magenta, behind magenta text in the dark mode.
  static const Color magentaContainer = Color(0xFF5A1149);

  /// A pale magenta, the text on [magentaContainer].
  static const Color onMagentaContainer = Color(0xFFFFD0F4);

  /// A deep lime, behind lime text in the dark mode.
  static const Color limeContainer = Color(0xFF2C4410);

  /// A pale lime, the text on [limeContainer].
  static const Color onLimeContainer = Color(0xFFDDFFAD);

  /// A deep red, behind what failed in the dark mode.
  static const Color redContainer = Color(0xFF561020);

  /// A pale red, the text on [redContainer].
  static const Color onRedContainer = Color(0xFFFFD0D8);

  /// Below the ground: the lowest surface in the dark mode.
  static const Color groundLowest = Color(0xFF030308);

  /// The website's frosted glass laid opaque over the ground: the first step.
  static const Color glass1 = Color(0xFF0F1122);

  /// The frosted glass, the second step.
  static const Color glass2 = Color(0xFF15172C);

  /// The frosted glass, the third and highest step; the light mode's inverse surface.
  static const Color glass3 = Color(0xFF1C1F38);

  /// The dark mode's outline, and the terminal's bright black.
  static const Color dusk = Color(0xFF6E77A0);

  /// The glass's fine border, in the dark mode.
  static const Color glassBorder = Color(0xFF2A2F50);

  /// A pale petrol, behind petrol text in the light mode.
  static const Color petrolContainer = Color(0xFFC2F6FA);

  /// A near-black petrol, the text on [petrolContainer].
  static const Color onPetrolContainer = Color(0xFF00262A);

  /// A pale magenta, behind deep magenta text in the light mode.
  static const Color deepMagentaContainer = Color(0xFFFFD5F3);

  /// A near-black magenta, the text on [deepMagentaContainer].
  static const Color onDeepMagentaContainer = Color(0xFF3A002D);

  /// A pale olive, behind olive text in the light mode.
  static const Color oliveContainer = Color(0xFFD6F5A4);

  /// A near-black olive, the text on [oliveContainer].
  static const Color onOliveContainer = Color(0xFF112000);

  /// A pale amber, behind what waits in the light mode.
  static const Color brownContainer = Color(0xFFF3E4CB);

  /// A deep amber, behind what waits in the dark mode.
  static const Color amberContainer = Color(0xFF3A2A0C);

  /// A pale red, behind what failed in the light mode.
  static const Color deepRedContainer = Color(0xFFFFD9DF);

  /// A near-black red, the text on [deepRedContainer].
  static const Color onDeepRedContainer = Color(0xFF3F0011);

  /// The light mode's surfaces over its ground: the first step.
  static const Color pale1 = Color(0xFFF0F2FA);

  /// The light mode's surfaces, the second step.
  static const Color pale2 = Color(0xFFEAEDF7);

  /// The light mode's surfaces, the third step.
  static const Color pale3 = Color(0xFFE3E7F3);

  /// The light mode's surfaces, the fourth and highest step.
  static const Color pale4 = Color(0xFFDCE1F0);

  /// The light mode's fine border.
  static const Color paleBorder = Color(0xFFC9CFE3);

  /// Cyan at a third, what the terminal draws behind a selection.
  static const Color cyanSelection = Color(0x5500F0FF);

  /// The terminal's blue, which the website has none of.
  static const Color terminalBlue = Color(0xFF6E8BFF);

  /// The terminal's white, a shade below the text.
  static const Color terminalWhite = Color(0xFFC9D0F0);

  /// The terminal's bright red.
  static const Color brightRed = Color(0xFFFF8FA2);

  /// The terminal's bright green, a paler lime.
  static const Color brightLime = Color(0xFFD4FF8A);

  /// The terminal's bright yellow, a paler amber.
  static const Color brightAmber = Color(0xFFFFCB6B);

  /// The terminal's bright blue.
  static const Color brightBlue = Color(0xFF9DB0FF);

  /// The terminal's bright magenta.
  static const Color brightMagenta = Color(0xFFFF7AE5);

  /// The terminal's bright cyan.
  static const Color brightCyan = Color(0xFF7CF9FF);

  /// One logical pixel, the thinnest line a screen draws.
  static const double hairline = 1;

  /// The border of what has the focus, as the website draws it.
  static const double focusLine = 2;

  /// Four logical pixels.
  static const double space1 = 4;

  /// Eight logical pixels.
  static const double space2 = 8;

  /// Twelve logical pixels.
  static const double space3 = 12;

  /// Sixteen logical pixels.
  static const double space4 = 16;

  /// Twenty logical pixels.
  static const double space5 = 20;

  /// Twenty-four logical pixels.
  static const double space6 = 24;

  /// A small corner, as the website's badges have.
  static const double radiusSm = 8;

  /// A card's corner, the website's small radius.
  static const double radiusMd = 12;

  /// A dialog's corner, the website's large radius.
  static const double radiusLg = 18;
}

/// The colours of a piece of work's state, each paired with a shape so it reads without colour too
/// (walk 8: running, waiting, needing a person and stopped told apart at a glance).
///
/// Each comes in a dark and a light tone, since the lime and amber that glow on black vanish on white.
abstract final class StateColours {
  /// A single vocabulary for chips in light and dark themes.
  static Color forWords(String words, ColorScheme scheme) {
    final word = words.toLowerCase();
    final tones = of(scheme);
    return switch (word) {
      'working' ||
      'running' ||
      'passed' ||
      'connected' ||
      'trusted' ||
      'on the machine' ||
      'ok' ||
      'open' => tones.working,
      'waiting' ||
      'connecting' ||
      'in preparation' ||
      'still running' ||
      'setting up again' ||
      'not yet vouched for' ||
      'not yet' ||
      'being put on' ||
      'token given, being taken' ||
      'held' ||
      'degraded' ||
      'shut' ||
      'locked' => tones.waiting,
      'failed' ||
      'not connected' ||
      'not connected; state unknown' ||
      'interrupted' ||
      'not answering' ||
      'refused' ||
      'revoked' ||
      'refused by the machine' ||
      'missing' => scheme.error,
      'needs you' || 'waits for you' || 'waits for your token' => scheme.primary,
      _ => tones.stopped,
    };
  }

  /// Working, waiting or quiet, and stopped, for the brightness of [scheme].
  static ({Color working, Color waiting, Color stopped}) of(ColorScheme scheme) => scheme.brightness == Brightness.dark
      ? (working: Primitives.lime, waiting: Primitives.amber, stopped: Primitives.muted)
      : (working: Primitives.olive, waiting: Primitives.brown, stopped: Primitives.steel);

  /// What a state's round mark stands on.
  static ({Color good, Color waits, Color bad, Color unknown}) behindMark(ColorScheme scheme) => (
    good: scheme.tertiaryContainer,
    waits: scheme.brightness == Brightness.dark ? Primitives.amberContainer : Primitives.brownContainer,
    bad: scheme.errorContainer,
    unknown: scheme.surfaceContainerHighest,
  );
}

/// The colours of a console, which follow the window's light or dark but are its own: an agent's
/// lines are read on them for hours, and the window's surfaces are chosen for other things.
class ConsoleColours {
  /// Constructor taking every colour.
  const ConsoleColours({
    required this.background,
    required this.text,
    required this.strong,
    required this.muted,
    required this.edge,
    required this.ok,
    required this.error,
    required this.noteBackground,
    required this.noteText,
  });

  /// The dark console.
  static const ConsoleColours dark = ConsoleColours(
    background: Primitives.ground,
    text: Color(0xFFC9D1F5),
    strong: Primitives.text,
    muted: Primitives.muted,
    edge: Color(0xFF2A2F50),
    ok: Primitives.lime,
    error: Color(0xFFFF8FA3),
    noteBackground: Color(0xFF2A0D18),
    noteText: Color(0xFFFFC2CE),
  );

  /// The light console.
  static const ConsoleColours light = ConsoleColours(
    background: Color(0xFFFFFFFF),
    text: Color(0xFF1E2440),
    strong: Color(0xFF0B0B1A),
    muted: Color(0xFF565E80),
    edge: Color(0xFFC9CFE3),
    ok: Color(0xFF2F5200),
    error: Color(0xFFA30F34),
    noteBackground: Color(0xFFFDE8EC),
    noteText: Color(0xFF7A0A26),
  );

  /// The ones for [brightness].
  static ConsoleColours of(Brightness brightness) => brightness == Brightness.dark ? dark : light;

  /// What the lines stand on.
  final Color background;

  /// A line.
  final Color text;

  /// A heading, and the name in the bar above.
  final Color strong;

  /// What is said beside the lines.
  final Color muted;

  /// A console's edge and a pill's.
  final Color edge;

  /// A result that went well.
  final Color ok;

  /// An error.
  final Color error;

  /// What the line about work waiting on a person stands on.
  final Color noteBackground;

  /// That line's words.
  final Color noteText;
}

/// Space between things, in logical pixels.
abstract final class Space {
  /// Above and below each line of a block that reads as one, such as a diff.
  static const hairline = Primitives.hairline;

  /// Hairline separation, inside a row.
  static const tight = Primitives.space1;

  /// Between a mark and the words beside it.
  static const small = Primitives.space2;

  /// Between rows, and inside a dense control.
  static const normal = Primitives.space3;

  /// Between field groups, beyond the tight space under a field for its own explanation.
  static const fieldGroup = Primitives.space4;

  /// Inside a pane, around its content.
  static const wide = Primitives.space4;

  /// Inside a card of a page, and between its cards.
  static const card = Primitives.space5;

  /// Around something that stands on its own.
  static const loose = Primitives.space6;
}

/// Fixed sizes that carry a decision rather than a measurement.
abstract final class Sizes {
  /// The most height the parts of one step of a run take before they scroll.
  static const double runParts = 240;

  /// A leaf head may scroll in a short window, leaving room for its content.
  static const double leafHeadHeightFraction = 0.65;

  /// The share of the window's height a building block's panel may take in *Needs you*: it grows with its content,
  /// and the bound only gives a panel that is a scroll list of its own a height to scroll in.
  static const blockPanelHeightFraction = 0.9;

  /// The share of a start's page its output takes once it is shown: it scrolls by itself, the rest is for the steps.
  static const startOutputHeightFraction = 0.5;

  /// The tallest an element of a building block may stand on a task's row or page.
  static const blockLine = 160.0;

  /// The tallest a building block's element in the line above a terminal may be: one line of buttons.
  static const blockTerminalBar = 48.0;

  /// The widest a building block's element at the end of a task's row may be.
  static const blockTrailing = 160.0;

  /// How wide the names stand beside the answers a wizard shows once more.
  static const reviewLabel = 160.0;

  /// The small switch of a bar: its width, height and knob.
  static const double smallSwitchWidth = 38;

  /// See [smallSwitchWidth].
  static const double smallSwitchHeight = 22;

  /// See [smallSwitchWidth].
  static const double smallSwitchKnob = 16;

  /// How far a terminal's or an agent's log text stands from the sides of the pane.
  static const double terminalSide = 26;

  /// The narrowest the side panel with a task's console stands: about 70 columns of its terminal.
  static const double consolePanelNarrowest = 560;

  /// The widest the side panel with a task's console is dragged.
  static const double consolePanelWidest = 900;

  /// The narrowest a page stands beside the side panel with a task's console: a building block's narrowest page. Where
  /// the window holds less beside the panel, the panel covers the page.
  static const double pageBesideConsole = 560;

  /// How far one press of an arrow key moves the side panel's edge.
  static const double consolePanelStep = 20;

  /// The width of the side panel's edge that is dragged.
  static const double consolePanelEdge = 8;

  /// The most height the words on a machine's missing protections take above a console; more of them scroll.
  static const double protectionWordsHighest = 72;

  /// The most height the diff of a waiting change takes in its dialog before it scrolls.
  static const mergeDiff = 360.0;

  /// How tall an output that grows, such as a machine's Prepare protocol, stands in its dialog.
  static const followingOutput = 260.0;

  /// Words beside a dialog's button, saying what it waits for.
  static const dialogWords = 360.0;

  /// How wide the whole of a held terminal copy stands in its dialog: lines of a terminal, not a sentence.
  static const heldCopyWhole = 720.0;

  /// The height of one repository to choose in the start's first step.
  static const sourceRow = 56.0;

  /// The most height those repositories take: whole rows, five of them.
  static const sourceRows = sourceRow * 5;

  /// From this width on, a repository's name and what can be done with it stand side by side.
  static const repositoryBeside = 480.0;

  /// How wide the forges a search goes over are named at its end.
  static const forgesSearched = 320.0;

  /// From this width on, the search of the forges holds its hint and those forges beside each other.
  static const forgesBesideSearch = 660.0;

  /// A tab of *Running*, tall enough to be hit with a pointer or a finger.
  static const runningTab = 44.0;

  /// The dot of a tab of *Running*.
  static const runningDot = 10.0;

  /// How wide the search over all work may grow.
  static const workSearch = 260.0;

  /// How wide one of a row's facts is at least, so they stand in columns.
  static const workFact = 150.0;

  /// The filter in each independent list header.
  static const listFilter = 200.0;

  /// The information icon beside a page title.
  static const pageInfo = 20.0;

  /// A leaf's filter with its desktop sort and fold targets.
  static const leafTools = 272.0;

  /// The narrowest a fact's tile on a page of facts may be before the tiles wrap.
  static const factTile = 200.0;

  /// The largest share of a leaf head's width its filter may take to show its whole hint; the rest keeps the title.
  static const leafToolsShare = 0.6;

  /// The desktop sort target.
  static const leafSort = 36.0;

  /// The minimum pane width for a single row of leaf tools.
  static const leafHead = 760.0;

  /// Below this card width a state stands under the name.
  static const rowChipBeside = 480.0;

  /// The largest share of a row's width its buttons take beside its words before they wrap; the rest keeps the name.
  static const rowActionsShare = 0.6;

  /// The largest share of a row's width its state, or its one action, takes beside its name; the name takes what
  /// they leave, and is cut only past it.
  static const rowSideShare = 0.3;

  /// The least room a row's words keep beside its state; with less, the state stands under the name.
  static const rowWordsBesideChip = 160.0;

  /// What an icon button in a list's header measures on a desktop window.
  static const iconTarget = 32.0;

  /// The names down the side of a machine's details.
  static const detailLabel = 112.0;

  /// The round mark of how a machine stands.
  static const signalMark = 48.0;

  /// The icon in [signalMark].
  static const signalIcon = 26.0;

  /// The mark of one step of a setup.
  static const stepMark = 18.0;

  /// The line around what waits for the person.
  static const waitingBorder = Primitives.focusLine;

  /// What anything to press measures in a window narrow enough to be a tablet or a phone.
  static const touchTarget = 44.0;

  /// The scrollable verified-person picker.
  static const personPicker = 320.0;

  /// The repository picker leaves room for search and the dialog's actions.
  static const repositoryPicker = 240.0;

  /// The collapsed line shared by every expandable list entry.
  static const listRowHeight = 64.0;

  /// The main action leaves room for the name and disclosure on a phone.
  static const listActionCompact = 88.0;

  /// Long action names cannot crowd the item name on a desktop.
  static const listAction = 200.0;

  /// The projects column. Wide enough for a project name and its counts, no wider.
  static const projectsPane = 260.0;

  /// What is open, when there is room for it beside the work rather than over it.
  static const openedPane = 420.0;

  /// A mark saying whether something is running.
  static const mark = 16.0;

  /// The dot beside a task or a project.
  static const dot = 8.0;

  /// An icon inside a row.
  static const rowIcon = 18.0;

  /// The icon and the arrow of a line that unfolds what stands below it.
  static const foldIcon = 20.0;

  /// Where what such a line unfolds begins, under its title.
  static const foldStart = foldIcon + Space.small;

  /// Where the details of a credential begin: under its name, past its mark.
  static const detailsStart = rowIcon + 2 * Space.small;

  /// The labels of those details, in one column.
  static const detailsLabel = 96.0;

  /// The line of a sign drawn here beside the icon set's, on an icon's grid of 24.
  static const signLine = 1.8;

  /// A dialog that asks several things at once, wide enough for a URL or a key on one line.
  static const dialog = 620.0;

  /// The choice of one agent on the page of what work may reach.
  static const egressAgent = 360.0;

  /// What a dialog or a page tells in parts: a sentence stays short enough to read, and an address stands on one line.
  static const toldParts = 680.0;

  /// The body of *My cards & keys*, as wide as a dialog that asks several things: a key or a URL on one line.
  static const cardsPage = dialog;

  /// A dialog that explains before it asks: a paragraph, a command line or a list, then the choice.
  static const dialogMedium = 560.0;

  /// The body of the wizard that starts work: a repository's row keeps its branch beside its name.
  static const startWizard = 716.0;

  /// The page that says which server to rent, as wide as the wizard that starts work.
  static const serverAdvisor = startWizard;

  /// The number a counter shows between its buttons, wide enough for three digits.
  static const counterNumber = 44.0;

  /// How tall the dialog that starts work stands, in every step and whatever arrives; less where the window is lower.
  static const startWizardHeight = 880.0;

  /// Below this width the fields of the new checkout stand under each other.
  static const sideBySide = 520.0;

  /// The mark of one step in a wizard's head.
  static const wizardMark = 26.0;

  /// What was asked, beside its answer on the start's review.
  static const reviewAsked = 150.0;

  /// Half of [wizardMark], as a circle takes it.
  static const wizardMarkRadius = wizardMark / 2;

  /// The field of a start's machine or project, with its name and what it is.
  static const placeField = 60.0;

  /// One to choose in the list under [placeField].
  static const placeRow = 56.0;

  /// How tall a list of [rows] places is before it scrolls, its edges counted.
  static double placeList(int rows) => placeRow * rows + Space.small * 2 + Space.tight;

  /// The mark at the one chosen in that list.
  static const placeMark = 20.0;

  /// The folders a checkout or a place for one is chosen among.
  static const folderList = 300.0;

  /// What stands in [folderList] in place of its rows, the list's own edges taken off.
  static const folderListInside = folderList - Space.loose * 2;

  /// A row in [folderList], its own edges taken off.
  static const folderRow = placeRow - Space.small * 2;

  /// The least of [folderList] where a file is chosen: with less room it scrolls with what stands above it.
  static const folderListLow = folderRow * 4;

  /// The path of a file chosen, before it scrolls.
  static const chosenPath = 72.0;

  /// A branch in a repository's row.
  static const branchField = 170.0;

  /// A list opened under its field.
  static const dropDown = 280.0;

  /// Widening or narrowing what a running task can reach.
  static const reachDialog = 540.0;

  /// The emergency stop, before it acts and after.
  static const emergencyStopDialog = 520.0;

  /// A short question with one field or one short list under it.
  static const dialogSmall = 460.0;

  /// A dialog holding a single field or a single sentence of answer.
  static const dialogNarrow = 420.0;

  /// What could not be read, above what could: a few lines at most, then it scrolls.
  static const problemBox = 132.0;

  /// The command finder's width.
  static const finder = 560.0;

  /// The command finder's height at most, so its list scrolls rather than filling the window.
  static const finderHeight = 460.0;

  /// How far below the window's top edge the command finder opens.
  static const finderInset = 72.0;

  /// The tree of machines when it slides in over a narrow window.
  static const drawer = 300.0;

  /// The labeled navigation tree beside the page on desktop and tablet.
  static const tree = 280.0;

  /// The minimum desktop navigation row height.
  static const treeRow = 40.0;

  /// The focus outline used by the navigation tree.
  static const focusStroke = 2.0;

  /// Leaves the selected tree row near the top when it is revealed.
  static const treeScrollAlignment = 0.25;

  /// How much of a card its action takes at most, beside the words it belongs to.
  static const double cardActionShare = 0.5;

  /// The drawer never covers the entire phone.
  static const drawerFraction = 0.85;

  /// Maximum organization name width in the title bar.
  static const organization = 200.0;

  /// Maximum organization name width on a phone.
  static const organizationPhone = 120.0;

  /// The name column of a list of names and values in small print.
  static const label = 110.0;

  /// The name column of a detail's fields.
  static const fieldName = 140.0;

  /// The label column of facts read as label and value, wide enough for a label of three words.
  static const factLabel = 180.0;

  /// A tile in a wall of them: a task, a failed operation, the tile that starts work.
  static const tile = 320.0;

  /// The widest an entry of a command menu draws its words, so a long reason wraps rather than widens the menu.
  static const menuEntry = 320.0;

  /// How tall the tile that starts work is.
  static const startTileHeight = 120.0;

  /// The mark on the tile that starts work.
  static const startMark = 32.0;

  /// A running operation's spinner, in place of its mark.
  static const operationSpinner = 14.0;

  /// The line a spinner is drawn with.
  static const spinnerStroke = 2.0;

  /// The status line's bar, saying something is under way.
  static const progressBar = 2.0;

  /// The bar of a start's progress on its row: its height, and the widest it stands.
  static const startBar = 6.0;

  /// See [startBar].
  static const startBarWidest = 420.0;

  /// The place at a task row's end its one button stands in, so the states of all rows stand under each other.
  static const rowButton = 196.0;

  /// The place of a row's arrow and menu, kept empty in a row that has neither.
  static const rowEnd = 96.0;

  /// How round the ends of the bar of a start are.
  static const startBarRound = 3.0;

  /// The border of the selected tile.
  static const selectedBorder = 2.0;

  /// The border around what the finder has taken you to.
  static const highlightBorder = 3.0;

  /// A divider takes no more room than its line.
  static const divider = Primitives.hairline;

  /// A terminal inside a dialog: enough rows for a prompt, an answer and what came of it.
  static const terminal = 240.0;

  /// What an agent writes, in the terminal's look: on a tile, and enlarged.
  static const terminalText = 12.0;

  /// The same, small, on a tile.
  static const terminalTextSmall = 11.0;

  /// A task's terminal session, and its earlier output read back above it.
  static const sessionText = 13.0;

  /// A button that changes the size of a terminal's text.
  static const terminalTextButton = 28.0;

  /// The icon of such a button.
  static const terminalTextIcon = 18.0;

  /// The line of those buttons between the side panel's head and its terminal.
  static const terminalTextLine = 32.0;

  /// The line height of terminal text, as a terminal spaces its rows.
  static const terminalLineHeight = 1.25;

  /// The terminal pane of the terminal diagnosis: a dozen rows to type into, the log below it.
  static const diagnosisTerminal = 220.0;

  /// A stable reading area keeps host setup actions still as its protocol grows.
  static const hostProtocolHeight = 400.0;

  /// A reader this close to the protocol's end follows incoming entries.
  static const hostProtocolEndThreshold = Space.small;
}

/// Corner radii.
abstract final class Radii {
  /// Inside a pane: a card, a summary, a block of output.
  static const small = Primitives.radiusSm;

  /// A card that stands on its own.
  static const medium = Primitives.radiusMd;
}

/// Dimensions and feedback shared by every action tile.
abstract final class ActionTiles {
  /// The width of each grid column.
  static const width = 280.0;

  /// The height of every action, including unavailable ones.
  static const height = 136.0;

  /// The prominent outlined mark above the title.
  static const icon = 40.0;

  /// The maximum title lines before truncation keeps every tile the same size.
  static const titleLines = 2;

  /// The shadow at rest.
  static const elevation = 8.0;

  /// The shadow under the pointer.
  static const hoverElevation = 14.0;

  /// The shadow while pressed.
  static const pressedElevation = 4.0;

  /// Unavailable actions lie flat.
  static const disabledElevation = 0.0;

  /// The maximum width of an explanation or refusal.
  static const tooltipWidth = 360.0;

  /// The bubble sits beyond the tile instead of over its title.
  static const tooltipOffset = height / 2 + Space.small;

  /// The delay before showing an explanation on hover.
  static const tooltipDelay = Duration(milliseconds: 500);

  /// Muted ink for unavailable actions.
  static const disabledInk = 0.60;

  /// The hover state layer.
  static const hoverInk = 0.08;

  /// The pressed state layer.
  static const pressedInk = 0.16;

  /// No state layer at rest.
  static const noInk = 0.0;
}

/// Shared translucent fills.
abstract final class Opacities {
  /// The ground of the chosen row in a list of the start.
  static const chosenRow = 0.4;

  /// Tint behind a state chip.
  static const stateChip = 0.12;

  /// Rows last read from a machine that no longer answers.
  static const stale = 0.5;
}
