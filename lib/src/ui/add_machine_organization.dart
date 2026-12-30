import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/organization_server.dart';
import '../app/server_first_login.dart';
import '../app/server_setup.dart';
import 'command_to_copy.dart';
import 'following_output.dart';
import 'host_token_panel.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// The line that prints the server's own host key fingerprint, run on the server to compare.
const compareCommand = 'ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub';

/// How a server that was lost is brought back, on the step *Its use*.
Widget bringBack(ServerSetup setup) => Folded(
  what: 'how to bring back a server that was lost',
  foldKey: const Key('setup-bring-back'),
  opens: setup.identityWay != IdentityWay.anew,
  child: RadioGroup<IdentityWay>(
    groupValue: setup.identityWay,
    onChanged: (way) => setup.identityWay = way ?? setup.identityWay,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (setup.identityWay != IdentityWay.anew && setup.name.isNotEmpty && setup.chosenBefore == null)
          const Text(
            'Another computer set that server up, so what this wizard does not ask, such as the limits of the forge and '
            'the systems of the VMs, starts with its defaults.',
            key: Key('setup-defaults-again'),
          ),
        const RadioListTile<IdentityWay>(
          key: Key('setup-identity-new'),
          contentPadding: EdgeInsets.zero,
          value: IdentityWay.anew,
          title: Text('Set it up as a new server'),
          subtitle: Text('It gets a new identity, and its card names the new host key.'),
        ),
        const RadioListTile<IdentityWay>(
          key: Key('setup-identity-keepassxc'),
          contentPadding: EdgeInsets.zero,
          value: IdentityWay.fromKeePassXc,
          title: Text('Bring back a server, from KeePassXC'),
          subtitle: Text('It becomes the server it was. A terminal asks for your KeePassXC password.'),
        ),
        const RadioListTile<IdentityWay>(
          key: Key('setup-identity-code'),
          contentPadding: EdgeInsets.zero,
          value: IdentityWay.byCode,
          title: Text('Bring back a server, by its recovery code'),
          subtitle: Text('It becomes the server it was. You type the code you wrote down.'),
        ),
      ],
    ),
  ),
);

/// The step *Its login*: root's login goes to the card of a Machine Admin. [onTerminal] opens a terminal on the server,
/// where `sudo` asks the first login for its password.
List<Widget> loginPage(BuildContext context, OrganizationServer server, {required VoidCallback onTerminal}) {
  final setup = server.setup;
  final theme = Theme.of(context);
  final key = setup.key;
  final line = setup.bootstrapLine;
  final run = setup.bootstrapRun;
  final root = setup.root;
  return <Widget>[
    Text(
      'On an organization’s server only the card of a Machine Admin logs in as root. This replaces the keys there now.',
      style: theme.textTheme.bodySmall,
    ),
    if (setup.fetching)
      const ShortWait('Reading the server’s key…')
    else if (setup.keyProblem case final problem?)
      Text(
        problem,
        key: const Key('setup-key-problem'),
        style: TextStyle(color: theme.colorScheme.error),
      ),
    if (key != null && !setup.compared) ...<Widget>[
      const Text(
        'This computer does not know this key of the server yet. Run this on the server, in its provider’s console or a '
        'login you trust, and compare what it prints:',
      ),
      const CommandToCopy(command: compareCommand, textKey: Key('setup-compare-command')),
      SelectableText(
        key.fingerprint,
        key: const Key('setup-fingerprint'),
        style: theme.textTheme.titleMedium?.copyWith(fontFamily: 'monospace'),
      ),
      if (setup.oldKey case final old?)
        Text(
          'Your own known_hosts holds ${old.host} with another key: ${old.fingerprints.join('; ')}. That is what '
          'usually happens when a provider gives a deleted server’s address to a new one. Once you compared the new '
          'fingerprint, installing takes the old key out of ${old.files.join(', ')}; until then it stays.',
          key: const Key('setup-old-key'),
          style: TextStyle(color: theme.colorScheme.error),
        ),
      OutlinedButton(
        key: const Key('setup-compared'),
        onPressed: () => setup.compared = true,
        child: const Text('I compared this fingerprint'),
      ),
    ],
    if (setup.compared) ...<Widget>[
      Text('The window runs one line on the server as ${setup.firstLogin}, then tries the new login.'),
      Folded(
        what: 'the line',
        foldKey: const Key('setup-show-line'),
        // Typed there by the person, it has to be at hand.
        opens: run?.state == BootstrapRunState.wantsPassword,
        child: line == null
            ? const Text('The line is shown once your identity was read again.')
            : CommandToCopy(command: line, textKey: const Key('host-bootstrap-command')),
      ),
      if (setup.runningBootstrap)
        const ShortWait('Running the line on the server…')
      else if (setup.tryingRoot)
        const ShortWait('Trying the new login…')
      else if (root != null)
        CheckLine(
          mark: CheckMark.of(passed: root.state == RootLoginState.open),
          words: root.state == RootLoginState.open ? 'Root logs in with your Machine Admin card.' : root.words,
          wordsKey: const Key('setup-root-answer'),
        )
      else if (run != null && run.state != BootstrapRunState.ran)
        CheckLine(mark: CheckMark.of(passed: false), words: run.words, wordsKey: const Key('setup-bootstrap-answer')),
      if (!setup.runningBootstrap && !setup.tryingRoot && root?.state != RootLoginState.open)
        Wrap(
          spacing: Space.small,
          runSpacing: Space.small,
          children: <Widget>[
            if (run != null && run.state != BootstrapRunState.ran)
              OutlinedButton(
                key: const Key('setup-open-terminal'),
                onPressed: onTerminal,
                child: const Text('Open a terminal on the server'),
              ),
            TextButton(
              key: const Key('setup-try-root'),
              onPressed: () => unawaited(setup.tryRoot()),
              child: const Text('Only try the new login'),
            ),
          ],
        ),
    ],
  ];
}

