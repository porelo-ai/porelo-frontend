import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/commands.dart';
import '../app/connections.dart';
import '../app/forge_uses.dart';
import '../app/host_runs.dart';
import '../app/vault.dart';
import '../app/vault_devices.dart';
import 'command_menu.dart';
import 'connection_wizard.dart' show notInTheVault;
import 'expandable_list_row.dart';
import 'filtered_list_section.dart';
import 'host_give_up_view.dart';
import 'tokens.dart';

/// A machine's vault and what can be done with it, for the block of *Credentials* that shows it.
class VaultPart {
  /// Takes the vault, its commands and what each act does.
  const VaultPart({
    required this.vault,
    required this.commands,
    required this.atTheMachine,
    required this.showsDevices,
    required this.hostRuns,
    required this.onGiveUp,
    required this.onRevoke,
    required this.onGrant,
    required this.highlight,
    required this.onShown,
  });

  /// What the vault says of itself, and the devices that open it.
  final Vault vault;

  /// What can be done with the vault, by its own commands.
  final List<Command> commands;

  /// Whether this window runs on the vault's machine, where its passphrase is typed: the last device is revoked only
  /// there.
  final bool atTheMachine;

  /// Whether the machine can say which devices open its vault; without it nothing is said of them.
  final bool showsDevices;

  /// The hosts whose identity this computer's vault keeps; null on another machine.
  final HostRuns? hostRuns;

  /// Gives a host's kept identity up.
  final ValueChanged<String> onGiveUp;

  /// Revokes one way in, once the person said yes.
  final ValueChanged<Keyslot> onRevoke;

  /// Grants the authorization an entry names, once, in a browser.
  final ValueChanged<Credential> onGrant;

  /// The command the finder went to, which opens the vault's menu with it marked.
  final String? highlight;

  /// Called once the menu has opened on [highlight].
  final VoidCallback onShown;
}

/// One row of a block: a credential with a description, or a plain entry of the vault.
typedef _Entry = ({
  String id,
  bool key,
  String type,
  String place,
  String liesIn,
  List<(String, bool)> marks,
  List<(String, String)> details,
  List<String> warnings,
  Command? act,
});

/// What a machine signs in with, in two blocks: its vault, and what lies outside it.
class CredentialsBlocks extends StatefulWidget {
  /// Takes the vault, the credentials described, and what a row can do.
  const CredentialsBlocks({
    required this.part,
    required this.records,
    required this.adapters,
    required this.filter,
    required this.descending,
    required this.onRemove,
    required this.whyNotRemove,
    super.key,
  });

  /// The machine's vault and what can be done with it.
  final VaultPart part;

  /// Every credential with a description, in the vault and outside it.
  final List<CredentialRecord> records;

  /// The machine's adapters, or null where they were not read.
  final List<AdapterInfo>? adapters;

  /// The page's filter.
  final TextEditingController filter;

  /// Whether the names go from the last to the first.
  final bool descending;

  /// Removes one credential's description, by its id.
  final ValueChanged<CredentialRecord> onRemove;

  /// Why none can be forgotten now, or null.
  final String? whyNotRemove;

  @override
  State<CredentialsBlocks> createState() => _CredentialsBlocksState();
}

String _day(String instant) => instant.length >= 10 ? instant.substring(0, 10) : instant;

class _CredentialsBlocksState extends State<CredentialsBlocks> {
  final _open = <String>{};
  bool _devices = false;
  bool _hosts = false;

  static bool _ended(String expires) => switch (DateTime.tryParse(expires)) {
    final at? => !at.isAfter(DateTime.now()),
    null => false,
  };

  static String _type(String kind) => switch (kind) {
    'ssh-key' => 'SSH key',
    'token' => 'Token',
    'basic' => 'Login and password',
    'header' => 'Header',
    'oauth' || 'oauth-device' || 'oauth-code' => 'Sign-in',
    'api-key' => 'API key',
    '' => 'not recorded',
    _ => kind.replaceAll('-', ' '),
  };

  static String _place(CredentialRecord each) => switch (each.source) {
    'VAULT' => 'vault',
    'AGENT' => 'ssh agent',
    'FILE' => 'file',
    'ENVIRONMENT' => 'variable',
    final other => other.toLowerCase(),
  };

