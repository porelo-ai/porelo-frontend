import 'wire.dart';

/// A project's conversation, on a transport that keeps one: its room, for Matrix.
class ProjectMessages {
  /// The transport, as a peer's address names it: `matrix`.
  final String transport;

  /// What the transport calls it (a room's id), or empty before it was set up on this machine.
  final String conversation;

  /// What the project's messages reach through it, as the transport says: its homeserver.
  final List<String> reaches;

  /// Whether this machine can carry the project's messages now.
  final bool ready;

  /// Why not, in the machine's words, or empty.
  final String detail;

  /// Whether it must stay on this machine's loopback: an `offline` project.
  final bool loopbackOnly;

  /// Why its messages wait now, in the machine's words (the vault locked), or empty while they move.
  /// Empty from a daemon older than the field, which says nothing either way.
  final String waits;

  /// The dependency an interface can act on; unknown values are kept without guessing an action.
  final String waitsOn;

  /// The vault file checked by the daemon, or empty when it did not name one.
  final String vault;

  /// Constructor taking every field.
  const ProjectMessages({
    required this.transport,
    required this.conversation,
    required this.reaches,
    required this.ready,
    required this.detail,
    required this.loopbackOnly,
    this.waits = '',
    this.waitsOn = '',
    this.vault = '',
  });

  /// Reads one from a reply, or null where there is none.
  static ProjectMessages? of(Object? value) => value is Map<String, dynamic>
      ? ProjectMessages(
          transport: wireString(value, 'transport'),
          conversation: wireString(value, 'conversation'),
          reaches: wireStrings(value, 'reaches'),
          ready: value['ready'] == true,
          detail: wireString(value, 'detail'),
          loopbackOnly: value['loopbackOnly'] == true,
          waits: wireString(value, 'waits'),
          waitsOn: wireString(value, 'waitsOn'),
          vault: wireString(value, 'vault'),
        )
      : null;
}

/// Someone who has joined a project's conversation.
class MessageMember {
  /// The name the join was given.
  final String person;

  /// The account the transport made for them.
  final String user;

  /// Constructor taking both.
  const MessageMember({required this.person, required this.user});

  /// Reads one from a reply.
  factory MessageMember.from(Map<String, dynamic> map) =>
      MessageMember(person: wireString(map, 'person'), user: wireString(map, 'user'));
}

/// What removing a joined person answered, including any account the transport kept.
class MessageMemberRemoved {
  /// The remaining account, or empty when nothing remained.
  final String user;

  /// Whether the transport kept the account.
  final bool kept;

  /// The daemon's explanation of the kept account.
  final String why;

  /// Constructs the daemon's removal answer.
  const MessageMemberRemoved({required this.user, required this.kept, required this.why});

  /// Reads each known field, tolerating older replies.
  factory MessageMemberRemoved.from(Map<String, dynamic> map) =>
      MessageMemberRemoved(user: wireString(map, 'user'), kept: map['kept'] == true, why: wireString(map, 'why'));
}

/// What joining a project's conversation answered: **once**, the login in it and nowhere else.
class MessagesJoined {
  /// The transport it is on.
  final String transport;

  /// The login as the transport gave it, passed through: for Matrix `homeserver`, `user`, `room`,
  /// `password`, and `loopback` ("true") with `port` where the homeserver is the machine's loopback.
  final Map<String, String> login;

  /// What a terminal prints.
  final String shown;

  /// Whether the person's existing account was invited into this room rather than made: its login has no password,
  /// and the person accepts the invitation in the client they use already. False where a daemon does not say.
  final bool invited;

  /// Constructor taking every field.
  const MessagesJoined({required this.transport, required this.login, required this.shown, this.invited = false});

  /// Reads one from a reply.
  factory MessagesJoined.from(Map<String, dynamic> map) => MessagesJoined(
    transport: wireString(map, 'transport'),
    login: wireStringMap(map, 'login'),
    shown: wireString(map, 'shown'),
    invited: map['invited'] == true,
  );

  /// Whether the homeserver is the machine's own loopback, so a client elsewhere needs [port] forwarded.
  bool get loopback => login['loopback'] == 'true';

