import 'dart:async';

import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show forgeAddress;

import 'core_credentials.dart';
import 'credential_instances.dart' show SignInReadiness, forgeSignInCommand, signInReadiness;
import 'desk.dart';
import 'device_key.dart';
import 'fleet_backend.dart';
import 'forge_connection.dart';
import 'host_token_sources.dart';
import 'machines.dart';
import 'keystore.dart';
import 'organization_source.dart';
import 'run_here.dart';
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

/// Hands tokens on using the existing vault and host steps, with questions supplied by the caller.
class TokenHandOns {
  /// Uses this computer's vault; injected dependencies remain owned by the caller.
  TokenHandOns({this.localBackend, this.deviceKeys, this.core, this.signIn, this.said});

  /// Says to the person what they should know of a hand-on that went through, such as an account the forge did
  /// not confirm.
  final void Function(String words)? said;

  /// Runs a forge's sign-in on this computer's machine in a terminal, answering whether it ended well, or null where
  /// the person chose to paste a token instead, which `askFirst` lets them; null as a whole where no terminal can be
  /// shown, and the kept or a typed token is the only way.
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

  /// How the kept forge token reaches Core's vault.
  final CoreCredentials? core;

  /// Prepares the person's token for the organization's repository: a credential of its instance serving git, at
  /// [forgeAdapter] where the person chose which adapter serves the forge.
  Future<void> prepareOrganizationForge(
    String repository,
    ForgeConnection forges, {
    String? forgeAdapter,
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required Future<bool> Function(String address) askForToken,
  }) async {
    final String address;
    final String destination;
    final String origin;
    try {
      final scp = RegExp(r'^git@([^:]+):[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$').firstMatch(repository);
      final uri = scp == null ? Uri.tryParse(repository) : null;
      if (scp == null &&
          (uri == null ||
              !const ['https', 'ssh'].contains(uri.scheme) ||
              (uri.hasPort && (uri.port < 1 || uri.port > 65535)) ||
              !RegExp(r'^/[A-Za-z0-9][A-Za-z0-9._-]{0,99}/[A-Za-z0-9][A-Za-z0-9._-]{0,99}/?$').hasMatch(uri.path) ||
              uri.hasQuery ||
              uri.hasFragment ||
              (uri.scheme == 'https' ? uri.userInfo.isNotEmpty : uri.userInfo != 'git'))) {
        throw const FormatException();
      }
      address = forgeAddress(scp?.group(1) ?? uri!.host);
      // The machine maps the repository's own address to its instance, its port and scheme included.
      destination = scp == null ? repository : 'ssh://git@$address/${repository.split(':').last}';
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
      forges,
      address: address,
      destination: destination,
      chosen: forgeAdapter == null ? null : CredentialInstance(adapter: forgeAdapter, address: origin),
      stillHere: stillHere,
      openVault: openVault,
      askForToken: askForToken,
    );
  }

  /// Hands on the person's token for a block's forge origin, by the same need.
  Future<void> prepareForgeForBlock(
    String origin,
    ForgeConnection forges, {
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required Future<bool> Function(String address) askForToken,
  }) async {
    final host = blockForgeHost(origin);
    await _handForgeTokenOn(
      forges,
      address: host,
      destination: 'https://$host/',
      stillHere: stillHere,
      openVault: openVault,
      askForToken: askForToken,
    );
  }

  Future<void> _handForgeTokenOn(
    ForgeConnection forges, {
    required String address,
    required String destination,
    CredentialInstance? chosen,
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required Future<bool> Function(String address) askForToken,
  }) async {
    // Organization commands run here, regardless of which machine happens to be selected in the window.
    // On Windows this computer is the WSL distribution, which Porelo's command line also runs in.
    final machine = desk.isWindows
        ? Machine.local()
        : Machine(name: 'this machine', socketPath: Backend.local().socketPath);
    final backend = localBackend ?? PoreloBackend(Machines.backendFor(machine), machine: machine.name);
    final vault = Vault(keys: deviceKeys ?? PlatformDeviceKeyStore());
    try {
      _checkHere(stillHere);
      await backend.open();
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
      // Signed in again under the person's own record, so the new grant replaces it rather than standing beside it.
      final own = held != null && held.holder.kind == 'PERSON' ? held.id : null;
      // A token kept only to read a forge's page, whose git goes by SSH key, is handed on only when the person gives it.
      final kept = await forges.hasGitToken(address);
      final readiness = kept || signIn == null ? SignInReadiness.notServed : await _signInAt(backend, instance);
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
        if (!kept && (!stillHere() || !await askForToken(address))) {
          throw const OrganizationRefused('No forge token was handed over.');
        }
        _checkHere(stillHere);
        // Once handed on, the token is in the vault: what the vault says of it is answered, whoever still looks.
        final confirmed = await forges.handTokenToVault(address, instance, core: core, id: own);
        if (!confirmed) {
          said?.call(
            'Porelo stored the token for ${instance.where}, but the forge did not confirm whose account it acts as. '
            'It is used as it is; look under Credentials if a push is refused.',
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
    } on WorkspaceRefused catch (refused) {
      throw OrganizationRefused(refused.words, answered: false);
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
