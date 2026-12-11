import 'package:flutter/foundation.dart' show immutable;
import 'package:path/path.dart' as path;
import 'package:porelo_host/porelo_host.dart'
    show HostPlan, HostPreparationSettings, PreparedHost, SecretsFile, checkHostName;

import '../host_protocol.dart';
import 'setup.dart' show SetupSettings;

/// Whether a root step on [host] goes in as root@ now, by the setup this window keeps for it in [records]: only between
/// its first setup here and its first token, never on a host it did not set up.
bool rootLoginsFirstOn(Map<String, HostUpRecord> records, String host) =>
    records.values.any((record) => record.hostName == host && record.rootLoginsFirst);

/// A validated rental identity and optional signed-state setup progress.
@immutable
class HostUpRecord {
  /// Keeps public setup references.
  const HostUpRecord({
    this.scalewayProject = '',
    this.givenAddress = '',
    this.givenHostKey = '',
    this.host,
    this.hostName = '',
    this.account = '',
    this.publicKey = '',
    this.forge = true,
    this.preparationSettings = const HostPreparationSettings(),
    this.preparedHost,
    this.rentalTag,
    this.setupFolder,
    this.collection = '',
    this.collectionSha256 = '',
    this.machineFile = '',
    this.preparing = false,
    this.startedAt,
    this.protocol = const [],
    this.awaitsFirstToken = false,
    this.adminLogin = '',
  });

  /// The explanation shown wherever an older rental is recovered.

  /// The provider project that owns the billed server.
  final String scalewayProject;

  /// The existing server's address, empty for provider rentals.
  final String givenAddress;

  /// Whether a rental stands behind it, rather than a machine that simply exists.
  bool get isRental => givenAddress.isEmpty && scalewayProject.isNotEmpty;

  /// The existing server's independently supplied SSH host key.
  final String givenHostKey;

  /// The settings key, including migrated project-mode rentals.
  final String? host;

  /// The server tag's name.
  final String hostName;

  /// The legacy project account, used only to identify its rental.
  final String account;

  /// The original provider tag retained when a legacy rental is set up again.
  final String? rentalTag;

  /// The original provider identity, independent of a replacement host card's name.
  String rentalTagFor(String project) =>
      rentalTag ?? (hostName.isEmpty ? HostPlan.tagFor(project) : HostPlan.serverTagFor(hostName));

  /// The person's public identity reference for new setup.
  final String publicKey;

  /// Whether setup includes a host forge.
  final bool forge;

  /// The checked runner limits and local forward ends retained for setup retry.
  final HostPreparationSettings preparationSettings;

  /// The checked SSH completion, absent until confirmed.
  final PreparedHost? preparedHost;

  /// The old setup location, retained only to identify a migrated rental.
  final String? setupFolder;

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

  /// Whether this window set the host up and it has not yet taken its first central token: until then its admins have
  /// no login on it, so root's login is the only way in, and only then.
  final bool awaitsFirstToken;

  /// Whether a root step on the set-up host goes in as root@ now: only between a finished first setup and its token.
  bool get rootLoginsFirst => awaitsFirstToken && preparedHost != null;

  /// The admin's login on the host once it took its first token, by which every later up and down goes with sudo;
  /// empty before.
  final String adminLogin;

  /// The same setup, waiting for its first token.
  HostUpRecord withAwaitingFirstToken() => _copy(awaitsFirstToken: true);

  /// The same setup past its first token: root's login is closed, and its admin [login] goes in with sudo.
  HostUpRecord withFirstTokenTaken(String login) {
    if (!_login.hasMatch(login) || login == 'root') throw FormatException('$login is no admin login.');
    return _copy(awaitsFirstToken: false, adminLogin: login);
  }

  static final _login = RegExp(r'^[a-z][a-z0-9-]{0,31}$');

  /// What up and down add to reach the host as its admin's login with sudo, once root's login is closed.
  List<String> get _asAdmin => adminLogin.isEmpty || awaitsFirstToken ? const [] : ['--admin-login', adminLogin];

