import 'dart:async';

import 'package:flutter/material.dart';
import 'package:guided_walk/guided_walk.dart';
import 'package:porelo_frontend/client.dart';

import '../app/this_computer.dart';
import '../app/connections.dart';
import '../app/credential_instances.dart' show SignInReadiness, credentialIdFor, signInReadiness;
import '../app/forge_records.dart' show forgeHostOf;
import '../app/forge_uses.dart' show servicesWords;
import '../app/new_connection.dart';
import '../app/shown_address.dart' show saidShown;
import 'choice_field.dart';
import 'pick_a_file.dart';
import 'tokens.dart';
import 'dialog_scroll.dart';

/// What a value kept outside the vault means, said wherever such a value is chosen or shown.
const notInTheVault =
    'Not in the vault: it is kept in plain form on the machine, where anyone who '
    "can read this account's files can read it, and locking the vault does not protect it.";

/// Whose a credential made here can be: a task's credentials are made by the machine for the task, never here.
const _holders = <Choice<String>>[
  Choice('PERSON', 'You', id: Key('holder-PERSON'), means: 'Used for what you do and what your tasks do in your name.'),
  Choice('HOST', 'This machine, for everybody who uses it', id: Key('holder-HOST')),
  Choice('ORGANIZATION', 'The organization', id: Key('holder-ORGANIZATION')),
];

/// The kinds a machine knows, offered where an adapter takes them; one it names that is not here is offered by name.
const _kindWords = <String, String>{
  'token': 'A token',
  'ssh-key': 'An SSH key',
  'basic': 'A login and password',
  'header': 'A secret sent in a header',
  'api-key': 'An API key',
};

/// The kinds offered where the machine names no adapter that takes any.
const _anyKinds = <String>['token', 'ssh-key', 'basic'];

/// The instance chosen as "another address", rather than one the machine's project files name.
const _another = '';

/// Where the value comes from, by kind. A key, a token and a password each have their own ways.
enum _Way { signIn, onTheMachine, ofThisComputer, variable, vault }

/// Asks, step by step, for a credential to declare: what it is, where its value comes from, and
/// — asked of the machine without writing anything — whether it would work.
///
/// [adapters] are the machine's adapters with the instances its project files name; [keys] lists the machine's own
/// ssh keys; [check] is a dry run of the declaration; [address] fills in an address the person came from. With
/// [forAForge] only the adapters that serve a forge, and the forges they are named for, are offered.
Future<NewCredential?> askForAConnection(
  BuildContext context, {
  String address = '',
  bool forAForge = false,
  List<AdapterInfo> adapters = const <AdapterInfo>[],
  required Future<List<SshKey>> Function() keys,
  required Future<CredentialDeclared> Function(NewCredential asked) check,
  required PickAFile pick,
  String keysAt = '',
  Future<void> Function()? makeTheVault,
  Future<void> Function()? openTheVault,
}) => showDialog<NewCredential>(
  context: context,
  builder: (context) => _ConnectionWizard(
    address: address,
    forAForge: forAForge,
    adapters: adapters,
    keys: keys,
    check: check,
    pick: pick,
    keysAt: keysAt,
    makeTheVault: makeTheVault,
    openTheVault: openTheVault,
  ),
);

class _ConnectionWizard extends StatefulWidget {
  const _ConnectionWizard({
    required this.address,
    required this.forAForge,
    required this.adapters,
    required this.keys,
    required this.check,
    required this.pick,
    required this.keysAt,
    this.makeTheVault,
    this.openTheVault,
  });

  /// Makes the machine's vault in a terminal there, or null where nothing here reaches that machine.
  final Future<void> Function()? makeTheVault;

  /// Opens the machine's vault in a terminal there, or null likewise.
  final Future<void> Function()? openTheVault;

  /// An address the person came from, or empty.
  final String address;

  /// Whether only what serves a forge is offered.
  final bool forAForge;
  final List<AdapterInfo> adapters;
  final Future<List<SshKey>> Function() keys;
  final Future<CredentialDeclared> Function(NewCredential asked) check;
  final PickAFile pick;
  final String keysAt;

  @override
  State<_ConnectionWizard> createState() => _ConnectionWizardState();
}

/// One instance the wizard offers: an adapter at an address.
typedef _Offered = ({String adapter, String address, List<String> services});

