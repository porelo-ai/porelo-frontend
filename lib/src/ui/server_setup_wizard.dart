import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_host/porelo_host.dart' show VmPool, hostFeatures, vmPoolSystems;

import '../app/hidden_values.dart';
import '../app/host_token_sources.dart';
import '../app/server_first_login.dart';
import '../app/server_setup.dart';
import '../telemetry/press_binding.dart';
import 'command_to_copy.dart';
import 'field_column.dart';
import 'following_output.dart';
import 'hidden_text.dart';
import 'host_check_list.dart';
import 'host_preparation_settings.dart';
import 'tokens.dart';
import 'wizard.dart';

/// Opens a terminal on this computer running [command], and returns once it ended.
typedef OpenServerTerminal = Future<void> Function(BuildContext context, List<String> command);

/// The line that prints the server's own host key fingerprint, run on the server to compare.
const compareCommand = 'ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub';

/// Shows [ServerSetupWizard] as the one dialog it is.
Future<void> showServerSetupWizard(
  BuildContext context, {
  required ServerSetup setup,
  required OpenServerTerminal openTerminal,
  HostTokenStep Function(String host)? token,
  VoidCallback? onUnlock,
}) => showDialog<void>(
  context: context,
  builder: (context) => ServerSetupWizard(setup: setup, openTerminal: openTerminal, token: token, onUnlock: onUnlock),
);

/// Sets a server up as a machine of the organization, one question per page.
///
/// [token] is the last step's giving of the host's forge token, made once the machine is prepared; null leaves the
/// token to the machine's row.
class ServerSetupWizard extends StatefulWidget {
  /// Asks what [setup] needs, opening a terminal on the server by [openTerminal].
  const ServerSetupWizard({required this.setup, required this.openTerminal, this.token, this.onUnlock, super.key});

  /// Opens this computer's Porelo-Vault in a terminal, from the token's page.
  final VoidCallback? onUnlock;

  /// What is asked and proven.
  final ServerSetup setup;

  /// Opens the provider's first login in a terminal.
  final OpenServerTerminal openTerminal;

  /// Gives the prepared host its token, made for the host once its name is known.
  final HostTokenStep Function(String host)? token;

  @override
  State<ServerSetupWizard> createState() => _ServerSetupWizardState();
}

class _ServerSetupWizardState extends State<ServerSetupWizard> {
  late final _address = TextEditingController(text: widget.setup.address);
  late final _login = TextEditingController(text: widget.setup.firstLogin);
  final _pasted = TextEditingController();
  final _goBackTo = ValueNotifier<int?>(null);
  HostTokenStep? _token;
  bool _inTerminal = false;

  /// The address the paste box's text was given for: a key pasted for another server says nothing of this one.
  late String _pastedFor = _setup.address;

  /// The pasted text last handed to the setup, whose outcome the key's page then says.
  String? _taken;

  /// Whether the machine was chosen from the list here, rather than given from where this was asked.
  bool _chosenHere = false;

  ServerSetup get _setup => widget.setup;

  /// The page of the SSH host key, where a start-over opens.
  static const _keyPage = 2;

  @override
  void initState() {
    super.initState();
    _letGoOfTheAddress = hiddenValues.follow(() => [_setup.address]);
    _setup.keyChangedSinceCompared.addListener(_keyChanged);
    _setup.addListener(_setupChanged);
    unawaited(_setup.start());
  }

  late final void Function() _letGoOfTheAddress;

  void _keyChanged() {
    if (!_setup.keyChangedSinceCompared.value) return;
    _setup.keyChangedSinceCompared.value = false;
    _clearPasted();
    _goBackTo.value = null;
    _goBackTo.value = _keyPage;
  }

  void _setupChanged() {
    if (_setup.address == _pastedFor) return;
    _pastedFor = _setup.address;
    _clearPasted();
  }

  void _clearPasted() {
    _pasted.clear();
    _taken = null;
  }

  void _takePasted(String value) {
    _taken = value.trim();
    unawaited(_setup.pasteKey(value));
  }

  /// Why the key's page cannot go on for text pasted but not taken, or null.
  String? get _pastedWaits {
    final text = _pasted.text.trim();
    if (text.isEmpty || text == _taken) return null;
    return 'Press Take the pasted key, or clear the box: what is pasted there is not taken yet.';
  }

