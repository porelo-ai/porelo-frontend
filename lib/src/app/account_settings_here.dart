import 'dart:convert';
import 'dart:io';

import 'package:porelo_contracts_daemon/machine.dart' show AccountSettingsAnswer;

import '../wire/limit_factors.dart';
import 'machines.dart';
import 'run_here.dart';
import 'run_porelo.dart';
import 'window_log.dart' show windowLog;

/// Reads this account's settings through `porelo-client` where this computer has no Porelo whose daemon would give
/// them, and keeps them as this computer's own.
///
/// A call that fails or an answer that cannot be read keeps none, so what needs one of them still refuses; nothing is
/// replaced by a number of this program's.
Future<void> readAccountSettingsHere({RunHere run = runPoreloClient}) async {
  final here = machineLimits.local ?? Machine.local().name;
  try {
    final ran = await run(poreloClient, const ['settings', '--json']);
    if (ran.code != 0) throw FormatException('$poreloClient ended with ${ran.code}');
    final said = AccountSettingsAnswer.fromJson(jsonDecode(ran.out));
    machineSettings.keep(here, AccountSettings.from(said));
  } on Exception catch (error) {
    machineSettings.forget(here);
    windowLog.warn(
      'The settings of this account could not be read${error is ProcessException ? ': $poreloClient did not start' : ''}.',
      sent: 'The settings of this account could not be read.',
      error: error,
    );
  }
}
