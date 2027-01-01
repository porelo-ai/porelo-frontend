import 'package:porelo_contracts_daemon/machine.dart' as contract;
import 'package:porelo_contracts_daemon/messaging.dart' as contract;

import 'protection.dart';
import 'wire.dart';

/// Someone who has joined a conversation.
class MessageMember {
  /// The name the join was given.
  final String person;

  /// The account the transport made for them.
  final String user;

  /// Constructor taking both.
  const MessageMember({required this.person, required this.user});

  /// Reads one from a reply.
  factory MessageMember.from(contract.MessageMember said) => MessageMember(person: said.person, user: said.user);
}

/// What letting a person into a conversation answered: every join is an invitation of the person's own login, with no
/// password.
class MessagesJoined {
  /// The transport it is on.
  final String transport;

  /// The login as the transport gave it, passed through: for Matrix `homeserver`, `user` and `room`, and
  /// `port` where the homeserver is the machine's own loopback.
  final Map<String, String> login;

  /// What a terminal prints.
  final String shown;

  /// Constructor taking every field.
  const MessagesJoined({required this.transport, required this.login, required this.shown});

  /// Reads one from a reply.
  factory MessagesJoined.from(contract.JoinMessagesAnswer said) =>
      MessagesJoined(transport: said.transport, login: said.login, shown: said.shown);

  /// The person's account, as the room lists it; empty where the machine named none.
  String get user => login['user'] ?? '';
}

/// One account in a conversation's room, as the transport claims it.
class RoomMember {
  /// The account's id in the room.
  final String id;

  /// The name the room shows for it.
  final String shown;

  /// `join` or `invite`; a word this build does not know is kept as it came.
  final String state;

  /// `task`, `person`, `helper` or `other`; a word this build does not know is kept as it came.
  final String kind;

  /// The task it is, only where this machine recorded one.
  final String? task;

  /// Constructor taking every field.
  const RoomMember({required this.id, required this.shown, required this.state, required this.kind, this.task});

  /// Reads one from a reply.
  factory RoomMember.from(contract.RoomMember said) =>
      RoomMember(id: said.id, shown: said.shown, state: said.state, kind: said.kind, task: wireOptional(said.task));
}

/// A conversation's room and everybody in it.
class RoomMembers {
  /// The room's address as the machine gave it, checked by whoever opens it.
  final String room;

  /// Everybody in it or invited, whole.
  final List<RoomMember> members;

  /// Constructor taking both.
  const RoomMembers({required this.room, required this.members});
}

/// The port a person's own Matrix client reaches a machine's homeserver at, as the machine's `Node` says.
class MatrixPort {
  /// The port, or null where the machine names none.
  final int? port;

  /// Why the machine gives no port although one is set, in its words, or null.
  final String? refused;

  /// Constructor taking both.
  const MatrixPort({this.port, this.refused});

  /// Reads it from a `Node` reply; throws a [FormatException] for a port that is no number or a refusal that is
  /// no text, never read as none.
  factory MatrixPort.from(contract.NodeAnswer said) =>
      MatrixPort(port: said.matrixPort, refused: said.matrixPortRefused);
}

/// One thing that makes a message wait, worded where it was found and never here.
class HeldExplanation {
  /// The filter's name for its rule, or empty where the explanation is Porelo's.
  final String ruleId;

  /// Why the message waits, in one short sentence.
  final String summary;

  /// What was found, in full, or empty.
  final String reason;

  /// Constructor taking every field.
  const HeldExplanation({required this.summary, this.ruleId = '', this.reason = ''});

  /// Reads one from a reply.
  factory HeldExplanation.from(contract.HeldExplanation said) =>
      HeldExplanation(ruleId: said.ruleId, summary: said.summary, reason: said.reason);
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

  /// filter, every-message, outside, or empty for any other: what kind of reason it waits for.
  final String cause;

  /// Why it waits, each in the machine's order.
  final List<HeldExplanation> explanations;

  /// How the task of this machine that wrote it was protected when this host first recorded it; null where no task of this machine did.
  final RecordedProtection? sender;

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
    this.cause = '',
    this.explanations = const [],
    this.sender,
  });

  /// Reads one from a reply.
  factory HeldMessage.from(contract.HeldMessage said) => HeldMessage(
    task: said.task,
    standing: said.standing,
    message: said.message,
    id: said.id,
    role: said.role,
    peer: said.peer,
    kind: said.kind,
    at: said.at,
    reason: said.reason,
    direction: said.direction,
    cause: said.cause,
    explanations: [for (final each in said.explanations) HeldExplanation.from(each)],
    sender: switch (said.weaker) {
      final weaker? => RecordedProtection(weaker: weaker, runtime: said.runtime, lacks: said.lacks),
      null => null,
    },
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

  /// filter, every-message, outside, or empty for any other: what kind of reason it waits for.
  final String cause;

  /// Why it waits, each in the machine's order.
  final List<HeldExplanation> explanations;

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
    this.cause = '',
    this.explanations = const [],
  });

  /// Reads one from a reply.
  factory HeldMessageRead.from(contract.ReadHeldAnswer said) => HeldMessageRead(
    outcome: said.outcome,
    standing: said.standing,
    message: said.message,
    id: said.id,
    role: said.role,
    peer: said.peer,
    kind: said.kind,
    at: said.at,
    text: said.text,
    reason: said.reason,
    direction: said.direction,
    cause: said.cause,
    explanations: [for (final each in said.explanations) HeldExplanation.from(each)],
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
  factory MessageRelease.from(contract.ReleaseAnswer said) =>
      MessageRelease(outcome: said.outcome, message: said.message, id: said.id, detail: said.detail);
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

  /// How the task of this machine that wrote it was protected then; null where no task of this machine did.
  final RecordedProtection? sender;

  /// Constructor taking every field.
  const TalkEvent({
    required this.task,
    required this.at,
    required this.event,
    required this.message,
    required this.id,
    required this.peer,
    required this.detail,
    this.sender,
  });

  /// Reads one from a reply.
  factory TalkEvent.from(contract.TalkAnswer said) => TalkEvent(
    task: said.task,
    at: said.at,
    event: said.event,
    message: said.message,
    id: said.id,
    peer: said.peer,
    detail: said.detail,
    sender: switch (said.weaker) {
      final weaker? => RecordedProtection(weaker: weaker, runtime: said.runtime, lacks: said.lacks),
      null => null,
    },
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
  factory TalkPeer.from(contract.TalkPeer said) => TalkPeer(
    name: said.name,
    address: said.address,
    trust: said.trust,
    perDay: said.perDay,
    mode: said.mode,
    held: said.held,
    sentToday: said.sentToday,
    receivedToday: said.receivedToday,
  );

  /// Whether a message to it goes without a person reading it first. Never while it is held.
  bool get reachable => !held && (mode == 'allow' || mode == 'off');
}
