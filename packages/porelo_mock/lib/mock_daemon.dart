import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Thrown from a handler to refuse the call, the way the daemon refuses one.
///
/// A method that refuses depending on *what it was asked* is a real thing — `NoSuchLog` is
/// exactly that — and a stand-in that could only refuse a whole method could not produce it.
class MockRefusal implements Exception {
  /// Constructor taking the fully-qualified error name and whatever goes with it.
  const MockRefusal(this.error, [this.parameters = const <String, dynamic>{}]);

  /// Fully-qualified error name.
  final String error;

  /// Whatever the error carries.
  final Map<String, dynamic> parameters;
}

/// A conversation's room, as a stand-in keeps it.
class MockRoom {
  /// Constructor taking its address and who is in it.
  MockRoom(this.alias, [List<Map<String, dynamic>>? members]) : members = members ?? <Map<String, dynamic>>[];

  /// The room's address.
  final String alias;

  /// Everybody in it or invited, as the wire says them.
  final List<Map<String, dynamic>> members;

  /// The account of each person a join recorded, by name.
  final Map<String, String> joined = <String, String>{};
}

/// A stand-in for `porelod`, speaking real varlink over a real unix socket.
///
/// **Not scaffolding until the backend is ready.** It is permanent, because it produces states a
/// real daemon cannot be made to produce on demand, and those are the hard ones: a method missing
/// because the backend is older, an outcome this build has never heard of, a stream cut
/// mid-flight, a task refusing to be removed because it holds work. A real daemon always has all
/// its methods and only ever sends values it knows, so those rules are otherwise unenforceable.
///
/// It also means the suite needs no podman, no containers and no runtime - so it runs anywhere.
class MockDaemon {
  /// Registers a project's conversations, with the state a join leaves; tests may replace or remove them.
  MockDaemon() {
    method('RoomMembers', (parameters) {
      final room = _roomOf(parameters);
      final members = room.members;
      final first = membersInOneReply;
      final reading = '${_readings.length}'.padLeft(32, '0');
      if (members.length > first) _readings[reading] = room;
      return <String, dynamic>{
        'room': room.alias,
        'members': members.take(first).toList(),
        if (members.length > first)
          'paged': <String, dynamic>{'reading': reading, 'members': members.length, 'next': first},
      };
    });
    method('RoomMembersPage', (parameters) {
      final members =
          _readings[parameters['reading']]?.members ?? (throw MockRefusal('$interfaceName.RoomMembersReadingGone'));
      final from = parameters['from'] as int;
      final after = from + membersInOneReply;
      return <String, dynamic>{
        'members': members.skip(from).take(membersInOneReply).toList(),
        if (after < members.length) 'next': after,
      };
    });
    method(
      'MessageMembers',
      (parameters) => <String, dynamic>{
        'members': <Map<String, dynamic>>[
          for (final MapEntry(key: person, value: user) in _roomOf(parameters).joined.entries)
            <String, dynamic>{'person': person, 'user': user},
        ],
      },
    );
    method('JoinMessages', (parameters) {
      final room = _roomOf(parameters);
      final person = '${parameters['person']}';
      final user = '@$person:localhost';
      if (room.joined.containsKey(person)) {
        throw MockRefusal('$interfaceName.MemberExists', <String, dynamic>{'person': person, 'user': user});
      }
      room.joined[person] = user;
      if (!room.members.any((member) => member['id'] == user)) {
        room.members.add(<String, dynamic>{'id': user, 'shown': person, 'state': 'invite', 'kind': 'person'});
      }
      return <String, dynamic>{
        'transport': 'matrix',
        'login': <String, String>{
          'homeserver': 'http://127.0.0.1:8008',
          'user': user,
          'room': room.alias,
          'loopback': 'true',
        },
        'shown': '',
        'invited': true,
      };
    });
  }

  // The room each reading that goes on in pages is of.
  final Map<String, MockRoom> _readings = <String, MockRoom>{};

  /// How many of a room's members one reply carries; the rest comes in pages.
  int membersInOneReply = 200;

  /// The rooms of its conversations, by `project/conversation`; one not here has no room.
  final Map<String, MockRoom> rooms = <String, MockRoom>{};

  MockRoom _roomOf(Map<String, dynamic> parameters) =>
      rooms['${parameters['project']}/${parameters['conversation']}'] ??
      (throw MockRefusal('$interfaceName.NoRoom', <String, dynamic>{'project': parameters['project']}));

  /// Interfaces this pretends to serve, in the order `GetInfo` reports them.
  ///
  /// Set it to something newer to check that a client picks the highest name it understands, or
  /// to something older to check it refuses politely.
  List<String> interfaces = const ['org.varlink.service', 'org.fuin.porelo.Tasks1'];

  /// Interface the methods below are registered under.
  String interfaceName = 'org.fuin.porelo.Tasks1';

  /// Version reported by `GetInfo`.
  String version = '0.1.0-mock';

