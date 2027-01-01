import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_model.dart';
import '../app/held_reason.dart';
import '../app/held_message_words.dart';
import '../app/lost_contact.dart';
import '../app/machines.dart';
import '../app/shown_address.dart' show withoutAddressSecrets;
import '../app/shown_text.dart';
import 'dialog_scroll.dart';
import 'protected_words.dart';
import 'tokens.dart';
import 'told_parts.dart';

String _line(String said) => lineWhole(withoutAddressSecrets(said));
String _shown(String said) => writtenOut(withoutAddressSecrets(said));

/// The expanded record under a message's single decision action in *Needs you*.
class HeldMessageRow extends StatelessWidget {
  /// Constructor taking the message and its own machine.
  const HeldMessageRow({
    required this.machine,
    required this.fleet,
    required this.message,
    this.agents = const [],
    this.resolved = false,
    this.read,
    this.onRead,
    super.key,
  });

  /// The agents listed on this message's machine.
  final List<Agent> agents;

  /// Whether this is a historical row whose message is only read.
  final bool resolved;

  /// The full text kept when the person explicitly read it.
  final HeldMessageRead? read;

  /// Records a successful explicit read.
  final void Function(HeldMessageRead read)? onRead;

  /// The machine holding the message.
  final Machine machine;

  /// What that machine knows and accepts as a decision.
  final FleetModel fleet;

  /// The message as listed.
  final HeldMessage message;

  @override
  Widget build(BuildContext context) {
    final detail = Padding(
      key: ValueKey<String>('held-message ${machine.name}/${message.task}/${message.handle}'),
      padding: const EdgeInsets.all(Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.tight,
        children: [
          if (!resolved)
            Text(
              message.direction == 'in'
                  ? 'It is sent already. You decide only whether this task gets it.'
                  : message.direction == 'out'
                  ? 'Nothing of it was sent. It waits here until you decide.'
                  : 'Leave it for now: nothing is decided, and it stays under Needs you.',
              key: ValueKey<String>('held-message-inbound ${message.task}/${message.handle}'),
            ),
          Text('On ${_line(machine.name)}, in the task ${_line(fleet.shownOf(message.task))}'),
        ],
      ),
    );
    if (!resolved) return detail;
    return Semantics(
      container: true,
      label: _line(fleet.shownOf(message.task)),
      child: InkWell(
        onTap: () => unawaited(
          showDialog<void>(
            context: context,
            builder: (_) =>
                HeldMessageDialog(fleet: fleet, message: message, agents: agents, readOnly: true, initialRead: read),
          ),
        ),
        child: detail,
      ),
    );
  }
}

/// Reads the whole message as inert text before deciding about exactly that message.
class HeldMessageDialog extends StatefulWidget {
  /// Constructor taking the machine model and the message as listed.
  const HeldMessageDialog({
    required this.fleet,
    required this.message,
    this.agents = const [],
    this.onRead,
    this.readOnly = false,
    this.initialRead,
    super.key,
  });

  /// Records a successful explicit read of the whole message.
  final void Function(HeldMessageRead read)? onRead;

  /// Shows retained text without offering another decision.
  final bool readOnly;

  /// The full text kept from a previous read.
  final HeldMessageRead? initialRead;

  /// The message's own machine model.
  final FleetModel fleet;

  /// The message as listed.
  final HeldMessage message;

  /// Only the agents listed by this message's own machine.
  final List<Agent> agents;

  @override
  State<HeldMessageDialog> createState() => _HeldMessageDialogState();
}

class _HeldMessageDialogState extends State<HeldMessageDialog> {
  HeldMessageRead? _read;
  String? _problem;
  bool _deciding = false;
  MessageRelease? _done;
  // A refusal may carry the person's own explanation.
  final _reason = TextEditingController();
  String _refusedWith = '';

