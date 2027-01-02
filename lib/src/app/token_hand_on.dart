import 'dart:async';

import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show forgeAddress;

import 'credential_instances.dart' show SignInReadiness, forgeSignInCommand, signInReadiness, storeTokenCommand;
import 'device_key.dart';
import 'fleet_backend.dart';
import 'host_token_sources.dart';
import 'machines.dart';
import 'keystore.dart';
import 'organization_source.dart';
import 'tunnel.dart' show ConnectToSocket, SocketProbe, connectToSocket, probeSocket;
import 'vault.dart';

/// The host of a block's bare https origin, refused before any credential is touched.
String blockForgeHost(String origin) {
  // Read from the text itself: a parsed address drops a default port such as `:443` and an empty one.
  final host = RegExp(r'^https://([^/:@?#\\\s]+)/?$').firstMatch(origin)?.group(1);
  if (host == null) {
    throw const OrganizationRefused(
      'A forge was named that is not an https address alone, so no token was handed over.',
    );
  }
  try {
    return forgeAddress(host);
  } on FormatException {
    throw const OrganizationRefused(
      'A forge was named that is not an https address alone, so no token was handed over.',
    );
  }
}

/// Runs the command that stores a token of an instance on this computer's machine in a terminal, where the person
/// types the token at Porelo's own prompt, answering whether the command ended well.
typedef TypeToken = Future<bool> Function(Machine machine, CredentialInstance instance, List<String> command);

/// Hands tokens on using the existing vault and host steps, with questions supplied by the caller.
class TokenHandOns {
  /// Uses this computer's vault; injected dependencies remain owned by the caller.
  TokenHandOns({this.localBackend, this.deviceKeys, this.signIn, this.connect = connectToSocket});

  /// Connects to the service's own socket where it did not answer, to tell a stopped one from any other failure.
  final ConnectToSocket connect;

  /// Runs a forge's sign-in on this computer's machine in a terminal, answering whether it ended well, or null where
  /// the person chose to paste a token instead, which `askFirst` lets them; null as a whole where none can be run, and
  /// a typed token is the only way.
  final Future<bool?> Function(Machine machine, List<String> command, {required bool askFirst})? signIn;

  /// How this computer's adapters serve the forge's sign-in at [instance]; none from a Porelo that cannot say.
  static Future<SignInReadiness> _signInAt(FleetBackend backend, CredentialInstance instance) async {
    try {
      return signInReadiness(await backend.adapters(), instance);
    } on FeatureNotSupported {
      return SignInReadiness.notServed;
    }
  }

  /// This computer's backend, where supplied.
  final FleetBackend? localBackend;

  /// Where this device keeps its vault keys.
  final DeviceKeyStore? deviceKeys;

  /// Prepares the person's token for the organization's repository: a credential of its instance serving git, at
  /// [forgeAdapter] where the person chose which adapter serves the forge.
  Future<void> prepareOrganizationForge(
    String repository, {
    String? forgeAdapter,
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required TypeToken typeToken,
  }) async {
    final String address;
    final String destination;
    final String origin;
    try {
      // Porelo names an organization's address without its user, so an ssh address may come without git's.
      final scp = RegExp(r'^(?:git@)?([^:/@]+):(?!\.{1,2}/)[A-Za-z0-9._-]+/(?!\.{1,2}$)[A-Za-z0-9._-]+$')
          .firstMatch(repository);
      final uri = scp == null ? Uri.tryParse(repository) : null;
      if (scp == null &&
          (uri == null ||
              !const ['https', 'ssh'].contains(uri.scheme) ||
              (uri.hasPort && (uri.port < 1 || uri.port > 65535)) ||
              !RegExp(r'^/[A-Za-z0-9][A-Za-z0-9._-]{0,99}/[A-Za-z0-9][A-Za-z0-9._-]{0,99}/?$').hasMatch(uri.path) ||
              uri.hasQuery ||
              uri.hasFragment ||
              (uri.userInfo.isNotEmpty && (uri.scheme == 'https' || uri.userInfo != 'git')))) {
        throw const FormatException();
      }
      address = forgeAddress(scp?.group(1) ?? uri!.host);
      // The machine maps the repository's own address to its instance, its port and scheme included. At an ssh address
      // it takes a key alone, so a token is asked for at the forge's web address.
      destination = scp != null
          ? 'https://$address/${repository.split(':').last}'
          : uri!.scheme == 'ssh'
          ? 'https://$address${uri.path}'
          : repository;
      // As the machine maps it: an https address keeps its port, and an ssh one says nothing of the web's.
      origin = uri != null && uri.scheme == 'https' && uri.hasPort
          ? 'https://$address:${uri.port}/'
          : 'https://$address/';
    } on FormatException {
      throw const OrganizationRefused(
        'Porelo cannot tell which forge this address is on, so no token was handed over. '
        'Write it as https://forge.example.org/owner/repository or git@forge.example.org:owner/repository.',
      );
    }
    await _handForgeTokenOn(
      destination: destination,
      chosen: forgeAdapter == null ? null : CredentialInstance(adapter: forgeAdapter, address: origin),
      stillHere: stillHere,
      openVault: openVault,
      typeToken: typeToken,
    );
  }

