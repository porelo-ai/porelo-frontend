import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:material_ui/material_ui.dart';

import '../app/hidden_values.dart';
import '../app/host_keys.dart';
import 'dialog_scroll.dart';
import 'tokens.dart';

/// The fingerprint of [key], an OpenSSH public key as `type base64`, as `ssh-keygen -l` prints it.
String fingerprintOf(String key) =>
    'SHA256:${base64.encode(sha256.convert(base64.decode(key.split(' ').last)).bytes).replaceAll('=', '')}';

/// Shows the key [now] that [name], a Lima VM, answers with beside the one [known] for it, and asks whether to take it.
Future<bool> confirmAnotherKey(
  BuildContext context, {
  required String name,
  required String known,
  required String now,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) {
        Widget shown(Key id, String key) => SelectableText(
          fingerprintOf(key),
          key: id,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        );
        return AlertDialog(
          scrollable: true,
          title: Text('The key of $name is not the one known for it'),
          content: SizedBox(
            width: Sizes.dialogMedium,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'That is usual when you made the VM anew. If you did not, another program on this Mac may be '
                  'answering in its place: do not take the key then.',
                  key: const Key('host-key-changed'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: Space.normal),
                const Text('Known until now:'),
                shown(const Key('host-key-known'), known),
                const SizedBox(height: Space.small),
                const Text('Answers now:'),
                shown(const Key('host-key-fingerprints'), now),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('host-key-refuse'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Do not trust it'),
            ),
            FilledButton(
              key: const Key('host-key-accept'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Replace the old key'),
            ),
          ],
        );
      },
    ) ??
    false;

/// Shows a host's keys the first time it is reached and asks whether to trust them.
///
/// **Trusting is the choice that has to be made, never the one that happens**: the refusal is the
/// plain button and the trust is a separate, deliberate one, because a key accepted without looking
/// is the whole of what somebody in the middle needs.
Future<bool> confirmHostKey(BuildContext context, HostKeyCheck check) async {
  hiddenValues.keep([check.host]);
  if (check.pinnedByHost) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('The server key cannot be trusted here'),
        content: Text(check.problem!),
        actions: <Widget>[TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
      ),
    );
    return false;
  }
  final one = check.fingerprints.length == 1;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(check.changed ? 'The key of ${check.host} is not the one known for it' : 'Trust ${check.host}?'),
          content: SizedBox(
            width: Sizes.dialogMedium,
            child: DialogScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (check.changed)
                    Text(
                      'A different key is known for this address. That is usual when the '
                      'address was given to a new machine — one you just created, say. Otherwise it '
                      'can be somebody in the middle. Compare the key below with what the machine itself '
                      'says on its console before replacing the old one: '
                      '`ssh-keygen -lf ${check.keyFile}`.',
                      key: const Key('host-key-changed'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    )
                  else
                    Text(
                      'This machine has not been reached from here before. Compare its ${one ? 'key' : 'keys'} with what '
                      'the machine itself says, on its console: '
                      '`ssh-keygen -lf ${check.keyFile}`.',
                    ),
                  const SizedBox(height: Space.normal),
                  SelectableText(
                    check.fingerprints.join('\n'),
                    key: const Key('host-key-fingerprints'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('host-key-refuse'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Do not trust it'),
            ),
            FilledButton(
              key: const Key('host-key-accept'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                check.changed
                    ? 'Replace the old key'
                    : one
                    ? 'Trust this key'
                    : 'Trust these keys',
              ),
            ),
          ],
        ),
      ) ??
      false;
}
