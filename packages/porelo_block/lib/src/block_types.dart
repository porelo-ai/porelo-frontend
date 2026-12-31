import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'release_work_ranges.dart';

/// A project listed on a machine.
@immutable
class BlockProject {
  /// Takes the project's name, whether it is the machine's own for unplaced work, and its own repository.
  const BlockProject(this.name, {this.isDefault = false, this.ownRepository, this.upstream});

  /// The project's name.
  final String name;

  /// Whether it is the project every machine has for work of no project of its own.
  final bool isDefault;

  /// The project's own repository, or null where it has none.
  final String? ownRepository;

  /// Where [ownRepository] is followed from, as the machine lists it, or null where it names none.
  final String? upstream;
}

/// A machine the window lists, as a block is told of it.
@immutable
class BlockMachine {
  /// Takes the machine's identity, its name and kind, how it stands to this window, and its projects.
  const BlockMachine({
    required this.id,
    required this.name,
    required this.kind,
    required this.isThisComputer,
    required this.current,
    required this.watched,
    required this.reached,
    required this.reach,
    this.host,
    this.projects,
  });

  /// The organization's name of this host, as a project's row names the host it is placed on; null for a machine
  /// that is no host of the person's organization.
  final String? host;

  /// Names the machine in every call; it stays the same while the machine is listed.
  final String id;

  /// The name the person knows it by.
  final String name;

  /// What kind of machine it is, in the window's word, such as `host`; empty for one with none.
  final String kind;

  /// Whether the window runs on it.
  final bool isThisComputer;

  /// Whether it is the one the window shows now.
  final bool current;

  /// Whether the window follows it now.
  final bool watched;

  /// Whether the machine answers the window now.
  final bool reached;

  /// How the machine is reached or why it is not, in the window's words.
  final String reach;

  /// The projects listed there, or null where the window has no list of them.
  final List<BlockProject>? projects;
}

/// A task, named so that one machine's task is never taken for another's.
@immutable
class BlockTask {
  /// Takes the machine's id, the project and the task's name.
  const BlockTask({required this.machine, required this.project, required this.name});

  /// The machine's id.
  final String machine;

  /// The project's name.
  final String project;

  /// The task's name, its container's.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is BlockTask && other.machine == machine && other.project == project && other.name == name;

  @override
  int get hashCode => Object.hash(machine, project, name);

  @override
  String toString() => 'BlockTask($machine, $project, $name)';
}

/// What the window refused a block, in words for the person.
class BlockRefusal implements Exception {
  /// Takes the refusal's name, its words, the machine's parameters, and whether it is that this window does not offer it at all.
  const BlockRefusal(
    this.name,
    this.words, {
    this.parameters = const {},
    this.notOffered = false,
    this.byMachine = false,
  });

  /// The refusal's name, as the machine named it where it was the machine's.
  final String name;

  /// Why, in words for the person.
  final String words;

  /// What the machine said beside the name, as it came; empty where the refusal is the window's own.
  final Map<String, Object?> parameters;

  /// Whether this window or this machine does not offer what was asked at all.
  final bool notOffered;

  /// Whether the machine itself answered it; false for the window's own.
  final bool byMachine;

  @override
  String toString() => words;
}

/// A service of a machine a block asks to reach: where it listens on that machine, and how a socket there is reached
/// from afar. It names no transport, address or key: the window chooses them.
@immutable
class BlockService {
  /// Takes the socket's path, relative to the account's runtime directory on the machine, and the command that joins
  /// its standard input and output to that socket, or null where the window joins it itself.
  const BlockService({required this.socket, this.relay});

  /// The socket's path relative to the account's runtime directory on the machine, such as `porelo/planner.sock`.
  final String socket;

  /// The command, its program first, that joins its standard input and output to [socket] on the machine; null where
  /// the window reaches the socket without one.
  final List<String>? relay;

