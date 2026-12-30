import 'dart:async';

import 'package:guided_walk/guided_walk.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/connections.dart';
import '../app/vault.dart' show vaultEntries;
import 'credentials_blocks.dart';
import 'filtered_list_section.dart';
import 'hidden_text.dart';
import 'page_explanation.dart' show counted;
import 'pick_a_file.dart';
import 'tokens.dart';

/// How a machine connects out: every credential it is configured with, and what to do about one.
///
/// **Listed with the vault shut too**, because the list holds no secret — which is what tells
/// *"configured, open the vault"* from *"nothing here"*. A credential kept outside the vault is shown
/// as not protected, and never refused.
class ConnectionsView extends StatelessWidget {
  /// Constructor taking the connections and what each action does.
  const ConnectionsView({
    required this.connections,
    required this.onAdd,
    required this.onRemove,
    this.onRemoveWhatIsLeft,
    required this.head,
    required this.vaultPart,
    this.adapters,
    this.destinations,
    this.onStoreInATerminal,
    this.onSendAKey,
    this.keysAt = '',
    this.pick = pickWithTheDesktop,
    super.key,
  });

  /// The connections the machine keeps, and what changes them.
  final Connections connections;

  /// Asks what to declare, and declares it.
  final VoidCallback onAdd;

  /// Removes one credential, once the person said yes.
  final ValueChanged<CredentialRecord> onRemove;

  /// Tries again to delete the secret a removal left in the vault.
  final VoidCallback? onRemoveWhatIsLeft;

  /// Where the page sits and what its head says beside the connections' own words.
  final LeafHead head;

  /// The machine's vault and what can be done with it.
  final VaultPart vaultPart;

  /// The machine's adapters, which say what a kind of credential can be used for; null where they were not read.
  final List<AdapterInfo>? adapters;

  /// The machine's destinations, the last group of rows under the same head.
  final Widget? destinations;

  /// Stores the last declared value by typing it into a terminal on the machine; null where
  /// nothing here reaches that machine's `porelo`.
  final VoidCallback? onStoreInATerminal;

  /// Sends a key to the machine's store command on its standard input — a file of this computer's,
  /// by path, or what was pasted. Null where nothing here reaches that machine's `porelo`.
  final SendAKey? onSendAKey;

  /// Where this computer keeps its ssh keys, for the file dialog to start in.
  final String keysAt;

  /// Asks for a file of this computer.
  final PickAFile pick;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: connections,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      final state = vaultPart.vault.state;
      final plain = state == null ? 0 : vaultEntries(state).plain.length;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(Space.normal),
        child: FilteredListSection(
          key: ValueKey<String>('list ${head.id}'),
          storageId: head.id,
          title: 'Credentials',
          leaf: true,
          collapsible: false,
          path: head.path,
          pathKey: head.pathKey,
          search: head.filter,
          searchHint: 'Filter the credentials and destinations',
          read: connections.read,
          busy: connections.busy,
          problem: connections.problem,
          staleRows: head.stale,
          subtitle: counted(connections.all.length + plain, 'credential', 'credentials'),
          actions: <Widget>[
            FilledButton.icon(
              key: const Key('add-connection'),
              onPressed: connections.busy ? null : onAdd,
              icon: const Icon(Icons.add, size: Sizes.rowIcon),
              label: const Text('Add a credential'),
            ),
          ],
          beforeRows: <Widget>[
            ...head.notices,
            if (connections.removedWords.isNotEmpty)
              _Box(
                color: connections.removalRefused ? scheme.errorContainer : scheme.surfaceContainerHighest,
                child: Text(connections.removedWords, key: const Key('connections-removed')),
              ),
            if (connections.left case final left?)
              _Box(
                color: scheme.errorContainer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${connections.leftWords} '
                      'At the machine, `porelo vault remove credential/${left.id}` deletes it too.',
                      key: const Key('connections-left'),
                    ),
                    const SizedBox(height: Space.small),
                    OutlinedButton(
                      key: const Key('remove-left'),
                      onPressed: connections.busy || head.stale ? null : onRemoveWhatIsLeft,
                      child: const Text('Delete the secret'),
                    ),
                  ],
                ),
              ),
            if (connections.declared case final declared?)
              _Storing(
                // A new declaration is a new storing, and opens its own file dialog.
                key: ObjectKey(declared),
                declared: declared,
                onStoreInATerminal: onStoreInATerminal,
                onSendAKey: onSendAKey,
                keysAt: keysAt,
                pick: pick,
              ),
          ],
          rows: const <FilteredRow>[],
          blocks: ({required descending}) => CredentialsBlocks(
            part: vaultPart,
            records: connections.all,
            adapters: adapters,
            filter: head.filter,
            descending: descending,
            onRemove: onRemove,
            whyNotRemove: head.stale
                ? 'The machine does not answer; these are the credentials it last listed.'
                : connections.busy
                ? 'Still reading or changing the credentials.'
                : null,
          ),
          afterRows: <Widget>[?destinations],
        ),
      );
    },
  );
}

