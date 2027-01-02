import 'dart:convert';
import 'dart:io';

import 'package:porelo_contracts_daemon/machine.dart' show AccountSettingsAnswer;

import '../wire/limit_factors.dart';
import 'machines.dart';
import 'run_here.dart';
import 'run_porelo.dart';
import 'window_log.dart' show windowLog;

/// Reads this account's settings through `porelo-client` where no daemon of this computer gives them, and keeps them as
/// this computer's own.
///
/// A call that fails or an answer that cannot be read keeps none, so what needs one of them still refuses; nothing is
/// replaced by a number of this program's. What a daemon gave meanwhile stands.
Future<void> readAccountSettingsHere({RunHere run = runPoreloClient}) async {
  final here = machineLimits.local ?? Machine.local().name;
  final before = machineSettings.of(here);
  bool stillOurs() => identical(machineSettings.of(here), before);
  try {
    final ran = await run(poreloClient, const ['settings', '--json']);
    if (ran.code != 0) throw FormatException('$poreloClient ended with ${ran.code}');
    final said = AccountSettingsAnswer.fromJson(jsonDecode(ran.out));
    final settings = AccountSettings.from(said);
    if (stillOurs()) machineSettings.keep(here, settings);
  } on Exception catch (error) {
    if (stillOurs()) machineSettings.forget(here);
    windowLog.warn(
      'The settings of this account could not be read${error is ProcessException ? ': $poreloClient did not start' : ''}.',
      sent: 'The settings of this account could not be read.',
      error: error,
    );
  }
}
