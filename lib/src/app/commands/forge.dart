import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../links.dart';
import '../organization_source.dart';
import 'command.dart';

/// One action on the organization's page, which offers it only to the person whose role it belongs to.
Command organizationCommand({
  required String id,
  required String label,
  required VoidCallback run,
  String? unavailable,
  bool danger = false,
}) => Command(
  id: 'organization.$id',
  label: label,
  group: 'Organization',
  home: Home.organizationRow,
  run: run,
  unavailable: unavailable,
  danger: danger,
);

/// Opens [host]'s forge through its connection using the address its card supplies; [hasForge] is what the
/// organization says of it, known before any connection.
/// [onRefused] is told why the forward could not be raised anew, where it could not.
Command openHostForgeCommand({
  required String host,
  required HostConnections? connections,
  bool hasForge = true,
  void Function(String words)? onRefused,
}) {
  String? whyUnavailable() {
    if (!hasForge) return 'This host has no forge.';
    if (!(connections?.up(host) ?? false)) {
      return 'Connect first: the forge is reached through the connection';
    }
    return connections?.forgeUrl(host) == null ? 'This host has no forge.' : null;
  }

  return Command(
    id: 'organization.openForge/$host',
    label: 'Open its forge',
    group: 'Organization',
    home: Home.organizationRow,
    unavailableNow: whyUnavailable,
    run: () => unawaited(
      openHostForge(host: host, connections: connections).then((refused) {
        if (refused != null) onRefused?.call(refused);
      }),
    ),
  );
}

/// Has [host] read the organization now, rather than at its next round within five minutes; greyed with the reason
/// where this computer cannot ask it or the host offers no such start.
Command readOrganizationNowCommand({
  required String host,
  required HostConnections? connections,
  void Function(String words)? onAnswer,
}) => Command(
  id: 'organization.readNow/$host',
  label: 'Read the organization now',
  group: 'Organization',
  home: Home.organizationRow,
  unavailableNow: () => connections == null
      ? 'This computer cannot ask $host to read the organization now.'
      : connections.whyNotFollowNow(host),
  run: () => unawaited(
    connections
        ?.followNow(host)
        .then<void>((words) => onAnswer?.call(words), onError: (Object refused) => onAnswer?.call('$refused')),
  ),
);

/// Opens [host]'s forge, raising this computer's forward to it anew first where the forge gave no answer through it.
/// Answers why the forward could not be raised anew, or null. **Nothing is opened then**: raising it anew cancels the
/// forward first, and one only partly raised again leaves its port to whatever program took it meanwhile, which a
/// browser would hand the person's sign-in.
Future<String?> openHostForge({required String host, required HostConnections? connections}) async {
  if (connections == null) return null;
  final refused = await _forgeForwardAnswers(host, connections);
  if (refused != null) return refused;
  if (connections.forgeUrl(host) case final address?) await openLink(Uri.parse(address));
  return null;
}

/// Opens [address], a page on [host]'s forge through this computer's forward to it, raising the forward anew first as
/// [openHostForge] does where [connections] can; answers why it could not be raised anew, or null, and then opens
/// nothing, as [openHostForge] does not.
Future<String?> openOnHostForge(Uri address, {required String host, required HostConnections? connections}) async {
  final refused = connections == null ? null : await _forgeForwardAnswers(host, connections);
  if (refused != null) return refused;
  await openLink(address);
  return null;
}

/// Raises the forward to [host]'s forge anew where the forge gave no answer through it; why that failed, or null.
Future<String?> _forgeForwardAnswers(String host, HostConnections connections) async {
  try {
    if (await connections.forgeAnswers(host) == false) await connections.raiseForwardAnew(host);
  } on OrganizationRefused catch (refusal) {
    return refusal.words;
  } on Object catch (error) {
    // Whatever else went wrong is said beside the button, never left to an unawaited future.
    return "The forward to $host's forge could not be raised anew: $error";
  }
  return null;
}
