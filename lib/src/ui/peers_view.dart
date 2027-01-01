import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_backend.dart';
import '../app/mailboxes.dart';
import '../app/plan_chat.dart';
import '../app/start_refusals.dart' show TaskCalled;
import '../app/task_peers.dart';
import 'dialog_scroll.dart';
import 'protected_words.dart';
import 'tokens.dart';

/// Shows whom [task] may talk to, and lets a person hold each peer.
Future<void> showPeers(
  BuildContext context, {
  required FleetBackend backend,
  required Task task,
  Mailboxes? mailboxes,
  Set<String> sameProject = const <String>{},
  TaskCalled? called,
  TaskProtection? protection,
}) => showDialog<void>(
  context: context,
  builder: (_) => PeersDialog(
    peers: TaskPeers(backend, task)..load(),
    mailboxes: mailboxes,
    sameProject: sameProject,
    called: called,
    protection: protection,
  ),
);

/// Whom one task may talk to, and which of them is held.
class PeersDialog extends StatefulWidget {
  /// Constructor taking the task's peers.
  const PeersDialog({
    required this.peers,
    this.mailboxes,
    this.sameProject = const <String>{},
    this.called,
    this.protection,
    super.key,
  });

  /// What the sign beside the title reads, and the machine whose tasks the messages came from; null where there is none.
  final TaskProtection? protection;

  /// What a person calls a task of the same project; null where the machine's tasks are not known.
  final TaskCalled? called;

  /// Every task of the same project on this machine, the task itself included, for following what
  /// happens to the project's messages rather than the one task's.
  final Set<String> sameProject;

  /// The task's peers, asked of the machine.
  final TaskPeers peers;

  /// The machine's mailboxes, whose stream says what happened to the task's messages.
  final Mailboxes? mailboxes;

  @override
  State<PeersDialog> createState() => _PeersDialogState();
}

class _PeersDialogState extends State<PeersDialog> {
  /// Whether what happened is followed for every task of the project rather than this one.
  bool _wholeProject = false;