  /// Keeps recovery and its original rental identity throughout setup.
  HostUpRecord withPreparation(DateTime? instant) => _copy(preparing: instant != null, startedAt: instant);

  /// Replaces the public protocol without changing the rental identity.
  HostUpRecord withProtocol(List<HostProtocolEntry> entries) => _copy(protocol: List.unmodifiable(entries));

  /// Keeps only a checked SSH completion from the new setup flow.
  HostUpRecord withPreparedHost(PreparedHost value) {
    if (value.name != hostName) {
      throw StateError('The completion does not belong to this signed-state setup.');
    }
    return _copy(preparedHost: value);
  }

  /// The same server, answering with [key] now: a given server set up with its kept identity takes the identity's
  /// host key, and every later setup and give-back pins that one, never the key given for the first login.
  HostUpRecord withGivenHostKey(String key) => _copy(givenHostKey: key);

  /// Retains validated preparation choices without losing rental recovery.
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
    String? rentalTag,
    String? givenHostKey,
    bool? awaitsFirstToken,
    String? adminLogin,
  }) => HostUpRecord(
    scalewayProject: scalewayProject,
    givenAddress: givenAddress,
    givenHostKey: givenHostKey ?? this.givenHostKey,
    host: host ?? this.host,
    hostName: hostName,
    account: account,
    rentalTag: rentalTag ?? this.rentalTag,
    publicKey: publicKey,
    forge: forge,
    preparationSettings: preparationSettings,
    preparedHost: preparedHost ?? this.preparedHost,
    setupFolder: setupFolder,
    collection: collection,
    collectionSha256: collectionSha256,
    machineFile: machineFile,
    preparing: preparing ?? this.preparing,
    startedAt: preparing == false ? null : startedAt ?? this.startedAt,
    protocol: protocol ?? this.protocol,
    awaitsFirstToken: awaitsFirstToken ?? this.awaitsFirstToken,
    adminLogin: adminLogin ?? this.adminLogin,
  );

  /// Reads the minimum recovery identity before interpreting any optional setup state.
  ///
  /// Retired trust and credential metadata in old records is deliberately ignored. Corrupt
  /// progress cannot erase the provider identity needed to give a paid server back.
  static HostUpRecord? fromStored(Object? value) {
    if (value is! Map) return null;
    final provider = value['scalewayProject'];
    final givenAddress = value['givenAddress'] ?? '';
    final givenHostKey = value['givenHostKey'] ?? '';
    if (givenAddress is! String || givenHostKey is! String || provider is! String) return null;
    final given = givenAddress.isNotEmpty;
    if (given ? provider.isNotEmpty : !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(provider)) return null;
    if (!given && givenHostKey.isNotEmpty) return null;
    final tag = value['rentalTag'];
    if (tag != null) {
      if (tag is! String) return null;
      try {
        HostPlan.lockNameForTag(tag);
      } on FormatException {
        return null;
      }
    }
    final marker = value['oneClick'];
    if (marker != true) return null;
    final host = value['host'];
    final name = value['hostName'] ?? '';
    final account = value['account'] ?? '';
    if (host != null && host is! String || name is! String || account is! String) return null;
    try {
      if (host is String) {
        SecretsFile.checkHost(host);
      }
      if (name.isNotEmpty) {
        checkHostName(name);
      }
      if (account.isNotEmpty && !SetupSettings.isUserName(account)) return null;
    } on FormatException {
      return null;
    }
    final folder = value['setupFolder'];
    final setupFolder = folder is String && path.isAbsolute(folder) && !RegExp(r'[\x00\r\n]').hasMatch(folder)
        ? folder
        : null;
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
        !given && publicKey.isEmpty ||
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
    final login = value['adminLogin'] ?? '';
    if (login is! String || login.isNotEmpty && (!_login.hasMatch(login) || login == 'root')) return null;
    PreparedHost? prepared;
    HostPreparationSettings choices;
    try {
      choices = HostPreparationSettings.read(value['preparationSettings'] ?? <String, Object?>{});
      if (given) {
        PreparedHost.read({
          'name': name,
          'address': givenAddress,
          'ssh_port': 22,
          'ssh_host_key': givenHostKey,
          'services': choices.localServices,
        });
      }
      if (value['preparedHost'] != null) {
        prepared = PreparedHost.read(value['preparedHost']);
        if (prepared.name != name) return null;
      }
    } on FormatException {
      return null;
    }
    return HostUpRecord(
      scalewayProject: provider,
      givenAddress: givenAddress,
      givenHostKey: givenHostKey,
      host: host as String?,
      hostName: name,
      publicKey: publicKey,
      rentalTag: tag as String?,
      forge: forge,
      preparationSettings: choices,
      preparedHost: prepared,
      setupFolder: setupFolder,
      collection: collection,
      collectionSha256: digest,
      machineFile: machineFile,
      preparing: preparing,
      startedAt: startedAt,
      protocol: HostProtocolEntry.readMany(value['protocol']) ?? const [],
      awaitsFirstToken: value['awaitsFirstToken'] == true,
      adminLogin: login,
    );
  }

  /// The minimum recovery data or the new flow's public setup state.
  Map<String, Object?> get stored => {
    'scalewayProject': scalewayProject,
    if (givenAddress.isNotEmpty) ...{'givenAddress': givenAddress, 'givenHostKey': givenHostKey},
    if (host != null) 'host': host,
    if (hostName.isNotEmpty) 'hostName': hostName,
    if (account.isNotEmpty) 'account': account,
    if (rentalTag != null) 'rentalTag': rentalTag,
    if (setupFolder != null) 'setupFolder': setupFolder,
    if (preparing) 'preparing': true,
    if (awaitsFirstToken) 'awaitsFirstToken': true,
    if (adminLogin.isNotEmpty) 'adminLogin': adminLogin,
    if (startedAt != null) 'startedAt': startedAt!.toUtc().toIso8601String(),
    ...{
      'oneClick': true,
      'publicKey': publicKey,
      'forge': forge,
      'preparationSettings': preparationSettings.stored,
      if (preparedHost != null) 'preparedHost': preparedHost!.values,
      if (collection.isNotEmpty) 'collection': collection,
      if (collectionSha256.isNotEmpty) 'collectionSha256': collectionSha256,
      if (machineFile.isNotEmpty) 'machineFile': machineFile,
      if (protocol.isNotEmpty) 'protocol': [for (final entry in protocol) entry.stored],
    },
  };

  /// Builds setup arguments only for signed-state records.
  List<String> arguments(String project) {
    preparationSettings.check();
    return [
      '--host-name',
      hostName,
      '--public-key',
      publicKey,
      if (givenAddress.isNotEmpty) ...[
        '--given',
        givenAddress,
        '--host-key',
        givenHostKey,
      ] else ...[
        '--scaleway-project',
        scalewayProject,
      ],
      if (machineFile.isNotEmpty) ...['--machine-file', machineFile],
      ..._settingsAsChosen.arguments,
      if (rentalTag != null) ...['--rental-tag', rentalTag!],
      ..._asAdmin,
    ];
  }

  /// Identifies give-back without opening an obsolete SSH connection.
  List<String> giveBackArguments(String project) => [
    if (hostName.isEmpty) ...['--project', project, '--account', account] else ...['--host-name', hostName],
    if (publicKey.isNotEmpty) ...['--public-key', publicKey],
    if (givenAddress.isNotEmpty) ...[
      '--given',
      givenAddress,
      '--host-key',
      givenHostKey,
    ] else ...[
      '--scaleway-project',
      scalewayProject,
    ],
    '--forge',
    '${_settingsAsChosen.forge}',
    '--kvm',
    '${_settingsAsChosen.kvm}',
    if (rentalTag != null) ...['--rental-tag', rentalTag!],
    if (hostName.isNotEmpty) ..._asAdmin,
  ];

  /// The settings with this record's own forge, which an older record holds beside them.
  HostPreparationSettings get _settingsAsChosen => preparationSettings.withPlainChoices(
    forge: forge && preparationSettings.forge,
    kvm: forge && preparationSettings.forge && preparationSettings.kvm,
  );
}
