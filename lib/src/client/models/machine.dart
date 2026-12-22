import 'package:porelo_contracts_daemon/machine.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;

import 'contract_capabilities.dart';

/// One thing outside Porelo that a task depends on.
///
/// **Each of these fails far from its cause.** Without `nft` a container comes up with no ruleset;
/// without `nsenter` a clearance decision cannot reach a running task. Today a person learns about
/// them by starting work and watching it behave strangely.
class Probe {
  /// What is being reported, as an operator would name it.
  final String name;

  /// `OK`, `DEGRADED`, `MISSING` or `UNKNOWN` — a string rather than a type, by the rule that
  /// covers every other value here: one added later must render rather than throw.
  final String state;

  /// What was found, in one line.
  final String detail;

  /// The single next action.
  ///
  /// **Empty only when [state] is `OK`.** A probe that fails and names nothing to do about it
  /// cannot be constructed on the Porelo side, so this can be rendered without checking.
  final String action;

  /// Constructor taking every field.
  const Probe({required this.name, required this.state, required this.detail, required this.action});

  /// Reads one from a reply.
  factory Probe.from(contract.Probe said) =>
      Probe(name: said.name, state: said.state, detail: said.detail, action: said.action);

  /// Whether this one stops the machine running tasks at all.
  bool get stopsIt => state == 'MISSING';

  /// Whether it is fine.
  bool get fine => state == 'OK';

  /// Words for a person, unrecognized states included.
  String get label => switch (state) {
    'OK' => 'fine',
    'DEGRADED' => 'works, but not as well as it should',
    'MISSING' => 'missing',
    // **Its own answer, never the good case.** A probe that guesses well is indistinguishable
    // from one that works, so this says so instead of rounding up.
    'UNKNOWN' => 'could not be established',
    _ => state.toLowerCase().replaceAll('_', ' '),
  };
}

/// Whether a machine can actually run a task, and what it is short of.
class Health {
  /// Everything that was probed, in the order it came.
  final List<Probe> probes;

  /// Whether the machine can run tasks.
  ///
  /// **Never re-derived here.** It is false exactly when something is `MISSING`, and it is the
  /// same rule the CLI exits non-zero on — so the two cannot come to different conclusions about
  /// one machine. `DEGRADED` and `UNKNOWN` leave it true: the machine runs tasks, and the probes
  /// say how well.
  final bool ready;

  /// Constructor taking both.
  const Health({required this.probes, required this.ready});

  /// Reads one from a reply.
  factory Health.from(contract.DoctorAnswer said) =>
      Health(probes: said.probes.map(Probe.from).toList(), ready: said.ready);

  /// What is not fine, which is what a person came to read.
  List<Probe> get worthReading => probes.where((probe) => !probe.fine).toList();

  /// Whether it runs tasks but has something worth knowing about.
  bool get readyWithCaveats => ready && worthReading.isNotEmpty;
}

/// What a backend says it is.
class ServiceInfo {
  /// Product name.
  final String product;

  /// Build version. **Show it; never gate a feature on it.**
  final String version;

  /// Who publishes it.
  final String vendor;

  /// The names of the contracts it serves, in the order it gives them.
  final List<String> contracts;

  /// What it offers and what it protects a task with.
  final ContractCapabilities capabilities;

  /// Constructor taking every field.
  const ServiceInfo({
    required this.product,
    required this.version,
    required this.vendor,
    required this.contracts,
    required this.capabilities,
  });

  /// Reads one from what `Info` and `Describe` answered.
  factory ServiceInfo.from(contract.InfoAnswer said, ContractCapabilities described) => ServiceInfo(
    product: said.product,
    version: said.version,
    vendor: said.vendor,
    contracts: [for (final each in said.contracts) each.contract],
    capabilities: described,
  );
}