  @override
  void dispose() {
    widget.peers.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge(<Listenable?>[widget.peers, widget.mailboxes, widget.protection?.fleet]),
    builder: (context, _) {
      final model = widget.peers;
      final peers = model.peers;
      final text = Theme.of(context).textTheme;
      return AlertDialog(
        key: const Key('peers-dialog'),
        title: ProtectedWords('Holding messages to a peer', protection: widget.protection),
        content: SizedBox(
          width: Sizes.dialog,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Whom work may write to, and how much is asked first, is the project's, set once in
                // its project.yml: here is only the brake.
                Text(
                  'Whom work of ${model.task.project} may write to, and how much is asked first, is set in '
                  "the project's project.yml, in its repository. Here a peer can be held: nothing "
                  'goes to it until a person releases it, or until holding is off again.',
                  style: text.bodySmall,
                ),
                const SizedBox(height: Space.tight),
                // A peer's hold is its conversation's, not one task's and not the whole project's.
                Text(_reach(model.task), key: const Key('moderation-scope'), style: text.bodySmall),
                const SizedBox(height: Space.small),
                if (model.problem != null)
                  Text(
                    model.problem!,
                    key: const Key('peers-problem'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                if (peers == null && model.problem == null) const Text('Asking the machine…'),
                if (peers != null && peers.isEmpty && model.problem == null)
                  const Text('Its project names no peers, so it may talk to nobody.', key: Key('no-peers')),
                for (final peer in peers ?? const <TalkPeer>[]) _peer(context, peer),
                if (model.said != null)
                  Text(
                    model.said!,
                    key: const Key('said'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                if (widget.mailboxes case final mailboxes?)
                  ..._happened(
                    context,
                    _wholeProject
                        ? mailboxes.eventsOfAny(<String>{model.task.name, ...widget.sameProject})
                        : mailboxes.eventsOf(model.task.name),
                  ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('peers-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      );
    },
  );

  /// Whose messages a hold made from [task] stops, as the machine keeps it: those of one conversation.
  static String _reach(Task task) {
    final project = task.project;
    if (isPlansChat(task.conversation)) {
      return 'Holding applies to every task of its plan, including one started later, and to no other work of $project.';
    }
    if (task.conversation != null) {
      return 'Holding applies to every task in its conversation, including one started later, and to no other work of '
          '$project.';
    }
    return 'Holding applies to every task of $project that is in no conversation, including one started later.';
  }

  Widget _peer(BuildContext context, TalkPeer peer) {
    final model = widget.peers;
    final text = Theme.of(context).textTheme;
    return Card(
      key: ValueKey<String>('peer ${peer.name}'),
      child: Padding(
        padding: const EdgeInsets.all(Space.normal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ProtectedWords(
              _isOtherWork(peer) ? widget.called?.call(peer.name) ?? taskNameShown([peer.name]) : peer.name,
              protection: _isOtherWork(peer) ? _protectionOf(peer.name) : null,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            // Who it is, where the address alone says nothing to a person: "Written to alice" read
            // as writing to oneself (walk 8).
            if (_who(peer) case final who?) Text(who, key: ValueKey<String>('peer-who ${peer.name}')),
            SelectableText(peer.address, style: text.bodySmall),
            if (widget.mailboxes?.waitingWith(model.task.name, peer.name) case final waiting? when waiting > 0)
              Text(
                waiting == 1
                    ? 'One message with it waits for a person now, in what needs you.'
                    : '$waiting messages with it wait for a person now, in what needs you.',
                key: ValueKey<String>('peer-waiting ${peer.name}'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            const SizedBox(height: Space.small),
            SwitchListTile(
              key: ValueKey<String>('peer-held ${peer.name}'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Hold everything for it'),
              subtitle: const Text(
                'Nothing goes to it unless a person releases it, or until this is off '
                'again.',
              ),
              value: peer.held,
              onChanged: model.busy ? null : (held) => unawaited(model.setHeld(peer, held)),
            ),
          ],
        ),
      ),
    );
  }

  /// What happened to the task's messages, as the machine streams it: **never what they said**.
  List<Widget> _happened(BuildContext context, List<TalkEvent> events) {
    final text = Theme.of(context).textTheme;
    return <Widget>[
      const SizedBox(height: Space.normal),
      Text('What happened to its messages', style: text.titleSmall),
      Text('Since this interface connected; the machine does not stream what came before.', style: text.bodySmall),
      SwitchListTile(
        key: const Key('talk-whole-project'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text('For every task of ${widget.peers.task.project}, not only this one'),
        value: _wholeProject,
        onChanged: (whole) => setState(() => _wholeProject = whole),
      ),
      const SizedBox(height: Space.tight),
      if (events.isEmpty) const Text('Nothing yet.', key: Key('no-talk-events')),
      // A message that could not go is said as that, in the error's colour: a release that failed
      // at sending showed only as the same message held again (walk 8).
      for (final (index, event) in events.indexed)
        ProtectedWords(
          _eventWords(event),
          protection: _senderOf(event),
          after: _senderNamed(event),
          textKey: ValueKey<String>('talk-event $index'),
          style: event.event == 'deferred'
              ? text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)
              : text.bodySmall,
        ),
    ];
  }

  /// Where a line names the sender: its peer for a message that came in, else the message itself, since the line names
  /// no task then.
  static String _senderNamed(TalkEvent event) => event.event == 'delivered' ? '(${event.peer})' : event.message;

  /// What the sign beside the task [name] of this project reads, by its name there.
  TaskProtection? _protectionOf(String name) => switch (widget.protection) {
    final on? => TaskProtection(
      fleet: on.fleet,
      machine: on.machine,
      isIt: (task) => task.project == widget.peers.task.project && task.task == name,
    ),
    null => null,
  };

  /// What the sign beside the sender of [event] reads, as it was then; null where that task was not weaker, and where
  /// the machine says of no task of its own that it sent it.
  TaskProtection? _senderOf(TalkEvent event) {
    final on = widget.protection;
    final recorded = event.sender;
    if (on == null || recorded == null) return null;
    final sender = TaskProtection.recorded(recorded, fleet: on.fleet, machine: on.machine);
    return sender.own.words == null ? null : sender;
  }

  static String _eventWords(TalkEvent event) {
    final what = switch (event.event) {
      'taken' => 'taken from the outbox',
      'queued' => 'queued to go out',
      'sent' => 'sent',
      'deferred' => 'could not be sent yet, and is tried again on the next pass',
      'held' => 'held for a person',
      'delivered' => 'delivered to this task',
      'duplicate' => 'dropped as a duplicate',
      'refused' => 'refused by a person',
      'overridden' => 'delivered by a person despite the filter',
      _ => event.event,
    };
    final peer = event.peer.isEmpty ? '' : ' (${event.peer})';
    final why = event.detail.isEmpty ? '' : ': ${event.detail}';
    return '${event.at}  ${event.message}$peer $what$why';
  }

  /// Whether [peer] is another task of the same project, which is named by its name there.
  static bool _isOtherWork(TalkPeer peer) => peer.trust == 'vouched' && _inTheConversation(peer);

  static bool _inTheConversation(TalkPeer peer) => peer.address.endsWith(':');

  /// Who a peer is, in a sentence, from its address and trust: the project's other work, or whoever
  /// reads the plan's chat in a Matrix client; null where neither says.
  static String? _who(TalkPeer peer) {
    final scheme = peer.address.split(':').first;
    if (_isOtherWork(peer)) {
      return 'Another piece of work in this project: what is written to it reaches its inbox.';
    }
    if (_inTheConversation(peer)) {
      return 'Whoever reads the plan’s chat in a $scheme client, by the name ${peer.name}: '
          'a person who joined it, or another machine. What is written to it goes into the room.';
    }
    return null;
  }
}