  /// Why [service] cannot be asked for, before anyone is asked: a [socket] that is empty, absolute, holds a `..` or an
  /// empty segment, or leaves the runtime directory otherwise, or a [relay] without a program. Null where it can.
  static BlockConnectRefused? check(BlockService service) {
    final socket = service.socket;
    final segments = socket.split('/');
    if (socket.isEmpty ||
        socket.startsWith('/') ||
        socket.contains('\\') ||
        socket.contains('\u0000') ||
        segments.any((segment) => segment.isEmpty || segment == '.' || segment == '..')) {
      return BlockConnectRefused(
        BlockConnectFailure.wrongUse,
        'wrongUse',
        "The service's socket '$socket' does not lie inside the account's runtime directory.",
      );
    }
    if (service.relay case final relay? when relay.isEmpty || relay.first.trim().isEmpty) {
      return BlockConnectRefused(
        BlockConnectFailure.wrongUse,
        'wrongUse',
        "The relay to the service's socket '$socket' names no program.",
      );
    }
    return null;
  }

  @override
  bool operator ==(Object other) => other is BlockService && other.socket == socket && listEquals(other.relay, relay);

  @override
  int get hashCode => Object.hash(socket, relay == null ? null : Object.hashAll(relay!));

  @override
  String toString() => relay == null ? socket : '$socket through ${relay!.join(' ')}';
}

/// The names a block asks for a conversation by.
abstract final class BlockConversation {
  static final _name = RegExp(r'^[a-z][a-z0-9-]{0,47}$');

  /// Why [conversation] of [project] cannot be asked for, before anyone is asked: one of them is no plain name of
  /// lower-case letters, digits and dashes, a letter first and 48 characters at most. Null where it can.
  static BlockRefusal? check(String project, String conversation) {
    for (final (what, name) in [('project', project), ('conversation', conversation)]) {
      if (!_name.hasMatch(name)) return BlockRefusal('wrongUse', "The $what '$name' is no plain name.");
    }
    return null;
  }
}

/// A way the window holds open from this computer to a service of a machine, from which a block opens sockets. The
/// block never reaches the machine itself, and never learns how the window reached it.
abstract interface class BlockConnection {
  /// The [BlockMachine.id] the service runs on.
  String get machine;

  /// The service, as the block asked for it.
  BlockService get service;

  /// A new socket to the service, one for each call. Throws a [BlockConnectRefused] as the window's connect does, and
  /// one of [BlockConnectFailure.unreachable] once [done] has ended.
  Future<Socket> open();

  /// Ends once the window let the way go: its machine was dropped, the service left, or [close] was called. Sockets
  /// opened before may still be open; none opens after.
  Future<void> get done;

  /// Lets the way go; sockets already open are not closed by it.
  void close();
}

/// Why a block was not connected to a service.
enum BlockConnectFailure {
  /// The service asked for cannot be: see [BlockService.check]. The window refuses it before anything is asked.
  wrongUse,

  /// The machine was not reached.
  unreachable,

  /// The machine answered that it serves no such service.
  absent,

  /// The service's socket is there but refused the connection, or the machine refused the block this service; also
  /// every word this window does not know.
  refused,

  /// A socket was found, but the way to it is not proven to be the account's own.
  notProven,
}

/// A connect refused, with why: by the window before anyone is asked ([BlockConnectFailure.wrongUse], or a way it
/// could not prove), or by the machine ([BlockRefusal.byMachine]). A window without connect throws a plain
/// [BlockRefusal] whose [BlockRefusal.notOffered] is true instead, never this.
class BlockConnectRefused extends BlockRefusal {
  /// Takes why, its name and words, and what the machine said beside them.
  const BlockConnectRefused(this.failure, super.name, super.words, {super.parameters, super.byMachine});

  /// The machine's refusal [name] read as a failure; a name this window does not know is [BlockConnectFailure.refused],
  /// keeping the machine's name, words and parameters as they came.
  factory BlockConnectRefused.fromMachine(String name, String words, {Map<String, Object?> parameters = const {}}) =>
      BlockConnectRefused(
        BlockConnectFailure.values.asNameMap()[name] ?? BlockConnectFailure.refused,
        name,
        words,
        parameters: parameters,
        byMachine: true,
      );

  /// Why.
  final BlockConnectFailure failure;
}

/// One step of a certify, as the window tells it.
sealed class BlockCertifyEvent {
  const BlockCertifyEvent();
}

