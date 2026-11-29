import 'package:porelo_host/porelo_host.dart' show forgeAddress;

import 'forge_connection.dart';

/// What saving a forge came to: `done` the words to say once it was kept, `problem` the words to show on the form;
/// neither where nothing followed, as when the person put the token's terminal away.
typedef ForgeSaved = ({String? done, String? problem});

/// Saves a forge set up in the window: the address checked, and then by the person's choice renamed, set up for the
/// person's SSH identity, or given a token in a terminal and added or edited with it.
class ForgeSaving {
  /// Constructor taking the forges kept in the window.
  ForgeSaving(this.forges);

  /// The forges kept in the window.
  final ForgeConnection forges;

  /// Saves [editing], or a new forge where it is null, under [name] at [address] as typed. [useToken] chooses a token,
  /// asked by [askForToken] for the checked address, over the SSH identity. Nothing more once [stillHere] says the
  /// form went.
  Future<ForgeSaved> save({
    required ForgeEntry? editing,
    required String name,
    required String address,
    required bool useToken,
    required Future<bool> Function(String address) askForToken,
    required bool Function() stillHere,
  }) async {
    const nothing = (done: null, problem: null);
    final String checked;
    try {
      checked = forgeAddress(editing?.address ?? address);
    } on FormatException catch (error) {
      return (done: null, problem: error.message);
    }
    if (!useToken) {
      if (editing != null) {
        await forges.rename(editing, name);
        return forges.problem == null ? (done: '${name.trim()} is kept.', problem: null) : nothing;
      }
      try {
        final entry = await forges.addIdentity(name: name, address: checked);
        if (entry == null) return nothing;
        return (
          done: forges.connected
              ? '${entry.name} is reached using your SSH identity.'
              : '${entry.name} is configured for SSH identity; access has not been confirmed.',
          problem: null,
        );
      } on FormatException catch (error) {
        return (done: null, problem: error.message);
      }
    }
    final kept = await askForToken(checked);
    if (!stillHere() || !kept) return nothing;
    try {
      if (!await forges.hasToken(checked)) {
        return (done: null, problem: 'No token is kept for $checked. Enter it in the terminal.');
      }
      if (editing == null) {
        final made = await forges.add(name: name, address: checked);
        if (made == null) return nothing;
        return (
          done:
              '${made.name} is set up: logged in as ${forges.account?.login ?? '?'}, it reaches '
              '${forges.repositories?.length ?? 0} repositories.',
          problem: null,
        );
      }
      await forges.edit(editing, name: name);
      return forges.problem == null
          ? (done: '${name.trim()} has its token from the terminal.', problem: null)
          : nothing;
    } on Exception {
      return (done: null, problem: 'The system secret store could not be read.');
    }
  }
}
