/// Which server carries which work: the rule of porelo-host's page *Which server for what*, so both name the same size
/// for the same work.
library;

import 'dart:math' as math;

/// What is built on the server, with the memory counted for one build at a time.
enum BuildKind {
  /// Java on the JVM.
  java(3),

  /// Java compiled to a native image: a larger one and the Maven beside it.
  nativeImage(5),

  /// JavaScript or TypeScript.
  script(3),

  /// Anything else, which nobody measured and which counts as [java].
  other(3, measured: false);

  const BuildKind(this.countedGb, {this.measured = true});

  /// The memory counted for one build at a time, in GB.
  final double countedGb;

  /// Whether that rests on a measurement.
  final bool measured;
}

/// A size of server to rent.
enum ServerSize {
  /// The smallest.
  s('S', cpus: 4, memoryGb: 16, diskGb: 150, sharedGb: 11.4, sharedWithForgejoGb: 1.6),

  /// Twice the CPUs and memory of [s].
  m('M', cpus: 8, memoryGb: 32, diskGb: 200, sharedGb: 26.6, sharedWithForgejoGb: 9.2),

  /// Twice the CPUs and memory of [m].
  l('L', cpus: 16, memoryGb: 64, diskGb: 300, sharedGb: 57, sharedWithForgejoGb: 38),

  /// Twice the CPUs and memory of [l].
  xl('XL', cpus: 32, memoryGb: 128, diskGb: 600, sharedGb: 117.8, sharedWithForgejoGb: 98.8),

  /// The largest.
  xxl('XXL', cpus: 64, memoryGb: 256, diskGb: 1000, sharedGb: 239.4, sharedWithForgejoGb: 220.4);

  const ServerSize(
    this.label, {
    required this.cpus,
    required this.memoryGb,
    required this.diskGb,
    required this.sharedGb,
    required this.sharedWithForgejoGb,
  });

  /// What it is called.
  final String label;

  /// Its CPUs.
  final int cpus;

  /// Its memory.
  final int memoryGb;

  /// Its disk.
  final int diskGb;

  /// The part of its memory `porelo-host up` divides evenly among the people and the VMs, without Forgejo.
  final double sharedGb;

  /// The same part where Forgejo runs too.
  final double sharedWithForgejoGb;
}

/// What of the work a smaller size does not carry.
enum SizeReason {
  /// The sum of its memory is too small.
  memory,

  /// Each person's share of its memory is too small.
  sharePerPerson,

  /// The share of its memory for all VMs is too small.
  shareOfVms,

  /// It has too few CPUs.
  cpus,

  /// Its disk is too small.
  disk,
}

/// Why a server is of the kind it is, which decides that kind.
enum ServerReason {
  /// VMs need a physical server.
  vms,

  /// The largest size is a physical server.
  largest,

  /// A native image keeps every CPU busy.
  nativeImage,

  /// Several builds at once, Forgejo's own among them, keep the CPUs busy.
  severalBuilds,

  /// One build at a time does well on shared CPUs.
  oneBuild,
}

/// The work a server is to carry, and what the rule makes of it.
class ServerWork {
  /// Constructor taking the work; [builds] null while the person has not set them.
  const ServerWork({
    this.people = 1,
    this.agents = 1,
    this._builds,
    this.vms = 0,
    this.kind = BuildKind.java,
    this.forgejo = false,
  });

  /// The memory of the server itself.
  static const serverGb = 4.0;

  /// The memory of each person.
  static const personGb = 0.5;

  /// The memory of each agent.
  static const agentGb = 0.5;

  /// The memory of Forgejo with two builds of its own.
  static const forgejoGb = 11.25;

  /// The memory given to each VM.
  static const vmGb = 8;

  /// The memory of each VM, with what running it takes.
  static const runningVmGb = vmGb + 0.25;

  /// What is added to the memory.
  static const _reserve = 1.06;

  /// A share divided in binary fractions may miss its own figure by this much.
  static const _rounding = 1e-9;

  /// The people who work on it.
  final int people;

  /// The agents of all of them at the same time.
  final int agents;

  final int? _builds;

  /// The VMs on it.
  final int vms;

  /// What is built.
  final BuildKind kind;

  /// Whether Forgejo runs on it and builds.
  final bool forgejo;

  /// The builds at the same time: a third of the agents until the person sets them.
  int get builds => _builds ?? (agents / 3).ceil();

  /// The CPUs it needs.
  int get cpus => 2 * builds + 2 * vms + (forgejo ? 4 : 0);

  /// The memory of the server and its people.
  double get systemGb => serverGb + personGb * people;

  /// The memory of all agents.
  double get agentsGb => agentGb * agents;

  /// The memory of all builds.
  double get buildsGb => kind.countedGb * builds;

  /// The memory of all VMs.
  double get vmsGb => runningVmGb * vms;

  /// The memory it needs.
  double get memoryGb => (systemGb + agentsGb + buildsGb + vmsGb + (forgejo ? forgejoGb : 0)) * _reserve;

  /// The disk it needs.
  int get diskGb => 60 + 10 * agents + 40 * vms + (forgejo ? 40 : 0);

  /// The smallest size that carries it; null where more is needed than one size carries.
  ServerSize? get size => ServerSize.values.where((size) => _holds(size) && _sharesHold(size)).firstOrNull;

  /// What the next smaller size, or with no [size] the largest one, does not carry; null for the smallest size.
  SizeReason? get sizeReason {
    final size = this.size;
    if (size == ServerSize.s) return null;
    final smaller = size == null ? ServerSize.xxl : ServerSize.values[size.index - 1];
    if (memoryGb > smaller.memoryGb) return SizeReason.memory;
    if (cpus > smaller.cpus) return SizeReason.cpus;
    if (diskGb > smaller.diskGb) return SizeReason.disk;
    return _shareGb(smaller) + _rounding < _personNeedsGb ? SizeReason.sharePerPerson : SizeReason.shareOfVms;
  }

  /// Why its server is of the kind it is.
  ServerReason get reason {
    if (vms > 0) return ServerReason.vms;
    if (size == ServerSize.xxl) return ServerReason.largest;
    if (kind == BuildKind.nativeImage) return ServerReason.nativeImage;
    return forgejo || builds > 1 ? ServerReason.severalBuilds : ServerReason.oneBuild;
  }

  bool _holds(ServerSize size) => cpus <= size.cpus && memoryGb <= size.memoryGb && diskGb <= size.diskGb;

  bool _sharesHold(ServerSize size) => math.max(_personNeedsGb, vmsGb) <= _shareGb(size) + _rounding;

  // An agent or a build is one person's and cannot be shared out, so each has room for whole ones.
  double get _personNeedsGb =>
      personGb + agentGb * (agents / people).ceil() + kind.countedGb * (builds / people).ceil();

  /// The share of one person; the VMs together get as much.
  double _shareGb(ServerSize size) =>
      (forgejo ? size.sharedWithForgejoGb : size.sharedGb) / (people + (vms > 0 ? 1 : 0));
}