/// The person is asked to certify.
class BlockCertifyAsking extends BlockCertifyEvent {
  /// Takes nothing.
  const BlockCertifyAsking();
}

/// How many of the keys the machine's stock makes are certified so far.
class BlockCertifyProgress extends BlockCertifyEvent {
  /// Takes how many are done of how many.
  const BlockCertifyProgress({required this.done, required this.count});

  /// Certified so far.
  final int done;

  /// To be made and certified now: what the stock lacks of the count asked for, never more.
  final int count;
}

/// The plan's stock holds the keys asked for: the last event of a certify that went through. The keys never leave the
/// machine; a block learns only how many there are.
class BlockCertified extends BlockCertifyEvent {
  /// Takes every field.
  const BlockCertified({required this.made, required this.count, required this.validBefore});

  /// Made and certified by this certify; 0 where the stock already held [count].
  final int made;

  /// The unused keys the plan's stock holds now: the count asked for, or more where it held more already.
  final int count;

  /// When the first of the keys certified by this certify ends: the end asked for, or an earlier one where a key was kept
  /// from an earlier order, whose end it has. Where none was certified, the end the keys were to have, never that of the
  /// keys held already.
  final DateTime validBefore;
}

/// Why keys were not certified.
enum BlockCertifyFailure {
  /// The person said no; also every word this window does not know.
  declined,

  /// The person is not one the organization lists for the project today.
  notListed,

  /// No such project.
  unknownProject,

  /// The time asked for lies beyond what may be given.
  tooLong,

  /// The order cannot hold: a count below one, no purpose, or a release outside its bounds or other than the order
  /// beside it (see [BlockCertifyOrder.check]). The window refuses it before anyone is asked and before the machine is
  /// reached.
  wrongUse,
}

/// The check of a certify order that every window applies before it asks anyone.
abstract final class BlockCertifyOrder {
  /// Why an order of [count] keys for [purpose] until [until], releasing [release], cannot hold, or null where it can:
  /// a count below one, a blank purpose, a purpose, count or end other than the release's [BlockRelease.purpose],
  /// [BlockRelease.tasks] and [BlockRelease.until], or a release outside the bounds [BlockRelease] names.
  static BlockCertifyRefused? check(String purpose, int count, DateTime until, BlockRelease release) {
    if (count < 1) return _wrong('A certify asks for at least one key, not $count.');
    if (purpose.trim().isEmpty) return _wrong('A certify names what its keys are for.');
    if (release.purpose != purpose) return _wrong('A certify names another stock than its release.');
    if (release.tasks != count) {
      return _wrong('A certify asks for $count keys where its release names ${release.tasks} tasks.');
    }
    if (!release.until.isAtSameMomentAs(until)) return _wrong('A certify names another end than its release.');
    if (release.tasks > BlockRelease.mostTasks) {
      return _wrong('A release names at most ${BlockRelease.mostTasks} tasks, not ${release.tasks}.');
    }
    final work = release.work.runes;
    if (work.length > BlockRelease.mostWork) {
      return _wrong(
        'What a release starts is said in at most ${BlockRelease.mostWork} characters, not ${work.length}.',
      );
    }
    if (work.any(_forbidden)) {
      return _wrong('What a release starts holds a control, format, private or unassigned character.');
    }
    final repositories = release.repositories;
    if (repositories.isEmpty && !release.wholeProject) {
      return _wrong('A release names at least one repository, or the whole project.');
    }
    for (final name in repositories) {
      if (!_repository.hasMatch(name)) {
        return _wrong('A repository of a release is named by 1 to 63 of a-z, 0-9, dashes and single dots.');
      }
    }
    if (repositories.toSet().length != repositories.length) return _wrong('A release names a repository twice.');
    for (var i = 1; i < repositories.length; i++) {
      if (repositories[i - 1].compareTo(repositories[i]) > 0) {
        return _wrong('A release names its repositories sorted by character code.');
      }
    }
    if (release.value.length > BlockRelease.mostValue) return _wrong(BlockRelease.tooLarge);
    return null;
  }

