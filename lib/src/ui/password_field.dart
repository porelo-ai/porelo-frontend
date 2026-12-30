import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Asks for a login that becomes root on a machine, where the account this window works as there may not.
class RootLogin extends StatefulWidget {
  /// Constructor taking the machine's name and what is done with the login.
  const RootLogin({required this.machine, required this.onGiven, super.key});

  /// The machine's name.
  final String machine;

  /// Gets the login.
  final ValueChanged<String> onGiven;

  @override
  State<RootLogin> createState() => _RootLoginState();
}

class _RootLoginState extends State<RootLogin> {
  final _login = TextEditingController(text: 'root');

  void _give() {
    final login = _login.text.trim();
    if (login.isNotEmpty) widget.onGiven(login);
  }

  @override
  void dispose() {
    _login.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.normal,
    children: [
      Text(
        'The account this window works as on ${widget.machine} may not do this. Name the login you set the machine up '
        'with: root, or one that may use sudo.',
      ),
      TextField(
        key: const Key('root-login'),
        controller: _login,
        autofocus: true,
        onSubmitted: (_) => _give(),
        decoration: const InputDecoration(labelText: 'Login', helperText: 'This window keeps it for this machine.'),
      ),
      OutlinedButton(key: const Key('root-login-give'), onPressed: _give, child: const Text('Go on')),
    ],
  );
}

/// Asks for the administrator password of a machine whose `sudo` wants one. What is typed goes to that machine's `sudo`
/// alone and is taken out of the field at once.
class AdministratorPassword extends StatefulWidget {
  /// Constructor taking the machine's name and what is done with the password.
  const AdministratorPassword({required this.machine, required this.onGiven, super.key});

  /// The machine's name.
  final String machine;

  /// Gets the password once.
  final ValueChanged<String> onGiven;

  @override
  State<AdministratorPassword> createState() => _AdministratorPasswordState();
}

class _AdministratorPasswordState extends State<AdministratorPassword> {
  final _password = TextEditingController();

  void _give() {
    final password = _password.text;
    if (password.isEmpty) return;
    _password.clear();
    widget.onGiven(password);
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.normal,
    children: [
      TextField(
        key: const Key('administrator-password'),
        controller: _password,
        autofocus: true,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        onSubmitted: (_) => _give(),
        decoration: InputDecoration(
          labelText: 'The administrator password of ${widget.machine}',
          helperText: 'It goes to the machine’s sudo alone and is not kept.',
        ),
      ),
      OutlinedButton(key: const Key('administrator-password-give'), onPressed: _give, child: const Text('Go on')),
    ],
  );
}
