import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../wire/limit_factors.dart';
import 'conpty.dart' show windowsCommandLine;
import 'kernel32.dart';
import 'viewer_systems.dart';

/// Windows, whose viewer takes no Unix socket: a port of 127.0.0.1 for the viewer's process alone, and a job object
/// that ends the viewer and the command with this window, however it ends.
class WindowsViewer extends ViewerSystem {
  /// Takes, for a test, the environment that names the program folders.
  WindowsViewer({Map<String, String>? environment}) : _environment = environment ?? Platform.environment, super.base();

  final Map<String, String> _environment;
  int _job = 0;

  @override
  String? find() {
    for (final name in const ['ProgramW6432', 'ProgramFiles', 'ProgramFiles(x86)']) {
      final folder = _environment[name] ?? '';
      final path = '$folder\\TigerVNC\\vncviewer.exe';
      if (folder.isNotEmpty && FileSystemEntity.isFileSync(path)) return path;
    }
    return null;
  }

  @override
  ViewerInstall get install => (command: 'winget install --id TigerVNC.TigerVNC -e', without: '');

  @override
  Future<ViewDoor> open() async {
    final k = Kernel32();
    if (_job == 0) _job = jobKilledWithUs(k);
    if (_job == 0) throw const OSError('Windows would not make the job that ends the viewer with this window');
    return PortDoor(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0, backlog: 1), tcpOwners);
  }

  /// By this window's own call, which hands no handle on: a viewer that inherited the listening socket would keep the
  /// port open after it was closed here.
  @override
  Future<RunningViewer> startViewer(String path, List<String> arguments) async {
    final k = Kernel32();
    final listSize = k.alloc(sizeOf<IntPtr>()).cast<IntPtr>();
    k.initializeProcThreadAttributeList(nullptr, 1, 0, listSize);
    final list = k.alloc(listSize.value);
    final job = k.alloc(sizeOf<IntPtr>()).cast<IntPtr>()..value = _job;
    final startup = k.alloc(_startupInfoExBytes);
    final information = k.alloc(_processInformationBytes);
    final line = wideString(k, windowsCommandLine([path, ...arguments]));
    var listMade = false;
    try {
      listMade = k.initializeProcThreadAttributeList(list, 1, 0, listSize) != 0;
      // Made in the job, so there is no moment in which it would outlive this window.
      if (!listMade ||
          k.updateProcThreadAttribute(list, 0, _attributeJobList, job.cast(), sizeOf<IntPtr>(), nullptr, nullptr) ==
              0) {
        throw ProcessException(path, arguments, 'Windows would not end it with this window', k.getLastError());
      }
      startup.cast<Uint32>().value = _startupInfoExBytes;
      (startup.cast<Uint8>() + _attributeListOffset).cast<IntPtr>().value = list.address;
      final started = k.createProcess(
        nullptr,
        line,
        nullptr,
        nullptr,
        0,
        _extendedStartupInfoPresent,
        nullptr,
        nullptr,
        startup,
        information,
      );
      if (started == 0) throw ProcessException(path, arguments, 'Windows would not start it', k.getLastError());
      final handles = information.cast<IntPtr>();
      k.closeHandle(handles[1]);
      return _WindowsProcess((information.cast<Uint8>() + 16).cast<Uint32>().value, handles[0]);
    } finally {
      if (listMade) k.deleteProcThreadAttributeList(list);
      k
        ..free(listSize.cast())
        ..free(list)
        ..free(job.cast())
        ..free(startup)
        ..free(information)
        ..free(line.cast());
    }
  }

  @override
  Future<Process> startCommand(List<String> line) async {
    final started = await super.startCommand(line);
    final k = Kernel32();
    final process = k.openProcess(_setQuotaAndTerminate, 0, started.pid);
    final held = process != 0 && k.assignProcessToJobObject(_job, process) != 0;
    if (process != 0) k.closeHandle(process);
    // One that ended already is in no job and needs none: what it said is still to be read.
    if (!held && await _runs(started)) {
      started.kill();
      throw ProcessException(line.first, line.sublist(1), 'Windows would not end it with this window');
    }
    return started;
  }

  static Future<bool> _runs(Process started) => Future.any([
    started.exitCode.then((_) => false),
    Future<bool>.delayed(machineWait(const Duration(seconds: 1)), () => true),
  ]);

  @override
  void release() {
    if (_job != 0) Kernel32().closeHandle(_job);
    _job = 0;
  }
}

