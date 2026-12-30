import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/this_computer.dart';
import '../app/card_in_wsl.dart';
import '../app/commands.dart';
import '../app/identity.dart';
import '../app/key_recovery.dart' show BackupScope;
import '../app/links.dart';
import '../app/machines.dart';
import '../app/organization_source.dart' show forgeTokenNeeded, noTokenGiven;
import '../app/run_porelo.dart';
import '../app/session.dart';
import 'dialog_scroll.dart';
import 'field_column.dart';
import 'hidden_text.dart';
import 'pick_a_file.dart';
import 'tokens.dart';
import 'unlock_terminal.dart';
import 'wizard.dart';

/// Writes a person's new card to [file]; a card is public, so nothing more is asked of the file.
typedef WriteCard = Future<void> Function(String file, String card);

/// Writes the card to a file of this computer.
Future<void> writeCardFile(String file, String card) => writeTextFile(file, card);

/// Runs [command] in a terminal the person sees on this computer; answers its exit code and last line.
Future<({int code, String last})> _keyTerminal(
  BuildContext context, {
  required String title,
  required List<String> command,
  OpenTerminal? open,
}) async {
  var last = '';
  final end = await runInATerminal(
    context,
    title: title,
    explanation:
        '$keePassXcTerminalAsks The new key is kept in KeePassXC only, never in a file.${forgeTokenWords(command)}',
    machine: Machine.local(),
    command: poreloClientCommandHere(command),
    open: open,
    // The forge's token may be typed here, so nothing typed is drawn.
    echo: false,
    lastLine: (line) => last = line,
    answersForTheWindow: true,
    stillWorking: 'Waiting for KeePassXC and its SSH agent.',
  );
  // The end includes a code that arrived while the terminal closed; none seen is -1.
  return (code: end.code ?? -1, last: last);
}

/// The person's one key and card, the body of *My cards & keys*: its state, where it is filed, and the change of its
/// key.
class IdentityPage extends StatefulWidget {
  /// Constructor taking the model, a fake-backed one in tests, and the terminal opener.
  const IdentityPage({
    required this.model,
    this.open,
    this.chooseNewFile = chooseWithTheDesktop,
    this.writeCard = writeCardFile,
    this.cardInWsl,
    this.chooseOrganization,
    this.readsNoOrganization,
    super.key,
  });

  /// The identity as Core answers it.
  final IdentityModel model;

  /// Opens the terminal a key is made in; a stand-in in tests.
  final OpenTerminal? open;

  /// Asks where a lost key's new card is saved.
  final ChooseNewFile chooseNewFile;

  /// Writes a lost key's new card.
  final WriteCard writeCard;

  /// The card of the WSL distribution that is this computer, held by the page alone; null where there is none.
  final CardInWsl Function()? cardInWsl;

  /// Opens the choice of an organization, for a person whose card is there already; null on a computer with a Porelo.
  final VoidCallback? chooseOrganization;

  /// Whether this computer reads no organization now, so that no forge is known here; null where nobody can say.
  final bool Function()? readsNoOrganization;

  @override
  State<IdentityPage> createState() => _IdentityPageState();
}

class _IdentityPageState extends State<IdentityPage> {
  IdentityModel get _model => widget.model;
  final _database = TextEditingController();
  final _entry = TextEditingController();
  bool _proposing = false;
  bool _picking = false;
  bool _newKey = false;

  /// The rotation under review: an agent key, or a new KeePassXC key when [_reviewNew] is set; nothing runs before
  /// the person confirms it.
  AgentKey? _reviewKey;
  bool _reviewNew = false;

  @override
  void initState() {
    super.initState();
    _model.addListener(_lookInWsl);
    if (!_model.busy) unawaited(_model.load());
  }

  late final CardInWsl? _inWsl = widget.cardInWsl?.call();

  /// Asks the distribution for its card once this account is known to have none.
  void _lookInWsl() {
    final inWsl = _inWsl;
    if (inWsl == null || !_model.firstStart || inWsl.looked || inWsl.busy) return;
    unawaited(inWsl.look());
  }

  Future<void> _useMyCard(CardInWsl inWsl) async {
    await inWsl.use();
    // Whatever came of it, the page shows what is kept here now.
    if (mounted) await _model.load();
  }

  @override
  void dispose() {
    _model.removeListener(_lookInWsl);
    _inWsl?.dispose();
    for (final field in [_database, _entry]) {
      field.dispose();
    }
    // The choice of another key goes with the page; kept, it would turn a later plain change into a replacement of
    // the pending one. Told after this frame, as the model's listeners may be built in it.
    final model = _model;
    // One already running ends on its own answer.
    if (_replacingHere && model.replacing != null && !model.busy) scheduleMicrotask(model.stopReplacing);
    super.dispose();
  }

  /// Whether another key was chosen for a pending change here, so leaving the page goes back to it pending.
  bool _replacingHere = false;

  void _pick() {
    setState(() {
      _picking = true;
      _newKey = false;
    });
    unawaited(_model.readKeys());
  }

  void _useAnother(PendingIdentityOperation row) {
    _model.startReplacing(row);
    _replacingHere = true;
    _pick();
  }

  void _picked(AgentKey key) => setState(() {
    _picking = false;
    _reviewKey = key;
    _reviewNew = false;
  });

  /// Runs the reviewed rotation once; the model's guard decides whether it may start.
  Future<void> _confirmRotation() async {
    final key = _reviewKey;
    final viaKeepassxc = _reviewNew;
    setState(() {
      _reviewKey = null;
      _reviewNew = false;
    });
    if (key != null) return _model.rotate(key);
    if (!viaKeepassxc) return;
    final started = _model.rotateInTerminal(database: _database.text.trim(), entry: _entry.text.trim());
    if (started == null) return;
    await _inTerminal(context, _model, 'Change your key', started.command, started.id, widget.open);
  }

  void _cancelRotation() {
    _model.stopReplacing();
    setState(() {
      _reviewKey = null;
      _reviewNew = false;
    });
  }

