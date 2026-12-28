import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/models.dart' show AdapterInfo, AdapterInstance, CredentialRecord, PoreloFunction;
import '../client/porelo_client.dart' show FeatureNotSupported;
import '../telemetry/apart.dart';
import '../wire/limit_factors.dart';
import '../wire/daemon_exception.dart';
import 'fleet_backend.dart' show FleetBackend, offeredBy;
import 'lost_contact.dart';
import 'quiet_after_dispose.dart';
import 'window_log.dart';

/// A watched machine whose list of work was read, as [ForgeRecords] reaches it.
typedef ForgeMachine = ({String name, Object backend});

/// How a watched machine's forges stand: what was read of them, or why nothing was.
enum KeptStanding {
  /// The machine answered; its forges are the review instances of the answer, which may be none.
  read,

  /// The machine refused to list its adapters, in its words.
  unreadable,

  /// The machine's Porelo is older than its adapters, and cannot list them.
  older,

  /// Nothing was read yet, or the machine could not be reached.
  notReached,
}

/// The forges a watched machine's adapters serve, as its `Adapters` last answered, and how it stands.
@immutable
class KeptForges {
  /// Constructor taking the standing, the forges where they were read, and the words where they were not.
  const KeptForges(
    this.standing, {
    this.forges = const <KeptForge>[],
    this.noForges = const <String>{},
    this.words,
    this.adapters = const <AdapterInfo>[],
  });

  /// Every adapter the machine answered, with what each serves.
  final List<AdapterInfo> adapters;

  /// How it stands.
  final KeptStanding standing;

  /// Each review instance the machine's adapters serve, only where [standing] is [KeptStanding.read].
  final List<KeptForge> forges;

  /// The machine's adapters that serve neither git nor a review, such as a homeserver's: an account there is of no forge.
  final Set<String> noForges;

  /// The machine's words or the window's, where nothing was read.
  final String? words;
}

/// A review instance one of a machine's adapters serves: the forge its tasks reach there.
@immutable
class KeptForge {
  /// Constructor taking the adapter and its instance.
  const KeptForge(this.adapter, this.instance);

  /// The adapter that serves it.
  final String adapter;

  /// The instance, as the machine named it.
  final AdapterInstance instance;

  /// What tells its forge from another, as [forgeHostOf] reads it; null where its address names none.
  String? get host => forgeHostOf(instance.address);

  /// How its tasks read its comments, in words; the machine's silence is said as that, never as a reading.
  String get commentsWords => switch (instance.comments) {
    'TRUSTED' => 'comments trusted',
    'EXTENDED' => 'comments extended',
    '' => 'comments not said',
    final other => 'comments $other',
  };

  /// The review instances among [adapters]: a git instance at the same host is no forge.
  static List<KeptForge> allIn(List<AdapterInfo> adapters) => [
    for (final adapter in adapters)
      for (final instance in adapter.instances)
        if (instance.service == 'review') KeptForge(adapter.adapter, instance),
  ];
}

/// Reads which forges each watched machine's adapters serve, and how their comments are read, from its `Adapters`:
/// once for each connection to it, again on a refresh, and again a minute after it could not be read. A project file
/// on the machine names its forges, and this window writes none of them.
class ForgeRecords extends ChangeNotifier with QuietAfterDispose {
  /// Takes the watched machines whose list of work was read.
  ForgeRecords({required this.machines, this.now = DateTime.now});

  /// The watched machines whose list of work was read.
  final Iterable<ForgeMachine> Function() machines;

  /// The time now.
  final DateTime Function() now;

  /// How long a machine not read is left before it is asked again.
  static const _again = Duration(minutes: 1);

  /// The connection each machine was read through: a machine answering through another connection, one restarted or
  /// upgraded among them, is read again.
  final _read = <String, Object>{};

  /// When a machine last could not be read, so it is asked again only after [_again].
  final _notDone = <String, DateTime>{};

  /// The one look each machine not read waits for, so it is read again by itself once [_again] has passed.
  final _retries = <String, Timer>{};

  /// Sets [machine]'s one retry anew, or takes it away.
  void _retry(String machine, {required bool again}) {
    _retries.remove(machine)?.cancel();
    if (again) _retries[machine] = Timer(pollEvery(_again), apart('forges', look));
  }

  /// The machines a call goes to now, so none is asked twice at once.
  final _asking = <String>{};

  bool _gone = false;

  /// What each watched machine last answered, by name; a machine absent here was not asked yet.
  Map<String, KeptForges> get kept => Map.unmodifiable(_kept);
  final _kept = <String, KeptForges>{};

  void _keep(String machine, KeptForges now) {
    _kept[machine] = now;
    notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    for (final retry in _retries.values) {
      retry.cancel();
    }
    _retries.clear();
    super.dispose();
  }