  /// A repository's name, as the machine allows it: 1 to 63 characters, dashes and single dots only between letters
  /// and digits.
  static final _repository = RegExp(r'^(?=.{1,63}$)[a-z0-9]+(?:(?:-+|\.)[a-z0-9]+)*$');

  /// Whether [rune] lies in one of [forbiddenWorkRanges], found by binary search.
  static bool _forbidden(int rune) {
    var low = 0, high = forbiddenWorkRanges.length - 1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      final (first, last) = forbiddenWorkRanges[middle];
      if (rune < first) {
        high = middle - 1;
      } else if (rune > last) {
        low = middle + 1;
      } else {
        return true;
      }
    }
    return false;
  }

  static BlockCertifyRefused _wrong(String words) =>
      BlockCertifyRefused(BlockCertifyFailure.wrongUse, 'wrongUse', words);
}

/// What one press releases: the work started, the stock it draws on, the repositories its tasks may reach, how many
/// keys fit it and until when. A block hands it to `BlockHost.certify` beside the order, and the window signs its
/// [value] into each key it certifies for it.
@immutable
class BlockRelease {
  /// Takes every field.
  const BlockRelease({
    required this.work,
    required this.purpose,
    required this.repositories,
    required this.wholeProject,
    required this.tasks,
    required this.until,
  });

  /// What is started, in the words the sentence shows after `Work on`, such as `story “CCNG 7”`, `issue #12 “Fix the
  /// button”` or `plan “Round 13”`: at most 300 Unicode code points (`runes`, so an emoji counts once), none of them a
  /// control, format, surrogate, private-use or unassigned character or a line or paragraph separator of Unicode 16.0,
  /// empty only for a start pressed for one offer. The window reads no kind out of it.
  final String work;

  /// The stock it draws on: `planner/<plan>` for a plan, released once with one stock for all its work,
  /// `planner/<run>` for a start from the board, `planner/press/<offer>` for a start pressed for one offer.
  final String purpose;

  /// The repositories its tasks may reach, each 1 to 63 of `a-z 0-9 - .` with dashes or a single dot only between
  /// letters and digits, sorted by character code, each once; empty only beside [wholeProject].
  final List<String> repositories;

  /// Whether a task may also read every repository of the project.
  final bool wholeProject;

  /// From 1 to 1000: the unused keys that fit this release after the press, never a number to add.
  final int tasks;

  /// The end of the release.
  final DateTime until;

  /// The most [tasks] a release may name.
  static const mostTasks = 1000;

  /// The most Unicode code points [work] may have.
  static const mostWork = 300;

  /// The most characters [value] may have.
  static const mostValue = 2048;

  /// What the window says of a release whose [value] is longer than [mostValue].
  static const tooLarge = 'This release is too large to be signed in one go. Release less of it at once.';

  /// The value of the certificate extension `release@porelo`, made from this release alone:
  /// `v1:<purpose>:<work>:<reads>:<repositories>`, [purpose] and [work] as UTF-8 in base64url without padding,
  /// `<reads>` `project` where [wholeProject] holds and `own` where not, and [repositories] joined by commas. It holds no
  /// end, no count and no project: those are the certificate's own. Whether it may be signed is
  /// [BlockCertifyOrder.check]'s.
  String get value =>
      'v1:${_base64url(purpose)}:${_base64url(work)}:${wholeProject ? 'project' : 'own'}:${repositories.join(',')}';

  static String _base64url(String text) => base64Url.encode(utf8.encode(text)).replaceAll('=', '');
}

/// A certify that ended without certificates, with why. A window without certify answers a plain [BlockRefusal] whose
/// [BlockRefusal.notOffered] is true instead, never this.
class BlockCertifyRefused extends BlockRefusal {
  /// Takes why, its name and words, and what the machine said beside them.
  const BlockCertifyRefused(this.failure, super.name, super.words, {super.parameters, super.byMachine});

  /// The refusal [name] read as a failure; a name this window does not know is [BlockCertifyFailure.declined], keeping
  /// the name, words and parameters as they came.
  factory BlockCertifyRefused.fromMachine(String name, String words, {Map<String, Object?> parameters = const {}}) =>
      BlockCertifyRefused(
        BlockCertifyFailure.values.asNameMap()[name] ?? BlockCertifyFailure.declined,
        name,
        words,
        parameters: parameters,
        byMachine: true,
      );

