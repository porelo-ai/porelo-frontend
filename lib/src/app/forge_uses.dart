import '../client/models.dart';

/// The services of a forge a person is told of, in order, each by its name in the contracts.
const _told = <String, String>{'git': 'git', 'review': 'pull requests', 'build': 'builds', 'issues': 'issues'};

/// What a kind of credential can be used for, as the adapters of a machine describe their services. It is what is
/// possible with such a kind: what this very key or token may do, only its forge knows.
const usesExplained =
    'What a key or token can be used for goes by its kind. What this very one is allowed to do, only its forge knows.';

String _listed(List<String> words) =>
    words.length < 2 ? words.join() : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';

/// [services], by their names in the contracts, in the words a person reads; one not known here as it is spelled.
String servicesWords(Iterable<String> services) => _listed([
  for (final each in services)
    switch (each) {
      'git' => 'fetching and pushing',
      'admin' => 'deploy keys',
      'directory' => 'people and their keys',
      _ => _told[each] ?? each.replaceAll('-', ' '),
    },
]);

/// Whether [adapter] serves a forge, more than git alone.
bool _isAForges(AdapterInfo adapter) => !adapter.builtIn && adapter.service('review') != null;

/// The adapter called [name] that described itself, or null.
AdapterInfo? _called(String name, List<AdapterInfo> adapters) =>
    adapters.where((each) => each.adapter == name && each.refused.isEmpty).firstOrNull;

/// The services shown of a forge, in order: its name in the contracts and a column's head.
const forgeServices = <(String, String)>[
  ('git', 'Git'),
  ('review', 'Pull requests'),
  ('build', 'Builds'),
  ('issues', 'Issues'),
];

/// Which of [forgeServices] the forge at [host] offers: git by Porelo's own, the rest as the adapter that serves it
/// there describes it; null for one nothing here knows. The adapter is the one an instance or a credential of the
/// forge names, else one whose describe names this very host; one that would serve any host says nothing of this one.
Map<String, bool?> forgeOffers(String host, {required Iterable<String> named, required List<AdapterInfo> adapters}) {
  final forge =
      named.map((each) => _called(each, adapters)).nonNulls.where(_isAForges).firstOrNull ??
      adapters
          .where((each) => _isAForges(each) && each.gitAddresses.any((one) => Uri.tryParse(one)?.host == host))
          .firstOrNull;
  return {
    for (final (service, _) in forgeServices)
      service: service == 'git'
          ? adapters.any((each) => each.service('git') != null)
                ? true
                : adapters.isEmpty || adapters.any((each) => each.refused.isNotEmpty)
                ? null
                : false
          : forge == null
          ? null
          : forge.service(service) != null,
  };
}

/// Whether a credential serves a service: whole, in part or not.
enum ForgeUse {
  /// All of the service.
  whole,

  /// Only some of its functions.
  part,

  /// Not at all.
  none,
}

/// Whether [credential]'s kind serves [service], as the adapters describe it, and what its exception leaves of it.
ForgeUse forgeUse(CredentialRecord credential, String service, List<AdapterInfo> adapters) {
  final own = _called(credential.instance.adapter, adapters);
  final by = service == 'git' ? adapters.where((each) => each.service('git') != null).firstOrNull : own;
  final served = by?.service(service);
  if (served == null || !served.credentialKinds.contains(credential.kind)) return ForgeUse.none;
  final only = credential.exception;
  if (only == null) return ForgeUse.whole;
  if (only.service != service) return ForgeUse.none;
  return only.functions.isEmpty || served.functions.every(only.functions.contains) ? ForgeUse.whole : ForgeUse.part;
}

/// What [only] leaves of a service: git's own functions by name, another service whole or in part, as its adapter's
/// describe tells.
String exceptionWords(CredentialException only, List<AdapterInfo> adapters, {required String adapter}) {
  if (only.service == 'git') {
    final to = [
      for (final each in const ['fetch', 'push'])
        if (only.functions.contains(each)) each,
    ];
    return 'Only to ${to.isEmpty ? 'fetch and push' : _listed(to)}';
  }
  final whole = _called(adapter, adapters)?.service(only.service)?.functions;
  final part = only.functions.isNotEmpty && (whole == null || !whole.every(only.functions.contains));
  final service = _told[only.service] ?? only.service;
  return part ? 'Only for some of what $service offer' : 'Only for $service';
}

/// Which part of the forge called [name] [credential] is for: its path, else all of it.
String credentialFor(CredentialRecord credential, String name) {
  final path = credential.instance.path.replaceAll(RegExp(r'^/+|/+$'), '');
  return path.isEmpty ? 'whole $name' : path;
}

/// What [credential] can be used for at its instance, by its kind; an exception's own service and functions where it
/// has one.
String credentialUsesWords(CredentialRecord credential, List<AdapterInfo> adapters) {
  if (credential.exception case final only?) {
    return exceptionWords(only, adapters, adapter: credential.instance.adapter);
  }
  final own = _called(credential.instance.adapter, adapters);
  // A model provider is no adapter of the gate, and its key or sign-in is for it alone.
  if (own == null && !const {'token', 'ssh-key', 'basic'}.contains(credential.kind)) {
    return 'For ${credential.instance.adapter}';
  }
  if (own == null) return 'What it can be used for is not known: ${credential.instance.adapter} is no adapter here';
  final served = <String>{
    // Git at a forge goes through Porelo's own, whichever adapter the credential names.
    if (own.builtIn || _isAForges(own))
      for (final each in adapters)
        if (each.service('git') case final git? when git.credentialKinds.contains(credential.kind)) 'git',
    for (final each in own.services)
      if (each.credentialKinds.contains(credential.kind)) each.name,
  };
  final others = own.builtIn || _isAForges(own)
      ? [
          for (final MapEntry(:key, :value) in _told.entries)
            if (key != 'git' && served.contains(key)) value,
        ]
      : [for (final each in served) _told[each] ?? each];
  final git = served.contains('git') && (own.builtIn || _isAForges(own));
  if (!git && others.isEmpty) return 'No service here takes its kind';
  if (others.isEmpty) return 'Only to fetch and push';
  return git ? 'To fetch and push, and for ${_listed(others)}' : 'For ${_listed(others)}';
}