  Future<void> _makeMyCard() async {
    IdentityProposal? proposal;
    String? whyNone;
    setState(() => _proposing = true);
    try {
      proposal = await _model.core.propose();
    } on IdentityRefused catch (refused) {
      whyNone = switch (refused.reason) {
        // Without a reason of Porelo's own there is nothing to say of it.
        null => null,
        // Porelo names a command for these two, and the form below does the same.
        forgeTokenNeeded =>
          'this computer has no vault that holds a token for your forge. Sign in to your forge in the browser, read '
              'your login there, and type it here.',
        // Any other wrong call keeps Porelo's words.
        'usage' when widget.readsNoOrganization?.call() ?? false =>
          'this computer knows no forge to ask for your name.',
        _ => refused.goingOn ?? refused.words,
      };
    } on Exception {
      // Older Core installations and unreadable proposals use the established first-start flow.
    } finally {
      if (mounted) setState(() => _proposing = false);
    }
    if (!mounted) return;
    final found = proposal;
    final manual =
        found == null ||
        await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _ProposedCardDialog(model: _model, proposal: found),
            ) ==
            true;
    if (!mounted || !manual) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FirstStartWizard(model: _model, open: widget.open, nothingFound: whyNone),
    );
  }

  List<Command> _commands() => [
    Command(
      id: 'identity.changeKey',
      label: 'Change my key…',
      group: 'My key',
      home: Home.openedView,
      unavailable: _model.whyNotChange,
      run: _pick,
    ),
  ];

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const Key('identity-page'),
    padding: const EdgeInsets.all(Space.wide),
    child: Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Sizes.cardsPage),
        child: ListenableBuilder(
          listenable: Listenable.merge([_model, _inWsl]),
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_model.busy || (_inWsl?.busy ?? false)) const LinearProgressIndicator(),
              if (_model.problem case final problem?)
                _Problem(
                  problem,
                  reason: _model.problemReason,
                  reread: _model.load,
                  tryAgain: _model.tryAgainWithAToken,
                ),
              if (_model.firstStart) ..._firstStart(context),
              if (_model.card case final card?) ...[
                if (_inWsl case final inWsl? when inWsl.worksWith(card))
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.normal),
                    child: Text('You work here as ${card.login}, with the same card as in ${inWsl.distribution}.'),
                  )
                else if (_inWsl case final inWsl? when inWsl.problem != null) ...[
                  ..._problemOf(context, inWsl),
                  _useMyCardButton(inWsl),
                  const SizedBox(height: Space.normal),
                ],
                ..._card(context, card),
              ],
              if (_model.card == null && _model.operation?.action == 'renew') IdentityRenewal(model: _model),
              if (_model.unfinishedId case final id?) _Unfinished(id: id, model: _model, open: widget.open),
              if (_model.operation case final operation? when operation.action != 'renew')
                _OperationView(
                  operation,
                  plan: _model.handoverPlan,
                  chooseNewFile: widget.chooseNewFile,
                  writeCard: widget.writeCard,
                ),
              if (_reviewKey != null || _reviewNew) _rotationReview(context),
              if (_picking)
                _newKey
                    ? _KeepassxcFields(
                        database: _database,
                        entry: _entry,
                        busy: _model.busy,
                        onShow: () => setState(() {
                          _picking = false;
                          _reviewKey = null;
                          _reviewNew = true;
                        }),
                      )
                    : _KeyPicker(
                        model: _model,
                        title: 'Pick your new key',
                        onPicked: _picked,
                        onNewKey: () => setState(() => _newKey = true),
                      ),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _firstStart(BuildContext context) => switch (_inWsl) {
    // Known only once the distribution answered: until then neither way is offered.
    final inWsl? when !inWsl.looked => const [],
    final inWsl? when inWsl.card != null => _offer(context, inWsl),
    // It may keep the person's card, so making another is not offered until it answered.
    final inWsl? when inWsl.problem != null => [
      ..._problemOf(context, inWsl),
      _lookAgain(inWsl),
      // It answered that it keeps none, so a new one is offered as where there never was one.
      if (inWsl.gone) ...[const SizedBox(height: Space.loose), ..._noCard(context)] else ..._haveACard(),
    ],
    _ => _noCard(context),
  };

  /// The card is in the distribution already: a person has one card and one key, so making another is not offered.
  List<Widget> _offer(BuildContext context, CardInWsl inWsl) => [
    Text('You already have a card in ${inWsl.distribution}.', style: Theme.of(context).textTheme.titleMedium),
    Text('Use it on Windows too. Your key and your work in ${inWsl.distribution} stay as they are.'),
    const SizedBox(height: Space.small),
    ..._problemOf(context, inWsl),
    _useMyCardButton(inWsl),
  ];

  List<Widget> _problemOf(BuildContext context, CardInWsl inWsl) => [
    if (inWsl.problem case final problem?) ...[
      Text(
        problem,
        key: const Key('identity-wsl-problem'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      const SizedBox(height: Space.small),
    ],
  ];

  /// Outlined where making a card is offered below it, which is the likelier way there.
  Widget _lookAgain(CardInWsl inWsl) {
    const key = Key('identity-look-again');
    const words = Text('Try again');
    final press = inWsl.busy ? null : () => unawaited(inWsl.look());
    return inWsl.gone
        ? OutlinedButton(key: key, onPressed: press, child: words)
        : FilledButton(key: key, onPressed: press, child: words);
  }

  Widget _useMyCardButton(CardInWsl inWsl) => FilledButton(
    key: const Key('identity-use-my-card'),
    onPressed: inWsl.busy || _model.busy ? null : () => unawaited(_useMyCard(inWsl)),
    child: Text(inWsl.problem == null ? 'Use my card here' : 'Try again'),
  );

  List<Widget> _noCard(BuildContext context) => [
    const Text('You have no card yet. Your card names you and your one SSH key, which KeePassXC keeps.'),
    const SizedBox(height: Space.small),
    FilledButton(
      key: const Key('identity-make-card'),
      onPressed: _model.busy || _proposing ? null : () => unawaited(_makeMyCard()),
      child: const Text('Make my card…'),
    ),
    ..._haveACard(),
  ];

  /// The way of a person whose card the organization has already.
  List<Widget> _haveACard() => [
    if (widget.chooseOrganization case final choose?) ...[
      const SizedBox(height: Space.loose),
      const Text(
        'You have a card already? Open the KeePassXC database that holds its key, then choose your Porelo '
        'organization.',
      ),
      const SizedBox(height: Space.small),
      OutlinedButton(
        key: const Key('identity-choose-organization'),
        onPressed: choose,
        child: const Text('Choose my organization…'),
      ),
    ],
  ];

  List<Widget> _card(BuildContext context, IdentityCard card) {
    final text = Theme.of(context).textTheme;
    final error = Theme.of(context).colorScheme.error;
    return [
      Text('${card.name} (${card.login})${card.email == null ? '' : ', ${card.email}'}', style: text.titleMedium),
      SelectableText(card.fingerprint, key: const Key('identity-fingerprint')),
      Text('Valid from ${card.created} until ${card.expires}'),
      IdentityRenewal(model: _model),
      if (card.predecessor case final before?) Text('Follows the key $before'),
      if (card.agent == AgentState.holds || card.renewDue != true || card.daysLeft == null)
        Text(_agentWords(card), style: card.agent == AgentState.holds ? null : TextStyle(color: error)),
      if (card.revoked) Text('This key is revoked.', style: TextStyle(color: error)),
      if (card.cardRefused case final why?) Text('Your card does not verify: $why', style: TextStyle(color: error)),
      const SizedBox(height: Space.small),
      Text('Organization', style: text.titleSmall),
      if (card.organization.isEmpty) const Text('No Porelo organization is read on this computer yet.'),
      for (final organization in card.organization) _OrganizationRow(organization),
      const SizedBox(height: Space.small),
      Text('Central forge', style: text.titleSmall),
      _ForgeRow(card.forge),
      if (card.pending.isNotEmpty) ...[
        const SizedBox(height: Space.small),
        Text('Unfinished changes', style: text.titleSmall),
        for (final pending in card.pending)
          _PendingChange(
            pending,
            model: _model,
            onUseAnother: pending.action == 'rotate' ? () => _useAnother(pending) : null,
            elsewhere: 'Another key for a lost key is chosen under “Replace a lost key…” on the Organization page.',
          ),
      ],
      const SizedBox(height: Space.small),
      for (final command in _commands()) _CommandButton(command),
    ];
  }

  Widget _rotationReview(BuildContext context) {
    final card = _model.card;
    final to = _reviewKey?.fingerprint ?? 'a new key KeePassXC keeps in ${_database.text.trim()}';
    return Column(
      key: const Key('identity-rotation-review'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.small),
        Text('What changing your key does', style: Theme.of(context).textTheme.titleSmall),
        Text('Your key ${card?.fingerprint ?? ''} is replaced by $to.'),
        if (_model.replacing case final row?)
          Text(
            'This starts again under a new ID, in place of the pending change ${row.id}. If that one has reached your '
            'organization, Porelo refuses this and its first card stands.',
          ),
        const Text('Porelo signs the new card with both keys and files it in your organization.'),
        if (_reviewNew) Text(keePassXcTerminalOpens),
        if (_model.whyNotChange case final why?) Text(why),
        Wrap(
          spacing: Space.small,
          children: [
            TextButton(
              key: const Key('identity-rotation-cancel'),
              onPressed: _cancelRotation,
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('identity-rotation-confirm'),
              onPressed: _model.whyNotChange == null ? () => unawaited(_confirmRotation()) : null,
              child: const Text('Change my key'),
            ),
          ],
        ),
      ],
    );
  }
}