  /// Why.
  final BlockCertifyFailure failure;
}

/// What was asked went out and no answer came, so nobody knows whether it was done: never a refusal.
class BlockUnanswered implements Exception {
  /// Takes why, in words for the person.
  const BlockUnanswered(this.words);

  /// Why, in words for the person.
  final String words;

  @override
  String toString() => words;
}

/// What a command run for a block ended with.
@immutable
class BlockRun {
  /// Takes the exit code and both outputs.
  const BlockRun(this.exit, this.out, this.err);

  /// The exit code.
  final int exit;

  /// The standard output.
  final String out;

  /// The standard error.
  final String err;
}

/// A model an agent may start with.
@immutable
class BlockModel {
  /// Takes the model's id and its readable name.
  const BlockModel(this.id, {this.label});

  /// The model's id, as a start names it.
  final String id;

  /// Its readable name, or null for its id alone.
  final String? label;
}

/// An agent a start on a machine may choose.
class BlockAgent {
  /// Takes the agent's name and what the window knows of it.
  const BlockAgent(
    this.name, {
    required this.choice,
    this.label,
    this.unready,
    this.models = const [],
    this.modelsWhy,
    this.efforts,
  });

  /// The agent's name, as a start names it.
  final String name;

  /// Its name in words, as its choice shows it; null where only [name] is known.
  final String? label;

  /// What a choice shows for it.
  final Widget choice;

  /// Why it cannot work there, or null when it can or the window cannot say.
  final String? unready;

  /// The models the window knows for it there; a model may still be typed.
  final List<BlockModel> models;

  /// Why its models could not be listed, or null when they could.
  final String? modelsWhy;

  /// The effort levels it takes: null when the window does not know them, empty when it takes none.
  final List<String>? efforts;
}

/// The window's sign-in of the agent a page chooses, on one machine. It notifies its listeners when [holds] or what
/// [panel] draws changes. What the machine cannot say holds nothing: its answer to the start decides then.
abstract interface class BlockSignIn implements Listenable {
  /// Follows [agent], by the name a start names it, called [label] for the person; null follows none. Never called
  /// while a page builds, since it notifies at once.
  void follow(String? agent, {String? label});

  /// Why nothing starts with the agent followed yet, in words, or null where its sign-in holds nothing back.
  String? get holds;

  /// The window's box with the sign-in and the taking over of one the machine holds; draws nothing where neither is
  /// needed.
  Widget panel();

  /// Lets go of it; a sign-in that runs goes on on the machine.
  void dispose();
}

/// The agents of a machine, and why any could not be asked.
class BlockAgents {
  /// Takes the agents and the failures, each named by what failed.
  const BlockAgents(this.agents, [this.failures = const {}]);

  /// The agents offered.
  final List<BlockAgent> agents;

  /// What could not be asked, by name, in the window's words.
  final Map<String, String> failures;
}

/// One step of a wizard.
class BlockWizardStep {
  /// Takes the step's title, its panel, its check and its review lines; [shown] false passes it over, though its
  /// lines stay on the review.
  const BlockWizardStep({
    required this.title,
    required this.panel,
    required this.check,
    required this.summary,
    this.words = '',
    this.shown = _always,
  });

  /// The step's title.
  final String title;

  /// What the step asks, in a sentence, or empty.
  final String words;

  /// The step's fields; the window draws the frame around them.
  final WidgetBuilder panel;

  /// Why the person cannot go on, or null when they can.
  final String? Function() check;

  /// The step's choices in words, one line each.
  final List<String> Function() summary;

  /// Whether the step has anything to choose now.
  final bool Function() shown;
}

bool _always() => true;

/// The factors a machine stretches the window's waits by; 1.0 changes nothing.
@immutable
class BlockLimits {
  /// Takes the four factors.
  const BlockLimits({this.services = 1, this.machines = 1, this.polling = 1, this.retries = 1});

  /// The factor of waits for a service.
  final double services;

  /// The factor of waits for a machine.
  final double machines;

  /// The factor of the time between two polls.
  final double polling;

