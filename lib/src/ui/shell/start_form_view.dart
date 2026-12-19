import 'package:flutter/material.dart';

import '../../app/run_here.dart';
import '../../app/start_place.dart';
import '../../app/start_work.dart';
import '../pick_a_file.dart';
import '../start_work_view.dart';

/// What a checkout is picked with: the desktop's folder dialog, stood in for in tests.
PickAFolder pickACheckout = pickFolderWithTheDesktop;

/// Shows the form [starting] fills on [place], with what is offered there, and answers once it is closed.
///
/// [pickAFolder] asks for the folder a new checkout is made in, and [runGit] reads a checkout on this computer.
Future<void> showTheStartForm(
  BuildContext context,
  StartWork starting,
  StartPlace place, {
  required PickAFolder pickAFolder,
  required RunHere runGit,
}) => showDialog<void>(
  context: context,
  builder: (context) => ListenableBuilder(
    listenable: place,
    builder: (context, _) {
      final on = place.handlers;
      return StartWorkDialog(
        // What the form reads of a machine is made once for it: another machine, or the first project, begins anew.
        key: ValueKey<(String?, bool)>((place.machine?.name, place.project == null)),
        starting: starting,
        place: place,
        inDefault: on?.inDefault,
        pickACheckout: pickACheckout,
        runGit: runGit,
        onStart: on?.onStart ?? () => false,
        onKeep: on?.onKeep ?? () {},
        onStoreTheCredential: on?.onStoreTheCredential,
        onImportTheSignIn: on?.onImportTheSignIn,
        onLogIn: on?.onLogIn,
        onOpenWithThisDevice: on?.onOpenWithThisDevice,
        onGrant: on?.onGrant,
        onFixInATerminal: on?.onFixInATerminal,
        onStoreTheMissing: on?.onStoreTheMissing,
        machine: on?.machine ?? '',
        thisComputer: on?.thisComputer ?? false,
        checkoutsHere: on?.checkoutsHere ?? false,
        pickAFolder: pickAFolder,
      );
    },
  ),
);
