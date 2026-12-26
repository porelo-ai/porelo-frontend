import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:porelo_frontend/client.dart' show RelayAdmission, RelayPlace, RelayUse;

import '../wire/limit_factors.dart';

/// A service of a host's card that the window carries a loopback port to, named by the role the host maps to its one
/// fixed socket: the host's relay command takes the role alone, never a path.
enum CarriedRole {
  /// The forge's web interface.
  forgeWeb('forge-web'),

  /// The forge's Git transport.
  forgeGit('forge-git'),

  /// The homeserver's client interface.
  homeserver('homeserver');

  const CarriedRole(this.word);

  /// The word the host's relay command takes.
  final String word;
}

/// Binds one listener of the window's own, for a test to stand in.
typedef BindLoopback = Future<RawServerSocket> Function(InternetAddress address, int port);

/// A port the window could not hold for a card, named with its family.
class CarrierRefused implements Exception {
  /// Constructor taking the port, its address and what the system said.
  const CarrierRefused(this.port, this.address, this.said);

  /// The port that could not be held.
  final int port;

  /// The loopback address it was bound on.
  final InternetAddress address;

  /// What the system said.
  final String said;

  /// The sentence for the person.
  String get message =>
      'Local port $port on ${address.address} is held by another program, so this computer cannot carry the '
      "host's connection on it: $said";

  @override
  String toString() => message;
}

