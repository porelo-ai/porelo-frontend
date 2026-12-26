import 'setup_identity.dart';

import 'package:flutter/foundation.dart' show immutable;
import 'package:porelo_host/porelo_host.dart' show HostPreparationSettings, PreparedHost, SecretsFile, checkHostName;

import '../host_protocol.dart';

/// The kept setup of one given server, and how far it came.
@immutable
class HostUpRecord {
  /// Keeps public setup references.
  const HostUpRecord({
    required this.givenAddress,
    required this.givenHostKey,
    this.host,
    this.hostName = '',
    this.publicKey = '',
    this.preparationSettings = const HostPreparationSettings(),
    this.preparedHost,
    this.collection = '',
    this.collectionSha256 = '',
    this.machineFile = '',
    this.preparing = false,
    this.startedAt,
    this.protocol = const [],
    this.identity = const SetupIdentity(),
  });

  /// The server's address.
  final String givenAddress;

  /// Its independently supplied SSH host key.
  final String givenHostKey;

  /// The settings key, where it differs from the server's name.
  final String? host;

  /// The server's name.
  final String hostName;

  /// The person's public identity reference for new setup.
  final String publicKey;

  /// The checked features, runner limits and local forward ends retained for setup retry.
  final HostPreparationSettings preparationSettings;

  /// The checked SSH completion, absent until confirmed.
  final PreparedHost? preparedHost;

  /// The debug collection reference, never a credential.
  final String collection;

  /// The collection's expected digest.
  final String collectionSha256;

  /// The private file holding what `up` hands the host of the organization.
  final String machineFile;

  /// Whether setup has not yet confirmed completion.
  final bool preparing;

  /// The UTC setup start, if recorded.
  final DateTime? startedAt;

  /// The retained public protocol.
  final List<HostProtocolEntry> protocol;

  /// What is known of the server's identity.
  final SetupIdentity identity;

  /// Replaces what is known of the server's identity.
  HostUpRecord withIdentity(SetupIdentity value) => _copy(identity: value);

  /// Keeps the setup recoverable while it runs.
  HostUpRecord withPreparation(DateTime? instant) => _copy(preparing: instant != null, startedAt: instant);

  /// Replaces the public protocol without changing anything else.
  HostUpRecord withProtocol(List<HostProtocolEntry> entries) => _copy(protocol: List.unmodifiable(entries));

  /// Keeps only a checked SSH completion from the new setup flow.
  HostUpRecord withPreparedHost(PreparedHost value) {
    if (value.name != hostName) {
      throw StateError('The completion does not belong to this signed-state setup.');
    }
    return _copy(preparedHost: value);
  }

  /// The same server, answering with [key] now: a given server set up with its kept identity takes the identity's
  /// host key, and every later setup and take-down pins that one, never the key given for the first login.
  HostUpRecord withGivenHostKey(String key) => _copy(givenHostKey: key);

  /// Retains validated preparation choices.
  HostUpRecord withPreparationSettings(HostPreparationSettings value) {
    value.check();
    return HostUpRecord.fromStored({...stored, 'preparationSettings': value.stored})!;
  }

  HostUpRecord _copy({
    bool? preparing,
    DateTime? startedAt,
    List<HostProtocolEntry>? protocol,
    PreparedHost? preparedHost,
    String? host,
    String? givenHostKey,
    SetupIdentity? identity,
  }) => HostUpRecord(
    givenAddress: givenAddress,
    givenHostKey: givenHostKey ?? this.givenHostKey,
    host: host ?? this.host,
    hostName: hostName,
    publicKey: publicKey,
    preparationSettings: preparationSettings,
    preparedHost: preparedHost ?? this.preparedHost,
    collection: collection,
    collectionSha256: collectionSha256,
    machineFile: machineFile,
    preparing: preparing ?? this.preparing,
    startedAt: preparing == false ? null : startedAt ?? this.startedAt,
    protocol: protocol ?? this.protocol,
    identity: identity ?? this.identity,
  );