class _ConnectionWizardState extends State<_ConnectionWizard> {
  int _step = 0;

  /// The offered instance chosen, by its key, [_another] for one typed, or null before a choice.
  String? _instance;
  String? _adapter;

  /// Whether several adapters are offered for the address the person came from.
  bool _severalFit = false;
  late final _address = TextEditingController(text: widget.address);
  final _path = TextEditingController();

  /// The one service chosen as the exception, or empty for every service of the instance.
  String _service = '';
  final Set<String> _functions = <String>{};
  String _holder = 'PERSON';
  final _account = TextEditingController();
  String? _kind;
  final _header = TextEditingController();
  final _id = TextEditingController();
  bool _idTyped = false;

  _Way? _way;
  String _keyPath = '';
  bool _intoTheVault = false;
  final _key = TextEditingController();
  String? _keyRefused;
  final _variable = TextEditingController();
  Future<List<SshKey>>? _keys;

  CredentialDeclared? _checked;
  String? _checkFailed;

  @override
  void initState() {
    super.initState();
    final from = _normalized(widget.address);
    final known = _offered.where((each) => from.isNotEmpty && from.startsWith(each.address)).toList();
    // An address with a part below the server is taken for no instance, and still fits those of its server.
    final came = widget.address.trim();
    _severalFit =
        _offered.where((each) => '$from $came'.split(' ').any((it) => it.startsWith(each.address))).length > 1;
    _instance = switch (known) {
      [] => from.isEmpty ? null : _another,
      [final one] => _keyOf(one),
      // Two adapters serve that address: the person picks one by its name.
      _ => null,
    };
    _suggestAnId();
  }

  @override
  void dispose() {
    for (final each in <TextEditingController>[_address, _path, _account, _header, _id, _key, _variable]) {
      each.dispose();
    }
    super.dispose();
  }

  static String _keyOf(_Offered offered) => '${offered.adapter} ${offered.address}';