/// A port of 127.0.0.1 the system chose.
class PortDoor implements ViewDoor {
  /// Takes the listening socket and what the system says of its connections, asked anew for each.
  PortDoor(this._server, this._owners);

  final ServerSocket _server;
  final Uint8List? Function() _owners;

  // Two colons: one would be read as a display's number.
  @override
  String get address => '127.0.0.1::${_server.port}';

  @override
  Stream<Socket> get arrivals => _server;

  @override
  bool isOf(Socket socket, int? pid) =>
      pid != null && ownerOf(_owners(), from: socket.remotePort, to: _server.port) == pid;

  @override
  Future<void> close() async => _server.close();
}

/// The process that holds the end [from] of the connection to the port [to], both of 127.0.0.1, in [table], a
/// `MIB_TCPTABLE_OWNER_PID`; null where it is not named there.
@visibleForTesting
int? ownerOf(Uint8List? table, {required int from, required int to}) {
  if (table == null || table.length < 4) return null;
  final data = ByteData.sublistView(table);
  final rows = data.getUint32(0, Endian.little);
  for (var at = 4; at + 24 <= table.length && (at - 4) ~/ 24 < rows; at += 24) {
    // State, then each end's address and port, both in the network's order, then the process.
    if (data.getUint32(at + 4) == 0x7f000001 &&
        data.getUint16(at + 8) == from &&
        data.getUint32(at + 12) == 0x7f000001 &&
        data.getUint16(at + 16) == to) {
      return data.getUint32(at + 20, Endian.little);
    }
  }
  return null;
}

/// Windows' table of the connections of IPv4 with the process of each, or null where it does not give one.
Uint8List? tcpOwners() {
  final k = Kernel32();
  final size = k.alloc(4).cast<Uint32>();
  try {
    // The table may grow between the two calls.
    for (var tries = 0; tries < 5; tries++) {
      final bytes = size.value;
      final table = bytes == 0 ? nullptr : k.alloc(bytes);
      try {
        final answer = _getExtendedTcpTable(table, size, 0, _ipv4, _connectionsWithOwner, 0);
        if (answer == 0 && bytes != 0) return Uint8List.fromList(table.cast<Uint8>().asTypedList(bytes));
        if (answer != _insufficientBuffer) return null;
      } finally {
        if (table != nullptr) k.free(table);
      }
    }
    return null;
  } finally {
    k.free(size.cast());
  }
}

class _WindowsProcess implements RunningViewer {
  _WindowsProcess(this.pid, this._handle) {
    _asking = Timer.periodic(pollEvery(const Duration(milliseconds: 100)), (_) => _look());
  }

  @override
  final int pid;

  final int _handle;
  final _ended = Completer<void>();
  late final Timer _asking;

  void _look() {
    if (_ended.isCompleted || Kernel32().waitForSingleObject(_handle, 0) != 0) return;
    _asking.cancel();
    Kernel32().closeHandle(_handle);
    _ended.complete();
  }

  @override
  Future<void> get ended => _ended.future;

  // A program of the desktop there has no outputs.
  @override
  Future<String> get lastWords async => '';

  @override
  Future<void> stop() async {
    _look();
    if (_ended.isCompleted) return;
    Kernel32().terminateProcess(_handle, 1);
    await ended.timeout(machineWait(const Duration(seconds: 2)));
  }
}

final _getExtendedTcpTable = DynamicLibrary.open('iphlpapi.dll')
    .lookupFunction<
      Uint32 Function(Pointer<Void>, Pointer<Uint32>, Int32, Uint32, Int32, Uint32),
      int Function(Pointer<Void>, Pointer<Uint32>, int, int, int, int)
    >('GetExtendedTcpTable');

const _ipv4 = 2;
const _connectionsWithOwner = 4; // TCP_TABLE_OWNER_PID_CONNECTIONS
const _insufficientBuffer = 122;
const _extendedStartupInfoPresent = 0x00080000;
const _attributeJobList = 0x0002000d; // PROC_THREAD_ATTRIBUTE_JOB_LIST
const _setQuotaAndTerminate = 0x0101; // PROCESS_SET_QUOTA, PROCESS_TERMINATE
// STARTUPINFOEXW, whose list follows STARTUPINFOW, and PROCESS_INFORMATION on 64-bit Windows.
const _startupInfoExBytes = 112;
const _attributeListOffset = 104;
const _processInformationBytes = 24;