  /// Reads a kept setup, or null where it names no server with its host key.
  static HostUpRecord? fromStored(Object? value) {
    if (value is! Map) return null;
    final givenAddress = value['givenAddress'];
    final givenHostKey = value['givenHostKey'];
    if (givenAddress is! String || givenAddress.isEmpty || givenHostKey is! String) return null;
    final marker = value['oneClick'];
    if (marker != true) return null;
    final host = value['host'];
    final name = value['hostName'] ?? '';
    if (host != null && host is! String || name is! String) return null;
    try {
      if (host is String) {
        SecretsFile.checkHost(host);
      }
      if (name.isNotEmpty) {
        checkHostName(name);
      }
    } on FormatException {
      return null;
    }
    final preparing = value['preparing'] == true;
    final start = value['startedAt'];
    final instant = start is String ? DateTime.tryParse(start) : null;
    final startedAt = instant?.isUtc == true ? instant : null;
    final publicKey = value['publicKey'];
    final forge = value['forge'] ?? true;
    final collection = value['collection'] ?? '';
    final digest = value['collectionSha256'] ?? '';
    final machineFile = value['machineFile'] ?? '';
    if (name.isEmpty ||
        publicKey is! String ||
        RegExp(r'[\x00\r\n]').hasMatch(publicKey) ||
        forge is! bool ||
        collection is! String ||
        digest is! String ||
        collection.contains('\x00') ||
        machineFile is! String ||
        machineFile.contains('\x00') ||
        digest.isNotEmpty && !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(digest) ||
        preparing && startedAt == null) {
      return null;
    }
    PreparedHost? prepared;
    HostPreparationSettings choices;
    SetupIdentity identity;
    try {
      identity = SetupIdentity.read(value['identity']);
      choices = HostPreparationSettings.read(value['preparationSettings'] ?? <String, Object?>{});
      // An older record held its forge beside the settings; without it, nothing that needs the forge stays.
      if (!forge) choices = choices.withFeatures(choices.features.where((each) => !_needForge.contains(each)));
      PreparedHost.read({
        'name': name,
        'address': givenAddress,
        'ssh_port': 22,
        'ssh_host_key': givenHostKey,
        'services': choices.localServices,
      });
      if (value['preparedHost'] != null) {
        prepared = PreparedHost.read(value['preparedHost']);
        if (prepared.name != name) return null;
      }
    } on FormatException {
      return null;
    }
    return HostUpRecord(
      givenAddress: givenAddress,
      givenHostKey: givenHostKey,
      host: host as String?,
      hostName: name,
      publicKey: publicKey,
      preparationSettings: choices,
      preparedHost: prepared,
      collection: collection,
      collectionSha256: digest,
      machineFile: machineFile,
      preparing: preparing,
      startedAt: startedAt,
      protocol: HostProtocolEntry.readMany(value['protocol']) ?? const [],
      identity: identity,
    );
  }

  /// The public setup state.
  Map<String, Object?> get stored => {
    'givenAddress': givenAddress,
    'givenHostKey': givenHostKey,
    if (host != null) 'host': host,
    if (hostName.isNotEmpty) 'hostName': hostName,
    if (preparing) 'preparing': true,
    if (startedAt != null) 'startedAt': startedAt!.toUtc().toIso8601String(),
    ...{
      'oneClick': true,
      'publicKey': publicKey,
      'preparationSettings': preparationSettings.stored,
      if (preparedHost != null) 'preparedHost': preparedHost!.values,
      if (collection.isNotEmpty) 'collection': collection,
      if (collectionSha256.isNotEmpty) 'collectionSha256': collectionSha256,
      if (machineFile.isNotEmpty) 'machineFile': machineFile,
      if (protocol.isNotEmpty) 'protocol': [for (final entry in protocol) entry.stored],
      if (!identity.isEmpty) 'identity': identity.stored,
    },
  };

  /// What `porelo-host up` sets the server up with.
  List<String> arguments() {
    preparationSettings.check();
    return [
      '--host-name',
      hostName,
      '--public-key',
      publicKey,
      '--given',
      givenAddress,
      '--host-key',
      givenHostKey,
      if (machineFile.isNotEmpty) ...['--machine-file', machineFile],
      ...?identity.brought?.arguments,
      ...preparationSettings.arguments,
    ];
  }

  /// What `porelo-host down` reaches the server with.
  List<String> takeDownArguments() => [
    '--host-name',
    hostName,
    if (publicKey.isNotEmpty) ...['--public-key', publicKey],
    '--given',
    givenAddress,
    '--host-key',
    givenHostKey,
    // A setup that broke off after the import left a server that answers with this key.
    if (identity.brought case final brought?) ...['--identity-key', brought.sshHostKey],
    ...preparationSettings.featureArguments,
  ];

  /// The features an older record's own `forge: false` takes out.
  static const _needForge = {'forge', 'kvm', 'vm-pool'};
}
