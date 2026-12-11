import 'dart:convert';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart';

const _usage = '''
porelo-host [--limits LINE] VERB ...
porelo-host up|down (--host-name NAME | --project NAME --account NAME)
            [--public-key "TYPE BASE64"]
            [--forge true|false] [--kvm true|false]
            (--scaleway-project ID [--zone fr-par-1] [--offer EM-I220E-NVME] | --given ADDRESS --host-key "TYPE BASE64")
            [--login-user NAME] [--admin-login LOGIN] [--distribution snapshots|releases]
            [--rental-tag TAG]
            [--give-back-anyway]
            [--memberships | --purge LOGIN ...]
            [--collection FILE --collection-sha256 HEX]
            [--machine-file FILE] [--identity-stdin]
porelo-host check --given ADDRESS --host-key "TYPE BASE64" --public-key "TYPE BASE64"
            [--forge true|false] [--kvm true|false] [--forge-runner-capacity N] [--forge-job-cpus N]
            [--forge-job-memory SIZE] [--collection FILE --collection-sha256 HEX]
porelo-host check --available [--collection FILE --collection-sha256 HEX]
porelo-host find --project NAME --scaleway-project ID [--zone fr-par-1]
porelo-host key set|forget PROVIDER
porelo-host key set scaleway [--from-file FILE]
porelo-host key check scaleway
porelo-host key sign-in FORGE [--client-id ID]
porelo-host --version
porelo-host --collection-info

  up      prepares an existing --given host as root using only --public-key from the local SSH agent; renting remains refused
  down    gives back the tagged rental after its down play; a failed play keeps the host
  --admin-login LOGIN  for up and down of a host that admitted its admins: every root step logs in as LOGIN and runs
          through sudo -n, never as root
  check   reads whether a given machine can carry what is chosen, by the carried collection's own check, as root over
          ssh with only --public-key from the local SSH agent; it changes nothing on the machine. One JSON object on
          standard output. Exit: 0 passed, 1 has findings, 2 the check gave no answer. --available exits 0 when the
          carried collection holds a check, and 4 when not, printing why in one line.
  find    names the server rented for the project now, as one JSON line with its id, address and
          whether it is ready, or exits 69 when none is; it changes nothing
  key     checks and keeps Scaleway's secret key or keeps a forge token, or forgets it;
          set reads from a terminal without echo; Scaleway also accepts an owner-only regular file
          check scaleway checks the stored secret without prompting or changing it;
          sign-in keeps a forge token from the forge's own sign-in: it shows an address and a code to confirm there,
          and keeps the token with its account once confirmed; github.com takes Porelo's app, another instance the
          client id of an app its administrator registered

--limits LINE, before the verb, is this computer's limits line as its Porelo gives it
            (services=F,machines=F,polling=F,retries=F, each 0.1 to 100): how long ssh, a host's command, the
            check and the keyring prompt are waited for follows its factors. Without it, each is 1.0.

One JSON line per step on standard output; the words for a person on standard error.
Exit: 0 done, 64 usage, 65 refused, 69 unreachable, 70 an unforeseen fault, 75 waiting for the person.

--scaleway-project rents from Scaleway Elastic Metal, with the key `key set scaleway` kept; --offer names
            another Elastic Metal offer than EM-I220E-NVME.
--given names a machine that exists already, with its host key; nothing is rented or given back.
--machine-file names the file whose organization part a server's up takes; up of a server refuses without it.
--identity-stdin, with up --given only, reads the host's identity kept in the person's Porelo-Vault from standard
            input, at most 256 KiB of JSON: the server is set up with its SSH host keys and read keys, and is pinned by
            its ed25519 host key once set up.
--memberships reads down's membership holders through the pinned rental login, changing nothing.
--purge LOGIN removes only that person's server account as root before down's play; repeat for each confirmed login.
--give-back-anyway gives the host back after a down play that did not finish; what it held is gone.''';

