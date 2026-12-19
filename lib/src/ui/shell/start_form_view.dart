import 'package:flutter/material.dart';

import '../../app/start_form.dart';
import '../../app/start_work.dart';
import '../pick_a_file.dart';
import '../start_work_view.dart';

/// Shows the form [starting] fills, with what [handlers] offer, and answers once it is closed.
///
/// [pickAFolder] asks for the folder a new checkout is made in.
Future<void> showTheStartForm(
  BuildContext context,
  StartWork starting,
  StartFormHandlers handlers, {
  required PickAFolder pickAFolder,
}) async {
  await openStartWork(
    context,
    starting: starting,
    onChangeProject: handlers.onChangeProject,
    onStart: handlers.onStart,
    onKeep: handlers.onKeep,
    onStoreTheCredential: handlers.onStoreTheCredential,
    onImportTheSignIn: handlers.onImportTheSignIn,
    onLogIn: handlers.onLogIn,
    onOpenWithThisDevice: handlers.onOpenWithThisDevice,
    onGrant: handlers.onGrant,
    onFixInATerminal: handlers.onFixInATerminal,
    onStoreTheMissing: handlers.onStoreTheMissing,
    machine: handlers.machine,
    thisComputer: handlers.thisComputer,
    checkoutsHere: handlers.checkoutsHere,
    pickAFolder: pickAFolder,
  );
}
