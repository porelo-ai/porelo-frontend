import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'installation_run.dart';
import 'lost_contact.dart';

/// What one machine carries of Porelo: its installation and each feature, as its porelo last said.
///
/// **What could not be read is said as such, never as absent.** A person who reads "absent" for a feature that is
/// there installs it again, and one who reads it for a feature that went believes their chat or forge is gone.
class MachineInstallation extends ChangeNotifier {
  /// What the machine last said, or null before it was read or when it could not be.
  Installation? said;

  /// What it said before, while it is read anew or while a read is still awaited after a run; never the present state.
  Installation? last;

  /// Whether the installation is still to be read after a run: a read the connection was lost for stays awaited.
  bool get awaited => _awaited;
  bool _awaited = false;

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

  /// Says that a run changed the installation: what was read before is of before, and so is any answer on its way.
  void changedByARun() {
    _asked = null;
    _awaited = true;
    last = said ?? last;
    said = null;
    problem = null;
    busy = false;
    notifyListeners();
  }

  /// Says that the read awaited after a run is tried no more on this connection: its problem stands alone, as nothing
  /// comes that the features of before would wait for.
  void givesUpWaiting() {
    last = null;
    notifyListeners();
  }

  /// Reads the machine's installation.
  Future<void> look(FleetBackend backend) async {
    final asked = _asked = Object();
    busy = true;
    // What an earlier read found says nothing of this one, which may fail.
    last = said ?? last;
    said = null;
    problem = null;
    notifyListeners();
    Installation? answer;
    String? why;
    var lost = false;
    try {
      if (!offeredBy(backend, PoreloFunction.machine)) throw const FeatureNotSupported('Installation');
      answer = await backend.installation();
    } on DaemonRefusal catch (refusal) {
      // Porelo says why it could not read the installation's kind; the reason is shown as it came.
      final reason = refusal.parameters['reason'];
      why = reason is String && reason.trim().isNotEmpty
          ? 'Refused: ${refusal.name}: ${reason.trim()}'
          : 'Refused: ${refusal.name}.';
    } on UnreadableAnswer catch (ex) {
      why = lostContact(ex);
    } on Disconnected catch (ex) {
      why = '${lostContact(ex)}.';
      lost = true;
    } on FeatureNotSupported {
      why = 'The Porelo on this machine cannot say what is installed: it is older than this window.';
    } on FormatException catch (ex) {
      why = ex.message;
    }
    if (!identical(asked, _asked)) return;
    said = answer;
    if (!lost) _awaited = false;
    // Only a read that still comes keeps what was known before.
    if (!_awaited) last = null;
    problem = why;
    readAt = answer == null ? readAt : DateTime.now();
    busy = false;
    notifyListeners();
  }

  /// Forgets what was read, and any answer still on its way: it was of a machine no longer shown.
  void forget() {
    _asked = null;
    _awaited = false;
    last = null;
    said = null;
    readAt = null;
    problem = null;
    busy = false;
    notifyListeners();
  }
}