  /// Asks every watched machine anew, so a project file changed on a machine shows after a refresh.
  void askAgain() {
    if (_gone) return;
    _read.clear();
    _notDone.clear();
    look();
  }

  /// Looks at every watched machine and reads each one not read through its connection yet.
  void look() {
    if (_gone) return;
    final watched = machines().toList();
    // What is kept only of a machine still watched.
    final gone = _kept.keys.where((name) => !watched.any((each) => each.name == name)).toList();
    for (final name in gone) {
      _kept.remove(name);
    }
    // A machine watched again later starts afresh, not behind a failure of before.
    for (final name in {..._retries.keys, ..._notDone.keys, ..._read.keys}) {
      if (watched.any((each) => each.name == name)) continue;
      _retry(name, again: false);
      _notDone.remove(name);
      _read.remove(name);
    }
    if (gone.isNotEmpty) notifyListeners();
    for (final machine in watched) {
      final backend = machine.backend;
      if (backend is! FleetBackend) continue;
      if (_read[machine.name] case final through? when identical(through, backend)) continue;
      if (_notDone[machine.name] case final at? when now().difference(at) < pollEvery(_again)) {
        // A clock set back since the failure has its retry come early: it waits for the rest.
        if (!(_retries[machine.name]?.isActive ?? false)) {
          _retries[machine.name] = Timer(pollEvery(_again) - now().difference(at), apart('forges', look));
        }
        continue;
      }
      if (!_asking.add(machine.name)) continue;
      unawaited(
        _readFrom(machine.name, backend).whenComplete(() {
          _asking.remove(machine.name);
          // The machine may answer through another connection by now: that one is read next.
          look();
        }),
      );
    }
  }

  // A machine taken out and another added under its name meanwhile, or one reached anew, is asked itself.
  bool _stillThrough(String machine, FleetBackend backend) =>
      machines().any((each) => each.name == machine && identical(each.backend, backend));

  Future<void> _readFrom(String machine, FleetBackend backend) async {
    try {
      // A machine without a gate serves no forge.
      final adapters = offeredBy(backend, PoreloFunction.gate) ? await backend.adapters() : const <AdapterInfo>[];
      if (_gone || !_stillThrough(machine, backend)) return;
      _read[machine] = backend;
      _notDone.remove(machine);
      _retry(machine, again: false);
      _keep(
        machine,
        KeptForges(
          KeptStanding.read,
          forges: KeptForge.allIn(adapters),
          adapters: adapters,
          noForges: <String>{
            for (final each in adapters)
              if (each.services.isNotEmpty && !each.services.any((one) => one.name == 'git' || one.name == 'review'))
                each.adapter,
          },
        ),
      );
    } on FeatureNotSupported {
      if (_gone || !_stillThrough(machine, backend)) return;
      // Nothing to read through this connection, and nothing wrong.
      _read[machine] = backend;
      _notDone.remove(machine);
      _retry(machine, again: false);
      _keep(machine, const KeptForges(KeptStanding.older));
    } on DaemonRefusal catch (refusal) {
      if (_gone || !_stillThrough(machine, backend)) return;
      _notDone[machine] = now();
      _retry(machine, again: true);
      _keep(machine, KeptForges(KeptStanding.unreadable, words: '$machine refused to list its adapters: $refusal'));
    } on UnreadableAnswer catch (unread) {
      if (_gone || !_stillThrough(machine, backend)) return;
      _notDone[machine] = now();
      _retry(machine, again: true);
      _keep(machine, KeptForges(KeptStanding.unreadable, words: lostContact(unread, machine)));
    } on Object catch (error) {
      if (_gone || !_stillThrough(machine, backend)) return;
      _notDone[machine] = now();
      _retry(machine, again: true);
      windowLog.warn(
        'The forges of $machine could not be read: $error',
        machine: machine,
        sent: 'The forges of a machine could not be read.',
        error: error,
      );
      _keep(machine, KeptForges(KeptStanding.notReached, words: '$machine was not reached: $error'));
    }
  }
}

/// One machine's forge, as its adapters serve it.
@immutable
class KeptOn {
  /// Constructor taking the machine and the forge it serves.
  const KeptOn(this.machine, this.forge);

  /// The machine's name.
  final String machine;

  /// The forge, as the machine's adapters serve it.
  final KeptForge forge;

  /// How the machine serves it, in words: the adapter, and how its tasks read its comments.
  String get words => '$machine: ${forge.adapter}, ${forge.commentsWords}';
}