// Ends with the run's code at once: an HTTPS connection to the provider, kept for reuse, would hold
// the program open for its idle time otherwise.
Future<void> main(List<String> arguments) async {
  try {
    final code = await runHostCommand(arguments);
    await stdout.flush();
    await stderr.flush();
    exit(code);
  } catch (_) {
    // Whatever was not foreseen still ends in one plain line, never a stack trace.
    stderr.writeln('porelo-host: the operation could not be confirmed');
    exit(70);
  }
}

/// The version this command was built as, given by `dart compile exe -Dporelo_host.version=…`.
const _version = String.fromEnvironment('porelo_host.version', defaultValue: 'unreleased');

/// The channel a host installs Porelo from unless one is asked for: the one this command was built for.
/// Only a release's own version, `<major>.<minor>.<patch>` as `tool/package.sh` compiles it from a tag, means
/// `releases`; a snapshot, a pre-release, an empty version and a build from source stay on `snapshots`.
String channelOf(String version) => RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ? 'releases' : 'snapshots';

/// Runs a host command with replaceable SSH and output for contract tests; [version] stands in for the compiled-in one.
Future<int> runHostCommand(
  List<String> arguments, {
  Remote? remote,
  StringSink? output,
  StringSink? errors,
  Map<String, String>? environment,
  Future<Process> Function(String, List<String>)? startSsh,
  String? resolvedExecutable,
  String? version,
  Future<void> Function(String address, String hostKey)? trust,
  Stream<List<int>>? identityInput,
}) async {
  version ??= _version;
  final out = output ?? stdout;
  final err = errors ?? stderr;
  int wrong(String why) => _wrong(why, errors: err);
  // Read before anything else, so no work starts under limits the line would refuse. A run without one has all
  // four at 1.0, whatever ran before it in the same process.
  hostLimits = LimitFactors.standard;
  if (arguments.isNotEmpty && arguments.first == '--limits') {
    if (arguments.length < 2) return wrong('--limits needs the limits line');
    try {
      hostLimits = LimitFactors.parse(arguments[1]);
    } on FormatException catch (error) {
      return wrong('--limits: ${error.message}');
    }
    arguments = arguments.sublist(2);
  }
  if (arguments.length == 1 && arguments.first == '--collection-info') {
    out.writeln('${hostCollection.version} ${hostCollection.sha256} ${hostCollection.fileName}');
    return Exit.done;
  }
  if (arguments.length == 1 && arguments.first == '--version') {
    out.writeln(version);
    return Exit.done;
  }
  if (arguments.isNotEmpty && arguments.first == 'key') {
    return runKeyCommand(arguments.sublist(1), output: out, errors: err);
  }
  if (arguments.isNotEmpty && arguments.first == 'find') return _find(arguments.sublist(1), output: out, errors: err);
  if (arguments.isNotEmpty && arguments.first == 'check') {
    return _check(
      arguments.sublist(1),
      remote: remote,
      output: out,
      errors: err,
      startSsh: startSsh,
      resolvedExecutable: resolvedExecutable,
    );
  }
  if (arguments.isEmpty || !<String>{'up', 'down'}.contains(arguments.first)) return wrong('up or down first');
  final verb = arguments.first;
  final options = <String, String>{};
  var giveBackAnyway = false;
  var memberships = false;
  var identityStdin = false;
  final purge = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final name = arguments[i];
    if (name == '--give-back-anyway' && verb == 'down') {
      giveBackAnyway = true;
    } else if (name == '--memberships' && verb == 'down') {
      memberships = true;
    } else if (name == '--identity-stdin') {
      identityStdin = true;
    } else if (name == '--purge' && verb == 'down' && i + 1 < arguments.length) {
      final login = arguments[++i];
      try {
        checkPurgeLogin(login);
      } on FormatException catch (error) {
        return wrong(error.message);
      }
      purge.add(login);
    } else if (const <String>{
          '--host-name',
          '--rental-tag',
          '--forge',
          '--kvm',
          '--forge-runner-capacity',
          '--forge-job-cpus',
          '--forge-job-memory',
          '--forge-web-port',
          '--forge-git-port',
          '--matrix-port',
          '--project',
          '--account',
          '--public-key',
          '--collection',
          '--collection-sha256',
          '--scaleway-project',
          '--zone',
          '--offer',
          '--given',
          '--host-key',
          '--login-user',
          '--admin-login',
          '--distribution',
          '--machine-file',
          '--bundle',
        }.contains(name) &&
        i + 1 < arguments.length) {
      options[name.substring(2)] = arguments[++i];
    } else {
      return wrong('unknown or incomplete option');
    }
  }
  if (giveBackAnyway && purge.isNotEmpty) return wrong('--purge cannot be combined with --give-back-anyway');
  if (memberships && (giveBackAnyway || purge.isNotEmpty)) {
    return wrong('--memberships cannot be combined with --purge or --give-back-anyway');
  }
  if (!options.containsKey('host-name') && options.containsKey('machine-file') != options.containsKey('bundle')) {
    err.writeln('porelo-host: --machine-file needs --bundle and vice versa');
    return Exit.refused;
  }
  if (options.containsKey('collection') != options.containsKey('collection-sha256')) {
    err.writeln('porelo-host: --collection needs --collection-sha256 and vice versa');
    return Exit.refused;
  }
  if (options['collection-sha256'] case final String digest when !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(digest)) {
    err.writeln('porelo-host: --collection-sha256 must contain 64 hexadecimal digits');
    return Exit.refused;
  }
  final serverOnly = options.containsKey('host-name');
  final needed = <String>[
    if (serverOnly) 'host-name' else ...['project', 'account'],
    if (verb == 'up') 'public-key',
  ];
  if (serverOnly &&
      (options.containsKey('project') || options.containsKey('account') || options.containsKey('bundle'))) {
    return wrong('a server takes no project, account or bundle');
  }
  if (options.containsKey('admin-login') && (!serverOnly || options.containsKey('login-user'))) {
    return wrong('--admin-login goes with --host-name alone, never with --login-user');
  }
  for (final flag in const ['forge', 'kvm']) {
    if (options[flag] != null && !const ['true', 'false'].contains(options[flag])) {
      return wrong('--$flag needs true or false');
    }
  }
  if (options['distribution'] != null && !const ['snapshots', 'releases'].contains(options['distribution'])) {
    return wrong('--distribution needs snapshots or releases');
  }
  final missing = needed.where((n) => !options.containsKey(n)).toList();
  if (missing.isNotEmpty) return wrong('missing ${missing.map((n) => '--$n').join(', ')}');
  final given = options.containsKey('given');
  if (given == options.containsKey('scaleway-project')) return wrong('either --scaleway-project or --given');
  if (given && !options.containsKey('host-key')) return wrong('--given needs --host-key');
  if (identityStdin && !(verb == 'up' && given)) return wrong('--identity-stdin goes with up --given alone');
  if (options['offer'] case final String offer when given || !RegExp(r'^[A-Z0-9][A-Z0-9-]*$').hasMatch(offer)) {
    return wrong('--offer takes an Elastic Metal offer name such as EM-I220E-NVME, with --scaleway-project');
  }
  if (verb == 'up' && (!given || !serverOnly)) {
    err.writeln('Verified SSH-only preparation requires the served Core and host setup contracts.');
    return Exit.refused;
  }
  if (verb == 'up' && !options.containsKey('machine-file')) return wrong('a server needs --machine-file');
  final HostPreparationSettings choices;
  try {
    choices = HostPreparationSettings.fromArguments([
      for (final entry in options.entries) ...['--${entry.key}', entry.value],
    ]);
  } on FormatException catch (error) {
    writeHostStep(
      Step('up', StepState.refused, fix: error.message),
      output: out,
      errors: err,
    );
    return Exit.refused;
  }
  final plan = HostPlan(
    project: options['project'] ?? '',
    account: options['account'] ?? '',
    hostName: options['host-name'],
    existingRentalTag: options['rental-tag'],
    forge: options['forge'] != 'false',
    publicKey: options['public-key'] ?? '',
    preparationSettings: choices,
    collection: options['collection'],
    collectionSha256: options['collection-sha256'],
    loginUser: options['login-user'] ?? (serverOnly ? 'root' : 'ubuntu'),
    distribution: options['distribution'] ?? channelOf(version),
    machineFile: options['machine-file'],
    bundle: options['bundle'],
  );
  final String knownHosts;
  CarriedIdentity? identity;
  try {
    plan.check(forSetup: false);
    if (verb == 'up') {
      try {
        HostFiles.signingFingerprint(plan.publicKey);
      } on HostFilesRefused catch (error) {
        throw FormatException(error.message);
      }
    }
    if (verb == 'up') plan.preparationSettings.check();
    if (given) {
      PreparedHost.read({
        'name': plan.hostName ?? 'given',
        'address': options['given'],
        'ssh_port': 22,
        'ssh_host_key': options['host-key'],
        'services': choices.localServices,
      });
    }
    knownHosts = '${poreloHostProjectLock(HostPlan.lockNameForTag(plan.tag), environment: environment)}.known_hosts';
    // Read and checked whole before any connection: a refused identity changes nothing anywhere.
    if (identityStdin) identity = await CarriedIdentity.readFrom(identityInput ?? stdin, host: plan.hostName!);
  } on FormatException catch (error) {
    writeHostStep(
      Step(verb == 'up' ? 'up' : 'give-back', StepState.refused, fix: error.message),
      output: out,
      errors: err,
    );
    return Exit.refused;
  }
  final HostProvider provider;
  if (given) {
    provider = GivenMachine(address: options['given']!, hostKey: options['host-key']!);
  } else {
    final (key, failed) = await _scalewayKey(errors: err);
    if (key == null) return failed!;
    provider = scalewayFor(options, scalewayOverHttps(key));
  }

  final ssh = OpenSsh(
    knownHosts: File(knownHosts),
    identity: '',
    agentOnly: true,
    agentPublicKey: plan.publicKey,
    start: startSsh,
  );
  final Remote reach;
  try {
    // Once a host admitted its admins, root logs in no more: its steps go by the admin's login and sudo.
    reach = switch (options['admin-login']) {
      final String login => SudoRemote(remote ?? ssh, login),
      null => remote ?? ssh,
    };
  } on FormatException catch (error) {
    return wrong(error.message);
  }
  final run = HostRun(
    provider: provider,
    remote: reach,
    trust: remote == null ? ssh.trust : trust,
    environment: environment,
    emit: (step) => writeHostStep(step, output: out, errors: err),
  );
  if (memberships) return run.memberships(plan);
  return verb == 'up' ? run.up(plan, identity: identity) : run.down(plan, giveBackAnyway: giveBackAnyway, purge: purge);
}

