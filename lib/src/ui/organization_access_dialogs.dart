import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/host_token_sources.dart' show DeclarationsUnread;
import '../app/connections.dart' show onTheMachine;
import '../app/core_credentials.dart';
import '../app/desk.dart';
import '../app/device_key.dart';
import '../app/fleet_backend.dart';
import '../app/lost_contact.dart';
import '../app/pty.dart' show TerminalStillRunning;
import '../app/run_here.dart';
import '../app/run_porelo.dart';
import '../app/machines.dart';
import '../app/session.dart';
import '../app/shown_address.dart' show addressNotShown, addressShown;
import '../app/vault.dart';
import '../app/organization_source.dart' show ForgeTokenRun;
import '../app/token_hand_on.dart';

import '../app/vault_unlock.dart';
import 'forges_page.dart' show askSignInOrPaste;
import 'tokens.dart';
import 'unlock_terminal.dart';
import 'vault_actions.dart';

export '../app/token_hand_on.dart' show blockForgeHost;

/// The independent comparison required before trusting any fetched host key.
const hostKeyComparisonWords = "Compare this with what your provider or the forge's own page publishes";

/// Decides when a read that met an unknown host key may ask the person: never from a timer, and once per host at a time.
class ForgeTrustAsking {
  /// Asks through [show].
  ForgeTrustAsking(this.show);

  /// Puts the question to the person.
  final Future<bool> Function(String host) show;

  final _open = <String, Future<bool>>{};
  final _tokens = <String, Future<ForgeTokenRun?>>{};
  Future<void> _tokenTerminals = Future<void>.value();
  int _quiet = 0;

  /// Runs [reads], which nobody asked for: an unknown key found in them is said and not asked about.
  Future<void> quietly(Future<void> Function() reads) async {
    _quiet++;
    try {
      await reads();
    } finally {
      _quiet--;
    }
  }

  /// Whether the host's key is now trusted; reads running side by side share one dialog.
  Future<bool> ask(String host) {
    if (_quiet > 0) return Future<bool>.value(false);
    return _open[host] ??= show(host).whenComplete(() {
      _open.remove(host);
    });
  }

  /// How the command [arguments] name ended with the forge's token, given through [show]; asked under the same rule as
  /// a host's key. Each command answers for itself alone, and one terminal stands at a time.
  Future<ForgeTokenRun?> token(List<String> arguments, Future<ForgeTokenRun?> Function() show) {
    if (_quiet > 0) return Future<ForgeTokenRun?>.value();
    return _tokens[arguments.join('\n')] ??= _inTurn(show).whenComplete(() {
      _tokens.remove(arguments.join('\n'));
    });
  }

  Future<ForgeTokenRun?> _inTurn(Future<ForgeTokenRun?> Function() show) {
    final asked = _tokenTerminals.then((_) => show());
    _tokenTerminals = asked.then<void>((_) {}, onError: (Object _) {});
    return asked;
  }
}

/// Shows Core's offered keys and records only the one the person explicitly confirms.
Future<bool> trustOrganizationForge(BuildContext context, String host, {CoreCredentials? core}) async {
  final credentials = core ?? CoreCredentials();
  return await showDialog<bool>(
        context: context,
        builder: (_) => _ForgeHostDialog(host: host, core: credentials),
      ) ??
      false;
}

class _ForgeHostDialog extends StatefulWidget {
  const _ForgeHostDialog({required this.host, required this.core});

  final String host;
  final CoreCredentials core;

  @override
  State<_ForgeHostDialog> createState() => _ForgeHostDialogState();
}

