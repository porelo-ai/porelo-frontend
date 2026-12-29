import 'dart:io' show ProcessException;

import '../wire/limit_factors.dart';
import 'host_session.dart' show poreloHost;
import 'machine_setup.dart' show MachineSetupFailed;
import 'run_here.dart';

/// Where an installed Porelo keeps its setup script.
const packagedSetupScript = '/usr/share/porelo/setup/porelo-setup.sh';

/// Porelo's setup script out of the collection this window carries, whose digest `porelo-host` compared. Throws a
/// [MachineSetupFailed] that says why there is none.
Future<String> carriedSetupScript({RunHere? run, String? executable}) async {
  final Ran ran;
  try {
    ran = await (run ?? runHere)(executable ?? poreloHost(), [...limitsArgumentsHere(), 'setup-script']);
  } on ProcessException {
    throw const MachineSetupFailed('porelo-host could not be run here, so the setup script cannot be read.');
  } on WorkspaceRefused catch (refused) {
    throw MachineSetupFailed(refused.words);
  }
  if (ran.code == 0 && ran.out.isNotEmpty) return ran.out;
  final said = ran.err.trim();
  throw MachineSetupFailed(
    said.isEmpty ? 'porelo-host could not give the setup script (exit ${ran.code}).' : said.split('\n').first,
  );
}
