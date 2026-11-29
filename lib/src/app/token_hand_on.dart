import 'dart:async';

import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show forgeAddress;

import 'core_credentials.dart';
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

/// The host of a planner's bare https origin, refused before any credential is touched.
String planningForgeHost(String origin) {
  // Read from the text itself: a parsed address drops a default port such as `:443` and an empty one.
  final host = RegExp(r'^https://([^/:@?#\\\s]+)/?$').firstMatch(origin)?.group(1);
  if (host == null) {
    throw const OrganizationRefused(
      'The planner named a forge that is not an https address alone, so no token was handed over.',
    );
  }
  try {
    return forgeAddress(host);
  } on FormatException {
    throw const OrganizationRefused(
      'The planner named a forge that is not an https address alone, so no token was handed over.',
    );
  }
}

/// Hands tokens on using the existing vault and host steps, with questions supplied by the caller.
class TokenHandOns {
  /// Uses this computer's vault; injected dependencies remain owned by the caller.
  TokenHandOns({this.localBackend, this.deviceKeys, this.core});

  /// This computer's backend, where supplied.
  final FleetBackend? localBackend;

  /// Where this device keeps its vault keys.
  final DeviceKeyStore? deviceKeys;

  /// How the kept forge token reaches Core's vault.
  final CoreCredentials? core;

  /// Prepares the token for the organization's repository, allowing a confirmed declaration change.
  Future<void> prepareOrganizationForge(
    String repository,
    ForgeConnection forges, {
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required Future<bool?> Function(String words, String name) confirmDeclaration,
    required Future<bool> Function(String address) askForToken,
  }) async {
    final String address;
    final String destination;
    final int? namedPort;
    final bool bySsh;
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
      namedPort = uri != null && uri.hasPort ? uri.port : null;
      bySsh = uri?.scheme == 'ssh';
      final api = '$address${uri?.scheme == 'https' && namedPort != null ? ':$namedPort' : ''}';
      final path = scp == null ? uri!.path.substring(1).replaceAll(RegExp(r'/+$'), '') : repository.split(':').last;
      destination = 'https://$api/$path';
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
      namedPort: namedPort,
      bySsh: bySsh,
      mayDeclare: true,
      stillHere: stillHere,
      openVault: openVault,
      confirmDeclaration: confirmDeclaration,
      askForToken: askForToken,
    );
  }

  /// Follows this computer's existing declaration for a planner's forge origin without changing it.
  Future<void> prepareForgeForPlanning(
    String origin,
    ForgeConnection forges, {
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required Future<bool?> Function(String words, String name) confirmDeclaration,
    required Future<bool> Function(String address) askForToken,
  }) async {
    final host = planningForgeHost(origin);
    await _handForgeTokenOn(
      forges,
      address: host,
      destination: 'https://$host/',
      namedPort: null,
      bySsh: false,
      mayDeclare: false,
      stillHere: stillHere,
      openVault: openVault,
      confirmDeclaration: confirmDeclaration,
      askForToken: askForToken,
    );
  }

  Future<void> _handForgeTokenOn(
    ForgeConnection forges, {
    required String address,
    required String destination,
    required int? namedPort,
    required bool bySsh,
    required bool mayDeclare,
    required bool Function() stillHere,
    required Future<bool?> Function(Vault, FleetBackend, Machine) openVault,
    required Future<bool?> Function(String words, String name) confirmDeclaration,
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
      final name = 'git.token.$address';
      Connection? declared;
      for (final entry in vault.state!.connections) {
        final match = entry.match;
        if (match.isEmpty || (entry.purpose != 'git' && entry.purpose != 'any') || !destination.startsWith(match)) {
          continue;
        }
        final boundary =
            destination.length == match.length ||
            match.endsWith('/') ||
            match.endsWith(':') ||
            '/:?#'.contains(destination[match.length]);
        if (boundary && (declared == null || match.length > declared.match.length)) declared = entry;
      }
      if (declared != null && declared.kind == 'TOKEN') {
        final authority = Uri.tryParse(declared.match)?.authority.toLowerCase();
        if (namedPort != null && authority != '$address:$namedPort') {
          throw OrganizationRefused(_noEntryForThePortWords(address, namedPort, ssh: bySsh));
        }
        if (declared.present) return;
        if (declared.source != 'VAULT' || declared.id != name || namedPort != null) {
          final words = _noTokenThereWords(declared);
          // A token in the vault is lent by the host's name, so a forge on its own port cannot take that way; and the
          // planner's ask names only the forge, too little to turn a declaration of the person's to the vault.
          if (namedPort != null || !mayDeclare) throw OrganizationRefused(words);
          final instead = await confirmDeclaration(words, name);
          if (instead != true) throw OrganizationRefused(words);
          _checkHere(stillHere);
          await backend.credentialDeclare(
            kind: declared.kind,
            match: declared.match,
            id: name,
            user: declared.user.isEmpty ? null : declared.user,
            purpose: declared.purpose,
            source: 'VAULT',
          );
          if (!stillHere()) throw const OrganizationRefused('The forge token handoff was canceled.');
        }
      }
      if (namedPort != null) {
        throw OrganizationRefused(_noEntryForThePortWords(address, namedPort, ssh: bySsh));
      }
      if (vault.credentials.any((entry) => entry.name == name && entry.characters > 0)) return;
      if (!await forges.hasToken(address)) {
        if (!stillHere() || !await askForToken(address)) {
          throw const OrganizationRefused('No forge token was handed over.');
        }
      }
      if (!stillHere()) throw const OrganizationRefused('The forge token handoff was canceled.');
      // Once handed on, the token is in the vault: what the vault says of it is answered, whoever still looks.
      await forges.handTokenToVault(address, core: core);
      await vault.look(backend);
      if (vault.problem != null ||
          !vault.readable ||
          !vault.credentials.any((entry) => entry.name == name && entry.characters > 0)) {
        throw const OrganizationRefused('Porelo did not confirm the forge token in the local vault.', answered: false);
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

/// Says which entry names a token that is not there, where it should come from, and what can be done.
String _noTokenThereWords(Connection entry) {
  final (from, missing, fix) = switch (entry.source) {
    'ENVIRONMENT' => (
      'the variable ${entry.id}',
      'the porelod service, which looks for it, does not have that variable',
      'Set ${entry.id} for the porelod service and for this window, which runs the command, and start both again',
    ),
    'FILE' => ('the file ${entry.id}', 'nothing is there', 'Put the token in ${entry.id}'),
    'VAULT' => (
      'the vault entry ${entry.id}',
      'the vault does not hold it',
      'Store the token in the vault as ${entry.id}',
    ),
    _ => (entry.sourceWords, 'nothing is there', 'Put the token there'),
  };
  return '$_theFile says the token for ${entry.match} comes from $from, and $missing. No token was handed over.\n\n'
      '$fix, or change or forget that entry in the file or under Connections, on this machine\'s menu.';
}

/// Says which address on its own port has no token of its own, and where to give it one.
String _noEntryForThePortWords(String address, int port, {required bool ssh}) => ssh
    ? 'Porelo lends no token to a forge reached by ssh on its own port, here $address:$port. '
          'No token was handed over. Use its https address for the Porelo organization instead.'
    : 'A token is lent to one port only, and https://$address:$port has no entry of its own in $_theFile. '
          'No token was handed over. Add a token for that address under Connections, on this machine\'s menu.';

const _theFile = "credentials.yml in Porelo's configuration folder";