String _agentWords(IdentityCard card) => switch (card.agent) {
  AgentState.holds => 'Your SSH agent holds this key.',
  AgentState.notHeld => 'Waiting for your key: your SSH agent does not hold it. Unlock KeePassXC and load the entry.',
  AgentState.absent => 'Waiting for your key: no SSH agent is reachable. Start KeePassXC with its SSH agent.',
  AgentState.unknown => 'Core says “${card.agentWord}” about your SSH agent, which this interface does not know.',
};

/// The card's renewal warning and action, shared with the Organization page.
class IdentityRenewal extends StatelessWidget {
  /// Uses the same operation model wherever the person sees the warning.
  const IdentityRenewal({required this.model, this.showProblems = false, super.key});

  /// The current card and any renewal in progress.
  final IdentityModel model;

  /// Includes refusals and retry controls where no card dialog surrounds this widget.
  final bool showProblems;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final card = model.card;
      final renewed = model.operation?.action == 'renew' ? model.operation?.expires : null;
      final due = card?.renewDue == true && card?.daysLeft != null;
      final unfinished = model.unfinishedAction == 'renew';
      if (!due && renewed == null && !unfinished) return const SizedBox.shrink();
      final error = Theme.of(context).colorScheme.error;
      final command = Command(
        id: 'identity.renew',
        label: 'Renew my card',
        group: 'My card',
        home: Home.openedView,
        unavailable: model.whyNotRenew,
        run: () => unawaited(model.renew()),
      );
      return Column(
        key: const Key('identity-renewal'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (due && card != null) ...[
            Text(
              card.daysLeft! < 0
                  ? 'Your card ended on ${card.expires}. ssh refuses your key on every machine, and you have left your '
                        'projects, until you renew it.'
                  : 'Your card ends ${switch (card.daysLeft!) {
                          0 => 'today',
                          1 => 'tomorrow',
                          final days => 'in $days days',
                        }}. Then ssh refuses your key on every machine, and you leave '
                        'your projects.',
              style: card.daysLeft! < 0 ? TextStyle(color: error) : null,
            ),
            if (card.agent != AgentState.holds) Text(_agentWords(card), style: TextStyle(color: error)),
            _CommandButton(command),
          ],
          if (renewed != null)
            Text('Renewed until $renewed. Each machine takes it at its next follow, within five minutes.'),
          if (showProblems)
            if (model.problem case final problem?)
              _Problem(problem, reason: model.problemReason, reread: model.load, tryAgain: model.tryAgainWithAToken),
          if (showProblems && unfinished && model.unfinishedId != null)
            _Unfinished(id: model.unfinishedId!, model: model, open: null),
          if (showProblems && model.busy) const LinearProgressIndicator(),
        ],
      );
    },
  );
}

/// Runs a change of key in a terminal the person sees, then takes what it answered.
Future<void> _inTerminal(
  BuildContext context,
  IdentityModel model,
  String title,
  List<String> command,
  String id,
  OpenTerminal? open,
) async {
  final ended = await _keyTerminal(context, title: title, command: command, open: open);
  await model.terminalEnded(code: ended.code, lastLine: ended.last, id: id);
}

/// The keys the agent serves, to choose one from.
class _KeyPicker extends StatelessWidget {
  const _KeyPicker({
    required this.model,
    required this.title,
    required this.onPicked,
    required this.onNewKey,
    this.forLostKey = false,
  });

  final IdentityModel model;
  final bool forLostKey;
  final String title;
  final ValueChanged<AgentKey> onPicked;
  final VoidCallback onNewKey;

  @override
  Widget build(BuildContext context) {
    final keys = model.keys;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.small),
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        if (keys == null && !model.busy) const Text('Your SSH agent’s keys could not be read.'),
        if (keys != null && keys.isEmpty) const Text('Your SSH agent serves no key.'),
        for (final key in keys ?? const <AgentKey>[])
          ListTile(
            key: Key('identity-key ${key.fingerprint}'),
            title: Text(key.comment.isEmpty ? key.fingerprint : '${key.comment} · ${key.fingerprint}'),
            subtitle: Text(
              model.whyNotSuccessor(key, forLostKey: forLostKey) ??
                  switch (key.keyListed) {
                    true => 'Listed at your forge.',
                    false => 'Not listed at your forge yet.',
                    null => 'Your forge was not asked.',
                  },
            ),
            // An unusable key is shown with its reason and never offered.
            // The current key is never its own successor, least of all when it is lost or stolen.
            enabled: model.whyNotSuccessor(key, forLostKey: forLostKey) == null && !model.busy,
            onTap: () => onPicked(key),
          ),
        TextButton(
          key: const Key('identity-new-in-keepassxc'),
          onPressed: onNewKey,
          child: const Text('Make a new key in KeePassXC instead'),
        ),
      ],
    );
  }
}

