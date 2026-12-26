import 'package:porelo_host/porelo_host.dart';

import 'desk.dart';

/// The central token an instance is started with, which a terminal hands to a host.
const centralTokenVariable = 'PORELO_CENTRAL_TOKEN';

/// Where the central push, the pull and a host's `org refresh` take their token from: the variable an instance was
/// started with, or the person's own [chosen] file, its master password typed in the terminal. Null where neither is.
CentralToken? centralToken(String? chosen, Map<String, String> environment) {
  if ((environment[centralTokenVariable] ?? '').isNotEmpty) return EnvironmentCentralToken(centralTokenVariable);
  return chosen == null ? null : SecretsFile(chosen, windows: desk.isWindows);
}