/// `check`: what the carried collection's check answers of a given machine, as one JSON object.
Future<int> _check(
  List<String> arguments, {
  required StringSink output,
  required StringSink errors,
  Remote? remote,
  Future<Process> Function(String, List<String>)? startSsh,
  String? resolvedExecutable,
}) async {
  int wrong(String why) => _wrong(why, errors: errors);
  final options = <String, String>{};
  var availableOnly = false;
  for (var i = 0; i < arguments.length; i++) {
    final name = arguments[i];
    if (name == '--available') {
      availableOnly = true;
    } else if (const <String>{
          '--given',
          '--host-key',
          '--public-key',
          '--collection',
          '--collection-sha256',
          '--forge',
          '--kvm',
          '--forge-runner-capacity',
          '--forge-job-cpus',
          '--forge-job-memory',
          '--forge-web-port',
          '--forge-git-port',
          '--matrix-port',
        }.contains(name) &&
        i + 1 < arguments.length) {
      options[name.substring(2)] = arguments[++i];
    } else {
      return wrong('$name is not an option of check, or lacks its value');
    }
  }
  if (options.containsKey('collection') != options.containsKey('collection-sha256')) {
    return wrong('--collection needs --collection-sha256 and vice versa');
  }
  if (availableOnly && options.keys.any((name) => !name.startsWith('collection'))) {
    return wrong('--available takes only a collection');
  }
  final carried = await readCarriedHostCheck(
    collection: options['collection'],
    collectionSha256: options['collection-sha256'],
    resolvedExecutable: resolvedExecutable,
  );
  if (availableOnly) {
    if (carried.why case final why?) output.writeln(why);
    return carried.files == null ? hostCheckNotCarried : Exit.done;
  }
  for (final flag in const ['forge', 'kvm']) {
    if (options[flag] != null && !const ['true', 'false'].contains(options[flag])) {
      return wrong('--$flag needs true or false');
    }
  }
  if (options['distribution'] != null && !const ['snapshots', 'releases'].contains(options['distribution'])) {
    return wrong('--distribution needs snapshots or releases');
  }
  final missing = const ['given', 'host-key', 'public-key'].where((name) => !options.containsKey(name)).toList();
  if (missing.isNotEmpty) return wrong('missing ${missing.map((name) => '--$name').join(', ')}');

  int answered(HostCheckAnswer answer) {
    output.writeln(jsonEncode(answer));
    return answer.exitCode;
  }

  final files = carried.files;
  if (files == null) {
    return answered(HostCheckAnswer.notAnswered(carried.why ?? 'The collection carried here holds no check.'));
  }
  final HostPreparationSettings choices;
  final address = options['given']!;
  final hostKey = options['host-key']!;
  final publicKey = options['public-key']!;
  try {
    choices = HostPreparationSettings.fromArguments([
      for (final entry in options.entries) ...['--${entry.key}', entry.value],
    ]);
    PreparedHost.read({
      'name': 'given',
      'address': address,
      'ssh_port': 22,
      'ssh_host_key': hostKey,
      'services': choices.localServices,
    });
    HostFiles.signingFingerprint(publicKey);
  } on FormatException catch (error) {
    return answered(HostCheckAnswer.notAnswered(error.message));
  } on HostFilesRefused catch (error) {
    return answered(HostCheckAnswer.notAnswered(error.message));
  }
  // Its own pin, gone with the run: trust() replaces a whole file, and up's or the shared one must not be touched.
  final pinned = await HostFileWriter().createPrivateTemporary(Directory.systemTemp, prefix: 'porelo-check-');
  try {
    final ssh = OpenSsh(
      knownHosts: File('${pinned.path}${Platform.pathSeparator}known_hosts'),
      identity: '',
      agentOnly: true,
      agentPublicKey: publicKey,
      start: startSsh,
      deadline: hostCheckLimit,
    );
    await ssh.trust(address, hostKey);
    return answered(
      await askHostCheck(
        files,
        choices: hostCheckChoices(choices, forge: options['forge'] != 'false', kvm: options['kvm']),
        send: hostCheckSender(remote ?? ssh, address),
      ),
    );
  } finally {
    await pinned.delete(recursive: true);
  }
}

