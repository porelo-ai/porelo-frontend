import 'wire.dart';

/// Which installation a machine has.
enum InstallationKind {
  /// Porelo from its package alone: no feature is installed, and chat and plans need the full installation.
  minimal,

  /// The full installation on a computer where a person works: a laptop, a WSL distribution, a VM.
  local,

  /// The full installation on a host that serves remote people.
  host,
}

/// How one feature stands on a machine.
enum FeatureState {
  /// Installed whole.
  installed,

  /// Not installed.
  absent,

  /// A run is installing it now.
  installing,

  /// A run is taking it out now.
  removing,

  /// A run that installed or took it out stopped halfway; which one is [Feature.stopped].
  partial,

  /// Not read: whether it is there is not known, which is never the same as absent.
  unread,
}

/// One program that holds a feature, as `porelo feature holders --json` gives it; a feature is not removed while one
/// holds it.
class FeatureHolder {
  /// Constructor taking every field.
  const FeatureHolder({this.holder, this.user, this.pid, this.since, this.why, this.comm});

  /// Reads one from a reply.
  factory FeatureHolder.from(Map<String, dynamic> map) => FeatureHolder(
    holder: wireOptional(map, 'holder'),
    user: wireOptional(map, 'user'),
    pid: map['pid'] is num ? (map['pid'] as num).toInt() : null,
    since: wireOptional(map, 'since'),
    why: wireOptional(map, 'why'),
    comm: wireOptional(map, 'comm'),
  );

  /// Which program holds it, as its record names it; null for a process that holds the lock with no record.
  final String? holder;

  /// The account it runs as; null once its process has ended.
  final String? user;

  /// Its process.
  final int? pid;

  /// When it took the feature, as its record says.
  final String? since;

  /// Why it holds the feature, as its record says.
  final String? why;

  /// The program name of a process that holds the lock with no record.
  final String? comm;

  /// The holder in one line: its record's name and reason, a program that gave none, or a bare process.
  String get words {
    final account = user == null ? '' : ' ($user)';
    if (holder case final named?) return '$named$account: ${why ?? 'gave no reason'}';
    final process = pid == null ? 'a process' : 'process $pid';
    if (comm case final program?) return '$program$account, $process: gave no reason';
    return '$process, which has ended: its lock was kept by a child';
  }
}

/// One feature of a machine: the Matrix homeserver, the forge, KVM, the VM pool or the message filter.
class Feature {
  /// Constructor taking every field.
  const Feature({required this.name, required this.state, this.stopped, this.reason, this.holders = const []});

  /// Reads one from a reply, refusing a state this build does not know.
  factory Feature.from(Map<String, dynamic> map) {
    final name = wireString(map, 'name');
    final said = wireString(map, 'state');
    final state = FeatureState.values.where((each) => each.name == said).firstOrNull;
    if (state == null) throw FormatException('The feature $name came in a state this window does not know: "$said".');
    final stopped = wireOptional(map, 'stopped');
    // A partial feature with no stopped run is a package the package database holds half installed.
    if (state == FeatureState.partial && stopped != null && stopped != 'installing' && stopped != 'removing') {
      throw FormatException(
        'The feature $name came partial, stopped while "$stopped", which this window does not know.',
      );
    }
    return Feature(
      name: name,
      state: state,
      stopped: state == FeatureState.partial ? stopped : null,
      reason: wireOptional(map, 'reason'),
      holders: wireList(map, 'holders').map(FeatureHolder.from).toList(),
    );
  }

  /// The feature's name as the installation entry takes it: `matrix`, `forge`, `kvm`, `vm-pool` or `filter`.
  final String name;

  /// How it stands.
  final FeatureState state;

  /// For a partial feature, the run that stopped halfway: `installing` or `removing`; null where the feature's package
  /// stands half installed in the package database.
  final String? stopped;

  /// For an unread feature, why it was not read.
  final String? reason;

  /// Every program that holds it now.
  final List<FeatureHolder> holders;
}

/// What is installed on one machine, as porelo reads it from the installation and the holders' records.
class Installation {
  /// Constructor taking both.
  const Installation({required this.kind, required this.features, this.step, this.command});

  /// Reads one from a reply, refusing a kind this build does not know, and a minimal one that does not say its step.
  factory Installation.from(Map<String, dynamic> map) {
    final said = wireString(map, 'kind');
    final kind = InstallationKind.values.where((each) => each.name == said).firstOrNull;
    if (kind == null) throw FormatException('The installation came as a kind this window does not know: "$said".');
    final step = wireOptional(map, 'step');
    final command = wireOptional(map, 'command');
    final minimal = kind == InstallationKind.minimal;
    if (minimal && (step == null || step.trim().isEmpty || command == null || command.trim().isEmpty)) {
      throw const FormatException('The minimal installation came without its step to the full one.');
    }
    if (!minimal && (step != null || command != null)) {
      throw FormatException('The $said installation came with a step to the full one, which only a minimal one has.');
    }
    return Installation(
      kind: kind,
      features: wireList(map, 'features').map(Feature.from).toList(),
      step: step,
      command: command,
    );
  }

  /// Which installation it is.
  final InstallationKind kind;

  /// Each feature, in the order porelo gives them.
  final List<Feature> features;

  /// For a minimal installation, porelo's sentence naming the step to the full one; null for the others.
  final String? step;

  /// For a minimal installation, the console command porelo names for that step; null for the others.
  final String? command;
}
