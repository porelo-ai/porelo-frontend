import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show BlockSignIn;

import '../app/agent_sign_in.dart';
import '../app/fleet_backend.dart';
import 'sign_in_panel.dart';
import 'tokens.dart' show Sizes;

/// The window's sign-in as a building block's page shows it, for the agent that page chooses.
///
/// Only an agent the machine says is not signed in holds anything back: a locked vault or an answer the machine cannot
/// give is the start's to meet, since the block has words, or a wait, of its own for it.
class AgentSignInForBlock extends ChangeNotifier implements BlockSignIn {
  /// Constructor taking the sign-in put on its machine, what tells that the machine's backend may be another, that
  /// backend (null while the machine is not watched), and what tells the person of a sign-in that goes on after the
  /// page let go of it.
  AgentSignInForBlock(this._signingIn, {required this.machines, required this.on, required this.left}) {
    _signingIn.addListener(_told);
    machines.addListener(_reconnected);
  }

  final SigningIn _signingIn;

  /// Notifies when [on] may answer another backend, as after a reconnect.
  final Listenable machines;

  /// The machine's backend, or null while it is not watched.
  final FleetBackend? Function() on;

  /// Tells the person that a sign-in goes on.
  final void Function(String words) left;

  /// Whether the machine said this agent has to sign in, or one signs it in: from then on the box stays.
  bool _needed = false;

  /// The agent followed, and its label.
  (String, String?)? _followed;
  bool _disposed = false;

  static const _startMeetsIt = {'CANNOT_SAY', 'NO_PROVIDER', 'VAULT_LOCKED'};

  @override
  void follow(String? agent, {String? label}) {
    if (_disposed || agent == _followed?.$1) return;
    _followed = agent == null ? null : (agent, label);
    _needed = false;
    _ask();
  }

  /// Asks the machine anew, for a sign-in made elsewhere: the box stays.
  void _ask() {
    _signingIn.forget();
    if (_disposed) return;
    if ((_followed, on()) case ((final agent, final label), final backend?)) {
      unawaited(_signingIn.ask(backend, agent: agent, label: label ?? ''));
    }
  }

  /// What another connection said is not this one's.
  void _reconnected() {
    if (_followed == null || identical(on(), _signingIn.on)) return;
    _needed = false;
    _ask();
  }

  void _told() {
    if (_signingIn.state == 'NOT_SIGNED_IN' || _signingIn.running) _needed = true;
    if (!_disposed) notifyListeners();
  }

  @override
  String? get holds {
    if (_signingIn.asking) return '${_signingIn.machine} is still asked whether ${_signingIn.who} is signed in.';
    if (!_needed) return null;
    if (_signingIn.out) return 'Wait until the sign-in has ended.';
    if (_signingIn.signedIn || _startMeetsIt.contains(_signingIn.state)) return null;
    return 'Sign in to ${_signingIn.who} first.';
  }

  @override
  Widget panel() => ListenableBuilder(
    listenable: this,
    builder: (context, _) => _needed
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SignInPanel(signingIn: _signingIn, keyed: 'block'),
              // A sign-in made at the machine itself is seen only once it is asked again.
              if (!_signingIn.signedIn)
                TextButton.icon(
                  key: const Key('block-sign-in-ask-again'),
                  onPressed: _signingIn.out ? null : _ask,
                  icon: const Icon(Icons.refresh, size: Sizes.rowIcon),
                  label: const Text('Ask again'),
                ),
            ],
          )
        : const SizedBox.shrink(),
  );

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    machines.removeListener(_reconnected);
    _signingIn.removeListener(_told);
    final words = _signingIn.leave();
    _signingIn.dispose();
    super.dispose();
    if (words != null) left(words);
  }
}