  /// The address as the machine names an instance: scheme, host and port, ending in `/`; empty where it is none.
  static String _normalized(String typed) {
    final text = typed.trim();
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme.isEmpty || uri.host.isEmpty || uri.userInfo.isNotEmpty) return '';
    // A part below the server goes into Path, never dropped: dropped, the credential would cover the whole instance.
    if (uri.path.isNotEmpty && uri.path != '/' || uri.hasQuery || uri.hasFragment) return '';
    return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}/';
  }

  /// The adapters whose describe was not refused.
  List<AdapterInfo> get _usable => widget.adapters.where((each) => each.refused.isEmpty).toList();

  /// The adapters offered: every usable one, or those that serve a forge where one is connected.
  List<AdapterInfo> get _offerable =>
      widget.forAForge ? _usable.where((each) => each.service('review') != null).toList() : _usable;

  /// Whether another adapter is offered at the address of [one].
  bool _sharesItsAddress(_Offered one) => _offered.where((other) => other.address == one.address).length > 1;

  /// Every instance the machine's project files name, once per adapter and address.
  List<_Offered> get _offered {
    final seen = <String, _Offered>{};
    for (final adapter in _offerable) {
      for (final instance in adapter.instances) {
        if (widget.forAForge && instance.service != 'review') continue;
        final key = '${adapter.adapter} ${instance.address}';
        final had = seen[key];
        seen[key] = (
          adapter: adapter.adapter,
          address: instance.address,
          services: <String>{...?had?.services, instance.service}.toList(),
        );
      }
    }
    return seen.values.toList();
  }

  /// The instance the first step describes, or null while it is not one yet.
  CredentialInstance? get _chosenInstance {
    final chosen = _instance;
    if (chosen == null) return null;
    if (chosen != _another) {
      final offered = _offered.where((each) => _keyOf(each) == chosen).firstOrNull;
      if (offered == null) return null;
      return CredentialInstance(adapter: offered.adapter, address: offered.address, path: _pathText);
    }
    final address = _normalized(_address.text);
    if (_adapter == null || address.isEmpty) return null;
    return CredentialInstance(adapter: _adapter!, address: address, path: _pathText);
  }

  String get _pathText => _path.text.trim().replaceAll(RegExp(r'^/+'), '');

  AdapterInfo? get _chosenAdapter {
    final name = _chosenInstance?.adapter ?? _adapter;
    return widget.adapters.where((each) => each.adapter == name).firstOrNull;
  }

  /// The services a credential of the chosen instance can serve: its adapter's own, and for a forge also git, which
  /// Porelo's built-in git adapter serves at every instance with git addresses, so an ssh key is one of them.
  List<AdapterService> get _services {
    final adapter = _chosenAdapter;
    if (adapter == null) return const <AdapterService>[];
    final builtIn = _usable.where((each) => each.builtIn).firstOrNull?.service('git');
    final ownGit = adapter.service('git') != null;
    return <AdapterService>[
      ...adapter.services,
      if (!adapter.builtIn && !ownGit && builtIn != null && adapter.gitAddresses.isNotEmpty) builtIn,
    ];
  }

  /// The kinds the chosen instance takes: its one service's, or any of its services'.
  List<String> get _kinds {
    final all = _services;
    if (all.isEmpty) return _anyKinds;
    final services = _service.isEmpty ? all : all.where((each) => each.name == _service);
    final kinds = <String>{for (final each in services) ...each.credentialKinds}.toList();
    return kinds.isEmpty ? _anyKinds : kinds;
  }

  List<Choice<_Way>> get _ways => switch (_kind) {
    'ssh-key' => const <Choice<_Way>>[
      Choice(_Way.onTheMachine, 'A key already on the machine', id: Key('way-machine')),
      Choice(_Way.ofThisComputer, 'A key on this computer, sent into the vault', id: Key('way-computer')),
      Choice(_Way.variable, 'An environment variable on the machine', id: Key('way-variable')),
    ],
    'basic' => const <Choice<_Way>>[
      Choice(_Way.vault, 'I type the password into a terminal; it goes into the vault', id: Key('way-vault')),
      Choice(_Way.variable, 'An environment variable on the machine that holds the password', id: Key('way-variable')),
    ],
    null => const <Choice<_Way>>[],
    _ => <Choice<_Way>>[
      if (_signInFits && (_signIn == SignInReadiness.ready || _signIn == SignInReadiness.unknown))
        const Choice(
          _Way.signIn,
          'I sign in at the forge in my browser',
          id: Key('way-sign-in'),
          means: 'A terminal shows an address and a code, and you confirm in your browser. No token is typed.',
        ),
      const Choice(_Way.vault, 'I type it into a terminal; it goes into the vault', id: Key('way-vault')),
      const Choice(_Way.variable, 'An environment variable on the machine', id: Key('way-variable')),
    ],
  };

  /// Whether a sign-in stores what was asked: it stores the person's token for the whole instance, with the account
  /// the forge signs in, so a narrower or another holder's credential is never offered one.
  bool get _signInFits =>
      _kind == 'token' && _holder == 'PERSON' && _pathText.isEmpty && _service.isEmpty && _account.text.trim().isEmpty;

  /// How the forge's sign-in stands for the chosen instance, as the machine's adapters answered.
  SignInReadiness get _signIn {
    final instance = _chosenInstance;
    return instance == null ? SignInReadiness.notServed : signInReadiness(widget.adapters, instance);
  }

  /// What the choices so far describe, the key's contents included only where it is sent.
  NewCredential get _asked {
    final instance = _chosenInstance!;
    final kind = _kind!;
    final exception = _service.isEmpty
        ? null
        : CredentialException(service: _service, functions: _functions.toList()..sort());
    final holder = CredentialHolder(kind: _holder);
    final account = _account.text.trim();
    // The kind's values that are not secret, by the keys the daemon reads: a header's name, a basic login's user.
    final parameters = <String, String>{
      if (kind == 'header') 'header': _header.text.trim(),
      if (kind == 'basic') 'user': account,
    };
    NewCredential made(String source, Storing storing, {String? location, String? fromFile, String? key}) =>
        NewCredential(
          id: _id.text.trim(),
          instance: instance,
          exception: exception,
          holder: holder,
          account: account.isEmpty ? null : account,
          kind: kind,
          parameters: parameters,
          source: source,
          storing: storing,
          location: location,
          fromFile: fromFile,
          key: key,
        );
    return switch (_way!) {
      _Way.signIn => made('VAULT', Storing.signIn),
      _Way.onTheMachine when _intoTheVault => made('VAULT', Storing.onTheMachine, fromFile: _keyPath),
      _Way.onTheMachine => made('FILE', Storing.nothing, location: _keyPath),
      _Way.ofThisComputer => made('VAULT', Storing.sendTheKey, key: _key.text),
      _Way.variable => made('ENVIRONMENT', Storing.nothing, location: _variable.text.trim()),
      _Way.vault => made('VAULT', Storing.inATerminal),
    };
  }

  String? get _idRefused => notACredentialId(_id.text.trim());

  bool get _describedEnough =>
      _chosenInstance != null &&
      _kind != null &&
      _kinds.contains(_kind) &&
      _idRefused == null &&
      (_kind != 'basic' || _account.text.trim().isNotEmpty) &&
      (_kind != 'header' || _header.text.trim().isNotEmpty);

  bool get _valueEnough => switch (_way) {
    null => false,
    _Way.onTheMachine => _keyPath.isNotEmpty && !_keyPath.endsWith('.pub'),
    _Way.ofThisComputer => _key.text.trim().isNotEmpty,
    _Way.variable => _variable.text.trim().isNotEmpty,
    _Way.vault || _Way.signIn => true,
  };

  /// Fills the id from the instance, the account and the kind until the person types one of their own.
  void _suggestAnId() {
    if (_idTyped) return;
    final instance = _chosenInstance;
    _id.text = instance == null
        ? ''
        : credentialIdFor(instance, login: _account.text.trim(), prefix: _kind == null ? '' : _kind!);
  }

  void _choose(void Function() change) => setState(() {
    change();
    if (_kind != null && !_kinds.contains(_kind)) {
      _kind = null;
      _way = null;
    }
    if (_way == _Way.signIn && !_signInFits) _way = null;
    _suggestAnId();
    _checks++;
    _checked = null;
    _checkFailed = null;
  });

  /// Counts the checks, so the answer to an earlier declaration never lands on a later one.
  int _checks = 0;

  /// Back never carries a secret: a key sent from here is chosen again.
  void _back() => _choose(() {
    _key.clear();
    _keyRefused = null;
    _step--;
  });

  Future<void> _next() async {
    if (_step == 1 && _way == _Way.ofThisComputer) {
      final refused = notAPrivateKey(_key.text);
      if (refused != null) {
        // Out of the field at once: what was put there is not kept, whatever it was.
        _key.clear();
        setState(() => _keyRefused = refused);
        return;
      }
    }
    _choose(() => _step++);
    if (_step == 2) await _check();
  }

  Future<void> _check() async {
    final asking = ++_checks;
    bool current() => mounted && asking == _checks;
    try {
      final answer = await widget.check(_asked);
      if (current()) setState(() => _checked = answer);
    } on FeatureNotSupported catch (ex) {
      if (current()) setState(() => _checkFailed = '$ex');
    } on Exception catch (ex) {
      if (current()) setState(() => _checkFailed = 'The machine could not be asked: $ex');
    }
  }

  Future<void> _fillFromAFile() async {
    final chosen = await widget.pick(
      initialDirectory: widget.keysAt.isEmpty ? null : widget.keysAt,
      title: 'Use this key',
    );
    if (chosen == null || !mounted) return;
    try {
      // Whole and at once: a key is a few hundred bytes, and a widget test cannot wait on real I/O.
      final read = readTextFileNow(chosen);
      _choose(() {
        _key.text = read;
        _keyRefused = notAPrivateKey(read);
        if (_keyRefused != null) _key.clear();
      });
    } on Object catch (error) {
      final why = fileRefusal(error);
      if (why == null) rethrow;
      setState(() => _keyRefused = 'That file could not be read: $why');
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = <String>['What it is for', 'Where its secret comes from', 'Check it'];
    return AlertDialog(
      key: const Key('connection-wizard'),
      title: Text('Add a credential — ${_step + 1} of 3: ${steps[_step]}'),
      content: SizedBox(
        width: Sizes.dialog,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            // A floating label rises above its field, into one that touches it.
            spacing: Space.small,
            children: switch (_step) {
              0 => _whatItIs(context),
              1 => _whereItsValueComesFrom(),
              _ => _whetherItWouldWork(context),
            },
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('connection-leave'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Leave it'),
        ),
        if (_step > 0) TextButton(key: const Key('wizard-back'), onPressed: _back, child: const Text('Back')),
        if (_step < 2)
          FilledButton(
            key: const Key('wizard-next'),
            onPressed: (_step == 0 ? _describedEnough : _valueEnough) ? () => unawaited(_next()) : null,
            child: const Text('Next'),
          )
        else
          FilledButton(
            key: const Key('connection-add'),
            onPressed: _checked?.canBeAdded ?? false ? () => Navigator.of(context).pop(_asked) : null,
            child: const Text('Add it'),
          ),
      ],
    );
  }

  List<Widget> _whatItIs(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final refused = widget.adapters.where((each) => each.refused.isNotEmpty).toList();
    final forge = widget.address.trim();
    return <Widget>[
      if (widget.forAForge && _severalFit)
        Text(
          '${saidShown(forgeHostOf(forge) ?? forge)} can be one of several kinds of server. Choose the kind that runs there.',
          key: const Key('connection-why-asked'),
        ),
      ChoiceField<String>(
        id: const Key('connection-instance'),
        label: 'Where it is used',
        value: _instance,
        onChanged: (chosen) => _choose(() {
          _instance = chosen;
          _service = '';
          _functions.clear();
        }),
        choices: <Choice<String>>[
          for (final each in _offered)
            Choice(
              _keyOf(each),
              // Where two serve the address, the adapter leads, since a long line is cut at its end.
              _sharesItsAddress(each) ? '${each.adapter} at ${each.address}' : '${each.address} (${each.adapter})',
              id: Key('instance ${_sharesItsAddress(each) ? '${each.adapter} ' : ''}${each.address}'),
              means: _offered.length < 2 ? '' : 'Used by your projects for ${servicesWords(each.services)}.',
            ),
          const Choice(_another, 'Another address', id: Key('instance-other')),
        ],
      ),
      if (_instance == _another) ...<Widget>[
        ChoiceField<String>(
          id: const Key('connection-adapter'),
          label: 'What kind of server it is',
          value: _adapter,
          onChanged: (chosen) => _choose(() {
            _adapter = chosen;
            _service = '';
            _functions.clear();
          }),
          choices: <Choice<String>>[
            for (final each in _offerable)
              Choice(
                each.adapter,
                each.builtIn ? 'Any git server' : each.adapter,
                id: Key('adapter ${each.adapter}'),
                means: 'For ${servicesWords([for (final service in each.services) service.name])}.',
              ),
          ],
        ),
        TextField(
          key: const Key('connection-address'),
          controller: _address,
          onChanged: (_) => _choose(() {}),
          decoration: InputDecoration(
            labelText: 'The server\'s address, such as https://forge.example.org/',
            errorText: _address.text.trim().isNotEmpty && _normalized(_address.text).isEmpty
                ? 'Only the server, such as https://forge.example.org/. What follows it goes into the next field.'
                : null,
          ),
        ),
      ],
      if (_instance != null)
        TextField(
          key: const Key('connection-path'),
          controller: _path,
          onChanged: (_) => _choose(() {}),
          decoration: const InputDecoration(
            labelText: 'Only for a part of it — optional, such as acme/ for one organization',
          ),
        ),
      if (widget.forAForge && _offerable.isEmpty)
        Text(
          'This machine cannot work with any forge yet: nothing for one is installed.',
          key: const Key('connection-no-forge-adapter'),
          style: small,
        ),
      for (final each in refused)
        Text(
          '${each.adapter} is not offered: ${each.refused}',
          key: Key('adapter-refused ${each.adapter}'),
          style: small,
        ),
      if (_services.isNotEmpty) ...<Widget>[
        ChoiceField<String>(
          id: const Key('connection-services'),
          label: 'What Porelo may use it for',
          value: _service,
          onChanged: (chosen) => _choose(() {
            _service = chosen ?? '';
            _functions.clear();
          }),
          choices: <Choice<String>>[
            const Choice('', 'Everything this kind of key or token is good for', id: Key('service-all')),
            for (final service in _services)
              Choice(
                service.name,
                service.name == 'git' ? 'Only to fetch and push' : 'Only for ${servicesWords([service.name])}',
                id: Key('service ${service.name}'),
              ),
          ],
        ),
        if (_services.where((each) => each.name == _service).firstOrNull case final service?)
          Wrap(
            spacing: Space.small,
            children: <Widget>[
              for (final function in service.functions)
                FilterChip(
                  key: Key('function $function'),
                  label: Text(function.replaceAll('-', ' ')),
                  selected: _functions.contains(function),
                  onSelected: (on) => _choose(() => on ? _functions.add(function) : _functions.remove(function)),
                ),
            ],
          ),
        if (_service.isNotEmpty)
          Text(
            _functions.isEmpty
                ? 'For all of it. Choose above to allow only a part.'
                : 'Only to ${_functions.map((each) => each.replaceAll('-', ' ')).join(', ')}. For the rest Porelo uses another credential for this '
                      'server, if there is one.',
            style: small,
          ),
      ],
      ChoiceField<String>(
        id: const Key('connection-holder'),
        label: 'Who it belongs to',
        value: _holder,
        onChanged: (chosen) => _choose(() => _holder = chosen ?? 'PERSON'),
        choices: _holders,
      ),
      ChoiceField<String>(
        id: const Key('connection-kind'),
        label: 'What kind it is',
        value: _kind,
        onChanged: (chosen) => _choose(() {
          _kind = chosen;
          _way = null;
        }),
        choices: <Choice<String>>[
          for (final kind in _kinds)
            Choice(
              kind,
              _kindWords[kind] ?? kind,
              id: Key('kind $kind'),
              means: kind == 'token' ? 'A restricted, read-only token is enough to fetch a repository.' : '',
            ),
        ],
      ),
      if (_kind == 'header')
        TextField(
          key: const Key('connection-header'),
          controller: _header,
          onChanged: (_) => _choose(() {}),
          decoration: const InputDecoration(labelText: 'The header\'s name, such as X-Api-Key'),
        ),
      TextField(
        key: const Key('connection-account'),
        controller: _account,
        onChanged: (_) => _choose(() {}),
        decoration: InputDecoration(
          labelText: _kind == 'basic' ? 'The login name there' : 'The account name there — optional',
          helperText: 'Where it can, Porelo asks the server which account it belongs to, and refuses it when that is another one.',
          helperMaxLines: 2,
        ),
      ),
      TextField(
        key: const Key('connection-name'),
        controller: _id,
        onChanged: (_) => _choose(() => _idTyped = true),
        decoration: InputDecoration(
          labelText: 'A name for it in Porelo',
          errorText: _id.text.isEmpty ? null : _idRefused,
          errorMaxLines: 2,
        ),
      ),
    ];
  }

  List<Widget> _whereItsValueComesFrom() {
    final way = _way;
    return <Widget>[
      ChoiceField<_Way>(
        id: const Key('connection-way'),
        label: 'Where its secret comes from',
        value: way,
        onChanged: (chosen) => _choose(() {
          _way = chosen;
          if (chosen == _Way.onTheMachine) _keys ??= widget.keys()..ignore();
        }),
        choices: _ways,
      ),
      if (way == _Way.onTheMachine) ...<Widget>[
        KeyOnTheMachine(
          keys: _keys!,
          chosen: _keyPath,
          // Trimmed once, where it is kept: the check and what is sent then read the same path.
          onChosen: (path) => _choose(() => _keyPath = path.trim()),
          onTyped: (path) => _choose(() => _keyPath = path.trim()),
        ),
        ChoiceField<bool>(
          id: const Key('connection-keep'),
          label: 'Where the key is kept',
          value: _intoTheVault,
          onChanged: (chosen) => _choose(() => _intoTheVault = chosen ?? false),
          choices: const <Choice<bool>>[
            Choice(false, 'It stays in its file', id: Key('keep-where-it-lies'), means: notInTheVault),
            Choice(
              true,
              'It is copied into the vault',
              id: Key('keep-in-the-vault'),
              means:
                  'The machine reads the file itself, and nothing of it passes through this window. The file stays where '
                  'it is.',
            ),
          ],
        ),
      ],
      if (way == _Way.ofThisComputer) ...<Widget>[
        // A private key: blanked, and left out of what a walk writes down.
        WalkSecret(
          child: TextField(
            key: const Key('connection-private-key'),
            controller: _key,
            minLines: 3,
            maxLines: 6,
            onChanged: (_) => _choose(() => _keyRefused = null),
            decoration: InputDecoration(
              labelText: 'The private key — paste it, or take it from a file below',
              errorText: _keyRefused,
              errorMaxLines: 3,
            ),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        OutlinedButton.icon(
          key: const Key('connection-key-from-file'),
          onPressed: () => unawaited(_fillFromAFile()),
          icon: const Icon(Icons.folder_open, size: Sizes.rowIcon),
          label: const Text('Take it from a key file on this computer'),
        ),
      ],
      if (way == _Way.variable)
        TextField(
          key: const Key('connection-variable'),
          controller: _variable,
          onChanged: (_) => _choose(() {}),
          decoration: InputDecoration(
            labelText: _kind == 'basic'
                ? 'The name of the variable with the password, such as FORGE_PASSWORD'
                : 'The name of the variable, such as FORGE_TOKEN',
          ),
        ),
      if (way != null)
        Text(_whereItLives(way), key: const Key('connection-lives'), style: Theme.of(context).textTheme.bodySmall),
    ];
  }

  String _whereItLives(_Way way) => switch (way) {
    _Way.signIn =>
      'It will be kept in the vault. Once you add it, a terminal opens with the forge\'s address and code. What the '
          'forge grants goes straight to the machine, never through this window.',
    _Way.onTheMachine when _intoTheVault => 'It will be kept in the vault.',
    _Way.onTheMachine => 'It stays in that file on the machine. $notInTheVault',
    _Way.ofThisComputer =>
      'It will be kept in the vault. The key is sent there once, and this window keeps nothing of it.',
    _Way.variable => 'It stays in that variable on the machine. $notInTheVault',
    _Way.vault =>
      'It will be kept in the vault. Once you add it, a terminal opens where you type it. It goes straight to the '
          'machine, never through this window.',
  };

  /// A vault that is not there, or shut, is fixed at the machine — and then asked about again.
  List<Widget> _aboutTheVault(String outcome) {
    final act = switch (outcome) {
      'NO_VAULT' => (widget.makeTheVault, const Key('connection-make-vault'), 'Make the vault on the machine'),
      'VAULT_LOCKED' => (widget.openTheVault, const Key('connection-open-vault'), 'Open the vault on the machine'),
      _ => null,
    };
    if (act == null || act.$1 == null) return const <Widget>[];
    return <Widget>[
      OutlinedButton(
        key: act.$2,
        onPressed: () async {
          await act.$1!();
          if (!mounted) return;
          _choose(() {});
          await _check();
        },
        child: Text(act.$3),
      ),
    ];
  }

  /// What a refusal means, where the machine's own sentence leaves it unsaid.
  static String _refusalWords(CredentialDeclared checked) => switch (checked.outcome) {
    'COLLIDES' =>
      '${checked.collidesWith.isEmpty ? 'Another credential' : checked.collidesWith} is already there for the same use. '
          'Remove it first, or add this one only for a part, such as one organization.',
    'ACCOUNT_DIFFERS' =>
      'It belongs to ${checked.identity.isEmpty ? 'another account' : 'the account ${checked.identity}'}, not to the one '
          'you named.',
    'ID_INVALID' => 'The machine does not take that name.',
    'ADAPTER_UNKNOWN' => 'This machine cannot work with that kind of server.',
    'INSTANCE_UNKNOWN' => 'There is no server of that kind at this address.',
    'SERVICE_UNKNOWN' || 'FUNCTION_UNKNOWN' => 'That kind of server does not offer what you chose to use it for.',
    'KIND_REFUSED' => 'What you chose to use it for does not take this kind of credential.',
    _ => '',
  };

  List<Widget> _whetherItWouldWork(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final checked = _checked;
    if (_checkFailed != null) {
      return <Widget>[Text(_checkFailed!, key: const Key('connection-check-failed'))];
    }
    if (checked == null) {
      return <Widget>[const Text('Checking it with the machine. Nothing is stored yet…')];
    }
    final asked = _asked;
    final refusal = _refusalWords(checked);
    return <Widget>[
      Text(
        checked.canBeAdded ? 'This can be added.' : 'This cannot be added yet.',
        key: const Key('connection-check-says'),
        style: checked.canBeAdded ? null : text.bodyLarge?.copyWith(color: scheme.error),
      ),
      if (refusal.isNotEmpty) Text(refusal, key: const Key('connection-check-refusal')),
      if (checked.detail.isNotEmpty) Text(checked.detail, key: const Key('connection-check-detail')),
      if (checked.identity.isNotEmpty && checked.outcome != 'ACCOUNT_DIFFERS')
        Text('It belongs to the account ${checked.identity}.', key: const Key('connection-identity')),
      ..._aboutTheVault(checked.outcome),
      if (checked.canBeAdded)
        Text(
          switch (asked.storing) {
            Storing.nothing => 'With “Add it” Porelo remembers where the secret is. The secret itself stays there.',
            Storing.sendTheKey =>
              'With “Add it” the key is sent into the vault. If the machine refuses it, nothing is stored.',
            Storing.onTheMachine =>
              'With “Add it” the machine copies the key into its vault. If it refuses the key, nothing is stored.',
            Storing.inATerminal =>
              'With “Add it” a terminal opens where you type the secret. If the machine refuses it, nothing is stored.',
            Storing.signIn =>
              'With “Add it” a terminal opens to sign in. If you do not finish the sign-in, nothing is stored.',
          },
          key: const Key('connection-next'),
          style: text.bodySmall,
        )
      else
        Text('Go back and change what does not fit.', style: text.bodySmall),
    ];
  }
}

/// The keys the machine's account already has, one picked rather than a path typed blind.
///
/// **Only a key with its private half is offered**: ssh signs with that file. A Porelo that cannot
/// list keys is not a machine without any, so it falls back to a typed path and says why.
class KeyOnTheMachine extends StatelessWidget {
  /// Constructor taking every field.
  const KeyOnTheMachine({
    super.key,
    required this.keys,
    required this.chosen,
    required this.onChosen,
    required this.onTyped,
  });

  /// The keys the machine has, to choose from.
  final Future<List<SshKey>> keys;

  /// The one chosen, or empty.
  final String chosen;

  /// What choosing one does.
  final ValueChanged<String> onChosen;

  /// What typing a path in place of choosing does.
  final ValueChanged<String> onTyped;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SshKey>>(
    future: keys,
    builder: (context, answer) {
      final small = Theme.of(context).textTheme.bodySmall;
      if (answer.hasError) {
        final why = answer.error is FeatureNotSupported
            ? "This machine's Porelo cannot list its keys yet, so its path is typed."
            : 'The machine could not list its keys (${answer.error}), so its path is typed.';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.small,
          children: <Widget>[
            Text(why, key: const Key('connection-keys-unavailable'), style: small),
            TextFormField(
              key: const Key('connection-id'),
              initialValue: chosen,
              onChanged: onTyped,
              decoration: InputDecoration(
                labelText: 'The key file on the machine, not on this computer, such as /home/me/.ssh/id_ed25519',
                errorText: chosen.trim().endsWith('.pub')
                    ? 'That is the public half. Name the private key file — usually the same name '
                          'without .pub.'
                    : null,
                errorMaxLines: 3,
              ),
            ),
          ],
        );
      }
      if (!answer.hasData) {
        return Text('Asking the machine which keys it has…', style: small);
      }
      final offered = answer.data!.where((each) => each.servesWhereItLies).toList();
      if (offered.isEmpty) {
        return Text(
          'This machine has no private key in ~/.ssh or named in ~/.ssh/config. To send one '
          'from this computer, choose “A key on this computer”.',
          key: const Key('connection-no-keys'),
          style: small,
        );
      }
      return ChoiceField<String>(
        id: const Key('connection-key'),
        label: 'Which key',
        hint: "Choose one of the machine's keys",
        value: offered.any((each) => each.path == chosen) ? chosen : null,
        onChanged: (path) {
          if (path != null) onChosen(path);
        },
        choices: <Choice<String>>[
          for (final key in offered)
            Choice(
              key.path,
              key.path,
              id: Key('key ${key.path}'),
              means: <String>[
                <String>[key.type, key.fingerprint, key.comment].where((each) => each.isNotEmpty).join('  '),
                if (key.found == 'CONFIGURED') 'Named by an IdentityFile in ~/.ssh/config.',
                if (key.obstacle.isNotEmpty) key.obstacle,
              ].join('\n'),
            ),
        ],
      );
    },
  );
}