  /// What this returns from `GetInterfaceDescription`, when anything.
  String? description;

  /// The error `GetInterfaceDescription` answers instead, while one is set.
  String? describeRefusal;

  /// Cuts every open connection the moment the next reply would be sent.
  ///
  /// For the requirement that a lost tunnel reads as a disconnection and never as a machine with
  /// nothing running on it.
  bool severed = false;

  final Map<String, _Handler> _methods = {};
  final List<Socket> _clients = [];
  ServerSocket? _server;
  Directory? _directory;

  /// How many connections are open now: what a test reads to see that a call it left closed its own.
  int get openConnections => _clients.length;

  /// Where this is listening. Valid once [start] has completed.
  String get socketPath => _path;
  late String _path;

  /// Registers a method that answers once.
  ///
  /// The name is bare - `List`, not the full interface - and is qualified with [interfaceName],
  /// so pointing the mock at a different interface moves every method with it.
  void method(String name, FutureOr<Map<String, dynamic>> Function(Map<String, dynamic>) answer) {
    _methods['$interfaceName.$name'] = _Handler.single(answer);
  }

  /// Registers a method that streams.
  ///
  /// The test drives the events; nothing here is on a timer. A mock that emitted on wall clock
  /// makes stream tests flaky, and flaky tests get deleted rather than fixed.
  ///
  /// [isFinal] lets a controlled finite stream send progress without holding one reply back.
  void stream(
    String name,
    Stream<Map<String, dynamic>> Function(Map<String, dynamic>) events, {
    bool Function(Map<String, dynamic>)? isFinal,
  }) {
    _methods['$interfaceName.$name'] = _Handler.streaming(events, isFinal);
  }

  /// Registers a method that refuses.
  void fails(String name, String error, [Map<String, dynamic> parameters = const {}]) {
    _methods['$interfaceName.$name'] = _Handler.failing(error, parameters);
  }

  /// Registers a method that streams endlessly, sending each event as it happens.
  ///
  /// Different from [stream] and the difference matters. [stream] holds each event back until the
  /// next one arrives, because a *finite* stream has to know which reply is its last. `Watch` and
  /// `Prompts` are not finite - a real daemon keeps them open for as long as the connection lives
  /// - and against a held-back stream every change reaches the interface one change late, which
  /// looks exactly like an interface that ignores its own events.
  void pushes(String name, Stream<Map<String, dynamic>> Function(Map<String, dynamic>) events) {
    _methods['$interfaceName.$name'] = _Handler.pushing(events);
  }

  /// Registers a method that accepts the call and never answers it.
  ///
  /// A wedged backend, which is a real state rather than a contrived one: a daemon whose event
  /// loop is blocked accepts connections and then says nothing, so the socket looks healthy and
  /// every call hangs. Met for real while building the frame.
  void neverAnswers(String name) {
    _methods['$interfaceName.$name'] = _Handler.streaming((_) => StreamController<Map<String, dynamic>>().stream, null);
  }

  /// Removes a method, so calling it answers `MethodNotFound`.
  ///
  /// This is how a backend older than the interface is simulated, and it is the only way to prove
  /// that a feature degrades instead of the whole client failing.
  void remove(String name) => _methods.remove('$interfaceName.$name');

  /// Binds the socket and starts answering.
  ///
  /// The directory is short on purpose: a unix socket path is limited to about 108 bytes on
  /// Linux, and a test harness's temporary directory can reach that on its own.
  Future<void> start() async {
    _directory = await Directory.systemTemp.createTemp('skm');
    _path = '${_directory!.path}/d.sock';
    _server = await ServerSocket.bind(InternetAddress(_path, type: InternetAddressType.unix), 0);
    _server!.listen(_serve);
  }

  /// Stops answering and removes the socket.
  Future<void> stop() async {
    for (final client in List<Socket>.from(_clients)) {
      client.destroy();
    }
    _clients.clear();
    await _server?.close();
    await _directory?.delete(recursive: true);
  }

  /// Methods that close the connection politely instead of answering.
  ///
  /// Different from [severConnections] and the difference matters: a destroyed socket surfaces as
  /// a socket error, while a *graceful* close mid-call surfaces as a stream simply ending. The
  /// second is the dangerous one - it looks like "nothing more to say" and would render as a
  /// machine with no tasks on it.
  final Set<String> hangUpOn = <String>{};

  /// Drops every open connection now, as a tunnel does.
  void severConnections() {
    severed = true;
    for (final client in List<Socket>.from(_clients)) {
      client.destroy();
    }
    _clients.clear();
  }