  String _for(CredentialRecord each) {
    final at = Uri.tryParse(each.instance.address);
    final host = at == null ? each.instance.address : '${at.host}${at.hasPort ? ':${at.port}' : ''}';
    final adapters = widget.adapters;
    // A model provider is no adapter and has no parts; which it is cannot be told before the adapters are read.
    if (host.isEmpty || adapters != null && !adapters.any((one) => one.adapter == each.instance.adapter)) {
      return each.instance.adapter;
    }
    final name = (each.forgeName ?? '').isEmpty ? host : each.forgeName!;
    final path = each.instance.path.replaceAll(RegExp(r'^/+|/+$'), '');
    return '$name, ${path.isEmpty ? 'whole forge' : path}';
  }

  _Entry _record(CredentialRecord each, bool vaultOpen) {
    final unknown = each.source == 'VAULT' && !vaultOpen;
    // A sign-in the machine renews by itself needs nothing of the person when its token ends.
    final renewed = each.renewedWhenUsed;
    final ended = !renewed && _ended(each.expires);
    return (
      id: each.id,
      key: each.kind == 'ssh-key',
      type: _type(each.kind),
      place: _for(each),
      liesIn: _place(each),
      marks: [
        if (valueMissing(each, vaultOpen: vaultOpen)) ('missing', true),
        if (ended) ('ended ${_day(each.expires)}', true),
      ],
      details: [
        ('Address', '${each.instance.where} (${each.instance.adapter})'),
        (
          'Use',
          switch (widget.adapters) {
            null => 'not known: the adapters of this machine were not read',
            final adapters => credentialUsesWords(each, adapters),
          },
        ),
        if (each.exception case final only? when only.functions.isNotEmpty) ('Only', only.functions.join(', ')),
        ('Held by', each.holder.words),
        ('Account', each.accountWords),
        (
          'Lies in',
          switch (each.source) {
            'AGENT' => 'the ssh agent${each.location.isEmpty ? '' : ', ${each.location}'}',
            'FILE' => each.location.isEmpty ? 'a file' : each.location,
            'ENVIRONMENT' => 'the variable ${each.location}',
            'VAULT' when unknown => 'the vault; while it is locked, nothing says whether the secret is there',
            'VAULT' => 'the vault',
            _ => each.sourceWords,
          },
        ),
        if (renewed)
          ('Ends', 'renewed when it is used')
        else if (each.expires.isNotEmpty)
          (ended ? 'Ended' : 'Ends', _day(each.expires)),
        for (final MapEntry(:key, :value) in each.parameters.entries) (key, value),
        if (each.carried.isNotEmpty) ('Sent with it', each.carried.join(', ')),
      ],
      warnings: [if (!each.protected) notInTheVault],
      act: Command(
        id: 'remove-credential ${each.id}',
        label: 'Remove…',
        group: 'Connections',
        home: Home.openedView,
        danger: true,
        unavailable: _whyNotRemove(each),
        run: () => unawaited(_remove(each)),
      ),
    );
  }

  _Entry _plain(Credential each) => (
    id: each.name,
    key: true,
    type: _type(each.type),
    place: '–',
    liesIn: 'vault',
    marks: [if (each.isGranted && each.grant == null) ('not granted', false)],
    details: [
      ('For', 'not recorded: a plain entry has no description'),
      if (each.isGranted)
        (
          'Granted',
          switch (each.grant) {
            null => 'not yet; work cannot use it until then',
            final grant =>
              'by ${grant.grantedBy.isEmpty ? 'an account not recorded' : grant.grantedBy}'
                  '${grant.grantedAt.isEmpty ? '' : ', ${_day(grant.grantedAt)}'}',
          },
        ),
      for (final MapEntry(:key, :value) in each.settings.entries) (key, value),
    ],
    warnings: const [],
    act: each.isGranted
        ? Command(
            id: 'grant ${each.name}',
            label: each.grant == null ? 'Grant it' : 'Grant it again',
            group: 'Connections',
            home: Home.openedView,
            run: () => widget.part.onGrant(each),
          )
        : null,
  );

