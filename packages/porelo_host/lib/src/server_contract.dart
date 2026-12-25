import 'host_record.dart';

/// Checks an account or project name before it reaches a host operation.
void checkAdminName(String value) {
  if (!RegExp(r'^[a-z][a-z0-9_-]{0,31}$').hasMatch(value)) {
    throw const FormatException('Use a lower-case login or project name, at most 32 characters.');
  }
}

/// The features a host can be set up with, in the order its inventory names them.
const hostFeatures = ['matrix', 'forge', 'kvm', 'vm-pool', 'filter', 'gvisor'];

/// The systems a VM pool can hold.
const vmPoolSystems = ['ubuntu', 'fedora'];

/// The VMs the forge's jobs take: which systems, and for how many accounts.
class VmPool {
  /// One Ubuntu system for two accounts unless chosen otherwise.
  const VmPool({this.systems = const ['ubuntu'], this.accounts = 2});

  /// The systems the pool holds, each at most once.
  final List<String> systems;

  /// How many accounts the pool serves, 1 to 8.
  final int accounts;

  /// Refuses an empty, unknown or repeated system and an account count out of range, each by its name.
  void check() {
    if (systems.isEmpty) throw const FormatException('The VM pool needs at least one system.');
    for (final (index, system) in systems.indexed) {
      if (!vmPoolSystems.contains(system)) {
        throw FormatException('Unknown VM pool system: $system. Choose from ${vmPoolSystems.join(', ')}.');
      }
      if (systems.indexOf(system) != index) throw FormatException('The VM pool names the system $system twice.');
    }
    if (accounts < 1 || accounts > 8) throw const FormatException('The VM pool takes 1 to 8 accounts.');
  }

  /// The pool as the inventory and a saved record name it.
  Map<String, Object> get stored => {'systems': List<String>.of(systems), 'accounts': accounts};

  /// Reads a saved pool without accepting coercions.
  factory VmPool.read(Object? value) {
    if (value is! Map) throw const FormatException('Invalid vm_pool.');
    final systems = value['systems'];
    final accounts = value['accounts'];
    if (systems is! List || systems.any((system) => system is! String)) {
      throw const FormatException('Invalid vm_pool systems.');
    }
    if (accounts is! int) throw const FormatException('Invalid vm_pool accounts.');
    return VmPool(systems: List.unmodifiable(systems.cast<String>()), accounts: accounts);
  }
}

/// Public choices retained for server preparation and local SSH forwards.
class HostPreparationSettings {
  /// Uses role defaults for omitted runner limits and standard local forwards.
  const HostPreparationSettings({
    this.people,
    this.forgeRunnerCapacity,
    this.forgeJobCpus,
    this.forgeJobMemory,
    this.forgeWebPort = 3000,
    this.forgeGitPort = 3001,
    this.matrixPort = 8448,
    this.features = defaultFeatures,
    this.vmPool,
  });

  /// What a new host is set up with.
  static const defaultFeatures = ['matrix', 'forge', 'filter'];

  /// The chosen features, from [hostFeatures] and in its order.
  final List<String> features;

  /// The VM pool, present only with the feature `vm-pool`.
  final VmPool? vmPool;

  /// Whether [feature] is chosen.
  bool has(String feature) => features.contains(feature);

  /// How many people the host is for, absent where the host works it out itself.
  final int? people;

  /// The runner's concurrent jobs, absent for the role default.
  final int? forgeRunnerCapacity;

  /// The CPUs per job, absent for the role default.
  final int? forgeJobCpus;

  /// The Podman memory limit per job, absent for the role default.
  final String? forgeJobMemory;

  /// The person's local forge web forward.
  final int forgeWebPort;

  /// The person's local forge Git forward.
  final int forgeGitPort;

  /// The person's local Matrix forward.
  final int matrixPort;