  /// The factor of the number of retries.
  final double retries;
}

/// How much a log entry matters, least first.
enum BlockLogLevel {
  /// What was asked and answered.
  debug,

  /// What was done.
  info,

  /// What failed and can be gone on from.
  warn,

  /// What the block itself got wrong.
  error,
}

/// A row in the window's rail, at its top or under a machine. The window draws it.
@immutable
class BlockEntry {
  /// Takes the row's id, the place it opens, its label and icon, and what stands beside it.
  const BlockEntry({
    required this.id,
    required this.place,
    required this.label,
    required this.icon,
    this.parent,
    this.count,
    this.countWords,
    this.badge,
    this.startsOpen = false,
  });

  /// Names the row among the block's rows of one machine, or of none.
  final String id;

  /// The row it stands under, or null for one directly under the machine, or at the top.
  final String? parent;

  /// The place it opens, the block's own text.
  final String place;

  /// Its label.
  final String label;

  /// Its icon.
  final IconData icon;

  /// The number beside it, or null where it is unknown or there is none; never 0 for unknown.
  final int? count;

  /// What [count] counts, said to a person who cannot see it or points at it; null where the number speaks for itself.
  final String? countWords;

  /// A short word beside it, or null for none.
  final String? badge;

  /// Whether the rows under it are unfolded at each start of the window; the person's fold then stands.
  final bool startsOpen;
}

/// Where a block's page stands: a machine or none, and the block's own text, which the window keeps and never reads.
@immutable
class BlockPlace {
  /// Takes the block's text and the machine's id.
  const BlockPlace({required this.place, this.machine});

  /// The machine's id, or null for a place of no machine.
  final String? machine;

  /// The block's own text.
  final String place;

  @override
  bool operator ==(Object other) => other is BlockPlace && other.machine == machine && other.place == place;

  @override
  int get hashCode => Object.hash(machine, place);

  @override
  String toString() => 'BlockPlace($machine, $place)';
}

/// A part of what a block's pages are for: a question and its answer.
@immutable
class BlockHelp {
  /// Takes the title and the words.
  const BlockHelp(this.title, this.words);

  /// Its title.
  final String title;

  /// Its words.
  final String words;
}

/// What the window gives a page to show with it.
@immutable
class BlockPageFrame {
  /// Takes the window's page note and its help button.
  const BlockPageFrame({required this.note, required this.help});

  /// The window's note on the page, placed once.
  final Widget note;

  /// The window's button that opens help.
  final Widget help;
}

/// How much a panel may interrupt, as the window's own notifications do.
enum BlockUrgency {
  /// A decision waits on the person.
  waiting,

  /// Something finished well.
  finishedWell,

  /// Something finished badly.
  finishedBadly,

  /// Somebody else answered it, such as a plan's deputy, and the person only reads it: it neither counts as needing
  /// them nor interrupts.
  answered,
}

/// A whole row of Needs you. Title and urgency are all the window notifies with.
abstract interface class BlockPanel {
  /// Names the panel within its block, the same while what it is about stays the same.
  String get id;

  /// The machine's id.
  String get machine;

  /// Since when it waits.
  DateTime get since;

  /// How much it may interrupt.
  BlockUrgency get urgency;

  /// The project on [machine] it is about, or null where it is about none; the person mutes notices by project.
  String? get project;

  /// Its title, one line.
  String get title;

  /// Whether the panel answers the person's search.
  bool matches(String query);

  /// Draws it, within the width and height it is given.
  Widget build(BuildContext context);

  /// Draws it after it was resolved, or null where the window keeps its title alone.
  Widget? resolved(BuildContext context);
}

/// Where a task takes a block's elements.
enum BlockSlot {
  /// A line under the head of the task's row: each block's element on a line of its own, laid out at most 160 logical
  /// pixels high.
  rowLine,

  /// The end of the task's row: every block's element stacked in one column, each laid out at most 160 logical pixels
  /// high and the column at most 160 wide. On a Work row the column stands at the row's end, and under it in a narrow
  /// window; on a Needs-you card it stands under the row's head, at its end in a wide window.
  rowTrailing,

  /// The fields of the task's page.
  detailFields,