  @override
  void initState() {
    super.initState();
    _read = widget.initialRead;
    if (_read == null) unawaited(_readIt());
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _readIt() async {
    try {
      final read = await widget.fleet.mailboxes.read(widget.fleet.backend, widget.message);
      if (mounted) {
        setState(() => _read = read);
        if (read.found) widget.onRead?.call(read);
      }
    } on DaemonRefusal catch (refusal) {
      if (mounted) setState(() => _problem = 'The machine refused to show it: ${_line(refusal.name)}.');
    } on Disconnected catch (ex) {
      if (!mounted) return;
      setState(
        () => _problem = ex is UnreadableAnswer
            ? _shown(lostContact(ex))
            : 'Lost contact while reading it: ${_line(ex.message)}',
      );
    }
  }

  Future<void> _decide({required bool refuse}) async {
    final read = _read;
    if (read == null || !read.found || _deciding || widget.readOnly || _done != null || !_decidable(read.standing)) {
      return;
    }
    final reason = refuse ? _reason.text.trim() : '';
    setState(() => _deciding = true);
    try {
      final done = await widget.fleet.mailboxes.decide(
        widget.fleet.backend,
        read,
        widget.message.task,
        refuse: refuse,
        reason: reason,
      );
      if (!mounted) return;
      // Report a completed decision where the person returns.
      final said = <String>[
        _outcome(done, read.direction, withWords: reason.isNotEmpty),
        if (done.outcome == 'RELEASED' && done.detail.isNotEmpty) _shown(done.detail),
      ].join(' ');
      final messenger = ScaffoldMessenger.maybeOf(context);
      // Delivery failures must stay visible until the person closes them.
      if (messenger == null || done.outcome == 'NOT_DELIVERABLE') {
        setState(() {
          _done = done;
          _refusedWith = reason;
        });
        return;
      }
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(key: const Key('held-message-decided'), content: Text(said)));
      return;
    } on DaemonRefusal catch (refusal) {
      if (mounted) setState(() => _problem = 'The machine refused the decision: ${_line(refusal.name)}.');
    } on Disconnected catch (ex) {
      if (!mounted) return;
      setState(
        () => _problem = ex is UnreadableAnswer
            ? '${_shown(lostContact(ex))}. Whether it was decided is not known.'
            : 'Lost contact before it was decided: ${_line(ex.message)}',
      );
    } finally {
      if (mounted) setState(() => _deciding = false);
    }
  }

  String _who(String direction, String peer) => heldMessageWho(
    widget.message,
    task: widget.fleet.tasks.where((each) => each.name == widget.message.task).firstOrNull,
    called: widget.fleet.shownOf(widget.message.task),
    agents: widget.agents,
    direction: direction,
    peer: peer,
    dialog: true,
  );