/// What every carrier of the window may spend together, and each alone: the person's key is used once for each
/// connection carried, so they are bounded.
///
/// A card's daemon is reached over ssh children of the window too, in places of its own ([daemonOf]): one for each
/// watch and each thing it follows, and [daemonCalls] for everything else, which wait for a place in turn instead of
/// being refused. The cap of all counts only what comes in bursts - the daemon's calls and streams that end beside the
/// carried connections and the readiness probe; the watches and follows are as many as the person set up and opened,
/// and a card never waits for them.
///
/// The relays of a block to the services of a host over ssh have places of their own too ([servicesOf]), [perCard] for
/// each host, and whatever an ssh child is for, its login first waits for one of the host's [loginsOf]. A relay that
/// waits ready gives its place to whoever asks for one.
class CarrierBudget {
  /// Constructor taking the bounds, and the clock a test stands in for.
  CarrierBudget({
    this.perCard = 16,
    this.inAll = 48,
    this.daemonCalls = 4,
    this.serviceStreams = 12,
    this.loginsAtOnce = 4,
    this.login = const Duration(seconds: 10),
    int ready = 0,
    this.startsPerSecond = 8,
    this.bufferedBytes = 256 * 1024,
    this.handshake = const Duration(seconds: 30),
    this.stalled = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : now = now ?? DateTime.now,
       ready = ValueNotifier(ready) {
    // A stream never takes the pool's last place, so a pool of one would admit none.
    if (daemonCalls < 2) throw ArgumentError.value(daemonCalls, 'daemonCalls', 'must be at least 2');
  }

  /// The budget every card of this window shares.
  static final window = CarrierBudget(ready: readyByDefault);

  /// How many relays wait ready for each service where the person chose nothing.
  static const readyByDefault = 2;

  /// The most relays that may wait ready for each service: no more logins to one host are under way at a time.
  static const mostReady = 4;

  /// About how much memory each one that waits takes on the machine it leads to, in MB, as measured there.
  static const megabytesEach = 27;

  /// How many relays wait ready for each service, their login done and nothing asked; a change holds at once.
  final ValueNotifier<int> ready;

  /// The most relays to one host's services that carry a stream: the other places are kept for calls.
  final int serviceStreams;

  /// The most logins to one host under way at a time: its sshd refuses some once ten wait.
  final int loginsAtOnce;

  /// How long one login may take, from its ssh's start.
  final Duration login;

  /// The most connections, pending and carried, of one card's services.
  final int perCard;

  /// The most connections to one card's daemon besides its watches; a stream holds one of them but never the last.
  final int daemonCalls;

  /// The most connections, pending and carried, of every card together.
  final int inAll;

  /// The most connections one card starts in any second.
  final int startsPerSecond;

  /// The most bytes one direction of a connection holds before it stops reading.
  final int bufferedBytes;

  /// How long a connection's ssh is given to say its first byte.
  final Duration handshake;

  /// How long a connection's ssh is given to take what the client sent once its bound is full; while it is waited for,
  /// the client is not read, so not even its end is seen.
  final Duration stalled;

  /// The clock the rate is read on.
  final DateTime Function() now;

  int _held = 0;

  /// How many places of all the streams hold, the daemons' that end and the services' together: never the last one,
  /// which is kept for what ends by itself.
  int _long = 0;

  /// The relays that hold a place of their card or host and wait for one of all, in the order they asked.
  final List<_Waiting> _waiting = [];

  /// The places of the relays that wait ready.
  final List<ServicePlace> _spares = [];

  /// Takes a place under [inAll] for one more ssh child of the window, or answers false when every place is taken.
  bool take() {
    if (!_hasRoom()) return false;
    _held++;
    return true;
  }

  /// Gives back a place [take] took, once its child has exited.
  void giveBack() {
    _held--;
    _admitWaiting();
  }

  /// Gives each relay waiting, in turn, a place of all it may take now.
  void _admitWaiting() {
    for (final ask in [..._waiting]) {
      if (!ask.mayRun || !_hasRoom()) continue;
      if (!_waiting.remove(ask)) continue;
      _held++;
      ask.admitted();
    }
  }

  /// Whether a place of all is free, once relays that wait ready gave way for it.
  bool _hasRoom() {
    while (_held >= inAll) {
      if (!_yieldOne()) return false;
    }
    return true;
  }

  /// Ends the newest relay that waits ready, of [host] alone where it is given, its place free at once; false where
  /// none waits.
  bool _yieldOne({ServiceRelays? host}) {
    final spare = _spares.where((each) => host == null || identical(each._relays, host)).lastOrNull;
    if (spare == null) return false;
    final giveWay = spare._giveWay!;
    spare._free();
    giveWay();
    return true;
  }

  final Map<String, ServiceRelays> _services = {};

  /// The places of the relays to the services of [host], the same for every connection to one of them.
  ServiceRelays servicesOf(String host) => _services[host] ??= ServiceRelays._(this);

  final Map<String, LoginPlaces> _logins = {};

  /// The places of the logins to [host], whatever they are for.
  LoginPlaces loginsOf(String host) => _logins[host] ??= LoginPlaces._(loginsAtOnce);

  final Map<String, DaemonRelays> _daemons = {};

  /// The places of the daemon of the card named [card], the same for every connection to it.
  DaemonRelays daemonOf(String card) => _daemons[card] ??= DaemonRelays._(this);
}

/// A relay that waits for a place under the cap of all.
abstract interface class _Waiting {
  /// Whether it may run now, whatever is free.
  bool get mayRun;

  /// It took one, and runs.
  void admitted();
}

/// The logins to one host under way at a time, [most] at most: the others wait in turn. One for a relay that is to wait
/// ready comes behind every other, and is given up for one.
class LoginPlaces {
  LoginPlaces._(this.most);

  /// The most under way at a time.
  final int most;

  final _held = <_LoginAsk>[];
  final _asks = <_LoginAsk>[];

  /// Waits for a place, or answers null once [abandoned] completed before one was given. One that may be given up names
  /// [giveWay], told once somebody else waits; its place is free once it left it.
  Future<RelayPlace?> enter({Future<void>? abandoned, void Function()? giveWay}) {
    final ask = _LoginAsk(this, giveWay);
    _asks.add(ask);
    _admitWaiting();
    void leave(Object? _) {
      if (_asks.remove(ask)) ask.answer.complete(null);
    }

    abandoned?.then<void>(leave, onError: leave);
    return ask.answer.future;
  }

  void _admitWaiting() {
    while (_held.length < most && _asks.isNotEmpty) {
      final next = _asks.firstWhere((each) => !each.spare, orElse: () => _asks.first);
      _asks.remove(next);
      _held.add(next);
      next.answer.complete(next);
    }
    var wanted = _asks.where((each) => !each.spare).length - _held.where((each) => each.leaving).length;
    for (final each in _held.reversed.toList()) {
      if (wanted <= 0) return;
      if (!each.spare || each.leaving) continue;
      each.leaving = true;
      wanted--;
      each.giveWay!();
    }
  }
}

class _LoginAsk implements RelayPlace {
  _LoginAsk(this.places, this.giveWay);

  final LoginPlaces places;
  final void Function()? giveWay;
  final answer = Completer<RelayPlace?>();
  bool leaving = false;

  bool get spare => giveWay != null;

  @override
  void leave() {
    if (places._held.remove(this)) places._admitWaiting();
  }
}

/// The places of the relays to one host's services, [CarrierBudget.perCard] at most: one more waits in turn, for a
/// place of its host and then for one of all.
class ServiceRelays {
  ServiceRelays._(this.budget);

  /// The budget whose cap of all it counts under.
  final CarrierBudget budget;

  int _held = 0;
  int _streams = 0;
  final _asks = <_ServiceAsk>[];

  /// Waits for a place, or answers null once [abandoned] completed before one was given.
  Future<ServicePlace?> enter({Future<void>? abandoned}) {
    final ask = _ServiceAsk(this);
    _asks.add(ask);
    _admitWaiting();
    void leave(Object? _) => _abandon(ask);
    abandoned?.then<void>(leave, onError: leave);
    return ask.answer.future;
  }

  /// A place for a relay that is to wait ready, or null where there is no room to spare: it is never waited for, and
  /// leaves a host's worth of places of all free. [giveWay] ends the relay once somebody else needs the place.
  ServicePlace? spare(void Function() giveWay) {
    if (_held >= budget.perCard || _asks.isNotEmpty || budget._waiting.isNotEmpty) return null;
    if (budget._held >= budget.inAll - budget.perCard) return null;
    _held++;
    budget._held++;
    final place = ServicePlace._(this, giveWay);
    budget._spares.add(place);
    return place;
  }

  void _admitWaiting() {
    while (_asks.isNotEmpty && (_held < budget.perCard || budget._yieldOne(host: this))) {
      _held++;
      budget._waiting.add(_asks.removeAt(0));
    }
    budget._admitWaiting();
  }

  void _abandon(_ServiceAsk ask) {
    if (ask.answer.isCompleted) return;
    if (!_asks.remove(ask)) {
      budget._waiting.remove(ask);
      _held--;
    }
    ask.answer.complete(null);
    _admitWaiting();
  }
}

class _ServiceAsk implements _Waiting {
  _ServiceAsk(this.relays);

  final ServiceRelays relays;
  final answer = Completer<ServicePlace?>();

  @override
  bool get mayRun => true;

  @override
  void admitted() => answer.complete(ServicePlace._(relays, null));
}

/// The place of one relay to a host's service.
class ServicePlace implements RelayPlace {
  ServicePlace._(this._relays, this._giveWay);

  final ServiceRelays _relays;
  void Function()? _giveWay;
  bool _holding = true;
  bool _stream = false;

  /// The relay waited ready and is in use now: its place is no longer taken from it.
  void keep() {
    _giveWay = null;
    _relays.budget._spares.remove(this);
  }

  /// Counts its relay as one that carries a stream, or answers false where no more of them may: the places left are for
  /// calls.
  bool staysOpen() {
    if (_stream || !_holding) return true;
    final budget = _relays.budget;
    if (_relays._streams >= budget.serviceStreams || budget._long >= budget.inAll - 1) return false;
    _relays._streams++;
    budget._long++;
    return _stream = true;
  }

  void _free() {
    _holding = false;
    keep();
    _relays._held--;
    _relays.budget._held--;
    if (!_stream) return;
    _relays._streams--;
    _relays.budget._long--;
  }

  @override
  void leave() {
    if (!_holding) return;
    _free();
    _relays._admitWaiting();
  }
}

/// The places of one card's daemon relays: one for each watch, held for as long as it runs, one for each log or
/// project the window follows, and a pool of [CarrierBudget.daemonCalls] for every other connection, whose streams
/// never take its last place.
///
/// A watch or a follow is admitted at once, outside the cap of all. Any other relay first waits for a place of its card,
/// then for one of all; both are waited for in turn and never refused.
class DaemonRelays implements RelayAdmission {
  DaemonRelays._(this.budget);

  /// The budget whose cap of all it counts under.
  final CarrierBudget budget;

  final Set<String> _watches = {};
  int _calls = 0;
  int _streams = 0;
  final List<_Ask> _asks = [];

  @override
  Future<RelayPlace?> enter(RelayUse use, {Future<void>? abandoned}) {
    final ask = _Ask(this, use);
    _asks.add(ask);
    _admitWaiting();
    abandoned?.then<void>((_) => _abandon(ask), onError: (Object _) => _abandon(ask));
    return ask.answer.future;
  }

  /// Gives each relay waiting, in turn, a place of the card it may take now, and has it wait for one of all.
  void _admitWaiting() {
    for (final ask in [..._asks]) {
      final watch = ask.use.watch;
      if (ask.use.follows) {
        // One place for each thing the window follows, outside the cap of all.
        _asks.remove(ask);
        ask.admitted();
        continue;
      } else if (watch != null) {
        if (_watches.contains(watch)) continue;
        _watches.add(watch);
        _asks.remove(ask);
        ask.admitted();
        continue;
      }
      if (_calls >= budget.daemonCalls) continue;
      if (ask.use.long && _streams >= budget.daemonCalls - 1) continue;
      _calls++;
      if (ask.use.long) _streams++;
      _asks.remove(ask);
      budget._waiting.add(ask);
    }
    budget._admitWaiting();
  }

  void _giveBackCardPlace(_Ask ask) {
    final watch = ask.use.watch;
    if (ask.use.follows) return;
    if (watch != null) {
      _watches.remove(watch);
    } else {
      _calls--;
      if (ask.use.long) _streams--;
    }
  }

  /// A relay no longer wanted while it waits: it is never admitted, and the card's place it held is given back.
  void _abandon(_Ask ask) {
    if (ask.answer.isCompleted) return;
    if (!_asks.remove(ask)) {
      budget._waiting.remove(ask);
      _giveBackCardPlace(ask);
    }
    ask.answer.complete(null);
    _admitWaiting();
  }
}

/// One relay's wait for its places, and then the places it holds.
class _Ask implements _Waiting, RelayPlace {
  _Ask(this.relays, this.use);

  final DaemonRelays relays;
  final RelayUse use;
  final answer = Completer<RelayPlace?>();
  bool _holding = false;

  /// Whether it holds a place under the cap of all: a call or a stream that ends, never a watch or a follow.
  bool get _inAll => use.watch == null && !use.follows;

  @override
  bool get mayRun => !use.long || relays.budget._long < relays.budget.inAll - 1;

  @override
  void admitted() {
    _holding = true;
    if (_inAll && use.long) relays.budget._long++;
    answer.complete(this);
  }

  @override
  void leave() {
    if (!_holding) return;
    _holding = false;
    final budget = relays.budget;
    if (_inAll) {
      budget._held--;
      if (use.long) budget._long--;
    }
    relays._giveBackCardPlace(this);
    relays._admitWaiting();
    budget._admitWaiting();
  }
}

/// The loopback ports of one host's card, held by the window itself on both families, exclusively, with each
/// accepted connection carried to the host over a process of its own.
///
/// No other program can bind or share a held port, so none receives a connection meant for the card. While
/// [carrying] is false a connection is accepted and closed at once, never left to another program.
class LoopbackCarrier {
  /// Constructor taking each port with its role, how a connection's process is started, how a listener is bound and
  /// the budget it shares.
  LoopbackCarrier(
    Map<int, CarriedRole> ports, {
    required this._carry,
    BindLoopback? bind,
    CarrierBudget? budget,
    this.onExit,
    this.onLost,
  }) : ports = Map.unmodifiable(ports),
       _bind = bind ?? bindExclusive,
       budget = budget ?? CarrierBudget();

  /// Each port held, with the role it carries to.
  final Map<int, CarriedRole> ports;

  /// What this carrier may spend.
  final CarrierBudget budget;

  final Future<Process> Function(CarriedRole role, Future<void> abandoned) _carry;
  final BindLoopback _bind;

  /// Told how each connection's process exited, with the role it carried.
  final void Function(CarriedRole role, int code)? onExit;

  /// Told once, with its port and address, when the system closed a listener: every port is let go then, and nothing is
  /// carried any more; a new carrier has to hold them again.
  final void Function(int port, InternetAddress address)? onLost;

  /// Whether an accepted connection is carried; while false it is closed at once.
  bool carrying = false;

  /// Binds [address]:[port] so that no other socket may bind or share it.
  static Future<RawServerSocket> bindExclusive(InternetAddress address, int port) =>
      RawServerSocket.bind(address, port, v6Only: address.type == InternetAddressType.IPv6, shared: false);

  final List<RawServerSocket> _listeners = [];
  final Set<_Carried> _carried = {};
  final List<DateTime> _starts = [];
  bool _released = false;

  /// Binds every port on both loopback families, or none: a port that cannot be held refuses with [CarrierRefused].
  ///
  /// Nothing is accepted before every port is bound; a [release] meanwhile leaves nothing bound.
  Future<void> hold() async {
    final bound = <(RawServerSocket, CarriedRole, int, InternetAddress)>[];
    Future<void> letGo() async {
      for (final (listener, _, _, _) in bound) {
        await listener.close();
      }
    }

    for (final MapEntry(key: port, value: role) in ports.entries) {
      for (final address in [InternetAddress.loopbackIPv4, InternetAddress.loopbackIPv6]) {
        final RawServerSocket listener;
        try {
          listener = await _bind(address, port);
        } on SocketException catch (refused) {
          await letGo();
          throw CarrierRefused(port, address, refused.osError?.message ?? refused.message);
        }
        bound.add((listener, role, port, address));
        if (_released) {
          await letGo();
          return;
        }
      }
    }
    for (final (listener, role, port, address) in bound) {
      _listeners.add(listener);
      // The system closes a listener on an error, and the port is then free for anyone: the card no longer holds it.
      listener.listen(
        (client) => _accepted(client, role),
        onError: (Object _) => _lose(port, address),
        onDone: () => _lose(port, address),
        cancelOnError: true,
      );
    }
  }

  bool _lost = false;

  /// Whether the system closed one of its listeners: it carries nothing any more and holds no port.
  bool get lost => _lost;

  /// A listener closed that [release] did not close: nothing is carried, every port is let go, and [onLost] is told.
  void _lose(int port, InternetAddress address) {
    if (_released || _lost) return;
    _lost = true;
    unawaited(release());
    onLost?.call(port, address);
  }

  void _accepted(RawSocket client, CarriedRole role) {
    if (_released || _lost || !carrying || _carried.length >= budget.perCard || !budget._hasRoom() || !_mayStart()) {
      client.close();
      return;
    }
    if (!budget.take()) {
      client.close();
      return;
    }
    final carried = _Carried(this, client, role);
    _carried.add(carried);
    unawaited(carried.start());
  }

  /// Whether one more child may start in the last second, counting it if so.
  bool _mayStart() {
    final now = budget.now();
    _starts.removeWhere((start) => now.difference(start) >= const Duration(seconds: 1));
    if (_starts.length >= budget.startsPerSecond) return false;
    _starts.add(now);
    return true;
  }

  void _exited(_Carried carried) {
    if (_carried.remove(carried)) budget.giveBack();
  }

  /// Stops carrying: each connection carried so far is closed and its process ended, and what comes next is closed at
  /// once until [carrying] is set again.
  void stopCarrying() {
    carrying = false;
    for (final carried in [..._carried]) {
      // Cut here: how its relay ends says nothing of the host any more.
      carried.cut = true;
      carried.end();
    }
  }

  /// How long [release] waits for the connections' processes to exit.
  static Duration get exitWithin => machineWait(const Duration(seconds: 5));

  /// Closes every listener and every connection, and ends each connection's process, waiting up to [exitWithin] for
  /// them to exit.
  Future<void> release() async {
    _released = true;
    final listeners = [..._listeners];
    _listeners.clear();
    final exiting = [for (final carried in _carried) carried.exited];
    stopCarrying();
    for (final listener in listeners) {
      await listener.close();
    }
    await Future.wait(exiting).timeout(exitWithin, onTimeout: () => const []);
  }

  /// How many connections are pending or carried.
  int get connections => _carried.length;
}

/// One accepted connection and the process that carries it.
///
/// The client's side is a raw socket, so that each read takes no more than is asked: a buffered socket reads whatever
/// the system holds, megabytes at once.
class _Carried {
  _Carried(this.carrier, this.client, this.role);

  final LoopbackCarrier carrier;
  final RawSocket client;
  final CarriedRole role;
  Process? _process;
  Timer? _handshake;
  Timer? _stall;
  StreamSubscription<RawSocketEvent>? _events;
  StreamSubscription<List<int>>? _output;
  bool _over = false;
  bool _starting = true;
  // Told to what still waits to be started for it.
  final _left = Completer<void>();

  /// Whether the carrier cut it, on a reconnect or a release: its relay's end is not reported then.
  bool cut = false;
  final _exited = Completer<void>();

  /// Completes once its process exited, or none was started: only then is its place under the caps free.
  Future<void> get exited => _exited.future;

  /// Bytes read from the client and not yet flushed into the process.
  int _toProcess = 0;

  /// Bytes of the process for the client, not yet written.
  final _toClient = <List<int>>[];
  int _toClientBytes = 0;
  bool _outputDone = false;

  static const _mostPerRead = 16 * 1024;

  Future<void> start() async {
    _handshake = Timer(serviceWait(carrier.budget.handshake), end);
    client.readEventsEnabled = false;
    _events = client.listen(_event, onError: (Object _) => end(), onDone: end);
    final Process process;
    try {
      process = await carrier._carry(role, _left.future);
    } on Object {
      _starting = false;
      end();
      _done();
      return;
    }
    _starting = false;
    if (_over) {
      // It started after its connection was let go: nothing may keep it running.
      _stop(process);
      return;
    }
    _process = process;
    // A child gone mid-write fails here, unawaited otherwise.
    unawaited(process.stdin.done.then<void>((_) {}, onError: (Object _) => end()));
    unawaited(process.stderr.drain<void>().then<void>((_) {}, onError: (Object _) {}));
    // What it said last reaches the client through its output's end; one that ended and keeps its output open does not
    // hold the connection.
    unawaited(
      process.exitCode.then<void>((code) {
        if (!cut) carrier.onExit?.call(role, code);
        Timer(machineWait(const Duration(seconds: 2)), end);
      }, onError: (Object _) => end()),
    );
    _output = process.stdout.listen(
      _fromProcess,
      onError: (Object _) => end(),
      onDone: () {
        _outputDone = true;
        _endOnceWritten();
      },
      cancelOnError: true,
    );
    client.readEventsEnabled = true;
  }

  void _event(RawSocketEvent event) {
    if (_over) return;
    if (event == RawSocketEvent.read) {
      _fromClient();
    } else if (event == RawSocketEvent.write) {
      _write();
    } else if (event == RawSocketEvent.readClosed || event == RawSocketEvent.closed) {
      end();
    }
  }

  void _fromClient() {
    final process = _process;
    if (process == null || _toProcess >= carrier.budget.bufferedBytes) {
      client.readEventsEnabled = false;
      return;
    }
    final bytes = client.read(_mostPerRead);
    if (bytes == null || bytes.isEmpty) return;
    try {
      process.stdin.add(bytes);
    } on Object {
      end();
      return;
    }
    _toProcess += bytes.length;
    if (_toProcess < carrier.budget.bufferedBytes) return;
    client.readEventsEnabled = false;
    // Not even the client's end is seen until it reads again, so a child that never takes its bytes ends it.
    _stall = Timer(serviceWait(carrier.budget.stalled), end);
    process.stdin.flush().then<void>((_) {
      _stall?.cancel();
      _toProcess = 0;
      if (!_over) client.readEventsEnabled = true;
    }, onError: (Object _) => end());
  }

  void _fromProcess(List<int> bytes) {
    if (_over) return;
    _handshake?.cancel();
    _handshake = null;
    _toClient.add(bytes);
    _toClientBytes += bytes.length;
    _write();
    if (_toClientBytes >= carrier.budget.bufferedBytes) _output?.pause();
  }

  void _write() {
    while (_toClient.isNotEmpty && !_over) {
      final head = _toClient.first;
      final int written;
      try {
        written = client.write(head);
      } on SocketException {
        end();
        return;
      }
      _toClientBytes -= written;
      if (written < head.length) {
        _toClient[0] = head.sublist(written);
        client.writeEventsEnabled = true;
        return;
      }
      _toClient.removeAt(0);
    }
    if (_over) return;
    if (_toClientBytes < carrier.budget.bufferedBytes && (_output?.isPaused ?? false)) _output?.resume();
    _endOnceWritten();
  }

  void _endOnceWritten() {
    if (_outputDone && _toClient.isEmpty) end();
  }

  void end() {
    if (_over) return;
    _over = true;
    _left.complete();
    _handshake?.cancel();
    _stall?.cancel();
    unawaited(_output?.cancel());
    unawaited(_events?.cancel());
    client.close();
    if (_process case final process?) {
      _stop(process);
    } else if (!_starting) {
      _done();
    }
  }

  /// Ends [process], forcing it when it does not stop, and frees the place once it exited.
  void _stop(Process process) {
    process.kill();
    process.exitCode
        .timeout(
          machineWait(const Duration(seconds: 2)),
          onTimeout: () {
            process.kill(ProcessSignal.sigkill);
            return process.exitCode;
          },
        )
        .then<void>((_) => _done(), onError: (Object _) => _done());
  }

  void _done() {
    if (_exited.isCompleted) return;
    _exited.complete();
    carrier._exited(this);
  }
}
