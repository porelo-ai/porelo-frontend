import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'element_desktop.dart';
import 'fleet_backend.dart';
import 'homeserver_forwards.dart';
import 'homeserver_ports.dart';
import 'login_forward.dart' show ForwardRefused;
import 'lost_contact.dart';
import 'machines.dart';
import 'settings.dart';
import 'settings/machines.dart' show isMatrixPort;
import 'this_computer.dart';

/// Why a chat was not opened, in words for a person.
class ChatRefused implements Exception {
  /// Constructor taking the words, and whether the person left it themselves.
  const ChatRefused(this.words, {this.left = false});

  /// Why, in words for a person.
  final String words;

  /// Whether the person gave no name when asked: they know why nothing opened.
  final bool left;

  @override
  String toString() => words;
}

/// Asks the person for the name they go by in the chats of [machine]; null where they gave none.
typedef AskChatName = Future<String?> Function(Machine machine);

/// Whether [conversation] is the chat of a plan, as the machine names one.
bool isPlansChat(String? conversation) => conversation != null && conversation.startsWith(_plans);

const _plans = 'plan-';

final _chatName = RegExp(r'^[a-z][a-z0-9-]*$');

/// Why a person cannot name a task's chat [name], in words, or null where they can.
String? chatNameProblem(String name) => !_chatName.hasMatch(name)
    ? 'A chat\'s name starts with a lowercase letter and holds only lowercase letters, digits and "-".'
    : name.length > 48
    ? "A chat's name has at most 48 characters."
    // A task there would read as the plan's own work, and talk in that plan's chat where there is one.
    : isPlansChat(name)
    ? 'Names that begin with "$_plans" are the chats of plans. Choose another.'
    : null;

/// [room] as the machine gave it, where it is a room's alias, `#name:server`, that one part of a link's path can
/// carry; null for anything else, so nothing the machine says leads Element elsewhere.
String? roomAlias(String room) => room.length <= 255 && _alias.hasMatch(room) ? room : null;

final _alias = RegExp(r'^#[^#:/?\\\p{C}\p{Z}]+:(?:\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9.\-]+)(?::[0-9]{1,5})?$', unicode: true);

/// Opens a chat of a machine in the person's own Element: the room as the machine names it, at the machine's
/// homeserver, signed in there by the person themselves.
class PlanChats {
  /// Constructor taking the machines, where a person's name is kept, and what forwards a machine's homeserver.
  PlanChats({required this._machines, required this._settings, required this._forwards});

  final Machines _machines;
  final Settings _settings;
  final HomeserverForwards _forwards;

  final _opening = <(Machine, String, String), Future<void>>{};
  final _last = <String, Future<void>>{};
  bool _disposed = false;

  /// Lets a chat still being opened end without joining anybody or starting anything more.
  void dispose() => _disposed = true;

  /// Throws where nobody waits for the chat any more, or [backend] is no longer how [machine] is reached: what was
  /// asked before holds for neither.
  void _stillWanted(Machine machine, FleetBackend backend) {
    if (_disposed) throw const ChatRefused('The window was closed, so no chat was opened.');
    final letGo = _machines.all.any((each) => each.name == machine.name && each.disconnected);
    if (letGo || !identical(_machines.watching(machine)?.backend, backend)) {
      throw ChatRefused('${machine.name} is no longer connected here, so no chat was opened.');
    }
  }

  /// Opens [conversation] of [project] on [machine]; ends once Element was started at its room, and throws a
  /// [ChatRefused] where it was not. [askName] is asked only where the person's name on [machine] is not known.
  ///
  /// One at a time for each machine, so two chats opened at once ask for one name and raise one forward; the same chat
  /// asked for twice at once is opened once.
  Future<void> open(Machine machine, String project, String conversation, {required AskChatName askName}) {
    final asked = (machine, project, conversation);
    if (_opening[asked] case final underway?) return underway;
    final opened = (_last[machine.name] ?? Future<void>.value()).then(
      (_) => _open(machine, project, conversation, askName),
    );
    final ended = opened.then((_) {}, onError: (Object _) {});
    _opening[asked] = opened;
    _last[machine.name] = ended;
    unawaited(
      ended.then((_) {
        _opening.remove(asked);
        if (identical(_last[machine.name], ended)) _last.remove(machine.name);
      }),
    );
    return opened;
  }

  Future<void> _open(Machine machine, String project, String conversation, AskChatName askName) async {
    try {
      await _openIt(machine, project, conversation, askName);
    } on ChatRefused {
      rethrow;
    } on Object catch (fault) {
      throw ChatRefused('The chat could not be opened: $fault');
    }
  }

  Future<void> _openIt(Machine machine, String project, String conversation, AskChatName askName) async {
    final element = elementDesktop;
    if (!await element.installed()) {
      throw const ChatRefused(
        'Element is not installed on this computer, and a chat opens in it. It is offered at '
        'https://element.io/download.',
      );
    }
    if (!machine.sharesPortsHere && machine.host.isEmpty) {
      throw ChatRefused(
        '${machine.name} is reached through a socket this window does not forward, so its homeserver cannot be '
        'reached from here.',
      );
    }
    if (machine.disconnected) throw ChatRefused('${machine.name} is disconnected. Connect it first.');
    final backend = _machines.watching(machine)?.backend;
    if (backend == null) throw ChatRefused('${machine.name} is not answering yet: it is being opened.');
    final room = await _asked(machine, backend, () => backend.roomMembers(project, conversation));
    _addressOf(machine, room);
    final port = _portOf(machine, await _asked(machine, backend, backend.matrixPort));
    final members = await _letIn(machine, backend, project, conversation, room, askName);
    final address = _addressOf(machine, members);
    final homeserver = await _reach(machine, backend, port);
    _stillWanted(machine, backend);
    try {
      await element.open(homeserver: homeserver, machine: machine.name, room: address);
    } on Object catch (refused) {
      throw ChatRefused('Element could not be started: ${startRefusal(refused) ?? refused}');
    }
  }

