import 'package:flutter/material.dart';

import '../../app/start_place.dart';
import '../../app/start_work.dart';
import '../start_work_view.dart';

/// Shows the form [starting] fills on [place], with what is offered there, and answers once it is closed.
Future<void> showTheStartForm(BuildContext context, StartWork starting, StartPlace place) => showDialog<void>(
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
        onStart: on?.onStart ?? () => false,
        onStoreTheCredential: on?.onStoreTheCredential,
        onImportTheSignIn: on?.onImportTheSignIn,
        onLogIn: on?.onLogIn,
        onOpenWithThisDevice: on?.onOpenWithThisDevice,
        onGrant: on?.onGrant,
        onFixInATerminal: on?.onFixInATerminal,
        onStoreTheMissing: on?.onStoreTheMissing,
        onInstallAnAgent: on?.onInstallAnAgent,
        machine: on?.machine ?? '',
        thisComputer: on?.thisComputer ?? false,
        checkoutsHere: on?.checkoutsHere ?? false,
      );
    },
  ),
);