/// `find`: the server rented for `--project` now, asked of the provider alone.
Future<int> _find(List<String> arguments, {required StringSink output, required StringSink errors}) async {
  final err = errors;
  int wrong(String why) => _wrong(why, errors: err);
  final options = <String, String>{};
  for (var i = 0; i < arguments.length; i++) {
    final name = arguments[i];
    if (!const <String>{'--project', '--scaleway-project', '--zone'}.contains(name) || i + 1 >= arguments.length) {
      return wrong('$name is not an option of find');
    }
    final value = arguments[++i];
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(value)) return wrong('$name takes a name, not "$value"');
    options[name.substring(2)] = value;
  }
  final missing = const <String>['project', 'scaleway-project'].where((n) => !options.containsKey(n)).toList();
  if (missing.isNotEmpty) return wrong('missing ${missing.map((n) => '--$n').join(', ')}');
  final (key, failed) = await _scalewayKey(errors: err);
  if (key == null) return failed!;
  return findRented(scalewayFor(options, scalewayOverHttps(key)), options['project']!, out: output, err: err);
}

/// Prints the server [provider] lists for [project] as one JSON line to [out] and returns 0, or says to [err] that
/// none is rented and returns 69, or 65 where the provider fails. Asks [provider] for its list once and nothing else.
Future<int> findRented(
  HostProvider provider,
  String project, {
  required StringSink out,
  required StringSink err,
}) async {
  final RentedHost? host;
  try {
    host = await provider.find(HostPlan.tagFor(project));
  } on ProviderFailed catch (e) {
    // As up and down say it: the provider refused or could not be asked, which is no answer about the server.
    err.writeln('porelo-host: $e');
    return Exit.refused;
  }
  if (host == null) {
    err.writeln('porelo-host: no server of $project is rented');
    return Exit.unreachable;
  }
  out.writeln(jsonEncode({'id': host.id, 'address': host.address, 'ready': host.ready}));
  return Exit.done;
}

