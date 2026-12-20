import 'dart:async';

import 'models.dart';
import 'models/wire.dart';
import 'porelo_session.dart';

/// What a task may reach and say: its network clearance, and the prompts, held messages and talk that wait for a person.
///
/// Every call goes over the one [PoreloSession] it was given, and none opens a session of its own.
class ClearanceApi {
  /// Constructor taking the session its calls go over.
  ClearanceApi(this._session);

  final PoreloSession _session;

  /// The curated destination sets installed on this machine, and where they were found.
  ///
  /// Scanned every time rather than fixed: a set an operator drops into their own directory turns
  /// up without anything being rebuilt, and theirs wins over a packaged one of the same name —
  /// which is why the locations come back in search order.
  Future<(List<EgressSet>, List<String>)> sets() async {
    final reply = await _session.call('Sets');
    final sets = reply['sets'];
    final locations = reply['locations'];
    return (
      sets is List ? sets.whereType<Map<String, dynamic>>().map(EgressSet.from).toList() : <EgressSet>[],
      locations is List ? locations.whereType<String>().toList() : <String>[],
    );
  }

  /// What a project's work may reach, and what it asks for and is deliberately not given.
  ///
  /// The whole composition a task run uses, the agent's own grants and its provider's host
  /// included. `refused` is the distinction a dropped packet cannot make: "we said no" and
  /// "nobody added it" look identical to the firewall.
  ///
  /// Without [repository] it is what every repository of the project may reach; with one, that and
  /// what the repository adds, each host naming where it came from.
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egress(
    String project, {
    String? agent,
    String? repository,
  }) async {
    final reply = await _session.call('Egress', {'project': project, 'agent': ?agent, 'repository': ?repository});
    final hosts = reply['hosts'];
    final refused = reply['refused'];
    return (
      hosts is List ? hosts.whereType<Map<String, dynamic>>().map(EgressHost.from).toList() : <EgressHost>[],
      refused is List ? refused.whereType<String>().toList() : <String>[],
      RemovedSetting.list(reply['removed']),
    );
  }

  /// Changes what a project's work may reach, or says what the change would do.
  ///
  /// With [dryRun] it answers `PREVIEWED` and writes nothing, having worked out exactly the
  /// `opens` and `closes` a real call would produce. **Nothing here reaches a running task**: a
  /// container's ruleset is built when it starts, so a change applies to the next one.
  Future<EgressChange> setEgress(
    String project, {
    List<String>? addSets,
    List<String>? removeSets,
    List<String>? addDomains,
    List<String>? removeDomains,
    bool? dryRun,
    String? repository,
  }) async => EgressChange.from(
    await _session.call('SetEgress', {
      'project': project,
      'repository': ?repository,
      'addSets': ?addSets,
      'removeSets': ?removeSets,
      'addDomains': ?addDomains,
      'removeDomains': ?removeDomains,
      'dryRun': ?dryRun,
    }),
  );

  /// Lets a **running** task reach names it could not reach before.
  ///
  /// Unlike [setEgress], which edits a file the *next* task reads, this reaches the container in
  /// front of somebody: the resolver is told without being restarted, and the grant is recorded
  /// where the clearance watcher reads it.
  ///
  /// [scope] is required and there is no default — the daemon answers `ScopeRequired` to a call
  /// without one. [Scope.run] does not survive the task being stopped and started again.
  ///
  /// Names only. Sets are not granted this way, and **nothing narrows a running task**: taking a
  /// grant back from a container that has it is not decided, so there is no method for it.
  ///
  /// With [dryRun] it answers `PREVIEWED` with exactly the names a real call would grant, having
  /// changed nothing. Worth doing every time: this edit lands on work that is running.
  Future<Widened> widenTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async =>
      Widened.from(
        await _session.call('WidenTask', {'task': task, 'domains': domains, 'scope': scope.wire, 'dryRun': ?dryRun}),
      );

  /// Turns enforcement on or off on a task that is already running.
  ///
  /// **Deliberately not widening with a special value.** Those grant and withdraw names, and that
  /// the firewall stays loaded is what they mean; folding *"stop asking about anything"* into them
  /// would make one method mean two unrelated things, and the quiet one would be the dangerous
  /// one.
  Future<ClearanceSet> setClearance(String task, String mode, {bool? dryRun}) async =>
      ClearanceSet.from(await _session.call('SetClearance', {'task': task, 'mode': mode, 'dryRun': ?dryRun}));

  /// Takes names back from a running task, and optionally from its project file.
  ///
  /// **This stops new connections and not the ones already running.** A transfer in progress runs
  /// to its end, because the ruleset accepts established traffic without consulting the set again.
  ///
  /// [scope] is required and has no default, exactly as for widening: narrowing only the run when
  /// somebody meant the project too leaves the next task starting with the host still open.
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async =>
      Narrowed.from(
        await _session.call('NarrowTask', {'task': task, 'domains': domains, 'scope': scope.wire, 'dryRun': ?dryRun}),
      );

  /// Blocked connections from every running task, as they happen.
  ///
  /// One subscription covers tasks started after the call, so an interface never has to discover
  /// and connect to each task's own socket.
  Stream<Prompt> prompts() => _session.callMore('Prompts').map(Prompt.from);

  /// Every message waiting for a person on this machine, or in one task's mailbox: never its text.
  Future<List<HeldMessage>> held({String? task}) async {
    final reply = await _session.call('Held', <String, dynamic>{'task': ?task});
    final messages = reply['messages'];
    return messages is List
        ? messages.whereType<Map<String, dynamic>>().map(HeldMessage.from).toList()
        : const <HeldMessage>[];
  }