  /// The loopback port to forward, or null.
  int? get port => int.tryParse(login['port'] ?? '');
}

/// One message a person is asked to decide about, as `Held` lists it: **never its text**, which is
/// read on its own with `ReadHeld` when somebody opens it.
class HeldMessage {
  /// Container name of the task whose mailbox it is in.
  final String task;

  /// held, refused-by-filter, refused-by-person or unchecked. A plain string: a standing this build
  /// has not heard of is shown, not dropped.
  final String standing;

  /// Its file name.
  final String message;

  /// Its message id, or empty when none could be read.
  final String id;

  /// ROLE_USER when a person wrote it, ROLE_AGENT when a task did, or empty.
  final String role;

  /// The peer it was going to or came from, or empty.
  final String peer;

  /// question, answer, status, review-request or handover, or empty.
  final String kind;

  /// When the host first recorded it, RFC 3339, or empty.
  final String at;

  /// Why it is held, or for a refused one the filter's own answer.
  final String reason;

  /// out when it was leaving, in when it arrived from a peer, or empty from a daemon older than the
  /// field, which says nothing either way.
  final String direction;

  /// Constructor taking every field.
  const HeldMessage({
    required this.task,
    required this.standing,
    required this.message,
    required this.id,
    required this.role,
    required this.peer,
    required this.kind,
    required this.at,
    required this.reason,
    this.direction = '',
  });

  /// Reads one from a reply.
  factory HeldMessage.from(Map<String, dynamic> map) => HeldMessage(
    task: wireString(map, 'task'),
    standing: wireString(map, 'standing'),
    message: wireString(map, 'message'),
    id: wireString(map, 'id'),
    role: wireString(map, 'role'),
    peer: wireString(map, 'peer'),
    kind: wireString(map, 'kind'),
    at: wireString(map, 'at'),
    reason: wireString(map, 'reason'),
    direction: wireString(map, 'direction'),
  );

  /// Whether a person still has something to decide: held, or refused by the filter and so still
  /// deliverable after all. What a person refused for good, or the filter could not check, is only
  /// listed because it is still there.
  bool get waits => standing == 'held' || standing == 'refused-by-filter';

  /// How to name it to the machine: the file, which is what was listed, never a guess.
  String get handle => message.isNotEmpty ? message : id;
}

/// One message read in full with `ReadHeld`, so a person decides about what it says.
class HeldMessageRead {
  /// FOUND, NO_SUCH_MESSAGE or AMBIGUOUS.
  final String outcome;

  /// As [HeldMessage.standing], or empty when it was not found.
  final String standing;

  /// Its file name, which the decision names, so what was read is what is decided.
  final String message;

  /// Its message id, or empty.
  final String id;

  /// ROLE_USER, ROLE_AGENT, or empty.
  final String role;

  /// The peer, or empty.
  final String peer;

  /// Its kind, or empty.
  final String kind;

  /// When it was first recorded, or empty.
  final String at;

  /// Its parts in order, exactly as written. **Shown as text and never interpreted**: no markup, no
  /// link, nothing fetched.
  final List<String> text;

  /// Why it is held, or the filter's own answer.
  final String reason;

  /// out, in, or empty, as [HeldMessage.direction].
  final String direction;

  /// Constructor taking every field.
  const HeldMessageRead({
    required this.outcome,
    required this.standing,
    required this.message,
    required this.id,
    required this.role,
    required this.peer,
    required this.kind,
    required this.at,
    required this.text,
    required this.reason,
    this.direction = '',
  });

  /// Reads one from a reply.
  factory HeldMessageRead.from(Map<String, dynamic> map) => HeldMessageRead(
    outcome: wireString(map, 'outcome'),
    standing: wireString(map, 'standing'),
    message: wireString(map, 'message'),
    id: wireString(map, 'id'),
    role: wireString(map, 'role'),
    peer: wireString(map, 'peer'),
    kind: wireString(map, 'kind'),
    at: wireString(map, 'at'),
    text: wireStrings(map, 'text'),
    reason: wireString(map, 'reason'),
    direction: wireString(map, 'direction'),
  );

  /// Whether it was there to read.
  bool get found => outcome == 'FOUND';
}

