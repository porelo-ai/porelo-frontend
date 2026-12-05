import 'package:porelo_frontend/client.dart';

/// The instance of [match]: Porelo's own git at its scheme, host and port, with the path below it.
CredentialInstance instanceOfMatch(String match) {
  final uri = Uri.parse(match);
  return CredentialInstance(
    adapter: 'git',
    address: '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}/',
    path: uri.path.replaceAll(RegExp(r'^/+'), ''),
  );
}

/// As this computer's Porelo answers a need among [held]: the one present token of the person serves it, two
/// collide, one whose value is not there is MISSING_VALUE, none is NO_CREDENTIAL. A stand-in, never the daemon's rule.
CredentialChecked checkAmong(List<CredentialRecord> held) {
  final tokens = held.where((each) => each.kind == 'token' && each.holder.kind == 'PERSON').toList();
  if (tokens.length > 1) {
    return CredentialChecked(outcome: 'COLLIDES', collidesWith: [for (final each in tokens) each.id]);
  }
  if (tokens.isEmpty) return const CredentialChecked(outcome: 'NO_CREDENTIAL');
  final one = tokens.single;
  return CredentialChecked(outcome: one.present ? 'READY' : 'MISSING_VALUE', record: one, instance: one.instance);
}

/// A check that answers as [checkAmong] over what [held] reads; a throw of [held] is the check's.
Future<CredentialChecked> Function(CredentialNeed need) checkingAmong(Future<List<CredentialRecord>> Function() held) =>
    (_) async => checkAmong(await held());