  @override
  void dispose() {
    _letGoOfTheAddress();
    _setup.removeListener(_setupChanged);
    _setup.keyChangedSinceCompared.removeListener(_keyChanged);
    for (final field in [_address, _login, _pasted]) {
      field.dispose();
    }
    _goBackTo.dispose();
    _token?.dispose();
    super.dispose();
  }

  Future<void> _openTerminal() async {
    // An empty login would log in as `@address`, whoever ssh then takes that for.
    if (_setup.firstLogin.isEmpty) return;
    final pin = await _setup.pin();
    if (pin == null || !mounted) return;
    setState(() => _inTerminal = true);
    try {
      await widget.openTerminal(
        context,
        firstLoginCommand(pin: pin.file.path, user: _setup.firstLogin, address: _setup.address),
      );
    } finally {
      if (mounted) setState(() => _inTerminal = false);
    }
    // Once the terminal ends, whether the line ran is asked of root itself.
    if (mounted) await _setup.tryRoot();
  }

  Widget _machine(BuildContext context) {
    final choices = _setup.choices;
    final chosen = _setup.name;
    if (_chosenHere && _setup.accessRead && chosen.isNotEmpty && !choices.contains(chosen)) {
      // The organization was read again and the one chosen from the list is no longer offered. A machine given from
      // where this was asked keeps its name, so its refusal is what the page says.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _setup.accessRead && !_setup.choices.contains(_setup.name)) _setup.name = '';
      });
    }
    return FieldColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (choices.isNotEmpty)
          // Its own state reads the first value alone, so another list or choice makes a new field.
          KeyedSubtree(
            key: ValueKey('machine-choices ${<String>[...choices, '/', chosen].join(',')}'),
            child: DropdownButtonFormField<String>(
              key: const Key('setup-machine'),
              initialValue: choices.contains(chosen) ? chosen : null,
              decoration: const InputDecoration(
                labelText: 'Machine name',
                helperText:
                    'A machine the organization lists and you are Machine Admin of, not set up yet or not answering.',
                helperMaxLines: 3,
              ),
              items: [for (final each in choices) DropdownMenuItem(value: each, child: Text(each))],
              onChanged: (value) {
                _chosenHere = true;
                _setup.name = value ?? '';
              },
            ),
          ),
        if (chosen.isNotEmpty)
          RadioGroup<IdentityWay>(
            groupValue: _setup.identityWay,
            onChanged: (value) => _setup.identityWay = value ?? IdentityWay.anew,
            child: const Column(
              children: [
                RadioListTile(
                  key: Key('setup-identity-anew'),
                  value: IdentityWay.anew,
                  title: Text('Set it up as a new server'),
                  subtitle: Text('It gets a new identity, and its card names the new host key.'),
                ),
                RadioListTile(
                  key: Key('setup-identity-keepassxc'),
                  value: IdentityWay.fromKeePassXc,
                  title: Text('Bring back a server, from KeePassXC'),
                  subtitle: Text('It becomes the server it was. A terminal asks for your KeePassXC password.'),
                ),
                RadioListTile(
                  key: Key('setup-identity-code'),
                  value: IdentityWay.byCode,
                  title: Text('Bring back a server, by its recovery code'),
                  subtitle: Text('It becomes the server it was. You type the code you wrote down.'),
                ),
              ],
            ),
          ),
        const Text(
          'A machine not listed yet is listed by an Organization Admin with Add a machine on the organization\'s '
          'page, naming you its first Machine Admin.',
        ),
      ],
    );
  }

  Widget _where(BuildContext context) => FieldColumn(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      HidesFields(
        child: TextField(
          key: const Key('setup-address'),
          controller: _address,
          decoration: const InputDecoration(
            labelText: 'Server address',
            helperText: 'The IP address or name your provider shows for the server.',
          ),
          onChanged: (value) => _setup.address = value,
        ),
      ),
      TextField(
        key: const Key('setup-first-login'),
        controller: _login,
        decoration: const InputDecoration(
          labelText: 'First login',
          hintText: 'e.g. ubuntu',
          helperText: 'The account your provider made for you on the server, as its console or mail names it.',
        ),
        onChanged: (value) => _setup.firstLogin = value,
      ),
      CheckboxListTile(
        key: const Key('setup-provider-ready'),
        contentPadding: EdgeInsets.zero,
        title: const Text('My provider reports the server ready, with its installation finished'),
        subtitle: const Text(
          'Until then the server may answer with its installer\'s SSH key, which is not the one it keeps.',
        ),
        value: _setup.providerReady,
        onChanged: (value) => _setup.providerReady = value == true,
      ),
      if (_setup.sshProblem case final problem?) Text(problem, key: const Key('setup-ssh-problem')),
    ],
  );

  Widget _key(BuildContext context) {
    final key = _setup.key;
    final scheme = Theme.of(context).colorScheme;
    // A start-over opens here, past the pages that would say these.
    final startingOver = _setup.startingOver != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: [
        if (startingOver)
          if (_setup.whyNotMachine case final why?) Text(why, key: const Key('setup-access-state')),
        if (startingOver)
          if (_setup.sshProblem case final problem?) Text(problem, key: const Key('setup-ssh-problem')),
        Wrap(
          spacing: Space.small,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              key: const Key('setup-fetch-key'),
              onPressed: _setup.fetching || _setup.address.isEmpty
                  ? null
                  : () {
                      // A key fetched replaces one pasted, so nothing pasted stands beside it.
                      _clearPasted();
                      unawaited(_setup.fetchKey());
                    },
              child: const Text('Fetch SSH host key'),
            ),
            if (_setup.fetching) const Text('Fetching…', key: Key('setup-fetching')),
          ],
        ),
        HidesFields(
          child: TextField(
            key: const Key('setup-pasted-key'),
            controller: _pasted,
            decoration: const InputDecoration(
              labelText: 'Or paste the key',
              helperText: "The line of the server's /etc/ssh/ssh_host_ed25519_key.pub, if you have it from elsewhere.",
            ),
            onSubmitted: (typed) => onEnter(() => _takePasted(typed)),
            onChanged: (value) {
              // Clearing the box takes back a key that came from it, never one fetched and compared.
              if (value.trim().isEmpty) {
                _taken = null;
                if (_setup.pasted) unawaited(_setup.pasteKey(''));
              }
              setState(() {});
            },
          ),
        ),
        TextButton(
          key: const Key('setup-take-pasted'),
          onPressed: _setup.fetching ? null : () => _takePasted(_pasted.text),
          child: const Text('Take the pasted key'),
        ),
        if (_setup.keyProblem case final problem?) Text(problem, key: const Key('setup-key-problem')),
        if (key != null)
          DecoratedBox(
            key: const Key('setup-key-box'),
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(Radii.small),
            ),
            child: Padding(
              padding: const EdgeInsets.all(Space.normal),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.small,
                children: [
                  Text(_setup.pasted ? 'The pasted key' : 'The key the server answered with'),
                  SelectableText(key.key, style: const TextStyle(fontFamily: 'monospace')),
                  const Text('Its fingerprint:'),
                  SelectableText(
                    key.fingerprint,
                    key: const Key('setup-fingerprint'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontFamily: 'monospace'),
                  ),
                  const Text(
                    'On the server, in its provider\'s console or a login you trust, run this and compare what it '
                    'prints with the fingerprint above:',
                  ),
                  const CommandToCopy(command: compareCommand, textKey: Key('setup-compare-command')),
                ],
              ),
            ),
          ),
        if (_setup.oldKey case final old?)
          Text(
            key: const Key('setup-old-key'),
            'Your own known_hosts holds ${old.host} with another key: ${old.fingerprints.join('; ')}. That is what '
            'usually happens when a provider gives a deleted server\'s address to a new one. Once you compared the '
            'new fingerprint, preparing takes the old key out of ${old.files.join(', ')}; until then it stays.',
            style: TextStyle(color: scheme.error),
          ),
        if (key != null)
          CheckboxListTile(
            key: const Key('setup-compared'),
            contentPadding: EdgeInsets.zero,
            title: const Text('I compared this fingerprint'),
            value: _setup.compared,
            onChanged: (value) => _setup.compared = value == true,
          ),
      ],
    );
  }

  static const _featureWords = {
    'matrix': ('The Matrix homeserver', 'Chat with the host\'s people and agents.'),
    'forge': ('The forge', 'Builds run here, and take memory and CPUs from the tasks.'),
    'kvm': ('KVM', 'Needs a CPU with virtualization; for a job that makes a VM.'),
    'vm-pool': ('The VM pool', 'VMs for the forge\'s jobs; needs the forge and KVM.'),
    'filter': ('The message filter', 'Screens messages from outside before they reach an agent.'),
    'gvisor': ('gVisor', 'A kernel of its own for the tasks of projects that ask for it.'),
  };

  static const _systemNames = {'ubuntu': 'Ubuntu', 'fedora': 'Fedora'};

  /// Takes [feature] in or out; the VM pool brings the forge and KVM, and either of those taken out takes the pool.
  Future<void> _choose(String feature, bool on) async {
    if (!on && feature == 'filter' && !await _withoutFilter()) return;
    if (!mounted) return;
    final features = _setup.chosen.features.toSet();
    if (on) {
      features.add(feature);
      if (feature == 'vm-pool') features.addAll(const ['forge', 'kvm']);
    } else {
      features.remove(feature);
      if (feature == 'forge' || feature == 'kvm') features.remove('vm-pool');
    }
    _setup.chosen = _setup.chosen.withFeatures(features);
  }

  /// Whether the person, warned, still sets the host up without the message filter.
  Future<bool> _withoutFilter() async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('host-filter-warning'),
        title: const Text('Set up without the message filter?'),
        content: const Text(
          'Without the message filter, agents can send no messages, and messages from external senders are held '
          'for you.',
        ),
        actions: [
          FilledButton(
            key: const Key('host-filter-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep the filter'),
          ),
          TextButton(
            key: const Key('host-filter-drop'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Set up without it'),
          ),
        ],
      ),
    );
    return answer == true;
  }

  void _choosePool(VmPool pool) => _setup.chosen = _setup.chosen.withFeatures(_setup.chosen.features, vmPool: pool);

  Widget _vmPool(VmPool pool) => Padding(
    key: const Key('host-vm-pool'),
    padding: const EdgeInsets.only(left: Space.wide),
    child: FieldColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Its systems'),
            for (final system in vmPoolSystems)
              CheckboxListTile(
                key: Key('host-vm-pool $system'),
                contentPadding: EdgeInsets.zero,
                title: Text(_systemNames[system] ?? system),
                value: pool.systems.contains(system),
                // A pool holds at least one system, so its last one stays.
                onChanged: pool.systems.length == 1 && pool.systems.contains(system)
                    ? null
                    : (value) => _choosePool(
                        VmPool(
                          systems: [
                            for (final each in vmPoolSystems)
                              if (each == system ? value == true : pool.systems.contains(each)) each,
                          ],
                          accounts: pool.accounts,
                        ),
                      ),
              ),
          ],
        ),
        Wrap(
          spacing: Space.normal,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Accounts it serves'),
            DropdownButton<int>(
              key: const Key('host-vm-pool-accounts'),
              value: pool.accounts,
              items: [for (var count = 1; count <= 8; count++) DropdownMenuItem(value: count, child: Text('$count'))],
              onChanged: (value) {
                if (value != null) _choosePool(VmPool(systems: pool.systems, accounts: value));
              },
            ),
          ],
        ),
      ],
    ),
  );

  Widget _choices(BuildContext context) {
    final chosen = _setup.chosen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final feature in hostFeatures) ...[
          CheckboxListTile(
            key: Key('host-feature $feature'),
            contentPadding: EdgeInsets.zero,
            title: Text(_featureWords[feature]?.$1 ?? feature),
            subtitle: Text(_featureWords[feature]?.$2 ?? ''),
            value: chosen.has(feature),
            onChanged: (value) => unawaited(_choose(feature, value == true)),
          ),
          if (feature == 'vm-pool' && chosen.vmPool != null) _vmPool(chosen.vmPool!),
        ],
        HostPreparationSettingsForm(
          value: chosen,
          edits: _setup.settingsEdits,
          onChanged: (value) => _setup.chosen = value,
          onEdited: (edits) => _setup.settingsEdits = edits,
        ),
      ],
    );
  }

  Widget _handOver(BuildContext context) {
    final line = _setup.bootstrapLine;
    final root = _setup.root;
    final busy = _inTerminal || _setup.tryingRoot || _setup.runningBootstrap;
    final noLogin = _setup.firstLogin.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: [
        Text(
          'This line runs on the server, as ${_setup.firstLogin.isEmpty ? 'the first login' : _setup.firstLogin}, '
          'never on this computer. It replaces root\'s authorized keys with your Machine Admin card key; from then on '
          'Porelo logs in as root.',
        ),
        if (line == null)
          const Text('The line is shown once your identity was read again.')
        else
          CommandToCopy(command: line, textKey: const Key('host-bootstrap-command')),
        Text(
          'Run it for me runs it as ${_setup.firstLogin} at ${_setup.address}, trusting only the key you compared, '
          'and tries root\'s login right after. Where sudo wants your password, open a terminal on the server instead: '
          'paste the line there, type the password, and close the terminal when it is done; root\'s login is tried then.',
        ),
        Wrap(
          spacing: Space.small,
          runSpacing: Space.small,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              key: const Key('setup-run-bootstrap'),
              onPressed: line == null || busy || noLogin ? null : () => unawaited(_setup.runBootstrap()),
              child: const Text('Run it for me'),
            ),
            OutlinedButton(
              key: const Key('setup-open-terminal'),
              onPressed: busy || noLogin ? null : () => unawaited(_openTerminal()),
              child: const Text('Open a terminal on the server'),
            ),
            OutlinedButton(
              key: const Key('setup-try-root'),
              onPressed: busy ? null : () => unawaited(_setup.tryRoot()),
              child: const Text('Try the root login'),
            ),
            if (_setup.runningBootstrap)
              const Text('Running the bootstrap line on the server…', key: Key('setup-running-bootstrap')),
            if (_setup.tryingRoot) const Text('Trying the root login…', key: Key('setup-trying-root')),
          ],
        ),
        if (noLogin)
          const Text(
            'To run the line from here, give the first login your provider gave you: go Back to Where it is. Try the '
            'root login needs none, where the line has run already.',
            key: Key('setup-no-first-login'),
          ),
        if (_setup.bootstrapRun case final run? when run.state != BootstrapRunState.ran)
          Text(run.words, key: const Key('setup-bootstrap-answer')),
        if (root != null) Text(root.words, key: const Key('setup-root-answer')),
      ],
    );
  }

  Widget _check(BuildContext context) {
    if (_setup.hostCheck == null) {
      return Text(
        key: const Key('host-check-none'),
        _setup.noCheckWhy ?? 'The collection carried here holds no check, so preparing runs without one.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: [
        Wrap(
          spacing: Space.small,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              key: const Key('host-check-run'),
              onPressed: _setup.checking ? null : () => unawaited(_setup.runCheck()),
              child: const Text('Check this machine'),
            ),
            if (_setup.checking) const Text('Checking the machine…', key: Key('host-check-running')),
          ],
        ),
        if (_setup.checkAnswer case final answer?) HostCheckList(answer: answer),
      ],
    );
  }

  WizardActionState get _prepareState {
    if (_setup.preparing) return WizardActionState.running;
    if (_setup.prepared) return WizardActionState.done;
    if (_setup.prepareProblem != null) return WizardActionState.refused;
    return _setup.run == null ? WizardActionState.waiting : WizardActionState.refused;
  }

  Widget _prepare(BuildContext context) {
    final run = _setup.run;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: [
        if (_setup.preparing)
          Text(
            'Preparing machine ${_setup.name}. This can take minutes. It goes on if you close this wizard; its row '
            'opens the protocol again.',
          ),
        if (_setup.prepareProblem case final problem?) Text(problem, key: const Key('setup-prepare-problem')),
        // The run stopped on the very line it asked for: it stands here again, with where it runs.
        if (_setup.rootCommandAgain case final command?) ...[
          Text(
            'Run this on the server, logged in as ${_setup.firstLogin.isEmpty ? 'the first login your provider gave '
                      'you' : _setup.firstLogin}, never on this computer; then prepare again.',
          ),
          CommandToCopy(command: command, textKey: const Key('preparation-root-command')),
        ],
        if (_setup.mayEnterKeyAgain) ...[
          const Text(
            'The machine answered with another SSH host key than the one compared, and nothing of this try stands on '
            'it. Fetch or paste its key again and compare it; this preparation is let go once the new one starts.',
          ),
          FilledButton(
            key: const Key('preparation-another-key'),
            onPressed: _setup.enterKeyAgain,
            child: const Text('Enter the key again'),
          ),
        ] else if (_setup.mayPrepareAgain)
          FilledButton(
            key: const Key('setup-prepare-again'),
            onPressed: () => unawaited(_setup.prepare()),
            child: const Text('Prepare again'),
          ),
        // From the start on: the organization is read and the key fetched again before the command says anything.
        if (run != null || _setup.preparing)
          FollowingOutput(
            text: run?.session.protocolText ?? '',
            waitingForFirstLine: run?.waitsForFirstLine ?? _setup.preparing,
          ),
        if (_setup.prepared)
          const Text('The machine is ready, and its address, SSH host key and ports stand on its card.'),
      ],
    );
  }

  HostTokenStep? get _tokenStep {
    final make = widget.token;
    if (make == null || _setup.name.isEmpty) return null;
    return _token ??= make(_setup.name)..addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The organization read again may take the chosen machine out of the offer.
    listenable: Listenable.merge([_setup, ?_setup.access]),
    builder: (context, _) => Wizard(
      title: 'Set up a machine',
      changes: _setup,
      goBackTo: _goBackTo,
      firstStep: _setup.startingOver == null ? null : _keyPage,
      action: 'Prepare the machine',
      reviewWords: 'This is what will be prepared. Preparing installs Porelo on the server and changes it.',
      steps: [
        WizardStep(
          title: 'Which machine',
          words: 'The organization\'s machine this server becomes.',
          panel: _machine,
          // A start-over is of the machine whose run stopped, and of no other.
          shown: () => _setup.startingOver == null,
          check: () => _setup.whyNotMachine,
          summary: () => [
            'Machine: ${_setup.name}',
            if (_setup.identityWay == IdentityWay.fromKeePassXc) 'It is brought back, from KeePassXC.',
            if (_setup.identityWay == IdentityWay.byCode) 'It is brought back, by its recovery code.',
            if (_setup.replacesALostServer)
              'An earlier server of this name was set up from here and does not answer. It must not come back.',
          ],
        ),
        WizardStep(
          title: 'Where it is',
          words: 'Where this computer reaches the server, and the login your provider gave you.',
          panel: _where,
          check: () => _setup.whyNotWhere,
          beforeNext: _setup.askSsh,
          summary: () => ['Address: ${_setup.address}, first login ${_setup.firstLogin}'],
        ),
        WizardStep(
          title: 'Its SSH host key',
          words: 'The key the server proves itself with, compared on the server before anything logs in.',
          panel: _key,
          check: () => _pastedWaits ?? _setup.whyNotKey,
          summary: () => [
            if (_setup.key case final key?)
              'SSH host key: ${key.fingerprint}${_setup.pasted ? ' (pasted)' : ''}, compared',
          ],
        ),
        WizardStep(
          title: 'What it will run',
          words: 'What the machine is set up for. These can be changed only by setting it up again.',
          panel: _choices,
          check: () => HostPreparationSettingsForm.whyNot(_setup.chosen, _setup.settingsEdits),
          summary: () => [hostFeaturesInWords(_setup.chosen)],
        ),
        WizardStep(
          title: 'Hand the login over',
          words: 'Root\'s login goes to your Machine Admin card key, by one line run on the server.',
          panel: _handOver,
          check: () => _setup.whyNotLogin,
          summary: () => [if (_setup.whyNotLogin == null) 'Root logs in with your Machine Admin card key.'],
        ),
        WizardStep(
          title: 'The check',
          words: 'A check that only reads, and says what would stand in the way.',
          panel: _check,
          check: () => _setup.whyNotCheck,
          summary: () => [if (_setup.hostCheck != null && _setup.whyNotCheck == null) 'The check passed.'],
        ),
      ],
      actionSteps: [
        WizardActionStep(
          title: 'Prepare',
          // It reads as done, so it stands only once that is so.
          words: _prepareState == WizardActionState.done
              ? 'Porelo is installed on the server, and its card in the organization gets its address and key.'
              : '',
          panel: _prepare,
          run: _setup.prepare,
          state: () => _prepareState,
          // Once started, preparing runs on in this computer's setup owner, and the machine's row opens its protocol
          // again; before that, or once it ended, leaving drops the answers and asks.
          goesOnWhenLeft: () => _setup.run?.running ?? false,
        ),
        if (widget.token != null)
          WizardActionStep(
            title: 'Give it your token',
            words:
                'The machine reads the organization\'s repositories with read keys it adds itself, once, with your '
                'forge token. It does not keep the token.',
            panel: (context) => _tokenStep == null
                ? const SizedBox.shrink()
                : HostTokenPanel(step: _tokenStep!, onUnlock: widget.onUnlock),
            run: () async => _tokenStep?.ask(),
            state: () => switch (_tokenStep) {
              null => WizardActionState.refused,
              final step when step.given => WizardActionState.done,
              final step when step.asking || step.giving => WizardActionState.running,
              _ => WizardActionState.waiting,
            },
          ),
      ],
    ),
  );
}