class _ForgeHostDialogState extends State<_ForgeHostDialog> {
  List<OfferedHostKey> _keys = [];
  OfferedHostKey? _chosen;
  String? _problem;
  bool _busy = true;
  bool _known = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final offer = await widget.core.offered(widget.host);
      if (!mounted) return;
      setState(() {
        _keys = offer.keys;
        _known = offer.known;
        _chosen = _keys.length == 1 ? _keys.single : null;
      });
    } on WorkspaceRefused catch (refused) {
      if (mounted) setState(() => _problem = refused.words);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _trust() async {
    final key = _chosen;
    if (_busy || key == null) return;
    setState(() => _busy = true);
    try {
      await widget.core.trust(widget.host, key);
      if (mounted) Navigator.pop(context, true);
    } on WorkspaceRefused catch (refused) {
      if (mounted) {
        setState(() {
          _problem = refused.words;
          _chosen = null;
          _keys = [];
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text('Trust ${widget.host}?'),
      content: SizedBox(
        width: Sizes.dialog,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_known)
                const Text('This computer already remembers a key for this host. Compare before replacing it.'),
              for (final key in _keys)
                ListTile(
                  title: SelectableText('${key.type}  ${key.fingerprint}'),
                  leading: Icon(_chosen == key ? Icons.check_circle_outline : Icons.circle_outlined),
                  onTap: _busy ? null : () => setState(() => _chosen = key),
                ),
              const Text(hostKeyComparisonWords),
              if (_problem != null) Text(_problem!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _busy || _chosen == null ? null : _trust, child: const Text('Trust it')),
      ],
    ),
  );
}

/// Opens the local vault first, then has only a missing forge token stored there, by the forge's sign-in or typed at
/// Porelo's prompt, for [forgeAdapter] where the person chose which adapter serves the forge.
Future<void> prepareOrganizationForge(
  BuildContext context,
  String repository, {
  String? forgeAdapter,
  OpenTerminal? open,
  FleetBackend? localBackend,
  DeviceKeyStore? deviceKeys,
}) async {
  await TokenHandOns(
    localBackend: localBackend,
    deviceKeys: deviceKeys,
    signIn: (machine, command, {required askFirst}) =>
        _signInHere(context, machine, command, askFirst: askFirst, open: open),
  ).prepareOrganizationForge(
    repository,
    forgeAdapter: forgeAdapter,
    stillHere: () => context.mounted,
    openVault: (vault, backend, machine) => showDialog<bool>(
      context: context,
      builder: (_) => _OrganizationVaultDialog(vault: vault, backend: backend, machine: machine, open: open),
    ),
    typeToken: (machine, instance, command) => _typeTokenHere(context, machine, instance, command, open: open),
  );
}

/// Runs the command [arguments] name in a terminal where `porelo-client` takes the forge's token: from the person's
/// KeePassXC file [secrets], where one is declared, or typed. Its words say whether it only reads or [changes] the
/// organization. Answers how it ended, and only once it has: one that outlives its terminal is ended, as it might still
/// write what the person left.
Future<ForgeTokenRun?> askForgeTokenHere(
  BuildContext context,
  List<String> arguments, {
  bool changes = false,
  String? secrets,
  OpenTerminal? open,
}) async {
  if (!context.mounted) return null;
  final use = changes ? 'this one change' : 'this one read';
  String? answer;
  try {
    final end = await runInATerminal(
      context,
      title: 'The forge asks for a token',
      explanation: secrets == null
          ? 'The organization is private, and its forge says who belongs to it only with a token. Type yours into the '
                'terminal. It is used for $use, and nothing keeps it.'
          : 'The organization is private, and its forge says who belongs to it only with a token. $asksForKeePassXc asks '
                'for the password of $secrets in the terminal. The token is used for $use, and nothing keeps it.',
      stillWorking: secrets == null ? 'Waiting for your token.' : 'Waiting for the password.',
      machine: Machine.local(),
      command: poreloClientCommandHere([poreloClient, ...arguments, ...forgeTokenOption(secrets), '--json']),
      open: open,
      echo: false,
      waitsOnItsProgram: true,
      answersForTheWindow: true,
      jsonAnswer: (said) => answer = said,
    );
    return end.started ? (code: end.code, answer: answer) : null;
  } on TerminalStillRunning catch (still) {
    await still.end?.call();
    return (code: await still.ended, answer: answer);
  }
}

/// Puts a block's forge token into this computer's vault, as the person's credential of the forge's instance.
Future<void> prepareForgeForBlock(
  BuildContext context,
  String origin, {
  OpenTerminal? open,
  FleetBackend? localBackend,
  DeviceKeyStore? deviceKeys,
}) async {
  await TokenHandOns(
    localBackend: localBackend,
    deviceKeys: deviceKeys,
    signIn: (machine, command, {required askFirst}) =>
        _signInHere(context, machine, command, askFirst: askFirst, open: open),
  ).prepareForgeForBlock(
    origin,
    stillHere: () => context.mounted,
    openVault: (vault, backend, machine) => showDialog<bool>(
      context: context,
      builder: (_) => _OrganizationVaultDialog(vault: vault, backend: backend, machine: machine, open: open),
    ),
    typeToken: (machine, instance, command) => _typeTokenHere(context, machine, instance, command, open: open),
  );
}

/// Runs a forge's sign-in on this computer's Porelo in a terminal, answering whether it ended well: the forge's
/// address and code show there, and what it grants goes to the vault, never through this window. With [askFirst] the
/// person may choose to paste a token instead, answered as null.
Future<bool?> _signInHere(
  BuildContext context,
  Machine machine,
  List<String> command, {
  required bool askFirst,
  OpenTerminal? open,
}) async {
  if (!context.mounted) return false;
  if (askFirst) {
    final choice = await askSignInOrPaste(context, 'the forge');
    if (choice != true || !context.mounted) return choice == null ? false : null;
  }
  // Through the account's login shell, as every command this window runs here, so it meets the account's own porelo.
  final run = onTheMachine(machine, command, terminal: true);
  if (run == null) return false;
  final end = await runInATerminal(
    context,
    title: 'Sign in to the forge',
    explanation:
        'Follow the address the terminal shows and confirm there, in your browser. Porelo stores what the forge '
        'grants in this computer’s vault; no token is typed, and none passes through this program.',
    machine: machine,
    command: run,
    open: open,
    forwardsALoginReply: true,
  );
  return end.code == 0;
}

/// Lets the person type a token of [instance] at the prompt of [command] on this computer's Porelo, answering whether
/// it ended well: the token goes from the terminal to the vault, and what Porelo says of its account shows there.
Future<bool> _typeTokenHere(
  BuildContext context,
  Machine machine,
  CredentialInstance instance,
  List<String> command, {
  OpenTerminal? open,
}) async {
  if (!context.mounted) return false;
  final run = onTheMachine(machine, command, terminal: true);
  if (run == null) return false;
  final end = await runInATerminal(
    context,
    title: 'Store a token for the forge',
    explanation:
        'Enter your own token for ${addressShown(instance.where) ?? addressNotShown} at Porelo’s prompt in this terminal. It goes '
        'straight to this computer’s vault, and never through this program.',
    machine: machine,
    command: run,
    open: open,
  );
  return end.code == 0;
}

/// Reads the credentials this computer's Porelo-Vault holds, asked by `Credentials` alone; throws [DeclarationsUnread]
/// with why where it cannot be asked, so that a daemon not answering is never read as a vault without a token.
Future<List<CredentialRecord>> readThisComputersDeclarations({FleetBackend? localBackend}) =>
    _askThisComputer((backend) async => (await backend.credentials()).records, localBackend: localBackend);

/// Asks this computer's Porelo which credential would serve [need], as `CredentialCheck` answers; throws
/// [DeclarationsUnread] with why where it cannot be asked.
Future<CredentialChecked> checkThisComputersNeed(CredentialNeed need, {FleetBackend? localBackend}) =>
    _askThisComputer((backend) => backend.credentialCheck(need), localBackend: localBackend);

Future<T> _askThisComputer<T>(Future<T> Function(FleetBackend backend) ask, {FleetBackend? localBackend}) async {
  final machine = desk.isWindows
      ? Machine.local()
      : Machine(name: 'this machine', socketPath: Backend.local().socketPath);
  final backend = localBackend ?? PoreloBackend(Machines.backendFor(machine), machine: machine.name);
  try {
    await backend.open();
    return await ask(backend);
  } on UnreadableAnswer catch (unread) {
    throw DeclarationsUnread(lostContact(unread, "This computer's Porelo"));
  } on Disconnected catch (lost) {
    throw DeclarationsUnread("This computer's Porelo (porelod) did not answer: ${lost.message}");
  } on DaemonRefusal catch (refused) {
    throw DeclarationsUnread("This computer's Porelo refused to say what its vault declares: ${refused.name}.");
  } on FeatureNotSupported catch (older) {
    throw DeclarationsUnread("This computer's Porelo cannot say what its vault declares: $older");
  } on Exception catch (error) {
    throw DeclarationsUnread("This computer's Porelo did not answer: $error");
  }
}

/// This computer's own Porelo, not yet opened: its own socket, never one `PORELO_SOCKET` forwards from a host.
PoreloBackend thisComputersPorelo() {
  final machine = desk.isWindows
      ? Machine.local()
      : Machine(name: 'this machine', socketPath: Backend.local().socketPath);
  return PoreloBackend(Machines.backendFor(machine), machine: machine.name);
}

/// Whether this computer's Porelo-Vault is shut, as its Porelo answers; null where it did not answer.
Future<bool?> isThisComputersVaultShut({FleetBackend? localBackend}) async {
  final backend = localBackend ?? thisComputersPorelo();
  try {
    await backend.open();
    final vault = await backend.credentials();
    // A vault not made yet is not shut: opening it cannot help.
    return vault.exists && !vault.readable;
  } catch (_) {
    // Whatever answered, or did not, says nothing of the vault: a daemon that is not Porelo throws an Error.
    return null;
  }
}

/// Whether this computer's Porelo-Vault stands open, as its Porelo answers: false where it is shut, not made yet, or
/// Porelo did not answer, so no caller takes an unanswered question for an open vault.
Future<bool> isThisComputersVaultOpen({FleetBackend? localBackend}) async {
  final backend = localBackend ?? thisComputersPorelo();
  try {
    await backend.open();
    final vault = await backend.credentials();
    return vault.exists && vault.readable;
  } catch (_) {
    // Whatever answered, or did not, says nothing of the vault: a daemon that is not Porelo throws an Error.
    return false;
  }
}

class _OrganizationVaultDialog extends StatefulWidget {
  const _OrganizationVaultDialog({required this.vault, required this.backend, required this.machine, this.open});

  final Vault vault;
  final FleetBackend backend;
  final Machine machine;
  final OpenTerminal? open;

  @override
  State<_OrganizationVaultDialog> createState() => _OrganizationVaultDialogState();
}

class _OrganizationVaultDialogState extends State<_OrganizationVaultDialog> {
  bool _busy = false;

  Future<void> _act({bool device = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (device) {
        await showDialog<void>(
          context: context,
          builder: (_) => OpenDialog(
            onOpen: (minutes) => widget.vault.devices.unlock(widget.backend, minutes: minutes),
            answer: () => widget.vault.devices.problem ?? widget.vault.devices.said ?? '',
          ),
        );
      } else if (widget.vault.missing) {
        await runInATerminal(
          context,
          title: 'Make the vault on ${widget.machine.name}',
          explanation: 'Choose a passphrase and type it twice. It goes straight to the machine.',
          machine: widget.machine,
          command: makeCommandFor(widget.machine)!,
          open: widget.open,
        );
      } else {
        await unlockInATerminal(
          context,
          machine: widget.machine,
          command: unlockCommandFor(widget.machine)!,
          open: widget.open,
        );
      }
      await widget.vault.lookAt(widget.backend, widget.machine.name);
      if (mounted && widget.vault.problem == null && widget.vault.readable && !widget.vault.missing) {
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('The vault'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.vault.lockSays),
          if (widget.vault.problem != null) Text(widget.vault.problem!),
          VaultButtons(
            vault: widget.vault,
            onLock: _busy ? null : () => _act(device: true),
            onOpenWithThePassphrase: _busy ? null : () => _act(),
            onMakeIt: _busy ? null : () => _act(),
          ),
          if (!_busy && widget.vault.devices.enrolledHere)
            OutlinedButton(onPressed: _act, child: const Text('Open it here, with its passphrase, in a terminal')),
        ],
      ),
      actions: [TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel'))],
    ),
  );
}