/// Where a new key in KeePassXC goes.
class _KeepassxcFields extends StatelessWidget {
  const _KeepassxcFields({required this.database, required this.entry, required this.busy, required this.onShow});

  final TextEditingController database;
  final TextEditingController entry;
  final bool busy;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) => FieldColumn(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Porelo makes the key and hands it to KeePassXC; it is never written to a file.'),
      TextField(
        key: const Key('identity-database'),
        controller: database,
        decoration: const InputDecoration(
          labelText: 'Your KeePassXC database',
          helperText: 'The .kdbx file KeePassXC opens, for example ~/Passwords.kdbx',
        ),
      ),
      TextField(
        key: const Key('identity-entry'),
        controller: entry,
        decoration: const InputDecoration(
          labelText: 'Entry (optional)',
          helperText: 'GROUP/NAME of the entry to keep the key in; Porelo names one when empty',
        ),
      ),
      FilledButton(
        key: const Key('identity-open-terminal'),
        onPressed: busy ? null : onShow,
        child: const Text('Show what it does'),
      ),
    ],
  );
}

/// Replaces the person's own lost key: what it does first, then a new key signed by nothing else, or their backup key.
class ReplaceLostKeyDialog extends StatefulWidget {
  /// Constructor taking the model, the places a backup key may serve and how it is used.
  const ReplaceLostKeyDialog({
    required this.model,
    required this.places,
    required this.useBackup,
    this.open,
    this.chooseNewFile = chooseWithTheDesktop,
    this.writeCard = writeCardFile,
    super.key,
  });

  /// The identity as Core answers it.
  final IdentityModel model;

  /// The places the person holds, for which they may have a backup key.
  final List<BackupScope> places;

  /// Opens the terminal that uses the backup key of a place.
  final Future<void> Function(BackupScope scope) useBackup;

  /// Opens the terminal a key is made in; a stand-in in tests.
  final OpenTerminal? open;

  /// Asks where the new card is saved.
  final ChooseNewFile chooseNewFile;

  /// Writes the new card.
  final WriteCard writeCard;

  @override
  State<ReplaceLostKeyDialog> createState() => _ReplaceLostKeyDialogState();
}

class _ReplaceLostKeyDialogState extends State<ReplaceLostKeyDialog> {
  IdentityModel get _model => widget.model;
  final _database = TextEditingController();
  final _entry = TextEditingController();
  bool _newKey = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    await _model.load();
    if (mounted && _model.card != null) await _model.readKeys();
  }

  @override
  void dispose() {
    _database.dispose();
    _entry.dispose();
    super.dispose();
  }

  Future<void> _planInKeepassxc() async {
    if (_database.text.trim().isEmpty) {
      setState(() => _model.problem = 'Name your KeePassXC database file.');
      return;
    }
    await _model.planLostKeyInKeepassxc(database: _database.text.trim(), entry: _entry.text.trim());
  }

  Future<void> _confirmInTerminal() async {
    final started = _model.confirmLostKeyInTerminal();
    if (started == null) return;
    await _inTerminal(context, _model, 'Replace your lost key', started.command, started.id, widget.open);
  }

  void _useAnother(PendingIdentityOperation row) {
    _model.startReplacing(row);
    setState(() => _newKey = false);
    unawaited(_model.readKeys());
  }

  Future<void> _useBackup(BackupScope scope) async {
    await widget.useBackup(scope);
    await _model.load();
  }

  List<Command> get _backupCommands => [
    for (final place in widget.places)
      Command(
        id: 'identity.useBackup ${place.receiptKey}',
        label: 'Use my backup key for ${place.words}…',
        group: 'My key',
        home: Home.openedView,
        unavailable: _model.lostKeyCardMade
            ? null
            : 'First make your new key above: the backup key puts that card in place of the lost key.',
        run: () => unawaited(_useBackup(place)),
      ),
  ];

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('replace-lost-key'),
    title: const Text('Replace a lost key'),
    content: SizedBox(
      width: Sizes.dialog,
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: _model,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_model.busy) const LinearProgressIndicator(),
              if (_model.problem case final problem?)
                _Problem(
                  problem,
                  reason: _model.problemReason,
                  reread: _model.load,
                  tryAgain: _model.tryAgainWithAToken,
                ),
              if (_model.firstStart) const Text('You have no card on this computer yet, so no key can be replaced.'),
              if (_model.unfinishedId case final id?) _Unfinished(id: id, model: _model, open: widget.open),
              if (_model.operation case final operation?)
                _OperationView(
                  operation,
                  plan: _model.handoverPlan,
                  chooseNewFile: widget.chooseNewFile,
                  writeCard: widget.writeCard,
                ),
              for (final pending in _model.card?.pending ?? const <PendingIdentityOperation>[])
                _PendingChange(
                  pending,
                  model: _model,
                  onUseAnother: pending.action == 'revoke-lost' ? () => _useAnother(pending) : null,
                  elsewhere: 'Another key for this change is chosen under “My cards & keys”.',
                ),
              if (_model.lostKeyPlan case final reviewed?)
                _PlanView(
                  reviewed.plan,
                  model: _model,
                  confirm: reviewed.database == null ? _model.confirmLostKey : _confirmInTerminal,
                )
              else if (_model.card != null && (_model.operation == null || _model.replacing != null)) ...[
                if (_model.whyNotLostKey case final why? when !_model.busy) Text(why),
                if (_model.whyNotLostKey == null || _model.busy)
                  _newKey
                      ? _KeepassxcFields(
                          database: _database,
                          entry: _entry,
                          busy: _model.busy,
                          onShow: () => unawaited(_planInKeepassxc()),
                        )
                      : _KeyPicker(
                          model: _model,
                          title: 'Pick the key that replaces the lost one',
                          forLostKey: true,
                          onPicked: (key) => unawaited(_model.planLostKey(key)),
                          onNewKey: () => setState(() => _newKey = true),
                        ),
              ],
              if (_model.card != null)
                for (final command in _backupCommands) _CommandButton(command),
            ],
          ),
        ),
      ),
    ),
    // A plan under review answers with its own Cancel and confirmation.
    actions: [
      if (_model.lostKeyPlan == null)
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
    ],
  );
}

