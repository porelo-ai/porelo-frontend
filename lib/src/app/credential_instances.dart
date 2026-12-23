import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';

/// The instance a repository's address belongs to on a machine, as the machine maps it, with its check of the
/// person's credential there; `problem` is the machine's words when no instance or two cover the address.
///
/// The machine alone knows which adapter covers an address, so the window asks it rather than guess from a host.
typedef InstanceAnswer = ({CredentialInstance? instance, CredentialChecked checked, String? problem});

/// Asks [backend]'s machine which instance [address] belongs to and which credential of the person serves
/// [service] there, with [function] where the use names one and [kind] where only one kind of credential will do.
Future<InstanceAnswer> instanceOf(
  FleetBackend backend,
  String address, {
  String service = 'git',
  String function = '',
  String kind = '',
}) async {
  final checked = await backend.credentialCheck(
    CredentialNeed(address: address, service: service, function: function, kind: kind),
  );
  final instance = checked.instance;
  final problem = switch (checked.outcome) {
    'INSTANCE_UNKNOWN' || 'INSTANCE_AMBIGUOUS' =>
      checked.detail.isEmpty ? 'The machine cannot tell which forge $address belongs to.' : checked.detail,
    _ when instance == null => checked.detail.isEmpty ? 'The machine named no instance for $address.' : checked.detail,
    _ => null,
  };
  return (instance: problem == null ? instance : null, checked: checked, problem: problem);
}

/// Whether a forge's sign-in stores a credential of an instance, as the machine's adapters answer it.
enum SignInReadiness {
  /// The adapter serves it and the instance has its client: offered first, in place of a pasted token.
  ready,

  /// The adapter serves it, but the instance's administrator has entered no client id for it yet.
  noClientId,

  /// The adapter serves it, but the machine's projects do not name the instance, so the machine cannot say yet
  /// whether it has a client there: offered beside the pasted token.
  unknown,

  /// The adapter serves no sign-in: the token is pasted.
  notServed,
}

/// How the sign-in stands for [instance] among a machine's [adapters].
SignInReadiness signInReadiness(List<AdapterInfo> adapters, CredentialInstance instance) {
  final adapter = adapters.where((each) => each.adapter == instance.adapter && each.refused.isEmpty).firstOrNull;
  if (adapter == null || !adapter.servesSignIn) return SignInReadiness.notServed;
  final named = adapter.instances.where((each) => each.address == instance.address && each.signIn.isNotEmpty);
  return switch (named.firstOrNull?.signIn) {
    'READY' => SignInReadiness.ready,
    'NO_CLIENT_ID' => SignInReadiness.noClientId,
    _ => SignInReadiness.unknown,
  };
}

/// The command that signs the person in at [instance] on a machine and stores what the forge grants as their
/// credential, named [id] where the person gave one and by Porelo otherwise. Nothing of the grant passes the window.
List<String> forgeSignInCommand(CredentialInstance instance, {String? id}) => <String>[
  'porelo',
  'credentials',
  'sign-in',
  '--instance=${instance.adapter}@${instance.address}',
  if (id != null && id.isNotEmpty) '--id=$id',
];

/// The command that stores a token the person types at Porelo's own prompt as their credential of [instance]: it
/// replaces their record [id] where they have one, since a second one of the instance would collide with it. Without
/// one it gets a name no other of [records] has, since a record of the same name is replaced.
List<String> storeTokenCommand(CredentialInstance instance, {String? id, required List<CredentialRecord> records}) =>
    <String>[
      'porelo',
      'credentials',
      'declare',
      '--id=${id == null || id.isEmpty ? _freeIdFor(instance, records) : id}',
      '--instance=${instance.adapter}@${instance.where}',
      '--holder=PERSON',
      '--kind=token',
    ];

String _freeIdFor(CredentialInstance instance, List<CredentialRecord> records) {
  // The person's own token of this very instance is the one replaced.
  bool own(CredentialRecord each) =>
      each.instance == instance && each.exception == null && each.holder.kind == 'PERSON' && each.kind != 'ssh-key';
  final taken = <String>{
    for (final each in records)
      if (!own(each)) each.id,
  };
  var id = credentialIdFor(instance, prefix: 'token');
  for (var next = 2; taken.contains(id); next++) {
    id = credentialIdFor(instance, prefix: 'token-$next');
  }
  return id;
}

/// What a sign-in at [instance] that ended well left on the machine, for the person: the record named [id] where the
/// sign-in was given one, else the one person's credential of that instance that was not among the ids [before] it;
/// null where none or several are, so a credential the sign-in did not make is never named as its own.
String? signedInWords(
  List<CredentialRecord> records,
  CredentialInstance instance, {
  required Set<String> before,
  String? id,
}) {
  final made = records
      .where(
        (each) =>
            each.instance == instance &&
            each.holder.kind == 'PERSON' &&
            each.kind != 'ssh-key' &&
            (id == null || id.isEmpty ? !before.contains(each.id) : each.id == id),
      )
      .toList();
  if (made.length != 1) return null;
  return 'Stored ${made.single.id} for ${made.single.accountWords}.';
}

/// An id for a credential the window stores on the person's behalf: [login] and the instance's host, the form a
/// sign-in and a vault move give the same token, so one stored twice is one credential.
String credentialIdFor(CredentialInstance instance, {String login = '', String prefix = ''}) {
  final uri = Uri.tryParse(instance.address);
  final host = uri == null
      ? ''
      : '${uri.host}${uri.hasPort && uri.port != (uri.scheme == 'http' ? 80 : 443) ? '-${uri.port}' : ''}';
  final words = <String>[if (prefix.isNotEmpty) prefix, if (login.isNotEmpty) login, if (host.isNotEmpty) host];
  var id = words.join('-').toLowerCase().replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
  id = id.replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  if (id.isEmpty || !RegExp(r'^[a-z]').hasMatch(id)) id = 'c-$id';
  return id.length > 63 ? id.substring(0, 63).replaceAll(RegExp(r'-+$'), '') : id;
}