/// The forges the machines named in [order] serve, by host in the order first met: only a machine whose answer was
/// read has any here; one not read, unreadable or older serves none that are known.
Map<String, List<KeptOn>> forgesKeptByMachines(Map<String, KeptForges> kept, Iterable<String> order) {
  final byHost = <String, List<KeptOn>>{};
  for (final name in order) {
    final keeps = kept[name];
    if (keeps == null || keeps.standing != KeptStanding.read) continue;
    for (final forge in keeps.forges) {
      if (forge.host case final host?) byHost.putIfAbsent(host, () => <KeptOn>[]).add(KeptOn(name, forge));
    }
  }
  return byHost;
}

/// What tells the forge at [address] from another: its host in lower case, with its port where that is not the scheme's
/// own, and with the scheme where it is not https. A bare host is read as one over https; null where none is named.
String? forgeHostOf(String address) {
  final said = address.trim();
  final uri = Uri.tryParse(said.contains('://') ? said : 'https://$said');
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.hasPort ? '${uri.host.toLowerCase()}:${uri.port}' : uri.host.toLowerCase();
  return uri.scheme == 'https' ? host : '${uri.scheme}://$host';
}

/// One forge of *Central forges*, joined by its address from what the machines' adapters serve and from the accounts
/// the machine shown holds.
@immutable
class CentralForge {
  /// Constructor taking what tells it from another, its address, the machines that serve it and the accounts held.
  const CentralForge({
    required this.host,
    required this.address,
    this.on = const <KeptOn>[],
    this.held = const <CredentialRecord>[],
  });

  /// What tells it from another, as [forgeHostOf] reads it.
  final String host;

  /// Its address, as a machine spells it.
  final String address;

  /// The machines whose adapters serve it, in the order they are listed.
  final List<KeptOn> on;

  /// The person's credentials for it on the machine shown; never with a value.
  final List<CredentialRecord> held;

  /// The one machine its row and its page act on: [shown], the machine shown, where that one serves it or holds an
  /// account of it, else the first that serves it.
  String machineFor(String shown) =>
      held.isNotEmpty || on.isEmpty || on.any((each) => each.machine == shown) ? shown : on.first.machine;
}

/// The kinds of credential git and a forge take; a model's key is none of them.
const _atAForge = <String>{'token', 'ssh-key', 'basic'};

/// Every forge the machines named in [order] serve and [held], the credentials the machine [on] holds, name: one for
/// each address, those served first. Whether an adapter's credentials are for a forge is asked of [on] alone, since an
/// adapter of the same name may serve something else on another machine.
List<CentralForge> centralForges(
  Map<String, KeptForges> kept,
  Iterable<String> order,
  Iterable<CredentialRecord> held, {
  required String on,
}) {
  final served = forgesKeptByMachines(kept, order);
  final noForges = kept[on]?.noForges ?? const <String>{};
  final accounts = <String, List<CredentialRecord>>{};
  for (final each in held) {
    if (each.holder.kind != 'PERSON' || !const ['git', 'review', 'build', 'issues'].any(each.serves)) continue;
    // A record without an exception serves all of its instance, so what the instance is says whether that is a forge.
    if (!_atAForge.contains(each.kind) || noForges.contains(each.instance.adapter)) continue;
    if (forgeHostOf(each.instance.address) case final host?) (accounts[host] ??= <CredentialRecord>[]).add(each);
  }
  // One forge over https and over ssh is one entry: an ssh port says nothing of the forge's own, so a key goes to the
  // forge at its host with no port of its own, else to the only one there. Where several are there with ports of
  // their own, nothing says which it is of, and it stays an entry of its own.
  for (final host in accounts.keys.where((each) => each.startsWith('ssh://')).toList()) {
    final at = Uri.parse(host);
    final there = <String>{...served.keys, ...accounts.keys}
        .where(
          (each) =>
              !each.startsWith('ssh://') && Uri.parse(each.contains('://') ? each : 'https://$each').host == at.host,
        )
        .toSet();
    final to = !at.hasPort && there.contains(at.host)
        ? at.host
        : there.length == 1
        ? there.single
        : null;
    if (to != null) (accounts[to] ??= <CredentialRecord>[]).addAll(accounts.remove(host)!);
  }
  return <CentralForge>[
    for (final host in <String>{...served.keys, ...accounts.keys})
      CentralForge(
        host: host,
        address: served[host]?.first.forge.instance.address ?? accounts[host]!.first.instance.address,
        on: served[host] ?? const <KeptOn>[],
        held: accounts[host] ?? const <CredentialRecord>[],
      ),
  ];
}

/// The watched machines among [watched] whose forges are not known: not asked yet, not reached, unreadable or older.
List<String> machinesNotRead(Map<String, KeptForges> kept, Iterable<String> watched) => [
  for (final name in watched)
    if (kept[name]?.standing != KeptStanding.read) name,
];
