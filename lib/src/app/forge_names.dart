import '../client/models.dart';

/// The names of the forges a machine's adapters and credentials give, by [forgeNameKey] of their address. An address
/// two adapters name differently has none, so neither is shown for the other's.
Map<String, String> forgeNamesFrom({
  Iterable<AdapterInstance> instances = const <AdapterInstance>[],
  Iterable<CredentialRecord> records = const <CredentialRecord>[],
}) {
  final said = <String, Set<String>>{};
  void add(String address, String? name) {
    if (name == null || name.trim().isEmpty) return;
    said.putIfAbsent(forgeNameKey(address), () => <String>{}).add(name.trim());
  }

  for (final each in instances) {
    add(each.address, each.forgeName);
  }
  for (final each in records) {
    add(each.instance.address, each.forgeName);
  }
  return <String, String>{
    for (final MapEntry(:key, :value) in said.entries)
      if (value.length == 1) key: value.single,
  };
}

/// What a forge's name is joined by: its host, its port where it is not the scheme's own, and its path, for an address
/// with a scheme or without one.
String forgeNameKey(String address) {
  final said = address.trim();
  final uri = Uri.tryParse(said.contains('://') ? said : 'https://$said');
  if (uri == null || uri.host.isEmpty) return said.toLowerCase();
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  return '${uri.host.toLowerCase()}${uri.hasPort ? ':${uri.port}' : ''}$path';
}
