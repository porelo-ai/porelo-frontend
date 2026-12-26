import 'dart:async';
import 'dart:io';

import '../wire/limit_factors.dart';

/// Terminates an owned child, escalating when it ignores a graceful stop for [grace].
Future<void> stopOwnedProcess(Process process, {Duration grace = const Duration(seconds: 2)}) async {
  process.kill();
  try {
    await process.exitCode.timeout(machineWait(grace));
  } on TimeoutException {
    process.kill(ProcessSignal.sigkill);
    await process.exitCode.timeout(machineWait(const Duration(seconds: 2)));
  }
}

/// Ends an owned child with every process under it, those first: `limactl` leaves the ssh it started running.
Future<void> stopWithItsChildren(Process process) async {
  for (final pid in (await _under(process.pid)).reversed) {
    Process.killPid(pid);
  }
  await stopOwnedProcess(process);
}

// Every process under [pid], each after the one that started it.
Future<List<int>> _under(int pid) async {
  try {
    final ran = await Process.run('/usr/bin/pgrep', ['-P', '$pid']);
    final children = '${ran.stdout}'.split('\n').map(int.tryParse).nonNulls;
    return [
      for (final child in children) ...[child, ...await _under(child)],
    ];
  } on ProcessException {
    return const [];
  }
}