/// The button of the step *Its login*, or null while something runs; [onNext] goes on.
Widget? loginButton(OrganizationServer server, {required VoidCallback onNext}) {
  final setup = server.setup;
  if (setup.fetching || setup.runningBootstrap || setup.tryingRoot) return null;
  if (setup.key == null) {
    return FilledButton(
      key: const Key('setup-fetch-key'),
      onPressed: () => unawaited(setup.fetchKnownKey(server.trusts)),
      child: const Text('Check again'),
    );
  }
  if (setup.whyNotLogin == null) {
    return FilledButton(key: const Key('wizard-next'), onPressed: onNext, child: const Text('Next'));
  }
  return FilledButton(
    key: const Key('setup-run-bootstrap'),
    onPressed: setup.compared && setup.bootstrapLine != null ? () => unawaited(setup.runBootstrap()) : null,
    child: const Text('Run the line'),
  );
}

/// The step *Install* of an organization's server, which goes on when the wizard is left.
List<Widget> organizationInstallPage(BuildContext context, OrganizationServer server) {
  final setup = server.setup;
  final run = setup.run;
  final output = run?.session.protocolText ?? '';
  return <Widget>[
    if (setup.preparing) ...<Widget>[
      const LongWork(title: 'Setting up Porelo', nowKey: Key('install-now')),
      const Text('It goes on if you leave; the machine’s row in My machines opens it again.'),
    ],
    if (setup.prepared)
      CheckLine(
        mark: CheckMark.passed,
        words: 'Porelo runs on ${setup.name}, and its card in the organization has its address and key',
        wordsKey: const Key('install-done'),
      ),
    if (setup.prepareProblem case final problem?)
      SelectableText(
        problem,
        key: const Key('setup-prepare-problem'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    // The run stopped on the very line it asked for.
    if (setup.rootCommandAgain case final command?) ...<Widget>[
      Text('Run this on the server, logged in as ${setup.firstLogin}, never on this computer; then try again.'),
      CommandToCopy(command: command, textKey: const Key('preparation-root-command')),
    ],
    if (run != null || setup.preparing)
      Folded(
        what: 'the output',
        foldKey: const Key('install-show-output'),
        opens: setup.prepareProblem != null,
        child: FollowingOutput(text: output, waitingForFirstLine: run?.waitsForFirstLine ?? setup.preparing),
      ),
  ];
}

/// The button of that step, or null while it runs; [onNext] goes on to the token, [onKey] to the login's step, where a
/// changed key is compared anew.
Widget? organizationInstallButton(
  OrganizationServer server, {
  required VoidCallback onNext,
  required VoidCallback onKey,
}) {
  final setup = server.setup;
  if (setup.preparing) return null;
  if (setup.prepared) {
    return FilledButton(key: const Key('wizard-next'), onPressed: onNext, child: const Text('Next'));
  }
  if (setup.mayEnterKeyAgain) {
    return FilledButton(
      key: const Key('preparation-another-key'),
      onPressed: () {
        setup.enterKeyAgain();
        onKey();
      },
      child: const Text('Compare the key again'),
    );
  }
  return FilledButton(
    key: const Key('setup-prepare-again'),
    onPressed: () => unawaited(setup.prepare()),
    child: const Text('Try again'),
  );
}

/// The last step of an organization's server: its forge token.
List<Widget> tokenPage(BuildContext context, OrganizationServer server, {VoidCallback? onUnlock}) => <Widget>[
  Text(
    'The machine reads the organization’s repositories with read keys. It adds them itself, once, with your forge '
    'token, and does not keep the token.',
    style: Theme.of(context).textTheme.bodySmall,
  ),
  Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      CheckLine(
        mark: CheckMark.passed,
        words: 'Porelo runs on ${server.setup.name}',
        wordsKey: const Key('token-machine-ready'),
      ),
      HostTokenPanel(step: server.tokenStep, onUnlock: onUnlock, isShort: true),
    ],
  ),
  if (!server.tokenStep.given) const Text('Left out now, it can be given later on the machine’s page.'),
];