/// Scaleway's secret key from the secret store, or null and the code to end with.
Future<(String?, int?)> _scalewayKey({required StringSink errors}) async {
  final err = errors;
  final store = SecretStore.forThisSystem();
  final String? key;
  try {
    key = await store.read(providerKeyName('scaleway'));
  } on SecretStoreFailed {
    err.writeln('porelo-host: the operation could not be confirmed');
    return (null, Exit.refused);
  } finally {
    await store.close();
  }
  if (key == null) {
    return (null, _wrong('no key for scaleway is kept: run `porelo-host key set scaleway` first', errors: err));
  }
  return (key, null);
}

/// The Elastic Metal host [options] name: their project, zone and offer, each with its default.
ScalewayElasticMetal scalewayFor(Map<String, String> options, ScalewayApi api) => ScalewayElasticMetal(
  api: api,
  projectId: options['scaleway-project']!,
  zone: options['zone'] ?? 'fr-par-1',
  offer: options['offer'] ?? 'EM-I220E-NVME',
);

/// Runs key commands with replaceable storage, terminal input, and provider requests.
Future<int> runKeyCommand(
  List<String> arguments, {
  SecretStore Function()? openStore,
  ScalewayApi Function(String)? exchange,
  String? Function()? readKey,
  ForgeGrant Function(String host, String clientId)? grantFor,
  StringSink? output,
  StringSink? errors,
}) async {
  final err = errors ?? stderr;
  int wrong(String reason) {
    err.writeln('porelo-host: $reason\n\n$_usage');
    return Exit.usage;
  }

  int refused(String reason) {
    err.writeln('porelo-host: $reason');
    return Exit.refused;
  }

  if (arguments.isNotEmpty && arguments.first == 'sign-in') {
    return _signIn(arguments.sublist(1), openStore: openStore, grantFor: grantFor, errors: err);
  }
  if (arguments.length < 2 || !<String>{'set', 'forget', 'check'}.contains(arguments.first)) {
    return wrong('key set PROVIDER, key forget PROVIDER, or key check scaleway');
  }
  final verb = arguments.first;
  final scaleway = arguments[1] == 'scaleway';
  final fromFile = verb == 'set' && scaleway && arguments.length == 4 && arguments[2] == '--from-file';
  if ((!fromFile && arguments.length != 2) || (verb == 'check' && !scaleway)) {
    return wrong('key set scaleway [--from-file FILE], key check scaleway, or key set|forget PROVIDER');
  }
  final String name;
  try {
    name = providerKeyName(arguments[1]);
  } on FormatException catch (error) {
    return wrong(error.message);
  }
  if (verb == 'set' && !fromFile && readKey == null && !stdin.hasTerminal) {
    return wrong('key set needs a terminal for its prompt');
  }
  SecretStore? store;
  Future<int> execute() async {
    if (verb == 'forget') {
      store = (openStore ?? SecretStore.forThisSystem)();
      await store!.remove(name);
      err.writeln('porelo-host: the key for ${arguments[1]} is forgotten');
      return Exit.done;
    }
    final String? line;
    if (verb == 'check') {
      store = (openStore ?? SecretStore.forThisSystem)();
      line = await store!.read(name);
      if (line == null) return refused('no key for scaleway is kept: run `porelo-host key set scaleway` first');
    } else if (fromFile) {
      final file = File(arguments[3]);
      if (await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.file) {
        return refused('--from-file needs a regular file, not a symlink');
      }
      if ((Platform.isLinux || Platform.isMacOS) && ((await file.stat()).mode & 0x3f) != 0) {
        return refused('--from-file needs an owner-only file (mode 0600)');
      }
      final content = await file.readAsString();
      if (content.contains('=')) {
        final values = const LineSplitter().convert(content).where((line) {
          final equals = line.indexOf('=');
          return equals >= 0 && line.substring(0, equals).trim() == 'SECRET_KEY';
        }).toList();
        if (values.length != 1) return refused('the file must contain exactly one SECRET_KEY assignment');
        final value = values.single.substring(values.single.indexOf('=') + 1).trim();
        final quoted =
            value.length >= 2 &&
            ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'")));
        line = quoted ? value.substring(1, value.length - 1) : value;
      } else {
        line = content;
      }
    } else if (readKey != null) {
      line = readKey();
    } else {
      final echo = stdin.echoMode;
      try {
        stdin.echoMode = false;
        err.write('Token for ${arguments[1]}: ');
        line = stdin.readLineSync(encoding: utf8);
      } finally {
        stdin.echoMode = echo;
        err.writeln();
      }
    }
    final key = line?.trim() ?? '';
    if (scaleway) {
      final answer = await checkScalewayKey(key, exchange: exchange ?? scalewayOverHttps);
      if (answer.code != Exit.done) {
        err.writeln(answer.message);
        return answer.code;
      }
    } else if (key.isEmpty) {
      return wrong('no key entered at the terminal prompt');
    }
    if (verb == 'set') {
      store ??= (openStore ?? SecretStore.forThisSystem)();
      await store!.write(name, key);
    }
    if (scaleway) {
      (output ?? stdout).writeln('accepted');
    } else {
      err.writeln('porelo-host: the key for ${arguments[1]} is kept in the system\'s store');
    }
    return Exit.done;
  }

  try {
    try {
      return await execute();
    } finally {
      await store?.close();
    }
  } on Exception {
    return refused('the key could not be read or kept; check the input and the system secret store');
  }
}

