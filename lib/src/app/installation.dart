import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'installation_run.dart';

/// What one machine carries of Porelo: its installation and each feature, as its porelo last said.
///
/// **What could not be read is said as such, never as absent.** A person who reads "absent" for a feature that is
/// there installs it again, and one who reads it for a feature that went believes their chat or forge is gone.
class MachineInstallation extends ChangeNotifier {
  /// What the machine last said, or null before it was read or when it could not be.
  Installation? said;

  /// When [said] was read.
  DateTime? readAt;

  /// Whether it is being read right now.
  bool busy = false;

  /// Why it could not be read, in words.
  String? problem;

  /// The read whose answer is still wanted; an earlier one's answer is of another moment or machine.
  Object? _asked;

  /// The run of the machine's installation entry, once one was asked or found going; its changes are this model's.
  InstallationRun? get run => _run;
  InstallationRun? _run;

  /// The run of the machine's entry, made with [make] where none is yet.
  InstallationRun runOr(InstallationRun Function() make) {
    if (_run case final kept?) return kept;
    final made = _run = make()..addListener(notifyListeners);
    notifyListeners();
    return made;
  }

  @override
  void dispose() {
    _run?.removeListener(notifyListeners);
    _run?.dispose();
    super.dispose();
  }

  /// Reads the machine's installation.
  Future<void> look(FleetBackend backend) async {
    final asked = _asked = Object();
    busy = true;
    // What an earlier read found says nothing of this one, which may fail.
    said = null;
    problem = null;
    notifyListeners();
    Installation? answer;
    String? why;
    try {
      answer = await backend.installation();
    } on VarlinkException catch (refusal) {
      // Porelo says why it could not read the installation's kind; the reason is shown as it came.
      final reason = refusal.parameters['reason'];
      why = reason is String && reason.trim().isNotEmpty
          ? 'Refused: ${refusal.simpleName}: ${reason.trim()}'
          : 'Refused: ${refusal.simpleName}.';
    } on VarlinkDisconnected catch (ex) {
      why = 'Lost contact with the machine: ${ex.message}.';
    } on FeatureNotSupported {
      why = 'The Porelo on this machine cannot say what is installed: it is older than this window.';
    } on FormatException catch (ex) {
      why = ex.message;
    }
    if (!identical(asked, _asked)) return;
    said = answer;
    problem = why;
    readAt = answer == null ? readAt : DateTime.now();
    busy = false;
    notifyListeners();
  }

  /// Forgets what was read, and any answer still on its way: it was of a machine no longer shown.
  void forget() {
    _asked = null;
    said = null;
    readAt = null;
    problem = null;
    busy = false;
    notifyListeners();
  }
}