  /// Hands on the person's token for a block's forge origin, by the same need.
  Future<void> prepareForgeForBlock(
    String origin, {
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required TypeToken typeToken,
  }) async {
    final host = blockForgeHost(origin);
    await _handForgeTokenOn(
      destination: 'https://$host/',
      stillHere: stillHere,
      openVault: openVault,
      typeToken: typeToken,
    );
  }

  Future<void> _handForgeTokenOn({
    required String destination,
    CredentialInstance? chosen,
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required TypeToken typeToken,
  }) async {
    // Organization commands run here, regardless of which machine happens to be selected in the window.
    // On Windows this computer is the WSL distribution and on macOS the Lima VM, in which Porelo's command line runs
    // too.
    final machine = thisComputersMachine();
    final backend = localBackend ?? PoreloBackend(Machines.backendFor(machine), machine: machine.name);
    final vault = Vault(keys: deviceKeys ?? PlatformDeviceKeyStore());
    try {
      _checkHere(stillHere);
      try {
        await backend.open();
      } on Disconnected catch (lost) {
        // A VM's socket here is this window's forward, whose absence says nothing of the service.
        if (machine.isLima ||
            lost.reason != DisconnectionReason.socketUnavailable ||
            await probeSocket(machine.socketPath, connect) != SocketProbe.nobody) {
          rethrow;
        }
        throw const OrganizationRefused(
          "This computer's Porelo service is not running, so no forge token was handed over. "
          'Run “porelo setup” in a terminal, which starts it, then try again.',
          answered: false,
        );
      }
      _checkHere(stillHere);
      await vault.lookAt(backend, machine.name);
      if (!stillHere()) throw const OrganizationRefused('The forge token handoff was canceled.');
      if (vault.problem != null || vault.state == null) {
        throw const OrganizationRefused('Porelo cannot say what the local vault holds. Nothing was handed over.');
      }
      if (!vault.readable || vault.missing) {
        final opened = await openVault(vault, backend, machine);
        if (opened != true || !stillHere()) {
          throw const OrganizationRefused('The vault must be open before the forge token can be handed over.');
        }
      }
      // A token: an ssh key also serves git, but a forge's API and a host's setup take only a token.
      final need = chosen == null
          ? CredentialNeed(address: destination, service: 'git', kind: 'token')
          : CredentialNeed(instance: chosen, service: 'git', kind: 'token');
      final checked = await backend.credentialCheck(need);
      _checkHere(stillHere);
      final instance = _instanceOrRefuse(checked, destination, chosen: chosen);
      if (checked.outcome == 'READY') return;
      final held = checked.record;
      if (checked.outcome == 'CREDENTIAL_UNAVAILABLE') {
        // The credential is there; only its renewal failed now, so neither a sign-in nor a token would help.
        throw OrganizationRefused(
          'Porelo could not renew ${held == null ? 'the credential' : 'the credential ${held.id}'} for '
          '${instance.where} now${checked.detail.isEmpty ? '' : ': ${checked.detail}'}. '
          'Nothing was handed over; try again in a moment.',
        );
      }
      if (held != null && held.source != 'VAULT') throw OrganizationRefused(_noTokenThereWords(held));
      // Stored again under the person's own record, so the new token replaces it rather than standing beside it.
      final own = held != null && held.holder.kind == 'PERSON' ? held.id : null;
      final readiness = signIn == null ? SignInReadiness.notServed : await _signInAt(backend, instance);
      bool? signedIn;
      if (readiness == SignInReadiness.ready || readiness == SignInReadiness.unknown) {
        // Signed in on this computer's Porelo: the forge's grant goes to the vault, and no token to this window.
        if (!stillHere()) throw const OrganizationRefused('No forge token was handed over.');
        signedIn = await signIn!(
          machine,
          forgeSignInCommand(instance, id: own),
          askFirst: readiness == SignInReadiness.unknown,
        );
        if (signedIn == false) {
          throw const OrganizationRefused('The sign-in ended without a credential, so nothing was handed over.');
        }
      }
      if (signedIn == null) {
        // Typed at Porelo's own prompt: the token goes to the vault, and never to this window.
        if (!stillHere()) throw const OrganizationRefused('No forge token was handed over.');
        if (!await typeToken(
          machine,
          instance,
          storeTokenCommand(instance, id: own, records: vault.state?.records ?? const []),
        )) {
          throw const OrganizationRefused(
            'The terminal ended before Porelo stored a token, so nothing was handed over.',
          );
        }
      }
      final after = await backend.credentialCheck(need);
      if (after.outcome != 'READY') {
        throw OrganizationRefused(
          after.detail.isEmpty
              ? 'Porelo did not confirm the forge token in the local vault.'
              : 'Porelo did not confirm the forge token in the local vault: ${after.detail}',
          answered: false,
        );
      }
    } on OrganizationRefused {
      rethrow;
    } on Exception {
      throw const OrganizationRefused('The forge token handoff could not be confirmed.', answered: false);
    } finally {
      vault.dispose();
    }
  }