/// `key sign-in FORGE [--client-id ID]`: the forge's device grant, the code shown on standard error, and the token
/// kept with its account only once the forge named the account. Nothing is kept on any other end.
Future<int> _signIn(
  List<String> arguments, {
  SecretStore Function()? openStore,
  ForgeGrant Function(String host, String clientId)? grantFor,
  required StringSink errors,
}) async {
  if (!(arguments.length == 1 || (arguments.length == 3 && arguments[1] == '--client-id'))) {
    return _wrong('key sign-in FORGE [--client-id ID]', errors: errors);
  }
  if (arguments.first == 'scaleway') {
    return _wrong('scaleway takes a key, not a sign-in: key set scaleway', errors: errors);
  }
  final String host;
  final String name;
  try {
    host = forgeAddress(arguments.first);
    name = providerKeyName(host);
  } on FormatException catch (error) {
    return _wrong(error.message, errors: errors);
  }
  final clientId = signInClientId(host, entered: arguments.length == 3 ? arguments[2] : null);
  if (clientId == null) {
    errors.writeln(
      'porelo-host: no app to sign in to $host with: its administrator registers one, and its client id is given '
      'with --client-id; or keep a token with `porelo-host key set $host`',
    );
    return Exit.refused;
  }
  final grant = (grantFor ?? (host, clientId) => ForgeGrant(host, clientId, call: forgeOverHttps(limits: hostLimits)))(
    host,
    clientId,
  );
  final KeptForgeToken kept;
  try {
    kept = await grant.signIn((code) {
      errors.writeln('Open ${code.verificationUri} and enter the code ${code.userCode}');
      errors.writeln('Waiting for the sign-in at $host to be confirmed there.');
    });
  } on ForgeGrantEnded catch (ended) {
    errors.writeln('porelo-host: ${ended.message}');
    return ended.unreachable ? Exit.unreachable : Exit.refused;
  }
  SecretStore? store;
  try {
    store = (openStore ?? SecretStore.forThisSystem)();
    await store.write(name, kept.encode());
  } on Exception {
    errors.writeln('porelo-host: the token could not be kept; check the system secret store');
    return Exit.refused;
  } finally {
    await store?.close();
  }
  errors.writeln('porelo-host: signed in at $host as ${kept.account}; the token is kept in the system\'s store');
  return Exit.done;
}

int _wrong(String why, {StringSink? errors}) {
  (errors ?? stderr).writeln('porelo-host: $why\n\n$_usage');
  return Exit.usage;
}
