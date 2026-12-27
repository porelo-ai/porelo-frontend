import 'dart:async';
import 'dart:io';

import 'package:porelo_block/porelo_block.dart';

import 'forward_records.dart' show accountUid, pathFactsOf;

/// What the window reads of one file of a service's way: who owns it, its permission bits and whether it is a socket.
typedef SocketFacts = ({int uid, int mode, bool isSocket});

/// Reads [SocketFacts] of the file at [path] without following a link; null where the file is not there.
typedef ReadSocketFacts = Future<SocketFacts?> Function(String path);

/// The facts of [path] as the kernel gives them (`statx`, a link not followed), never as a program's words, which
/// change with the person's language.
Future<SocketFacts?> readSocketFacts(String path) async {
  final facts = pathFactsOf(path, null);
  if (facts == null) return null;
  return (uid: facts.owner, mode: facts.permissions, isSocket: facts.type == FileSystemEntityType.unixDomainSock);
}

/// The way from a block to a service of this computer: a socket in this account's runtime directory, proven to be the
/// account's own before each open.
class LocalServiceWay {
  /// Takes where the account's runtime directory is, null where there is none. [ownUid] and [read] are what the
  /// window's own code reads and a test stands in for, since a test cannot make a file of another owner.
  ///
  /// The account is asked for only once a socket is there to be proven: a computer without POSIX calls, as Windows,
  /// has no runtime directory and never reaches that question.
  LocalServiceWay(this.runtimeDirectory, {int? ownUid, ReadSocketFacts? read, int Function()? readUid})
    : _givenUid = ownUid,
      _readUid = readUid ?? accountUid,
      _read = read ?? readSocketFacts;

  /// The account's runtime directory, or null where there is none.
  final String? runtimeDirectory;

  final int? _givenUid;
  final int Function() _readUid;
  late final int _ownUid = _givenUid ?? _readUid();
  final ReadSocketFacts _read;

  /// The connection of [machine] to [service] on this computer.
  LocalConnection connection(String machine, BlockService service) => LocalConnection._(machine, service, this);

  BlockConnectRefused _refused(BlockConnectFailure failure, BlockService service, String words) =>
      BlockConnectRefused(failure, failure.name, words);

  /// The path of [service]'s socket, once its way is proven the account's own; throws a [BlockConnectRefused] telling
  /// what failed otherwise.
  Future<String> prove(BlockService service) async {
    final runtime = runtimeDirectory;
    if (runtime == null || runtime.isEmpty) {
      throw _refused(
        BlockConnectFailure.unreachable,
        service,
        'This computer has no runtime directory for the account, so the service at ${service.socket} cannot be reached.',
      );
    }
    final segments = service.socket.split('/');
    final folders = <String>[runtime];
    for (final segment in segments) {
      folders.add('${folders.last}/$segment');
    }
    final path = folders.last;
    for (final each in folders) {
      switch (FileSystemEntity.typeSync(each, followLinks: false)) {
        case FileSystemEntityType.notFound:
          throw _refused(BlockConnectFailure.absent, service, 'There is no service at $path: $each is not there.');
        case FileSystemEntityType.link:
          throw _refused(
            BlockConnectFailure.notProven,
            service,
            'The way to the service at $path is not proven to be the account\'s own: $each is a symbolic link.',
          );
        default:
      }
    }
    final socket = await _read(path);
    if (socket == null) throw _refused(BlockConnectFailure.absent, service, 'There is no service at $path.');
    final folder = folders[folders.length - 2];
    final facts = await _read(folder);
    String? failed;
    if (!socket.isSocket) {
      failed = '$path is not a socket';
    } else if (socket.uid != _ownUid) {
      failed = '$path belongs to the account ${socket.uid}, not to this account ($_ownUid)';
    } else if (socket.mode != 0x180) {
      failed = '$path has the permissions ${socket.mode.toRadixString(8)}, not 600';
    } else if (facts == null) {
      failed = '$folder could not be read';
    } else if (facts.uid != _ownUid) {
      failed = '$folder belongs to the account ${facts.uid}, not to this account ($_ownUid)';
    } else if (facts.mode != 0x1c0) {
      failed = '$folder has the permissions ${facts.mode.toRadixString(8)}, not 700';
    }
    if (failed != null) {
      throw _refused(
        BlockConnectFailure.notProven,
        service,
        'The way to the service at $path is not proven to be the account\'s own: $failed.',
      );
    }
    return path;
  }
}

/// A block's way to one service of this computer: each [open] proves the socket again and makes a socket of its own. It
/// is [done] once an open finds that the service left.
class LocalConnection implements BlockConnection {
  LocalConnection._(this.machine, this.service, this._way);

  @override
  final String machine;

  @override
  final BlockService service;

  final LocalServiceWay _way;
  final _done = Completer<void>();

  /// Refuses a service that is not there, or that no open can ever reach since this account has no runtime directory,
  /// letting the way go. Only that: a socket not proven yet, or that nobody listens on yet, may be one of a service just
  /// starting, and the next [open] asks again.
  Future<void> refuseAbsent() async {
    try {
      await _way.prove(service);
    } on Object catch (fault) {
      const never = {BlockConnectFailure.absent, BlockConnectFailure.unreachable};
      if (fault is! BlockConnectRefused || !never.contains(fault.failure)) return;
      close();
      rethrow;
    }
  }

  @override
  Future<Socket> open() async {
    try {
      return await _open();
    } on BlockConnectRefused catch (refused) {
      if (refused.failure == BlockConnectFailure.absent) close();
      rethrow;
    }
  }

  Future<Socket> _open() async {
    if (_done.isCompleted) {
      throw BlockConnectRefused(
        BlockConnectFailure.unreachable,
        'unreachable',
        'The way to ${service.socket} on $machine was let go.',
      );
    }
    final path = await _way.prove(service);
    try {
      return await Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0);
    } on SocketException catch (error) {
      final absent = error.osError?.errorCode == 2;
      throw BlockConnectRefused(
        absent ? BlockConnectFailure.absent : BlockConnectFailure.refused,
        absent ? 'absent' : 'refused',
        absent
            ? 'There is no service at $path.'
            : 'The service at $path does not answer: ${error.osError?.message ?? error.message}.',
      );
    }
  }

  @override
  Future<void> get done => _done.future;

  @override
  void close() {
    if (!_done.isCompleted) _done.complete();
  }
}