/// A change left pending: its state, and the two ways on, or Core's words where the organization already holds it.
class _PendingChange extends StatelessWidget {
  const _PendingChange(this.row, {required this.model, required this.onUseAnother, required this.elsewhere});

  final PendingIdentityOperation row;
  final IdentityModel model;

  /// Starts choosing another key here; null where this dialog does not choose one for this change.
  final VoidCallback? onUseAnother;

  /// Where another key is chosen when not here.
  final String elsewhere;

  @override
  Widget build(BuildContext context) {
    final stands = model.standing(row);
    return Column(
      key: Key('identity-pending ${row.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${row.action} ${row.id}${row.fingerprint == null ? '' : ', to the key ${row.fingerprint}'}'),
        if (stands != null)
          Text(stands, style: TextStyle(color: Theme.of(context).colorScheme.error))
        else ...[
          _CommandButton(
            Command(
              id: 'identity.tryAgain ${row.id}',
              label: 'Try again',
              group: 'My key',
              home: Home.openedView,
              unavailable: model.whyNotTryAgain(row),
              run: () => unawaited(model.tryAgain(row)),
            ),
          ),
          if (row.action != 'renew')
            _CommandButton(
              Command(
                id: 'identity.useAnotherKey ${row.id}',
                label: 'Use another key…',
                group: 'My key',
                home: Home.openedView,
                unavailable: model.whyNotReplace(row) ?? (onUseAnother == null ? elsewhere : null),
                run: onUseAnother ?? () {},
              ),
            ),
        ],
      ],
    );
  }
}

class _CommandButton extends StatelessWidget {
  const _CommandButton(this.command);

  final Command command;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton(key: Key(command.id), onPressed: command.available ? command.run : null, child: Text(command.label)),
      if (command.unavailable case final reason?) Text(reason, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _Problem extends StatelessWidget {
  const _Problem(this.words, {required this.reason, required this.reread, this.tryAgain});

  final String words;
  final String? reason;
  final Future<void> Function() reread;

  /// Asks for the refused change again; null where asking again helps nothing.
  final Future<void> Function()? tryAgain;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Column(
      key: const Key('identity-problem'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(words, style: TextStyle(color: error)),
        if (reason == 'key-not-served')
          const Text(
            'KeePassXC kept the key but its SSH agent does not serve it: the database is not open, or its SSH agent '
            'integration is off. Fix either, then read your card again.',
          ),
        if (tryAgain case final again?)
          OutlinedButton(
            key: const Key('identity-token-again'),
            onPressed: () => unawaited(again()),
            child: const Text('Try again'),
          ),
        TextButton(
          key: const Key('identity-reread'),
          onPressed: () => unawaited(reread()),
          child: const Text('Read my card again'),
        ),
      ],
    );
  }
}

class _OrganizationRow extends StatelessWidget {
  const _OrganizationRow(this.organization);

  final IdentityOrganization organization;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.tight),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(organization.address),
        Text(switch (organization.filed) {
          FiledState.done => 'Your card is filed and accepted.',
          FiledState.pending => 'Filed, waiting to be accepted.',
          FiledState.refused => 'Refused: ${organization.why}',
          FiledState.absent => 'Not filed yet.',
          FiledState.unknown => 'Core says “${organization.filedWord}”, which this interface does not know.',
        }),
        if (!organization.mayFile) ...[
          const Text('Your own key may not file it here. Ask one of them:'),
          for (final person in organization.whoMay) _ContactRow(person),
          if (organization.whoMay.isEmpty) const Text('Core names nobody who may.'),
        ],
      ],
    ),
  );
}

class _ContactRow extends StatelessWidget {
  const _ContactRow(this.person);

  final PersonContact person;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text('${person.name} (${person.login})${person.email == null ? '' : ', ${person.email}'}')),
      if (person.email case final email?) ...[
        TextButton(
          onPressed: () => unawaited(openLink(Uri(scheme: 'mailto', path: email))),
          child: const Text('Write'),
        ),
        TextButton(
          onPressed: () => unawaited(Clipboard.setData(ClipboardData(text: email))),
          child: const Text('Copy'),
        ),
      ],
    ],
  );
}

class _ForgeRow extends StatelessWidget {
  const _ForgeRow(this.forge);

  final ForgeKeyListing? forge;

  @override
  Widget build(BuildContext context) {
    final listing = forge;
    if (listing == null) return const Text('No Porelo organization is read yet, so no forge is known.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(switch (listing.keyListed) {
          true => 'Your key is among ${listing.login}’s public keys.',
          false => 'Your key is not among ${listing.login}’s public keys. Add it on your account page.',
          null => 'The forge lists no public keys or could not be asked; an admin confirms your fingerprint instead.',
        }),
        Wrap(
          spacing: Space.small,
          children: [
            if (listing.keysUrl case final page?)
              TextButton(
                key: const Key('identity-listed-keys'),
                onPressed: () => unawaited(openLink(page)),
                child: const Text('Your listed keys'),
              ),
            if (listing.accountUrl case final page?)
              TextButton(
                key: const Key('identity-account-page'),
                onPressed: () => unawaited(openLink(page)),
                child: const Text('Add a key at the forge'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Unfinished extends StatelessWidget {
  const _Unfinished({required this.id, required this.model, required this.open});

  final String id;
  final IdentityModel model;
  final OpenTerminal? open;

  Future<void> _retry(BuildContext context) async {
    final command = model.unfinishedCommand;
    if (command == null) return model.retry();
    await _inTerminal(context, model, 'Ask again under the same ID', command, id, open);
  }

  @override
  Widget build(BuildContext context) => Row(
    key: const Key('identity-unfinished'),
    children: [
      Expanded(
        child: Text('The change $id has not answered yet. Retry asks under the same ID, which makes no second.'),
      ),
      TextButton(
        key: const Key('identity-unfinished-retry'),
        onPressed: model.whyNotRetry == null ? () => unawaited(_retry(context)) : null,
        child: const Text('Retry'),
      ),
    ],
  );
}

class _OperationView extends StatelessWidget {
  const _OperationView(this.operation, {required this.plan, required this.chooseNewFile, required this.writeCard});

  final IdentityOperation operation;
  final LostKeyPlan? plan;
  final ChooseNewFile chooseNewFile;
  final WriteCard writeCard;

  @override
  Widget build(BuildContext context) {
    final again = operation.again ? ', as Porelo had already made it' : '';
    return Padding(
      key: const Key('identity-operation'),
      padding: const EdgeInsets.only(top: Space.small),
      child: operation.action == 'revoke-lost'
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your new card is made (${operation.id})$again. Nothing is filed and nothing is accepted yet.'),
                if (operation.card case final card?)
                  _NewCard(card, chooseNewFile: chooseNewFile, writeCard: writeCard)
                else
                  const Text(
                    'Core answered no new card, so there is nothing to hand over. Read your card again; Try again asks '
                    'for it under the same ID.',
                    key: Key('identity-lost-no-card'),
                  ),
                if (plan case final plan?)
                  _PlanWords(plan)
                else
                  const Text(
                    'No plan was read in this window, so nobody is named here. An organization owner accepts the '
                    'card; the Organization page lists them.',
                  ),
              ],
            )
          : Text('Your key is changed (${operation.id})$again.'),
    );
  }
}

/// A lost key's new card, public, to hand to an owner outside Porelo; nothing here accepts it.
class _NewCard extends StatefulWidget {
  const _NewCard(this.card, {required this.chooseNewFile, required this.writeCard});

  final String card;
  final ChooseNewFile chooseNewFile;
  final WriteCard writeCard;

  @override
  State<_NewCard> createState() => _NewCardState();
}

class _NewCardState extends State<_NewCard> {
  String? _said;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.card));
    if (mounted) setState(() => _said = 'Copied.');
  }