  /// The head of the task's page.
  pageHeader,

  /// The line above the task's terminal or log under *Work*, after its names and buttons: a link one line of buttons
  /// high. Every block's stands beside the others, and breaks into a further line where the width runs out.
  terminalBar,
}

/// What of a task a block reports itself, so that the window leaves its own row out.
enum BlockReported {
  /// That the task ended.
  end,
}

/// What a block knows of a task that the window decides by.
@immutable
class BlockTaskFacts {
  /// Takes whether the task may push.
  const BlockTaskFacts({this.mayPush});

  /// Whether the task writes code that is pushed, or null where the block does not know.
  final bool? mayPush;
}

/// What became of a level the person chose.
@immutable
class BlockLevelAnswer {
  /// Takes the level that holds now and, where it is not the chosen one, why not.
  const BlockLevelAnswer(this.taken, {this.whyNot});

  /// The level that holds now, or null where the block cannot say.
  final BlockLogLevel? taken;

  /// Why the chosen level was not taken, or null where it was.
  final String? whyNot;
}

/// A command of a block in the window's finder.
@immutable
class BlockCommand {
  /// Takes the command's id, its label, what it does, and why it cannot be used now.
  const BlockCommand({required this.id, required this.label, required this.run, this.words = '', this.unavailable});

  /// Names the command within its block.
  final String id;

  /// What the finder calls it.
  final String label;

  /// What it does, in a sentence, or empty.
  final String words;

  /// Why it cannot be used now, or null when it can.
  final String? unavailable;

  /// Does it.
  final Future<void> Function() run;
}

/// How a task's agent ended, as its machine recorded it.
@immutable
class BlockAgentEnd {
  /// Takes the end's time, whether the agent finished, and what it left.
  const BlockAgentEnd({
    required this.at,
    required this.finished,
    this.error = '',
    this.lastAnswer = '',
    this.unpushed = 0,
  });

  /// When, as the machine wrote it.
  final String at;

  /// Whether the agent answered its prompt to the end.
  final bool finished;

  /// What went wrong, or empty.
  final String error;

  /// The agent's last answer, or empty.
  final String lastAnswer;

  /// How many changed files never reached the gate.
  final int unpushed;
}

/// How a task said its own work ended.
@immutable
class BlockOutcome {
  /// Takes the machine's word, the reason and the time.
  const BlockOutcome(this.outcome, {this.why = '', this.at = ''});

  /// The machine's word, such as `DONE`; empty where it named none.
  final String outcome;

  /// The reason given, or empty.
  final String why;

  /// When, as the machine wrote it.
  final String at;
}

/// One branch a task's work landed on, as the machine gives it.
@immutable
class BlockLanding {
  /// Takes the branch, its ref, its remote and the commit.
  const BlockLanding({required this.branch, required this.ref, required this.remote, required this.commit});

  /// The branch.
  final String branch;

  /// Its ref.
  final String ref;

  /// Its remote.
  final String remote;

  /// The commit.
  final String commit;
}

/// A task as its machine lists it.
@immutable
class BlockTaskRow {
  /// Takes what the machine lists.
  const BlockTaskRow({
    required this.task,
    required this.name,
    required this.running,
    this.run,
    this.repository = '',
    this.callerKey = '',
    this.agentEnd,
    this.outcome,
    this.landed,
    this.mayPush,
  });

  /// The task: its machine, its project and its container.
  final BlockTask task;

  /// Its name within the project.
  final String name;

  /// Whether its container is up.
  final bool running;

  /// What tells this run from a later task's of the same name, or null where the machine does not say.
  final String? run;

  /// The repository it works in; empty is the project's own.
  final String repository;

  /// The key its starter gave; empty where none was given or the machine keeps none.
  final String callerKey;

  /// How its agent ended, or null while it has not or the machine does not say.
  final BlockAgentEnd? agentEnd;

  /// How the task said its work ended, or null where nothing is recorded.
  final BlockOutcome? outcome;

  /// Where its work landed: empty while it waits, null where the machine does not say.
  final List<BlockLanding>? landed;

  /// Whether it may push, or null where the machine does not say.
  final bool? mayPush;
}