/// What declaring wrote, and the storing of its value on the machine.
/// Sends a key to the machine, answering why nothing was stored, or null once it was.
typedef SendAKey = Future<String?> Function({String? file, String? pasted});

class _Storing extends StatefulWidget {
  const _Storing({
    super.key,
    required this.declared,
    required this.pick,
    this.onStoreInATerminal,
    this.onSendAKey,
    this.keysAt = '',
  });

  final CredentialDeclared declared;
  final PickAFile pick;
  final VoidCallback? onStoreInATerminal;
  final SendAKey? onSendAKey;
  final String keysAt;

  @override
  State<_Storing> createState() => _StoringState();
}

class _StoringState extends State<_Storing> {
  final _pasted = TextEditingController();

  /// Why the last key sent was not stored; it stays here, beside the way to try again.
  String? _refused;

  @override
  void dispose() {
    _pasted.dispose();
    super.dispose();
  }

  Future<void> _chooseAndSend() async {
    final chosen = await widget.pick(
      initialDirectory: widget.keysAt.isEmpty ? null : widget.keysAt,
      title: 'Send this key',
    );
    if (chosen != null && mounted) await _send(file: chosen);
  }

  Future<void> _send({String? file, String? pasted}) async {
    setState(() => _refused = null);
    final refused = await widget.onSendAKey?.call(file: file, pasted: pasted);
    if (mounted) setState(() => _refused = refused);
  }

  void _sendPasted() {
    final value = _pasted.text;
    // Out of the field at once: nothing here keeps a value once it has been sent.
    _pasted.clear();
    unawaited(_send(pasted: value));
  }

  @override
  Widget build(BuildContext context) {
    final declared = widget.declared;
    final scheme = Theme.of(context).colorScheme;
    final record = declared.record;
    final what = '${declared.replaced ? 'Updated' : 'Added'}: ${record.id}.';
    if (declared.storeCommand.isEmpty) {
      if (!declared.recorded && declared.outcome.isNotEmpty && declared.outcome != 'READY') {
        return _Box(
          color: scheme.surfaceContainerLow,
          child: Text(
            'The machine kept nothing of ${record.id}: '
            '${declared.detail.isEmpty ? declared.outcome : declared.detail}',
            key: const Key('connection-declared'),
          ),
        );
      }
      if (!record.present) {
        return _Box(
          color: scheme.surfaceContainerLow,
          child: Text(
            '$what Nothing is there yet: it is read ${record.sourceWords} on the '
            'machine, and a file of this computer is not on that machine. To send a key from '
            'here, remove it and add it again with “A key on this computer”.',
            key: const Key('connection-declared'),
          ),
        );
      }
      return _Box(
        color: scheme.surfaceContainerHighest,
        child: Text(
          '$what Its secret is already where you said, so there is nothing to store.',
          key: const Key('connection-declared'),
        ),
      );
    }
    final send = widget.onSendAKey;
    return _Box(
      color: scheme.surfaceContainerHighest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${record.id} is not stored yet: it is stored together with its secret, with this command:',
            key: const Key('connection-declared'),
          ),
          const SizedBox(height: Space.tight),
          SelectableText(
            declared.storeCommand.join(' '),
            key: const Key('store-command'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
          const SizedBox(height: Space.small),
          if (declared.storeStdin.isEmpty)
            OutlinedButton.icon(
              key: const Key('store-in-terminal'),
              onPressed: widget.onStoreInATerminal,
              icon: const Icon(Icons.terminal, size: Sizes.rowIcon),
              label: const Text('Type it into a terminal'),
            )
          else ...<Widget>[
            Text('Porelo takes ${declared.storeStdin} from you here:'),
            const SizedBox(height: Space.small),
            OutlinedButton.icon(
              key: const Key('store-choose-file'),
              onPressed: send == null ? null : () => unawaited(_chooseAndSend()),
              icon: const Icon(Icons.folder_open, size: Sizes.rowIcon),
              label: const Text('Choose a key file on this computer, and send it'),
            ),
            const SizedBox(height: Space.small),
            // A private key: blanked, and left out of what a walk writes down.
            WalkSecret(
              child: HidesFields(
                child: TextField(
                  key: const Key('store-paste'),
                  controller: _pasted,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: 'Or paste the private key'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: Space.tight),
            OutlinedButton(
              key: const Key('store-send-pasted'),
              onPressed: send == null ? null : _sendPasted,
              child: const Text('Send what was pasted'),
            ),
            if (_refused != null) ...<Widget>[
              const SizedBox(height: Space.small),
              Text(
                _refused!,
                key: const Key('store-refused'),
                style: TextStyle(color: scheme.error),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: Space.normal),
    padding: const EdgeInsets.all(Space.normal),
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Sizes.divider),
      borderRadius: BorderRadius.circular(Radii.small),
    ),
    child: child,
  );
}