  Future<void> _save() async {
    final file = await widget.chooseNewFile(title: 'Save my new card');
    if (file == null) return;
    String said;
    try {
      await widget.writeCard(file, widget.card);
      said = 'Saved to $file.';
    } on Object catch (error) {
      final why = fileRefusal(error);
      if (why == null) rethrow;
      said = 'It could not be saved to $file: $why.';
    }
    if (mounted) setState(() => _said = said);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Hand this card to an organization owner outside Porelo. A card is public, so any way will do.'),
      SelectableText(widget.card, key: const Key('identity-lost-card')),
      Wrap(
        spacing: Space.small,
        children: [
          TextButton(
            key: const Key('identity-lost-copy'),
            onPressed: () => unawaited(_copy()),
            child: const Text('Copy the card'),
          ),
          TextButton(
            key: const Key('identity-lost-save'),
            onPressed: () => unawaited(_save()),
            child: const Text('Save the card…'),
          ),
        ],
      ),
      if (_said case final said?) Text(said, key: const Key('identity-lost-said')),
    ],
  );
}

/// What a lost key's plan says: who must accept the new card at each place, and what is made again.
class _PlanWords extends StatelessWidget {
  const _PlanWords(this.plan);

  final LostKeyPlan plan;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Your new card is not signed by the lost key, so nothing takes it until an organization owner accepts it; '
        'accepting it revokes the old key.',
      ),
      const Text(
        'If your key was stolen, tell them at once and give them the new card. If they cannot have it soon, they can '
        'revoke your card now: that revokes the old key, and each machine takes it within five minutes or at once on its '
        'Refresh. You then hold no role until you come back with a new card. Your places in projects and on machines '
        "stay under your login; an owner's place names the old key and does not come back by itself.",
      ),
      const Text(
        'A backup key works only while the old key is still on the forge: use it first, then take the old key off '
        'the forge. After that only an owner can put the new card in place.',
      ),
      for (final person in plan.whoMay) _ContactRow(person),
      for (final host in plan.hosts) Text('Your vault on ${host.host} is deleted and made again.'),
      for (final signIn in plan.signIns)
        if (signIn.entries.isNotEmpty) Text('On ${signIn.host}, sign in again for: ${signIn.entries.join(', ')}'),
    ],
  );
}

class _PlanView extends StatelessWidget {
  const _PlanView(this.plan, {required this.model, required this.confirm});

  final LostKeyPlan plan;
  final IdentityModel model;
  final Future<void> Function() confirm;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('identity-lost-plan'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: Space.small),
      Text('What replacing your lost key does', style: Theme.of(context).textTheme.titleSmall),
      _PlanWords(plan),
      const Text('Porelo files nothing: you hand the new card to one of them yourself, outside Porelo.'),
      Wrap(
        spacing: Space.small,
        children: [
          TextButton(
            key: const Key('identity-lost-cancel'),
            onPressed: model.cancelLostKey,
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('identity-lost-confirm'),
            onPressed: model.busy ? null : () => unawaited(confirm()),
            child: const Text('Replace my key'),
          ),
        ],
      ),
    ],
  );
}

class _ProposedCardDialog extends StatefulWidget {
  const _ProposedCardDialog({required this.model, required this.proposal});

  final IdentityModel model;
  final IdentityProposal proposal;

  @override
  State<_ProposedCardDialog> createState() => _ProposedCardDialogState();
}

class _ProposedCardDialogState extends State<_ProposedCardDialog> {
  late final _fields = {for (final field in widget.proposal.missing) field: TextEditingController()};
  final _choices = <String, ProposedIdentityValue>{};
  bool _ran = false;

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  String? _value(String field) {
    if (_fields[field] case final input?) return input.text.trim();
    if (widget.proposal.ambiguous.containsKey(field)) return _choices[field]?.value;
    return widget.proposal.values[field]?.value;
  }

  String? get _whyNot {
    if (widget.model.whyNotCreate case final why?) return why;
    if (_ran) return 'Signing was asked once. Read the card again before starting over.';
    for (final field in widget.proposal.missing) {
      if (_value(field)?.isNotEmpty != true) return 'Enter your $field.';
    }
    for (final field in widget.proposal.ambiguous.keys) {
      if (!_choices.containsKey(field)) return 'Choose your $field.';
    }
    if (_value('login')?.isNotEmpty != true || _value('name')?.isNotEmpty != true) {
      return 'Your login and name are needed.';
    }
    final fingerprint = _value('key');
    if (fingerprint == null || !RegExp(r'^SHA256:\S{1,}$').hasMatch(fingerprint)) {
      return 'Enter the SHA256 fingerprint of your public key.';
    }
    return null;
  }

  Future<void> _sign() async {
    if (_whyNot != null) return;
    setState(() => _ran = true);
    final made = await widget.model.signProposal(
      login: _value('login')!,
      name: _value('name')!,
      email: _value('email'),
      fingerprint: _value('key')!,
    );
    if (!mounted) return;
    if (made) return Navigator.of(context).pop(false);
    // Nothing was signed for want of a token, so signing is asked for again.
    if (widget.model.problemReason == noTokenGiven) setState(() => _ran = false);
  }