/// What `Release` did with one message.
class MessageRelease {
  /// RELEASED, REFUSED, DELIVERED_DESPITE_FILTER, NOT_DELIVERABLE, NO_SUCH_MESSAGE or AMBIGUOUS.
  final String outcome;

  /// The file it acted on, or empty.
  final String message;

  /// The message id, or empty.
  final String id;

  /// Why, for NOT_DELIVERABLE.
  final String detail;

  /// Constructor taking every field.
  const MessageRelease({required this.outcome, required this.message, required this.id, required this.detail});

  /// Reads one from a reply.
  factory MessageRelease.from(Map<String, dynamic> map) => MessageRelease(
    outcome: wireString(map, 'outcome'),
    message: wireString(map, 'message'),
    id: wireString(map, 'id'),
    detail: wireString(map, 'detail'),
  );
}

/// Something that happened to a message in one mailbox, as `Talk` streams it. **Never what the
/// message said.**
class TalkEvent {
  /// Container name of the task whose mailbox it is about.
  final String task;

  /// When, RFC 3339.
  final String at;

  /// taken, queued, sent, deferred, held, delivered, duplicate, refused or overridden.
  final String event;

  /// The message's file name.
  final String message;

  /// Its id, or empty.
  final String id;

  /// The peer, or empty.
  final String peer;

  /// Why, for the events that have a why.
  final String detail;

  /// Constructor taking every field.
  const TalkEvent({
    required this.task,
    required this.at,
    required this.event,
    required this.message,
    required this.id,
    required this.peer,
    required this.detail,
  });

  /// Reads one from a reply.
  factory TalkEvent.from(Map<String, dynamic> map) => TalkEvent(
    task: wireString(map, 'task'),
    at: wireString(map, 'at'),
    event: wireString(map, 'event'),
    message: wireString(map, 'message'),
    id: wireString(map, 'id'),
    peer: wireString(map, 'peer'),
    detail: wireString(map, 'detail'),
  );
}

/// One peer a task may address, and what a person decided about it, as `Peers` answers.
class TalkPeer {
  /// What a message addresses.
  final String name;

  /// `<transport>:<rest>`.
  final String address;

  /// vouched or external: whether what arrives from it is checked again here.
  final String trust;

  /// How many messages a day this task may exchange with it, each way.
  final int perDay;

  /// prompt, allow, deny or off. A plain string: a mode this build has not heard of is shown.
  final String mode;

  /// Whether everything for this peer waits, whatever the mode says.
  final bool held;

  /// How many went to it today, or null from a daemon that does not say.
  final int? sentToday;

  /// How many came from it today, or null from a daemon that does not say.
  final int? receivedToday;

  /// Constructor taking every field.
  const TalkPeer({
    required this.name,
    required this.address,
    required this.trust,
    required this.perDay,
    required this.mode,
    required this.held,
    this.sentToday,
    this.receivedToday,
  });

  /// Reads one from a reply.
  factory TalkPeer.from(Map<String, dynamic> map) => TalkPeer(
    name: wireString(map, 'name'),
    address: wireString(map, 'address'),
    trust: wireString(map, 'trust'),
    perDay: wireInt(map, 'perDay'),
    mode: wireString(map, 'mode'),
    held: map['held'] == true,
    // Absent is not zero: an older daemon cannot say, and zero would claim nothing was used.
    sentToday: map['sentToday'] is num ? (map['sentToday'] as num).toInt() : null,
    receivedToday: map['receivedToday'] is num ? (map['receivedToday'] as num).toInt() : null,
  );

  /// Whether a message to it goes without a person reading it first. Never while it is held.
  bool get reachable => !held && (mode == 'allow' || mode == 'off');
}

/// What `Say` did: written into the outbox, never yet *sent*.
class Said {
  /// The file written into the outbox.
  final String message;

  /// WRITTEN.
  final String outcome;

  /// Constructor taking every field.
  const Said({required this.message, required this.outcome});

  /// Reads one from a reply.
  factory Said.from(Map<String, dynamic> map) =>
      Said(message: wireString(map, 'message'), outcome: wireString(map, 'outcome'));
}