  /// One message a person is asked to decide about, in full.
  Future<HeldMessageRead> readHeld(String task, String id) async =>
      HeldMessageRead.from(await _session.call('ReadHeld', <String, dynamic>{'task': task, 'id': id}));

  /// Releases one message, or refuses it for good; for one the filter refused, delivers it after
  /// all or keeps it refused.
  /// A refusal's [reason], the person's words, reaches the sender with it.
  Future<MessageRelease> release(String task, String id, {bool refuse = false, String? reason}) async =>
      MessageRelease.from(
        await _session.call('Release', <String, dynamic>{
          'task': task,
          'id': id,
          if (refuse) 'refuse': true,
          if (refuse && reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        }),
      );

  /// The peers [task] may address, and what a person decided about each.
  Future<List<TalkPeer>> peers(String task, String project) async {
    final reply = await _session.call('Peers', <String, dynamic>{'task': task, 'project': project});
    final peers = reply['peers'];
    return peers is List ? peers.whereType<Map<String, dynamic>>().map(TalkPeer.from).toList() : const <TalkPeer>[];
  }

  /// At most this many members are taken from one reading, and at most this many pages.
  static const _roomMembersAtMost = 100000;
  static const _roomPagesAtMost = 1000;

  /// The members in [reply]. Throws a [FormatException] for a list that is none or holds something else, which would
  /// read as fewer people than there are.
  static Iterable<Map<String, dynamic>> _membersIn(Map<String, dynamic> reply) {
    final members = reply['members'];
    if (members is! List || members.any((each) => each is! Map<String, dynamic>)) {
      throw const FormatException('the members were not answered as a list of them');
    }
    return members.cast<Map<String, dynamic>>();
  }

  /// The room of [conversation] in [project] and everybody in it, every page of it read. Throws a [FormatException]
  /// where the pages do not fit together, since the first of them alone would read as all.
  Future<RoomMembers> roomMembers(String project, String conversation) async {
    final reply = await _session.call('RoomMembers', <String, dynamic>{
      'project': project,
      'conversation': conversation,
    });
    final members = <RoomMember>[..._membersIn(reply).map(RoomMember.from)];
    final RoomMembers whole = RoomMembers(room: wireString(reply, 'room'), members: members);
    final paged = reply['paged'];
    if (paged == null) return whole;
    if (paged case {'reading': final String reading, 'members': final int counted, 'next': final int first}
        when counted <= _roomMembersAtMost) {
      int? next = first;
      for (var pages = 0; next != null; pages++) {
        if (pages >= _roomPagesAtMost || next != members.length || next >= counted) {
          throw const FormatException("the pages of the room's members do not fit together");
        }
        final page = await _session.call('RoomMembersPage', <String, dynamic>{
          'project': project,
          'reading': reading,
          'from': next,
        });
        members.addAll(_membersIn(page).map(RoomMember.from));
        next = switch (page['next']) {
          null => null,
          final int after when after > next => after,
          _ => throw const FormatException("a page of the room's members names no next one"),
        };
      }
      if (members.length == counted) return whole;
    }
    throw const FormatException("the room's members were cut without saying how to read on");
  }

  /// Has [person] invited into [conversation] of [project], with the login they have on this machine.
  Future<MessagesJoined> joinMessages(String project, String conversation, String person) async => MessagesJoined.from(
    await _session.call('JoinMessages', <String, dynamic>{
      'project': project,
      'conversation': conversation,
      'person': person,
    }),
  );

  /// Who has joined [conversation] of [project]. It does not name somebody whom only a task's start invited.
  Future<List<MessageMember>> messageMembers(String project, String conversation) async => <MessageMember>[
    ..._membersIn(
      await _session.call('MessageMembers', <String, dynamic>{'project': project, 'conversation': conversation}),
    ).map(MessageMember.from),
  ];

  /// Holds a peer, releases it, or changes its mode; what is left out stays as it is.
  Future<TalkPeer> moderate(String task, String project, String name, {bool? held, String? mode}) async {
    final reply = await _session.call('Moderate', <String, dynamic>{
      'task': task,
      'project': project,
      'name': name,
      'held': ?held,
      'mode': ?mode,
    });
    return TalkPeer(
      name: reply['name'] is String ? reply['name'] as String : name,
      address: '',
      trust: '',
      perDay: 0,
      mode: reply['mode'] is String ? reply['mode'] as String : '',
      held: reply['held'] == true,
    );
  }

  /// Puts a person's own words straight into [task]'s inbox, where its agent reads them. Never
  /// leaves the machine, so neither signed nor filtered. Answers the file written.
  Future<String> tell(String task, String text) async {
    final reply = await _session.call('Tell', <String, dynamic>{'task': task, 'text': text});
    return reply['message'] is String ? reply['message'] as String : '';
  }

  /// What happens to messages in every mailbox, from now on. Replays nothing: [held] says what
  /// already waits.
  Stream<TalkEvent> talk() => _session.callMore('Talk').map(TalkEvent.from);

  /// Answers one prompt.
  ///
  /// [Prompt.key] goes back unchanged. A task that is not running has no watcher to tell, and
  /// that is refused rather than accepted and dropped. Answers null when the machine took it, else why it did not:
  /// the machine's own line, display text and never a code.
  Future<String?> decide(Prompt prompt, {required bool allow}) async {
    final reply = await _session.call('Decide', {
      'task': prompt.task,
      'key': prompt.key,
      'address': prompt.destination,
      'allow': allow,
    });
    if (reply['ok'] == true) return null;
    return switch (reply['reason']) {
      final String reason when reason.trim().isNotEmpty => reason.trim(),
      _ => 'the machine did not say why',
    };
  }
}