  Widget _found(String field, ProposedIdentityValue? value) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SelectableText('${_label(field)}: ${value?.value ?? 'none'}'),
      if (value?.source case final source?) Text(source, style: Theme.of(context).textTheme.bodySmall),
    ],
  );

  static String _label(String field) => switch (field) {
    'login' => 'Login',
    'name' => 'Name',
    'email' => 'Email',
    'key' => 'Key fingerprint',
    _ => field,
  };

  static String _help(String field) => switch (field) {
    'login' => 'Your user name at the central forge',
    'name' => 'Your full name, as others should read it on your card',
    'email' => 'The address others write to about your access',
    'key' => 'The SHA256 fingerprint shown for your SSH key in KeePassXC or ssh-add -l',
    _ => '',
  };

  /// The field for a value nothing named; a fingerprint is hidden from its first character.
  Widget _asked(String field) {
    final asked = TextField(
      key: Key('identity-proposal $field'),
      controller: _fields[field],
      enabled: !_ran && !widget.model.busy,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: _label(field), helperText: _help(field)),
    );
    return field == 'key' ? HidesFields(child: asked) : asked;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.model,
    builder: (context, _) => AlertDialog(
      key: const Key('identity-proposal'),
      title: const Text('Make my card'),
      content: SizedBox(
        width: Sizes.dialog,
        child: DialogScroll(
          child: FieldColumn(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (['login', 'name', 'email', 'key'].any(
                (field) => !widget.proposal.missing.contains(field) && !widget.proposal.ambiguous.containsKey(field),
              ))
                Wrap(
                  spacing: Space.normal,
                  runSpacing: Space.small,
                  children: [
                    for (final field in ['login', 'name', 'email', 'key'])
                      if (!widget.proposal.missing.contains(field) && !widget.proposal.ambiguous.containsKey(field))
                        _found(field, widget.proposal.values[field]),
                  ],
                ),
              for (final field in widget.proposal.missing) _asked(field),
              for (final entry in widget.proposal.ambiguous.entries)
                DropdownButtonFormField<ProposedIdentityValue>(
                  key: Key('identity-proposal ${entry.key}'),
                  isExpanded: true,
                  decoration: InputDecoration(labelText: _label(entry.key)),
                  items: [
                    for (final value in entry.value)
                      DropdownMenuItem(
                        value: value,
                        child: Text('${value.value}${value.source == null ? '' : ' · ${value.source}'}'),
                      ),
                  ],
                  onChanged: _ran || widget.model.busy
                      ? null
                      : (value) => setState(() {
                          if (value != null) _choices[entry.key] = value;
                        }),
                ),
              for (final note in widget.proposal.notes) Text(note),
              if (widget.proposal.sshAdd case final command?) ...[
                SelectableText(command, key: const Key('identity-proposal-ssh-add')),
                TextButton(
                  onPressed: () => unawaited(Clipboard.setData(ClipboardData(text: command))),
                  child: const Text('Copy'),
                ),
              ],
              if (widget.model.busy) const LinearProgressIndicator(),
              if (widget.model.problem case final problem?)
                _Problem(problem, reason: widget.model.problemReason, reread: widget.model.load),
              if (_whyNot case final why?) Text(why),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: widget.model.whyNotCreate != null || _ran ? null : () => Navigator.of(context).pop(true),
          child: const Text('Enter it all myself'),
        ),
        TextButton(
          onPressed: widget.model.busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Close'),
        ),
        FilledButton(
          key: const Key('identity-proposal-sign'),
          onPressed: _whyNot == null ? () => unawaited(_sign()) : null,
          child: Text(widget.model.problemReason == noTokenGiven ? 'Try again' : 'Sign'),
        ),
      ],
    ),
  );
}

/// What a first card with a new key comes to: a key cannot be listed at the forge before it exists.
const _firstRunMakesNoCard =
    'A new key cannot be at your forge yet, so this makes the key and stops without a card. Add the key at your forge, '
    'then start this again and choose it under Use my existing key.';

/// Which kind of key the first card is made for.
enum _KeyChoice { existing, keepassxc }

/// The first start: who you are, which key, a summary, then Core makes the card.
///
/// **Making the card runs once**: coming back to its step reads the card again, never a second create.
class FirstStartWizard extends StatefulWidget {
  /// Constructor taking the model and the terminal opener, stand-ins in tests.
  const FirstStartWizard({required this.model, this.open, this.nothingFound, super.key});

  /// The identity as Core answers it.
  final IdentityModel model;

  /// Opens the terminal a new key is made in.
  final OpenTerminal? open;

  /// Why Porelo found nothing to fill in, said above the form; null where it said nothing of it.
  final String? nothingFound;

  @override
  State<FirstStartWizard> createState() => _FirstStartWizardState();
}

class _FirstStartWizardState extends State<FirstStartWizard> {
  IdentityModel get _model => widget.model;
  final _login = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _database = TextEditingController();
  final _entry = TextEditingController();
  final _choice = ValueNotifier<_KeyChoice?>(null);
  final _chosen = ValueNotifier<AgentKey?>(null);
  late final _changes = Listenable.merge([_model, _login, _name, _email, _database, _entry, _choice, _chosen]);
  bool _ran = false;

  /// The card's fingerprint before making, so a new KeePassXC key is told from an older card.
  String? _before;

  @override
  void dispose() {
    for (final field in [_login, _name, _email, _database, _entry]) {
      field.dispose();
    }
    _choice.dispose();
    _chosen.dispose();
    super.dispose();
  }

  void _choose(_KeyChoice choice) {
    _choice.value = choice;
    if (choice == _KeyChoice.existing && _model.keys == null) unawaited(_model.readKeys());
  }

  /// Whether an existing key's card was not made for want of a token: nothing was done, so it is asked for again.
  bool get _noToken => _choice.value == _KeyChoice.existing && _model.problemReason == noTokenGiven;

  Future<void> _make() async {
    // Once made or tried, only a read follows: a second create could make a second key.
    if (_ran && !_noToken) return _model.load();
    // The key before making is read now, so a card read later than the wizard opened is never taken as new.
    await _model.load();
    if (!mounted || _model.problem != null) return;
    _ran = true;
    _before = _model.card?.fingerprint;
    final email = _email.text.trim();
    if (_choice.value == _KeyChoice.existing) {
      final key = _chosen.value;
      if (key == null) return;
      await _model.useExistingKey(login: _login.text.trim(), name: _name.text.trim(), email: email, key: key);
      return;
    }
    final command = Identity.createInKeepassxc(
      login: _login.text.trim(),
      name: _name.text.trim(),
      email: email,
      database: _database.text.trim(),
      entry: _entry.text.trim(),
      secrets: _model.secretsFile?.call(),
    );
    final ended = await _keyTerminal(context, title: 'Make your key', command: command, open: widget.open);
    await _model.terminalEnded(code: ended.code, lastLine: ended.last);
  }

  WizardActionState get _state => !_ran || _model.busy
      ? WizardActionState.running
      : _whyNotMade == null
      ? WizardActionState.done
      : WizardActionState.refused;

