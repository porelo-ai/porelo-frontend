import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/agent_sign_in.dart';
import '../app/fleet_backend.dart';
import 'sign_in_panel.dart';
import 'tokens.dart';

/// Shows the sign-in of [agent] on the machine behind [backend] over the page, and closes once the machine says it is
/// signed in. Answers whether it is.
Future<bool> showSignInDialog(
  BuildContext context,
  SigningIn signingIn,
  FleetBackend backend, {
  required String agent,
  String label = '',
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _SignInDialog(signingIn, backend, agent: agent, label: label),
  );
  return signingIn.signedIn;
}

/// Shows the sign-in of [agent] as [showSignInDialog] does, on a [signingIn] of its own, and lets go of it once the
/// dialog is closed; [left] is told what to say of a sign-in that goes on by itself.
Future<bool> signInOver(
  BuildContext context,
  SigningIn signingIn,
  FleetBackend backend, {
  required String agent,
  required void Function(String words) left,
  String label = '',
}) async {
  try {
    return await showSignInDialog(context, signingIn, backend, agent: agent, label: label);
  } finally {
    final goesOn = signingIn.leave();
    signingIn.dispose();
    if (goesOn != null) left(goesOn);
  }
}

class _SignInDialog extends StatefulWidget {
  const _SignInDialog(this.signingIn, this.backend, {required this.agent, required this.label});

  final SigningIn signingIn;
  final FleetBackend backend;
  final String agent, label;

  @override
  State<_SignInDialog> createState() => _SignInDialogState();
}

class _SignInDialogState extends State<_SignInDialog> {
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    widget.signingIn.addListener(_told);
    unawaited(widget.signingIn.ask(widget.backend, agent: widget.agent, label: widget.label));
  }

  @override
  void dispose() {
    widget.signingIn.removeListener(_told);
    super.dispose();
  }

  void _told() {
    if (_closed || !mounted || !widget.signingIn.signedIn) return;
    _closed = true;
    // Taken away by itself, never whatever else lies over it, such as the sign-in's terminal.
    Navigator.of(context).removeRoute(ModalRoute.of(context)!);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('sign-in-dialog'),
    title: Text('Sign in to ${widget.label.isEmpty ? widget.agent : widget.label}'),
    content: SizedBox(
      width: Sizes.dialog,
      child: SingleChildScrollView(
        child: SignInPanel(signingIn: widget.signingIn, keyed: 'dialog'),
      ),
    ),
    actions: [
      TextButton(
        key: const Key('sign-in-dialog-close'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );
}
