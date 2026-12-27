import 'package:porelo_contracts_daemon/machine.dart' as contract;

import 'wire.dart';

/// Which installation a machine has.
enum InstallationKind {
  /// Porelo from its package alone: what most features need is not set up.
  minimal,

  /// Set up as a computer of one's own: a laptop, a WSL distribution, a VM.
  local,

  /// Set up as a host that serves remote people.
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

  /// Some of its parts are there: after a run that stopped halfway, which one is [Feature.stopped], or because they
  /// stood there before Porelo.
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
  factory FeatureHolder.from(contract.FeatureHolder said) => FeatureHolder(
    holder: wireOptional(said.holder),
    user: wireOptional(said.user),
    pid: said.pid,
    since: wireOptional(said.since),
    why: wireOptional(said.why),
    comm: wireOptional(said.comm?.value),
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

  /// Who uses the feature, in one line: the program with its account and process, and its reason where it gave one.
  String get words {
    final program = holder ?? comm;
    if (program == null) {
      return pid == null
          ? 'In use by a program that is not named'
          : 'In use by a program that process $pid started before it ended';
    }
    return [
      'In use by $program',
      if (user != null) ', account $user',
      if (pid != null) ' (process $pid)',
      if (why != null) ': $why',
    ].join();
  }
}

/// One feature of a machine: the Matrix homeserver, the forge, KVM, the VM pool, the message filter or gVisor.
class Feature {
  /// Constructor taking every field.
  const Feature({
    required this.name,
    required this.state,
    this.stopped,
    this.reason,
    this.before = false,
    this.missing = const [],
    this.holders = const [],
  });

  /// Reads one from a reply, refusing a state this build does not know and one that does not say whose it is.
  factory Feature.from(contract.InstalledFeature said) {
    final name = said.name;
    final state = FeatureState.values.where((each) => each.name == said.state).firstOrNull;
    if (state == null) {
      throw FormatException('The feature $name came in a state this window does not know: "${said.state}".');
    }
    final stopped = wireOptional(said.stopped);
    // A partial feature with no stopped run is one Porelo set nothing up in yet.
    if (state == FeatureState.partial && stopped != null && stopped != 'installing' && stopped != 'removing') {
      throw FormatException(
        'The feature $name came partial, stopped while "$stopped", which this window does not know.',
      );
    }
    return Feature(
      name: name,
      state: state,
      stopped: state == FeatureState.partial ? stopped : null,
      reason: wireOptional(said.reason),
      before: said.before,
      missing: said.missing,
      holders: said.holders.map(FeatureHolder.from).toList(),
    );
  }

  /// The feature's name as the installation entry takes it: `matrix`, `forge`, `kvm`, `vm-pool`, `filter` or
  /// `gvisor`.
  final String name;

  /// How it stands.
  final FeatureState state;

  /// For a partial feature, the run that stopped halfway: `installing` or `removing`; null where Porelo set
  /// nothing up in it yet.
  final String? stopped;

  /// For an unread feature, why it was not read.
  final String? reason;

  /// Whether every part of it stood on the machine before Porelo, which then never takes it out.
  final bool before;

  /// For a partial feature, the parts that are not there, in words to show.
  final List<String> missing;

  /// Every program that holds it now.
  final List<FeatureHolder> holders;
}

/// What is installed on one machine, as porelo reads it from the installation and the holders' records.
class Installation {
  /// Constructor taking both.
  const Installation({required this.kind, required this.features});

  /// Reads one from a reply, refusing a kind this build does not know.
  factory Installation.from(contract.InstallationAnswer said) {
    final kind = InstallationKind.values.where((each) => each.name == said.kind).firstOrNull;
    if (kind == null) {
      throw FormatException('The installation came as a kind this window does not know: "${said.kind}".');
    }
    return Installation(kind: kind, features: said.features.map(Feature.from).toList());
  }

  /// Which installation it is.
  final InstallationKind kind;

  /// Each feature, in the order porelo gives them.
  final List<Feature> features;
}