  /// Why the card read is not the newly made, working one; a failed run's problem counts too.
  String? get _whyNotMade =>
      _model.problem ??
      _model.whyNotMade(
        login: _login.text.trim(),
        fingerprint: _choice.value == _KeyChoice.existing ? _chosen.value?.fingerprint : null,
        before: _before,
      );

  @override
  Widget build(BuildContext context) => Wizard(
    title: 'Make your card',
    changes: _changes,
    action: 'Make my card',
    actionKey: const Key('identity-wizard-make'),
    reviewWords: 'Core makes your card from these answers. Nothing is made before you start it here.',
    steps: [
      WizardStep(
        title: 'Who you are',
        words: 'Your card names you. Others read these values when they let you into a project or a machine.',
        panel: (context) => FieldColumn(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.nothingFound case final why?)
              Text('Nothing is filled in: $why', key: const Key('identity-nothing-found')),
            TextField(
              key: const Key('identity-login'),
              controller: _login,
              decoration: const InputDecoration(
                labelText: 'Your login',
                helperText: 'Your user name at the central forge',
              ),
            ),
            TextField(
              key: const Key('identity-name'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Your name',
                helperText: 'Your full name, as others should read it on your card',
              ),
            ),
            TextField(
              key: const Key('identity-email'),
              controller: _email,
              decoration: const InputDecoration(
                labelText: 'Your email (optional)',
                helperText: 'The address others write to about your access; leave it empty to name none',
              ),
            ),
          ],
        ),
        check: () => _login.text.trim().isEmpty
            ? 'Enter your login at the central forge.'
            : _name.text.trim().isEmpty
            ? 'Enter your name.'
            : null,
        summary: () => [
          'Login: ${_login.text.trim()}',
          'Name: ${_name.text.trim()}',
          'Email: ${_email.text.trim().isEmpty ? 'none' : _email.text.trim()}',
        ],
      ),
      WizardStep(
        title: 'Which key',
        words:
            'Your one SSH key is kept by KeePassXC and served by its SSH agent. Use a key it already serves, or have '
            'Porelo make a new one into your KeePassXC database.',
        panel: (context) => _whichKey(context),
        check: () => switch (_choice.value) {
          null => 'Choose your existing key or a new one.',
          _KeyChoice.existing when _chosen.value == null => 'Pick one of the keys your SSH agent serves.',
          _KeyChoice.existing when _chosen.value?.keyListed == false =>
            'Add this key at your forge first: a first card needs a key the forge lists.',
          _KeyChoice.keepassxc when _database.text.trim().isEmpty => 'Name your KeePassXC database file.',
          _ => null,
        },
        summary: () => switch (_choice.value) {
          _KeyChoice.existing => ['Your existing key ${_chosen.value?.fingerprint ?? ''}'],
          _KeyChoice.keepassxc => [
            'A new key in ${_database.text.trim()}'
                '${_entry.text.trim().isEmpty ? '' : ', entry ${_entry.text.trim()}'}',
            keePassXcTerminalOpens,
            _firstRunMakesNoCard,
          ],
          null => ['No key chosen'],
        },
      ),
    ],
    actionSteps: [
      WizardActionStep(
        title: 'Your card',
        words: 'Core makes your card and checks that your SSH agent serves its key.',
        panel: (context) => _result(context),
        run: _make,
        state: () => _state,
      ),
    ],
  );

  Widget _whichKey(BuildContext context) {
    final keys = _model.keys;
    return FieldColumn(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.small,
          children: [
            ChoiceChip(
              key: const Key('identity-use-existing'),
              label: const Text('Use my existing key'),
              selected: _choice.value == _KeyChoice.existing,
              onSelected: (_) => _choose(_KeyChoice.existing),
            ),
            ChoiceChip(
              key: const Key('identity-make-new'),
              label: const Text('Make a new key'),
              selected: _choice.value == _KeyChoice.keepassxc,
              onSelected: (_) => _choose(_KeyChoice.keepassxc),
            ),
          ],
        ),
        if (_choice.value == _KeyChoice.existing)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_model.busy) const LinearProgressIndicator(),
              if (_model.problem case final problem?) Text(problem),
              if (keys != null && keys.isEmpty) const Text('Your SSH agent serves no key.'),
              for (final key in keys ?? const <AgentKey>[])
                ListTile(
                  key: Key('identity-key ${key.fingerprint}'),
                  selected: _chosen.value?.fingerprint == key.fingerprint,
                  title: Text(key.comment.isEmpty ? key.fingerprint : '${key.comment} · ${key.fingerprint}'),
                  subtitle: Text(
                    key.whyNot ??
                        (key.keyListed == false
                            ? 'Not listed at your forge yet: add it there first.'
                            : 'Ed25519, usable for your card.'),
                  ),
                  // An unusable key is shown with its reason and never offered.
                  enabled: key.usable,
                  onTap: () => _chosen.value = key,
                ),
            ],
          ),
        if (_choice.value == _KeyChoice.keepassxc) ...[
          const Text(_firstRunMakesNoCard, key: Key('identity-new-key-first')),
          TextField(
            key: const Key('identity-database'),
            controller: _database,
            decoration: const InputDecoration(
              labelText: 'Your KeePassXC database',
              helperText: 'The .kdbx file KeePassXC opens, shown in its title bar, for example ~/Passwords.kdbx',
            ),
          ),
          TextField(
            key: const Key('identity-entry'),
            controller: _entry,
            decoration: const InputDecoration(
              labelText: 'Entry (optional)',
              helperText: 'GROUP/NAME of the entry to keep the key in; Porelo names one when empty',
            ),
          ),
        ],
      ],
    );
  }

  Widget _result(BuildContext context) {
    final card = _model.card;
    if (_ran && !_model.busy && card != null && _whyNotMade == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Your card is made.'),
          SelectableText(card.fingerprint),
          if (card.forge?.keyListed == false) const Text('Add this key at your forge; the card page links it.'),
        ],
      );
    }
    if (!_ran || _model.busy) return const LinearProgressIndicator();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Core's refusal of a key the forge cannot list yet is this path's expected end, not a failure.
        if (_choice.value == _KeyChoice.keepassxc && _model.problemReason == 'not-allowed')
          const Text(
            'Your new key is made and kept in KeePassXC. Add it at your forge, then start this again and choose it '
            'under Use my existing key. Do not make another one.',
            key: Key('identity-new-key-next'),
          ),
        _Problem(
          _whyNotMade ?? 'No card is read.',
          reason: _model.problemReason,
          reread: _model.load,
          tryAgain: _noToken ? _make : null,
        ),
      ],
    );
  }
}