/// What each source of a forge token answered for a host, and the way on from each.
class HostTokenPanel extends StatelessWidget {
  /// Shows [step].
  const HostTokenPanel({required this.step, this.onUnlock, super.key});

  /// The step shown.
  final HostTokenStep step;

  /// Opens this computer's Porelo-Vault in a terminal, where this computer offers it.
  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: step,
    builder: (context, _) {
      final answers = step.answers;
      final offered = step.offered;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.small,
        children: [
          if (step.asking) Text('Reaching ${step.host} and asking where a token is…'),
          if (answers != null)
            for (final answer in answers)
              ListTile(
                key: Key('token-source ${answer.source.name}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(switch (answer.state) {
                  TokenSourceState.found => Icons.check_circle_outline,
                  TokenSourceState.none => Icons.remove_circle_outline,
                  TokenSourceState.failed => Icons.error_outline,
                }),
                title: Text(answer.name),
                subtitle: Text(answer.words),
              ),
          if (answers != null && offered == null)
            const Text('No source holds a token now. Each line above says why, and what to do.'),
          if (step.problem case final problem?) Text(problem, key: const Key('token-problem')),
          if (step.given) Text('${step.host} took the token.', key: const Key('token-given')),
          if (step.hearing) _running(Text('Asking ${step.host} what it says now that it has the token…')),
          Wrap(
            spacing: Space.small,
            runSpacing: Space.small,
            children: [
              if (offered != null && !step.given)
                FilledButton(
                  key: const Key('token-give'),
                  onPressed: step.giving || step.asking ? null : () => unawaited(step.giveFrom(offered)),
                  // While it runs it keeps its colour: greyed, it read as a button that had simply stopped working.
                  style: step.giving
                      ? FilledButton.styleFrom(
                          disabledBackgroundColor: Theme.of(context).colorScheme.primary,
                          disabledForegroundColor: Theme.of(context).colorScheme.onPrimary,
                        )
                      : null,
                  child: step.giving
                      ? _running(
                          Text('Handing the token to ${step.host}…'),
                          colour: Theme.of(context).colorScheme.onPrimary,
                        )
                      : Text(
                          step.onlyTyped
                              ? "Type the owner's token…"
                              : 'Give it the token from ${offered.name.toLowerCase()}',
                        ),
                ),
              OutlinedButton(
                key: const Key('token-ask-again'),
                onPressed: step.asking || step.giving ? null : () => unawaited(step.ask()),
                child: const Text('Ask again'),
              ),
              if (onUnlock != null &&
                  answers?.any((each) => each.source == TokenSource.declared && each.state != TokenSourceState.found) ==
                      true)
                OutlinedButton(onPressed: onUnlock, child: const Text("Open this computer's Porelo-Vault")),
            ],
          ),
        ],
      );
    },
  );

  Widget _running(Widget words, {Color? colour}) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: Space.small,
    children: [
      SizedBox.square(
        dimension: Sizes.mark,
        child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke, color: colour),
      ),
      Flexible(child: words),
    ],
  );
}