  static String _addressOf(Machine machine, RoomMembers room) =>
      roomAlias(room.room) ??
      (throw ChatRefused('${machine.name} named no room address this window can open, so nothing was opened.'));

  static int _portOf(Machine machine, MatrixPort said) {
    if (said.refused case final why?) throw ChatRefused('${machine.name} gives no Matrix port: $why');
    final port = said.port;
    if (port == null) {
      throw ChatRefused('${machine.name} names no Matrix port for your account, so its homeserver is not reached.');
    }
    if (!isMatrixPort(port)) {
      throw ChatRefused(
        '${machine.name} named port $port for its homeserver, which is not one between 1024 and 65535.',
      );
    }
    // A host's card is what the person took in; what the host itself answers opens no other port of it.
    if (machine.hostCard case final card? when card.matrixPort != port) {
      throw ChatRefused("${machine.name} named port $port for its homeserver, which is not the one on its card.");
    }
    return port;
  }

  /// Makes sure the person is in the room or invited into it, and answers the room as it stands then.
  Future<RoomMembers> _letIn(
    Machine machine,
    FleetBackend backend,
    String project,
    String conversation,
    RoomMembers room,
    AskChatName askName,
  ) async {
    // A host admitted the person under the login on its card; elsewhere only they know their name.
    final known = machine.hostCard?.login ?? _settings.chatName(machine.name);
    final person = known ?? await askName(machine);
    _stillWanted(machine, backend);
    if (person == null) throw const ChatRefused('No name was given, so no chat was opened.', left: true);
    bool lists(RoomMembers room, String? user) =>
        user != null &&
        user.isNotEmpty &&
        room.members.any((each) => each.id == user && (each.state == 'join' || each.state == 'invite'));

    final joined = await _asked(machine, backend, () => backend.messageMembers(project, conversation));
    var user = joined.where((each) => each.person == person).firstOrNull?.user;
    var now = room;
    if (!lists(now, user)) {
      user = await _asked(machine, backend, () async {
        try {
          return (await backend.joinMessages(project, conversation, person)).user;
        } on DaemonRefusal catch (refusal) {
          // In this very chat already, which is what was wanted.
          if (refusal.name == 'MemberExists') return '${refusal.parameters['user'] ?? ''}';
          // A name the machine takes no more is asked for again at the next opening.
          if (refusal.name == 'ConversationRefused') await _settings.rememberChatName(machine.name, null);
          rethrow;
        }
      });
      now = await _asked(machine, backend, () => backend.roomMembers(project, conversation));
      if (!lists(now, user)) {
        throw ChatRefused('${machine.name} does not list $person in this chat, so it was not opened.');
      }
    }
    if (machine.hostCard == null) await _settings.rememberChatName(machine.name, person);
    return now;
  }

  /// Where Element here reaches [machine]'s homeserver: this computer's own port, or one forwarded to the machine's.
  Future<String> _reach(Machine machine, FleetBackend backend, int port) async {
    if (!machine.sharesPortsHere) {
      try {
        await _forwards.hold(machine, port);
      } on Object catch (fault) {
        throw ChatRefused("${machine.name}'s homeserver cannot be reached from here: $fault");
      }
      _stillWanted(machine, backend);
      final here = _forwards.portOf(machine);
      if (here == null) {
        throw ChatRefused(
          "${machine.name}'s homeserver cannot be reached from here: "
          '${_forwards.problemOf(machine) ?? 'the forward did not come up.'}',
        );
      }
      try {
        return homeserverAddress(machine, here);
      } on ForwardRefused catch (refused) {
        throw ChatRefused("${machine.name}'s homeserver cannot be reached from here: ${refused.words}");
      }
    }
    return 'http://127.0.0.1:$port';
  }

  /// [ask]'s answer while it is still wanted, or a [ChatRefused] in the machine's words.
  Future<T> _asked<T>(Machine machine, FleetBackend backend, Future<T> Function() ask) async {
    _stillWanted(machine, backend);
    final answer = await _answerOf(machine, ask);
    _stillWanted(machine, backend);
    return answer;
  }

  static Future<T> _answerOf<T>(Machine machine, Future<T> Function() ask) async {
    try {
      return await ask();
    } on FeatureNotSupported {
      throw ChatRefused("${machine.name}'s Porelo cannot open a chat.");
    } on DaemonRefusal catch (refusal) {
      final said = refusal.parameters['message'];
      throw ChatRefused(switch (refusal.name) {
        'NoRoom' => "${machine.name} does not find this chat.",
        'NoTransport' => '${machine.name} has no transport that carries a chat.',
        'HomeserverUnreachable' => "${machine.name}'s homeserver is not reachable: ${said ?? 'it did not say why'}",
        final name => '${machine.name} refused it: ${said ?? name}',
      });
    } on UnreadableAnswer catch (unread) {
      throw ChatRefused('${machine.name} answered in a form this window cannot read: ${unread.message}');
    } on Disconnected catch (lost) {
      throw ChatRefused(lostContact(lost, machine.name));
    } on FormatException catch (unread) {
      throw ChatRefused('${machine.name} answered in a form this window cannot read: ${unread.message}');
    } on Object catch (fault) {
      throw ChatRefused('${machine.name} could not be asked: $fault');
    }
  }
}