  /// Owns [step] until its hand-over and host refresh end, even if its dialog closes meanwhile.
  Future<String?> giveHostToken(
    HostTokenStep step, {
    bool atOnce = false,
    required bool Function() stillHere,
    required Future<void> Function(HostTokenStep step) show,
  }) async {
    try {
      if (!stillHere()) return null;
      if (atOnce && await step.giveAtOnce(stillHere: stillHere)) return step.given ? null : step.problem;
      if (!stillHere()) return null;
      if (!atOnce) unawaited(step.ask(stillHere: stillHere));
      await show(step);
      await step.handOverEnded();
      if (step.given) return null;
      return step.problem ?? (atOnce ? 'No token was given. Give it when you are ready.' : null);
    } finally {
      await step.handOverEnded();
      step.dispose();
    }
  }
}

void _checkHere(bool Function() stillHere) {
  if (!stillHere()) throw const OrganizationRefused('The forge token handoff was canceled.');
}

/// The instance the person [chosen] or else the machine mapped [destination] to, or a refusal in its words where none,
/// two, or two equal credentials answer.
CredentialInstance _instanceOrRefuse(CredentialChecked checked, String destination, {CredentialInstance? chosen}) {
  final instance = chosen ?? checked.instance;
  switch (checked.outcome) {
    case 'COLLIDES':
      throw OrganizationRefused(
        'Two credentials on this machine answer for the forge of $destination equally: '
        '${checked.collidesWith.join(' and ')}. No token was handed over. Forget one of them under Credentials, '
        'beside the machine in My machines.',
      );
    case 'INSTANCE_UNKNOWN' || 'INSTANCE_AMBIGUOUS':
      throw OrganizationRefused(
        '${checked.detail.isEmpty ? 'Porelo cannot tell which forge $destination belongs to.' : checked.detail} '
        'No token was handed over.',
      );
  }
  if (instance == null) {
    throw OrganizationRefused(
      '${checked.detail.isEmpty ? 'Porelo named no forge for $destination.' : checked.detail} '
      'No token was handed over.',
    );
  }
  return instance;
}

/// Says which credential names a token that is not there, where it should come from, and what can be done.
String _noTokenThereWords(CredentialRecord held) {
  final (from, missing, fix) = switch (held.source) {
    'ENVIRONMENT' => (
      'the variable ${held.location}',
      'the porelod service, which looks for it, does not have that variable',
      'Set ${held.location} for the porelod service and for this window, which runs the command, and start both '
          'again',
    ),
    'FILE' => ('the file ${held.location}', 'nothing is there', 'Put the token in ${held.location}'),
    _ => (held.sourceWords, 'nothing is there', 'Put the token there'),
  };
  return 'The credential ${held.id} for ${held.instance.where} takes its token from $from, and $missing. '
      'No token was handed over.\n\n'
      "$fix, or forget ${held.id} under Credentials, beside the machine in My machines.";
}