  @override
  Widget build(BuildContext context) {
    final read = _read;
    final sender = heldMessageSender(
      widget.message,
      tasks: widget.fleet.tasks,
      called: widget.fleet.shownOf(widget.message.task),
    );
    final done = _done;
    final text = Theme.of(context).textTheme;
    final standing = read?.standing ?? widget.message.standing;
    final refused = standing == 'refused-by-filter';
    final direction = read?.direction ?? widget.message.direction;
    final reason = read == null ? heldReasonForMessage(widget.message) : heldReasonForRead(read);
    final choice = heldMessageChoice(standing: standing, cause: reason.cause, direction: direction);
    final incoming = direction == 'in';
    final canDecide = !widget.readOnly && read != null && read.found && done == null && _decidable(read.standing);
    final title = done?.outcome == 'NOT_DELIVERABLE'
        ? 'The message could not be delivered'
        : widget.readOnly
        ? 'Message record'
        : choice.title;
    return AlertDialog(
      key: const Key('held-message-dialog'),
      title: Text(title),
      content: SizedBox(
        width: Sizes.toldParts,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ProtectedWords(
                _who(direction, read?.peer ?? widget.message.peer),
                protection: switch (widget.message.sender) {
                  final recorded? when sender != null => TaskProtection.recorded(
                    recorded,
                    fleet: widget.fleet,
                    machine: widget.fleet.backend.label,
                  ),
                  _ => null,
                },
                after: sender,
                style: text.bodyLarge,
              ),
              if (_problem != null) Text(_problem!, key: const Key('held-message-problem')),
              if (done != null && done.outcome == 'NOT_DELIVERABLE')
                ToldWarning(
                  key: done.detail.isEmpty ? const Key('held-message-outcome') : null,
                  title: 'Nothing was sent',
                  children: [
                    if (done.detail.isNotEmpty)
                      Text('Porelo says: ${_shown(done.detail)}', key: const Key('held-message-outcome')),
                  ],
                )
              else if (done != null) ...[
                Text(
                  _outcome(done, direction, withWords: _refusedWith.isNotEmpty),
                  key: const Key('held-message-outcome'),
                ),
                if (done.outcome == 'RELEASED' && done.detail.isNotEmpty)
                  Text(_shown(done.detail), key: const Key('held-message-outcome-detail'), style: text.bodySmall),
              ],
              if (read == null && _problem == null) const Text('Reading it from the machine…'),
              if (read != null && !read.found) Text(_notThere(read.outcome), key: const Key('held-message-gone')),
              if (read != null && read.found) ...<Widget>[
                if (choice.warningTitle != null)
                  ToldWarning(
                    title: choice.warningTitle!,
                    key: const Key('held-message-standing'),
                    children: [for (final each in reason.sentences) Text(each)],
                  )
                else if (done == null)
                  Text(reason.sentences.join('\n'), key: const Key('held-message-standing'), style: text.bodyLarge),
                ToldPart(
                  icon: Icons.mail_outline,
                  title: 'The message, exactly as written',
                  children: [
                    for (final (index, part) in read.text.indexed)
                      ToldBox(
                        wraps: true,
                        child: SelectableText(writtenOut(part), key: ValueKey<String>('held-message-part $index')),
                      ),
                    if (incoming)
                      Text('It is sent already. You decide only whether this task gets it.', style: text.bodySmall),
                  ],
                ),
                if (canDecide)
                  ToldPart(
                    icon: Icons.help_outline,
                    title: 'What your answer does',
                    children: [
                      Text(
                        direction != 'in' && direction != 'out'
                            ? refused
                                  ? 'Keep it refused'
                                  : 'Refuse it'
                            : incoming
                            ? 'Refuse it: the task never gets it. Its agent is told that a message was refused. '
                                  'The sender is not told.'
                            : refused
                            ? 'Keep it refused: it is never sent. The task that wrote it is told.'
                            : 'Refuse it: it is never sent. The task that wrote it is told.',
                      ),
                      Text(
                        direction != 'in' && direction != 'out'
                            ? refused
                                  ? 'Deliver it despite the filter'
                                  : 'Release it'
                            : refused
                            ? incoming
                                  ? 'Deliver it despite the filter: this task gets it now, exactly as written.'
                                  : 'Deliver it despite the filter: it is sent now, exactly as written. '
                                        'The record says that you sent it.'
                            : incoming
                            ? 'Release it: the task gets it.'
                            : 'Release it: it is sent, unless messages to ${_line(read.peer)} '
                                  'are all refused on this machine.',
                        key: const Key('held-message-despite'),
                      ),
                      const Text('Leave it for now: nothing is decided, and it stays under Needs you.'),
                      const SizedBox(height: Space.tight),
                      TextField(
                        key: const Key('held-message-refuse-reason'),
                        controller: _reason,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'If you refuse it: why, in your words (optional)',
                          helperText: 'Told with your refusal.',
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: Space.normal),
                const Divider(height: Sizes.divider),
                if (read.reason.isNotEmpty)
                  ToldDetail(
                    title: refused || reason.cause == HeldCause.filter
                        ? 'The full answer of the filter'
                        : 'The full reason',
                    copy: read.reason,
                    copyKey: const Key('held-message-reason-copy'),
                    children: [
                      ToldBox(
                        wraps: true,
                        child: reason.cause == HeldCause.filter && reason.findings.any((each) => each.ruleId.isNotEmpty)
                            ? _Findings(reason.findings, key: const Key('held-message-findings'))
                            : SelectableText(_shown(read.reason), key: const Key('held-message-reason')),
                      ),
                    ],
                  ),
                ToldDetail(
                  title: 'What the machine recorded',
                  children: [
                    ToldBox(
                      wraps: true,
                      child: SelectableText(
                        _shown(
                          <String>[
                            'Machine: ${_line(widget.fleet.backend.label)}',
                            'Task: ${_line(widget.fleet.shownOf(widget.message.task))}',
                            'Direction: ${_line(read.direction)}',
                            'Standing: ${_line(read.standing)}',
                            if (read.role.isNotEmpty) 'Role: ${_line(read.role)}',
                            if (read.peer.isNotEmpty) 'Peer: ${_line(read.peer)}',
                            if (read.at.isNotEmpty) 'Recorded: ${_line(read.at)}',
                            'File: ${_line(read.message)}',
                            if (read.id.isNotEmpty) 'ID: ${_line(read.id)}',
                          ].join('\n'),
                        ),
                        key: const Key('held-message-facts'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('held-message-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            widget.readOnly
                ? 'Close'
                : done == null
                ? 'Leave it for now'
                : 'Done',
          ),
        ),
        if (canDecide) ...<Widget>[
          if (choice.refuseHighlighted) ...[
            TextButton(
              key: const Key('release-message'),
              onPressed: _deciding ? null : () => unawaited(_decide(refuse: false)),
              child: Text(refused ? 'Deliver it despite the filter' : 'Release it'),
            ),
            FilledButton(
              key: const Key('refuse-message'),
              autofocus: true,
              onPressed: _deciding ? null : () => unawaited(_decide(refuse: true)),
              child: Text(refused ? 'Keep it refused' : 'Refuse it'),
            ),
          ] else ...[
            TextButton(
              key: const Key('refuse-message'),
              onPressed: _deciding ? null : () => unawaited(_decide(refuse: true)),
              child: const Text('Refuse it'),
            ),
            FilledButton(
              key: const Key('release-message'),
              autofocus: true,
              onPressed: _deciding ? null : () => unawaited(_decide(refuse: false)),
              child: const Text('Release it'),
            ),
          ],
        ],
      ],
    );
  }

  static bool _decidable(String standing) => standing == 'held' || standing == 'refused-by-filter';

  static String _notThere(String outcome) => switch (outcome) {
    'NO_SUCH_MESSAGE' => 'It is no longer there: it was decided about, or its task took it, since it was listed.',
    'AMBIGUOUS' => 'The machine could not tell which message this is, so nothing is shown.',
    _ => 'The machine answered ${_line(outcome)}.',
  };

  static String _outcome(MessageRelease done, String direction, {bool withWords = false}) => switch (done.outcome) {
    'RELEASED' when direction == 'in' => 'Released. This task gets it on the next pass.',
    'RELEASED' when direction == 'out' =>
      'Released. It goes out on the next pass, unless its peer is set to refuse everything.',
    'RELEASED' => 'Released. Porelo tries to deliver it on the next pass; its direction is not recorded.',
    'REFUSED' when direction == 'in' =>
      'Refused for good. Its agent is told that a message was refused${withWords ? ', with your words' : ''}. '
          'The sender is not told.',
    'REFUSED' when direction == 'out' =>
      'Refused for good. The task that wrote it is told${withWords ? ', with your words' : ''}.',
    'REFUSED' => 'Refused for good.',
    'DELIVERED_DESPITE_FILTER' =>
      'Delivered despite the filter. The record says a person sent it after the filter refused it.',
    // Porelo's words whole and unmatched: they are no contract, and where it names what to do, it is in them.
    'NOT_DELIVERABLE' =>
      done.detail.isEmpty ? 'Nothing was sent.' : 'Nothing was sent. Porelo says: ${_shown(done.detail)}',
    'NO_SUCH_MESSAGE' => 'It was no longer there, so nothing was decided.',
    'AMBIGUOUS' => 'The machine could not tell which message this is, so nothing was decided.',
    _ => 'The machine answered ${_line(done.outcome)}.',
  };
}

/// Every finding with the filter's name for it and what it means.
class _Findings extends StatelessWidget {
  const _Findings(this.findings, {super.key});

  final List<HeldExplanation> findings;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.small,
    children: [
      for (final each in findings)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(_line(each.ruleId), style: const TextStyle(fontWeight: FontWeight.bold)),
            SelectableText(
              _shown(each.reason.trim().isEmpty ? each.summary : each.reason),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
    ],
  );
}