  /// These settings with [chosen] as their features, put in [hostFeatures]' order; the pool is [vmPool], or the one
  /// held, or the default pool, where `vm-pool` is chosen, and none where it is not.
  HostPreparationSettings withFeatures(Iterable<String> chosen, {VmPool? vmPool}) {
    final given = List<String>.of(chosen);
    final ordered = List<String>.unmodifiable([
      for (final feature in hostFeatures) ...given.where((each) => each == feature),
      ...given.where((each) => !hostFeatures.contains(each)),
    ]);
    return _copy(
      people: people,
      features: ordered,
      vmPool: ordered.contains('vm-pool') ? vmPool ?? this.vmPool ?? const VmPool() : null,
    );
  }

  /// These settings for [people], or for as many as the host works out where it is null.
  HostPreparationSettings withPeople(int? people) => _copy(people: people, features: features, vmPool: vmPool);

  HostPreparationSettings _copy({required int? people, required List<String> features, required VmPool? vmPool}) =>
      HostPreparationSettings(
        people: people,
        forgeRunnerCapacity: forgeRunnerCapacity,
        forgeJobCpus: forgeJobCpus,
        forgeJobMemory: forgeJobMemory,
        forgeWebPort: forgeWebPort,
        forgeGitPort: forgeGitPort,
        matrixPort: matrixPort,
        features: features,
        vmPool: vmPool,
      );

  /// Refuses an unknown or repeated feature, `vm-pool` without `forge` and `kvm`, a bad pool, invalid limits or
  /// colliding local service ports before setup.
  void check() {
    for (final (index, feature) in features.indexed) {
      if (!hostFeatures.contains(feature)) {
        throw FormatException('Unknown host feature: $feature. Choose from ${hostFeatures.join(', ')}.');
      }
      if (features.indexOf(feature) != index) throw FormatException('The host feature $feature is named twice.');
    }
    if (features.join(',') != hostFeatures.where(features.contains).join(',')) {
      throw FormatException('Name the host features in the order ${hostFeatures.join(', ')}.');
    }
    if (has('vm-pool') && !(has('forge') && has('kvm'))) {
      throw const FormatException('The host feature vm-pool needs the features forge and kvm.');
    }
    if (has('vm-pool') && vmPool == null) {
      throw const FormatException('The host feature vm-pool needs its systems and accounts.');
    }
    if (!has('vm-pool') && vmPool != null) {
      throw const FormatException('VM pool settings go only with the host feature vm-pool.');
    }
    vmPool?.check();
    if (people case final number? when number < 1) throw const FormatException(_wrongPeople);
    if ([forgeRunnerCapacity, forgeJobCpus].any((n) => n != null && n <= 0)) {
      throw const FormatException('Runner capacity and job CPUs must be positive integers.');
    }
    if (forgeJobMemory != null && !RegExp(r'^[1-9][0-9]*[bkmgBKMG]?$').hasMatch(forgeJobMemory!)) {
      throw const FormatException('Use a Podman memory limit such as 768m.');
    }
    final ports = [forgeWebPort, forgeGitPort, matrixPort];
    if (ports.any((p) => p < 1 || p > 65535) || ports.toSet().length != 3) {
      throw const FormatException('Choose three distinct local ports between 1 and 65535.');
    }
  }

  static const _wrongPeople = 'The number of people must be a whole number above 0.';

  /// The chosen local ends, never read from the host's service ports.
  Map<String, Map<String, int>> get localServices => {
    'forge': {'web_port': forgeWebPort, 'git_port': forgeGitPort},
    'matrix': {'port': matrixPort},
  };

  /// The forge role's exact optional inventory variables, omitted for its defaults.
  Map<String, Object> get roleSettings => {
    if (has('forge')) ...{
      'forge_runner_capacity': ?forgeRunnerCapacity,
      'forge_job_cpus': ?forgeJobCpus,
      'forge_job_memory': ?forgeJobMemory,
    },
  };

  /// The public preparation choices saved for retries.
  Map<String, Object> get stored => {
    'people': ?people,
    ...roleSettings,
    'forge_web_port': forgeWebPort,
    'forge_git_port': forgeGitPort,
    'matrix_port': matrixPort,
    'features': List<String>.of(features),
    if (vmPool case final pool?) 'vm_pool': pool.stored,
  };

  /// The features and the pool as a host command's arguments: `--features` always, so none reads as none.
  List<String> get featureArguments => [
    '--features',
    features.join(','),
    if (vmPool case final pool?) ...[
      '--vm-pool-systems',
      pool.systems.join(','),
      '--vm-pool-accounts',
      '${pool.accounts}',
    ],
  ];