  void _serve(Socket client) {
    _clients.add(client);
    // A client that goes away mid-write reports it here rather than from add(), and an
    // unhandled asynchronous error fails whatever test is running. Leaving is normal: it is
    // what canceling a stream looks like from this end.
    unawaited(client.done.catchError((Object _) => client));
    final buffer = BytesBuilder();
    client.listen(
      (chunk) {
        for (final byte in chunk) {
          if (byte != 0) {
            buffer.addByte(byte);
            continue;
          }
          final call = jsonDecode(utf8.decode(buffer.takeBytes())) as Map<String, dynamic>;
          unawaited(_handle(client, call));
        }
      },
      onError: (Object _) {},
      onDone: () => _clients.remove(client),
      cancelOnError: true,
    );
  }

  Future<void> _handle(Socket client, Map<String, dynamic> call) async {
    final method = call['method'];
    final raw = call['parameters'];
    final parameters = raw is Map<String, dynamic> ? raw : <String, dynamic>{};

    if (method == 'org.varlink.service.GetInfo') {
      return _send(client, {
        'parameters': {'vendor': 'fuin.org', 'product': 'Porelo', 'version': version, 'interfaces': interfaces},
      });
    }
    if (method == 'org.varlink.service.GetInterfaceDescription') {
      if (describeRefusal case final error?) return _send(client, {'error': error, 'parameters': <String, dynamic>{}});
      if (description == null) {
        return _send(client, {
          'error': 'org.varlink.service.InterfaceNotFound',
          'parameters': {'interface': '${parameters['interface']}'},
        });
      }
      return _send(client, {
        'parameters': {'description': description},
      });
    }

    if (hangUpOn.contains('$method'.split('.').last)) {
      _clients.remove(client);
      await client.close();
      return;
    }

    final handler = _methods[method];
    if (handler == null) {
      return _send(client, {
        'error': 'org.varlink.service.MethodNotFound',
        'parameters': {'method': '$method'},
      });
    }
    await handler.run(parameters, call['more'] == true, (reply) => _send(client, reply));
  }

  void _send(Socket client, Map<String, dynamic> message) {
    if (severed) return;
    try {
      client.add(utf8.encode(jsonEncode(message)));
      client.add(const [0]);
    } on StateError {
      // The client left. That is how a canceled stream looks from here, and it is normal.
    } on SocketException {
      // The same thing, seen a moment later: the socket is already gone rather than merely
      // closed. Canceling a stream is an ordinary act and must not fail the daemon.
    }
  }
}

class _Handler {
  final FutureOr<Map<String, dynamic>> Function(Map<String, dynamic>)? _single;
  final Stream<Map<String, dynamic>> Function(Map<String, dynamic>)? _events;
  final String? _error;
  final Map<String, dynamic> _errorParameters;
  final bool _immediate;
  final bool Function(Map<String, dynamic>)? _isFinal;

  _Handler.single(this._single)
    : _events = null,
      _error = null,
      _errorParameters = const {},
      _immediate = false,
      _isFinal = null;

  _Handler.streaming(this._events, this._isFinal)
    : _single = null,
      _error = null,
      _errorParameters = const {},
      _immediate = false;

  _Handler.pushing(this._events)
    : _single = null,
      _error = null,
      _errorParameters = const {},
      _immediate = true,
      _isFinal = null;

  _Handler.failing(this._error, this._errorParameters)
    : _single = null,
      _events = null,
      _immediate = false,
      _isFinal = null;

  Future<void> run(Map<String, dynamic> parameters, bool more, void Function(Map<String, dynamic>) send) async {
    try {
      await _answer(parameters, more, send);
    } on MockRefusal catch (refusal) {
      send({'error': refusal.error, 'parameters': refusal.parameters});
    } on TypeError {
      // A parameter of the wrong type, as varlink refuses it: unanswered, it read as a wedged daemon.
      send({'error': 'org.varlink.service.InvalidParameter', 'parameters': const <String, dynamic>{}});
    }
  }

  Future<void> _answer(Map<String, dynamic> parameters, bool more, void Function(Map<String, dynamic>) send) async {
    if (_error != null) {
      return send({'error': _error, 'parameters': _errorParameters});
    }
    if (_single != null) {
      return send({'parameters': await _single(parameters)});
    }
    final isFinal = _isFinal;
    if (isFinal != null) {
      await for (final event in _events!(parameters)) {
        final finished = isFinal(event);
        send({'parameters': event, if (!finished) 'continues': true});
        if (finished) return;
      }
      throw StateError('The mock stream ended without its final reply');
    }
    Map<String, dynamic>? previous;
    if (_immediate) {
      await for (final event in _events!(parameters)) {
        previous = event;
        send({'parameters': event, 'continues': true});
      }
      // Repeating the last state rather than sending an empty reply: an empty one would reach a
      // client as a machine with nothing on it, which is the reading a stream must never produce.
      if (previous != null) send({'parameters': previous});
      return;
    }
    await for (final event in _events!(parameters)) {
      if (previous != null) {
        send({'parameters': previous, 'continues': true});
      }
      previous = event;
    }
    // The last event carries no 'continues', which is what ends the stream. Holding one back is
    // the only way to know which one that is.
    send({'parameters': previous ?? const <String, dynamic>{}});
  }
}