  static String _count(List<_Entry> entries) => entriesWords(
    entries.length,
    missing: entries.where((each) => each.marks.any((mark) => mark.$1 == 'missing')).length,
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.filter, widget.part.vault, widget.part.vault.devices, widget.part.hostRuns]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        // An answer that could not be read again is no longer what the vault holds.
        final state = widget.part.vault.problem == null ? widget.part.vault.state : null;
        final readable = state?.readable ?? false;
        final inside = [
          for (final each in widget.records)
            if (each.source == 'VAULT') _record(each, readable),
          for (final each in widget.part.vault.credentials)
            if (!widget.records.any((one) => one.source == 'VAULT' && one.id == each.name)) _plain(each),
        ];
        final outside = [
          for (final each in widget.records)
            if (each.source != 'VAULT') _record(each, readable),
        ];
        final small = Theme.of(context).textTheme.bodySmall;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _vault(context, state, inside, wide),
            const SizedBox(height: Space.wide),
            _card(
              context,
              bar: _bar(context, 'Outside the vault', Text(_count(outside), style: small), const []),
              children: [
                if (widget.records.any((each) => !each.protected))
                  Padding(
                    padding: const EdgeInsets.only(top: Space.normal, left: Space.small),
                    child: Text(
                      'A key in a file is not protected by the vault.',
                      key: const Key('outside-not-protected'),
                      style: small?.copyWith(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                ..._rows(context, outside, wide, outside: true, empty: 'Nothing lies outside the vault.'),
              ],
            ),
          ],
        );
      },
    ),
  );

  Widget _vault(BuildContext context, VaultState? state, List<_Entry> entries, bool wide) {
    final part = widget.part;
    final small = Theme.of(context).textTheme.bodySmall;
    final colors = Theme.of(context).colorScheme;
    Command? byId(String id) => part.commands.where((each) => each.id == id).firstOrNull;
    final hosts = part.hostRuns?.identitiesHere;
    final slots = part.vault.devices.slots;
    final open = byId('vault.open');
    final (words, command, label) = switch (state) {
      null => ('not read', null, ''),
      VaultState(exists: false) => ('none yet', byId('vault.make'), 'Make the vault…'),
      VaultState(readable: true) => ('open · ${_count(entries)}', byId('vault.shut'), 'Lock'),
      _ => ('locked', open != null && open.available ? open : byId('vault.passphrase'), 'Unlock'),
    };
    return _card(
      context,
      key: const Key('vault-block'),
      bar: _bar(
        context,
        'Vault',
        Tooltip(
          message: (state?.vault ?? '').isEmpty ? words : state!.vault,
          child: Text(
            words,
            key: const Key('vault-state'),
            style: state != null && state.exists && !state.readable
                ? small?.copyWith(color: StateColours.of(colors).waiting)
                : small,
          ),
        ),
        [
          if (part.hostRuns != null && state != null && state.exists)
            if (hosts == null)
              Tooltip(
                message: part.hostRuns!.identitiesHereProblem ?? 'not read yet',
                child: Text('Host identities: not read', style: small),
              )
            else if (hosts.isNotEmpty)
              _opener(
                const Key('vault-hosts'),
                'Host identities: ${hosts.length}',
                _hosts,
                () => setState(() => _hosts = !_hosts),
              ),
          if (part.showsDevices && state != null && state.exists)
            _opener(
              const Key('vault-devices'),
              'Devices that open it: ${part.vault.devices.countWords}',
              _devices,
              () => setState(() => _devices = !_devices),
            ),
          if (command != null)
            Tooltip(
              message: command.unavailable ?? command.label,
              child: state!.exists
                  ? OutlinedButton(
                      key: Key(command.id),
                      onPressed: command.available ? command.run : null,
                      child: Text(label),
                    )
                  : FilledButton(
                      key: Key(command.id),
                      onPressed: command.available ? command.run : null,
                      child: Text(label),
                    ),
            ),
          CommandMenu(
            key: const Key('vault-actions'),
            commands: part.commands,
            tooltip:
                'What can be done with this vault; `porelo vault passphrase` at the machine changes its passphrase',
            highlight: part.highlight,
            onShown: part.onShown,
          ),
        ],
      ),
      children: [
        if (command?.unavailable case final why? when state != null) _note('${label.replaceAll('…', '')}: $why'),
        if (_hosts && hosts != null && hosts.isNotEmpty)
          _panel(
            KeptHostIdentities(
              hosts: hosts,
              problem: part.hostRuns!.identitiesHereProblem,
              whyNot: part.hostRuns!.whyNotGiveUp,
              onGiveUp: part.onGiveUp,
            ),
          ),
        if (part.vault.devices.keyGone case final gone?) _panel(Text(gone, key: const Key('device-key-gone'))),
        if (part.vault.devices.said case final said?) _panel(Text(said, key: const Key('devices-said'))),
        if (_devices)
          _panel(switch (part.vault.devices.problem) {
            null => _deviceList(context, slots),
            final problem => Text(problem, key: const Key('devices-problem')),
          }),
        if (state == null)
          _note(part.vault.problem ?? 'The machine has not said yet.')
        else if (!state.exists)
          _note('There is no vault yet. It is made at the machine, with a passphrase chosen there.')
        else ...[
          ..._rows(context, entries, wide, empty: state.readable ? 'It is open and holds nothing.' : ''),
          if (!state.readable) _note('Entries without a description are listed once it is open.'),
        ],
      ],
    );
  }

  Widget _note(String words) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.normal, horizontal: Space.small),
    child: Text(words, style: Theme.of(context).textTheme.bodySmall),
  );

  Widget _panel(Widget child) => Container(
    margin: const EdgeInsets.only(top: Space.normal),
    padding: const EdgeInsets.all(Space.normal),
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Space.hairline),
      borderRadius: BorderRadius.circular(Radii.small),
    ),
    child: child,
  );

  Widget _opener(Key id, String words, bool open, VoidCallback onPressed) => TextButton.icon(
    key: id,
    onPressed: onPressed,
    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Space.small)),
    iconAlignment: IconAlignment.end,
    icon: Icon(open ? Icons.expand_less : Icons.expand_more, size: Sizes.rowIcon),
    label: Text(words),
  );

  Widget _deviceList(BuildContext context, List<Keyslot> slots) {
    final text = Theme.of(context).textTheme;
    final devices = widget.part.vault.devices;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Devices that open it', style: text.titleSmall),
        for (final slot in slots)
          Padding(
            key: Key('keyslot ${slot.id}'),
            padding: const EdgeInsets.only(top: Space.small),
            child: Row(
              children: [
                Icon(slot.recovery ? Icons.password : Icons.devices_outlined, size: Sizes.rowIcon),
                const SizedBox(width: Space.small),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(devices.mine?.slot == slot.id ? '${slot.name} — this device' : slot.name),
                      Text(
                        slot.recovery
                            ? 'The passphrase, used at the machine.'
                            : '${storageWords(slot.storage)} Enrolled ${_day(slot.enrolled)}, '
                                  '${slot.lastUsed.isEmpty ? 'not used yet' : 'last used ${_day(slot.lastUsed)}'}.',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (!slot.recovery)
                  TextButton(
                    key: Key('revoke ${slot.id}'),
                    onPressed: devices.busy ? null : () => unawaited(_revoke(slot)),
                    child: const Text('Revoke'),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Why [each] cannot be removed now: with the vault shut its secret would stay behind.
  String? _whyNotRemove(CredentialRecord each) =>
      widget.whyNotRemove ??
      (each.source == 'VAULT' && !(widget.part.vault.state?.readable ?? false)
          ? 'The vault is not open. Open it first, so that the secret goes too.'
          : null);

  Future<void> _remove(CredentialRecord each) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${each.id}?'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: Text(
            each.source == 'VAULT'
                ? 'Porelo can then no longer use it, and its secret is deleted from the vault. This cannot be undone.'
                : 'Porelo can then no longer use it. ${Connections.staysWords(each)}',
            key: const Key('remove-says'),
          ),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('remove-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            key: const Key('remove-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    // Not asked of a list that went stale, or while another change runs, since the question was opened.
    if ((sure ?? false) && mounted && _whyNotRemove(each) == null) widget.onRemove(each);
  }

  Future<void> _revoke(Keyslot slot) async {
    final part = widget.part;
    ({String words, bool refused}) costNow() => revokeCost(
      slot: slot,
      slots: part.vault.devices.slots,
      itself: part.vault.devices.mine?.slot == slot.id,
      atTheMachine: part.atTheMachine,
    );
    final cost = costNow();
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(cost.refused ? '"${slot.name}" is not revoked from here' : 'Revoke "${slot.name}"?'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: Text(cost.words, key: const Key('revoke-says')),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('revoke-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cost.refused ? 'Close' : 'Keep it'),
          ),
          if (!cost.refused)
            FilledButton(
              key: const Key('revoke-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Revoke'),
            ),
        ],
      ),
    );
    if (!(sure ?? false) || !mounted) return;
    // Another device may have gone while the question stood: a yes to other consequences is no yes to these.
    if (costNow() != cost) return _revoke(slot);
    part.onRevoke(slot);
  }

  Widget _card(BuildContext context, {Key? key, required Widget bar, required List<Widget> children}) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: key,
      color: listCardColour(colors),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant, width: Space.hairline),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.normal),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [bar, ...children]),
      ),
    );
  }

  Widget _bar(BuildContext context, String title, Widget words, List<Widget> acts) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
    decoration: BoxDecoration(
      color: listHeadColour(Theme.of(context).colorScheme),
      borderRadius: BorderRadius.circular(Radii.small),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.normal,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.normal,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            words,
          ],
        ),
        if (acts.isNotEmpty) Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: Space.tight, children: acts),
      ],
    ),
  );

  List<Widget> _rows(BuildContext context, List<_Entry> all, bool wide, {bool outside = false, required String empty}) {
    final shown = [
      for (final each in all)
        if (passesFilter(
          widget.filter,
          '${each.id} ${each.type} ${each.place} ${each.liesIn} '
          '${[for (final (name, value) in each.details) '$name $value'].join(' ')}',
        ))
          each,
    ];
    shown.sort((a, b) => a.id.toLowerCase().compareTo(b.id.toLowerCase()) * (widget.descending ? -1 : 1));
    if (shown.isEmpty) return [if (all.isNotEmpty) _note('Nothing matches.') else if (empty.isNotEmpty) _note(empty)];
    final head = Theme.of(context).textTheme.labelMedium;
    return [
      if (wide)
        Padding(
          padding: const EdgeInsets.only(top: Space.normal, bottom: Space.small),
          child: _line(
            Text('Name', style: head),
            Text('Type', style: head),
            Text('For', style: head),
            Text(outside ? 'Lies in' : '', style: head),
            const SizedBox.shrink(),
          ),
        ),
      for (final (at, each) in shown.indexed) ...[
        if (wide || at > 0) const Divider(height: Space.hairline),
        _row(context, each, wide, outside),
      ],
    ];
  }

  Widget _line(Widget name, Widget type, Widget place, Widget liesIn, Widget acts) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.small),
    child: Row(
      children: [
        Expanded(flex: 9, child: name),
        Expanded(flex: 4, child: type),
        Expanded(flex: 6, child: place),
        Expanded(flex: 3, child: liesIn),
        SizedBox(
          width: Sizes.touchTarget + Sizes.iconTarget,
          child: Align(alignment: Alignment.centerRight, child: acts),
        ),
      ],
    ),
  );

  Widget _row(BuildContext context, _Entry each, bool wide, bool outside) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final open = _open.contains(each.id);
    final marks = [for (final (words, bad) in each.marks) StateChip(words, toneWords: bad ? 'missing' : null)];
    final icon = Icon(each.key ? Icons.key_outlined : Icons.password_outlined, size: Sizes.rowIcon);
    final acts = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (each.act case final act?)
          CommandMenu(key: ValueKey('acts ${each.id}'), commands: [act], tooltip: 'What can be done with ${each.id}'),
        Icon(open ? Icons.expand_less : Icons.expand_more, size: Sizes.rowIcon, color: colors.onSurfaceVariant),
      ],
    );
    final name = Row(
      children: [
        icon,
        const SizedBox(width: Space.small),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.small,
            children: [
              Text(each.id, key: const Key('credential-name'), style: text.bodyMedium),
              ...marks,
            ],
          ),
        ),
      ],
    );
    return Column(
      key: ValueKey('credential-row ${each.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: ValueKey('open ${each.id}'),
          onTap: () => setState(() => open ? _open.remove(each.id) : _open.add(each.id)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.touchTarget),
            child: wide
                ? _line(
                    name,
                    Text(each.type, style: text.bodyMedium),
                    Text(each.place, style: text.bodyMedium),
                    Text(outside ? each.liesIn : '', style: text.bodyMedium),
                    acts,
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.small),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              name,
                              Padding(
                                padding: const EdgeInsets.only(left: Sizes.rowIcon + Space.small),
                                child: Text(
                                  [each.type, if (each.place != '–') each.place, if (outside) each.liesIn].join(' · '),
                                  style: text.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                        acts,
                      ],
                    ),
                  ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(left: Sizes.detailsStart, bottom: Space.normal),
            child: Column(
              key: ValueKey('details ${each.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (label, value) in each.details)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.tight),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: Sizes.detailsLabel,
                          child: Text(label, style: text.bodySmall),
                        ),
                        Expanded(child: SelectableText(value, style: text.bodyMedium)),
                      ],
                    ),
                  ),
                for (final words in each.warnings)
                  Text(
                    words,
                    key: ValueKey('not-protected ${each.id}'),
                    style: text.bodySmall?.copyWith(color: colors.error),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