  /// The public setup arguments, using the same field names as saved choices.
  List<String> get arguments => [
    for (final entry in stored.entries)
      if (entry.key != 'features' && entry.key != 'vm_pool') ...[
        '--${entry.key.replaceAll('_', '-')}',
        '${entry.value}',
      ],
    ...featureArguments,
  ];

  /// Reads the public preparation options from a host command's arguments; without `--features`, the default ones.
  factory HostPreparationSettings.fromArguments(List<String> arguments) {
    final values = <String, Object>{};
    for (final key in [
      'people',
      'forge_runner_capacity',
      'forge_job_cpus',
      'forge_job_memory',
      'forge_web_port',
      'forge_git_port',
      'matrix_port',
      'features',
      'vm_pool_systems',
      'vm_pool_accounts',
    ]) {
      final option = '--${key.replaceAll('_', '-')}';
      final index = arguments.indexOf(option);
      if (index < 0) continue;
      if (index + 1 >= arguments.length) throw FormatException('Missing $option.');
      final value = arguments[index + 1];
      values[key] = switch (key) {
        'forge_job_memory' => value,
        'features' || 'vm_pool_systems' => value.isEmpty ? <String>[] : value.split(','),
        _ => int.tryParse(value) ?? value,
      };
    }
    final systems = values.remove('vm_pool_systems');
    final accounts = values.remove('vm_pool_accounts');
    if (systems != null || accounts != null) values['vm_pool'] = {'systems': ?systems, 'accounts': ?accounts};
    return HostPreparationSettings.read({'features': HostPreparationSettings.defaultFeatures, ...values});
  }

  /// Reads optional limits without accepting coercions or shell syntax.
  ///
  /// A record saved before features were named holds `forge` (absent: on) and `kvm` (absent: off) instead; it is
  /// read as `matrix` and `filter`, with `forge` where the forge was on and `kvm` where both were.
  factory HostPreparationSettings.read(Object? value) {
    if (value is! Map) throw const FormatException('Invalid server preparation settings.');
    int? number(String key) {
      final item = value[key];
      if (item != null && item is! int) throw FormatException('Invalid $key.');
      return item as int?;
    }

    final people = value['people'];
    if (people != null && people is! int) throw const FormatException(_wrongPeople);
    final memory = value['forge_job_memory'];
    if (memory != null && memory is! String) throw const FormatException('Invalid job memory.');
    bool choice(String key, {required bool otherwise}) {
      final item = value[key];
      if (item != null && item is! bool) throw FormatException('Invalid $key.');
      return item as bool? ?? otherwise;
    }

    final List<String> features;
    if (value['features'] case final named?) {
      if (named is! List || named.any((feature) => feature is! String)) {
        throw const FormatException('Invalid features.');
      }
      features = List.unmodifiable(named.cast<String>());
    } else {
      final forge = choice('forge', otherwise: true);
      final kvm = choice('kvm', otherwise: false);
      features = List.unmodifiable(['matrix', if (forge) 'forge', if (forge && kvm) 'kvm', 'filter']);
    }
    final pool = value['vm_pool'];
    final result = HostPreparationSettings(
      features: features,
      vmPool: pool == null ? null : VmPool.read(pool),
      people: people as int?,
      forgeRunnerCapacity: number('forge_runner_capacity'),
      forgeJobCpus: number('forge_job_cpus'),
      forgeJobMemory: memory as String?,
      forgeWebPort: number('forge_web_port') ?? 3000,
      forgeGitPort: number('forge_git_port') ?? 3001,
      matrixPort: number('matrix_port') ?? 8448,
    );
    result.check();
    return result;
  }
}

/// The separate-terminal bootstrap instruction; the interface never runs it.
String hostRootBootstrapCommand(String publicKey) {
  checkedEd25519(publicKey);
  return "sudo install -d -m 700 /root/.ssh && printf '%s\\n' '$publicKey' | "
      'sudo tee /root/.ssh/authorized_keys >/dev/null && sudo chmod 600 /root/.ssh/authorized_keys';
}
