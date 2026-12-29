import 'dart:convert';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:porelo_host/src/identity_commands.dart';
import 'package:porelo_host/src/identity_on_server.dart' show identityMayBeLeft;

const _usage = '''
porelo-host [--limits LINE] VERB ...
porelo-host up|down --host-name NAME --given ADDRESS --host-key "TYPE BASE64"
            [--public-key "TYPE BASE64"]
            [--people N]
            [--features matrix,forge,kvm,vm-pool,filter,gvisor] [--vm-pool-systems ubuntu,fedora --vm-pool-accounts 1-8]
            [--distribution snapshots|releases]
            [--memberships | --purge LOGIN ...]
            [--collection FILE --collection-sha256 HEX]
            [--machine-file FILE] [--identity-stdin | --identity-sha256 HEX --identity-key "TYPE BASE64"]
porelo-host check --given ADDRESS --host-key "TYPE BASE64" --public-key "TYPE BASE64"
            [--people N]
            [--features LIST] [--vm-pool-systems LIST --vm-pool-accounts N] [--forge-runner-capacity N] [--forge-job-cpus N]
            [--forge-job-memory SIZE] [--collection FILE --collection-sha256 HEX]
porelo-host check --available [--collection FILE --collection-sha256 HEX]
porelo-host setup-script [--collection FILE --collection-sha256 HEX]
porelo-host give-token --host-name NAME --ssh-config FILE --typed FORGE | --variable NAME | --keepassxc FILE
porelo-host keep-identity --host-name NAME --ssh-config FILE --card-key "TYPE BASE64" --keepassxc FILE
porelo-host show-code --host-name NAME --ssh-config FILE --card-key "TYPE BASE64"
porelo-host bring-identity --host-name NAME --address ADDRESS --host-key "TYPE BASE64" --public-key "TYPE BASE64"
            --card-key "TYPE BASE64" --keepassxc FILE | --card-key "TYPE BASE64" --code | --remove HEX
porelo-host key forget FORGE
porelo-host --version
porelo-host --collection-info

  up      prepares the server given as root using only --public-key from the local SSH agent
  down    takes Porelo off the server given by its down play; a play that fails leaves Porelo on it, and the server
          itself always stays yours
  check   reads whether a given machine can carry what is chosen, by the carried collection's own check, as root over
          ssh with only --public-key from the local SSH agent; it changes nothing on the machine. One JSON object on
          standard output. Exit: 0 passed, 1 has findings, 2 the check gave no answer. --available exits 0 when the
          carried collection holds a check, and 4 when not, printing why in one line.
  setup-script
          prints Porelo's setup script as the carried collection holds it. Exit: 4 when it holds none, with the reason on
          standard error.
  give-token
          asks for the forge's token in this terminal, without showing it, and hands it to the host waiting for it, as
          root over ssh by the host's pinned SSH config: typed, from a variable of the environment, or from the entry
          forge-central-token of a KeePassXC file, whose master password it asks for. Exit: the host's own once the
          token was sent; 65 when nothing was sent.
  keep-identity
          reads the identity of a running server, its SSH host keys and read keys, as root over ssh by its pinned SSH
          config and keeps it in a KeePassXC file as the entry porelo-host/NAME, whose master password it asks for. An
          entry with another host key is replaced only after a yes.
  show-code
          shows in this terminal the recovery code of a running server, 13 groups to be written down by hand: its
          ed25519 host key. Whoever has it can pretend to be this server.
  bring-identity
          puts the identity of a lost server on the new one that up then sets up as it, from the KeePassXC file or, with
          --code, from the recovery code typed here. Its last line names the identity for up: --identity-sha256 and
          --identity-key. --remove takes the identity of that SHA-256 away again, and no other one.
          --card-key, for these three, is the ed25519 host key the server's card names: without it, or with another
          key than the server's or the entry's, nothing is kept, shown or sent.
  key     forget FORGE, a host name such as git.example.org, removes the token kept here for that forge

--limits LINE, before the verb, is this computer's limits line as its Porelo gives it
            (services=F,machines=F,polling=F,retries=F, each 0.1 to 100): how long ssh, a host's command, the
            check and the keyring prompt are waited for follows its factors. Without it, each is 1.0.

One JSON line per step on standard output; the words for a person on standard error.
Exit: 0 done, 64 usage, 65 refused, 69 unreachable, 70 an unforeseen fault, 75 waiting for the person.

--given names the machine you have, with its host key.
--people, with up and check only, is how many people the host is for, a whole number above 0. Without it the host works
            it out: 4 GiB of memory for each person.
--machine-file names the file whose organization part up takes; up refuses without it.
--identity-stdin, with up only, reads the host's identity kept in the person's Porelo-Vault from standard
            input, at most 256 KiB of JSON: the server is set up with its SSH host keys and read keys, and is pinned by
            its ed25519 host key once set up.
--identity-sha256 and --identity-key, with up only, name the identity bring-identity put on the server: up checks it
            there, and the server is pinned by --identity-key once set up. down takes --identity-key alone, for a
            server that may answer with it already.
--memberships reads down's membership holders over the pinned host key, changing nothing.
--purge LOGIN removes only that person's server account as root before down's play; repeat for each confirmed login.''';

// Ends with the run's code at once, whatever is still open.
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
    return runKeyCommand(arguments.sublist(1), errors: err);
  }
  if (arguments.isNotEmpty && arguments.first == 'give-token') {
    final GiveTokenRequest request;
    try {
      request = GiveTokenRequest.parse(arguments.sublist(1), environment: environment);
    } on FormatException catch (error) {
      return wrong(error.message);
    } on HostFilesRefused catch (error) {
      err.writeln('porelo-host: ${error.message}');
      return Exit.refused;
    }
    return TokenGiver(request).run();
  }
  if (arguments.isNotEmpty && IdentityCommand.verbs.contains(arguments.first)) {
    final IdentityCommand command;
    try {
      command = IdentityCommand.parse(arguments, environment: environment);
    } on FormatException catch (error) {
      return wrong(error.message);
    } on HostFilesRefused catch (error) {
      err.writeln('porelo-host: ${error.message}');
      return Exit.refused;
    }
    return command.run();
  }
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
  if (arguments.isNotEmpty && arguments.first == 'setup-script') {
    return _setupScript(arguments.sublist(1), output: out, errors: err, resolvedExecutable: resolvedExecutable);
  }
  if (arguments.isEmpty || !<String>{'up', 'down'}.contains(arguments.first)) return wrong('up or down first');
  final verb = arguments.first;
  final options = <String, String>{};
  var memberships = false;
  var identityStdin = false;
  final purge = <String>[];
  for (var i = 1; i < arguments.length; i++) {
    final name = arguments[i];
    if (name == '--memberships' && verb == 'down') {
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
    } else if (<String>{
          if (verb == 'up') ...['--people', '--identity-sha256'],
          '--identity-key',
          '--host-name',
          '--features',
          '--vm-pool-systems',
          '--vm-pool-accounts',
          '--forge-runner-capacity',
          '--forge-job-cpus',
          '--forge-job-memory',
          '--forge-web-port',
          '--forge-git-port',
          '--matrix-port',
          '--public-key',
          '--collection',
          '--collection-sha256',
          '--given',
          '--host-key',
          '--distribution',
          '--machine-file',
        }.contains(name) &&
        i + 1 < arguments.length) {
      options[name.substring(2)] = arguments[++i];
    } else {
      return wrong('unknown or incomplete option');
    }
  }
  BroughtIdentity? brought;
  final identityKey = options['identity-key'];
  try {
    if (verb == 'up' && (identityKey != null || options.containsKey('identity-sha256'))) {
      if (identityStdin) return wrong('--identity-stdin does not go with an identity already on the server');
      if (identityKey == null || !options.containsKey('identity-sha256')) {
        return wrong('--identity-sha256 needs --identity-key and vice versa');
      }
      brought = BroughtIdentity(sha256: options['identity-sha256']!, sshHostKey: identityKey);
    } else if (identityKey != null) {
      checkedEd25519(identityKey);
    }
  } on FormatException catch (error) {
    return wrong(error.message);
  }
  // An `up` that does not get to its run takes the brought identity away itself, since the window leaves it to `up`.
  Future<int> refused(int code) async {
    if (brought case final brought?) {
      await _takeAway(
        brought,
        options,
        remote: remote,
        trust: trust,
        startSsh: startSsh,
        environment: environment,
        emit: (step) => writeHostStep(step, output: out, errors: err),
      );
    }
    return code;
  }

  if (memberships && purge.isNotEmpty) return wrong('--memberships cannot be combined with --purge');
  if (options.containsKey('collection') != options.containsKey('collection-sha256')) {
    err.writeln('porelo-host: --collection needs --collection-sha256 and vice versa');
    return refused(Exit.refused);
  }
  if (options['collection-sha256'] case final String digest when !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(digest)) {
    err.writeln('porelo-host: --collection-sha256 must contain 64 hexadecimal digits');
    return refused(Exit.refused);
  }
  final needed = ['host-name', 'given', 'host-key', if (verb == 'up') 'public-key'];
  if (options['distribution'] != null && !const ['snapshots', 'releases'].contains(options['distribution'])) {
    return refused(wrong('--distribution needs snapshots or releases'));
  }
  final missing = needed.where((n) => !options.containsKey(n)).toList();
  if (missing.isNotEmpty) return refused(wrong('missing ${missing.map((n) => '--$n').join(', ')}'));
  if (identityStdin && verb != 'up') return refused(wrong('--identity-stdin goes with up alone'));
  if (verb == 'up' && !options.containsKey('machine-file')) return refused(wrong('a server needs --machine-file'));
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
    return refused(Exit.refused);
  }
  final plan = HostPlan(
    hostName: options['host-name']!,
    publicKey: options['public-key'] ?? '',
    preparationSettings: choices,
    collection: options['collection'],
    collectionSha256: options['collection-sha256'],
    distribution: options['distribution'] ?? channelOf(version),
    machineFile: options['machine-file'],
  );
  final String knownHosts;
  CarriedIdentity? identity;
  try {
    plan.check();
    if (verb == 'up') {
      try {
        HostFiles.signingFingerprint(plan.publicKey);
      } on HostFilesRefused catch (error) {
        throw FormatException(error.message);
      }
    }
    if (verb == 'up') plan.preparationSettings.check();
    PreparedHost.read({
      'name': plan.hostName,
      'address': options['given'],
      'ssh_port': 22,
      'ssh_host_key': options['host-key'],
      'services': choices.localServices,
    });
    knownHosts = '${poreloHostProjectLock(HostPlan.lockNameFor(plan.hostName), environment: environment)}.known_hosts';
    // Read and checked whole before any connection: a refused identity changes nothing anywhere.
    if (identityStdin) identity = await CarriedIdentity.readFrom(identityInput ?? stdin, host: plan.hostName);
  } on FormatException catch (error) {
    writeHostStep(
      Step(verb == 'up' ? 'up' : 'take-off', StepState.refused, fix: error.message),
      output: out,
      errors: err,
    );
    return refused(Exit.refused);
  }
  final ssh = OpenSsh(
    knownHosts: File(knownHosts),
    identity: '',
    agentOnly: true,
    agentPublicKey: plan.publicKey,
    start: startSsh,
  );
  final run = HostRun(
    server: GivenServer(address: options['given']!, hostKey: options['host-key']!),
    remote: remote ?? ssh,
    trust: remote == null ? ssh.trust : trust,
    environment: environment,
    emit: (step) => writeHostStep(step, output: out, errors: err),
  );
  if (memberships) return run.memberships(plan, identityKey: identityKey);
  return verb == 'up'
      ? run.up(plan, identity: identity, brought: brought)
      : run.down(plan, purge: purge, identityKey: identityKey);
}

/// Takes [brought] off the server that [options] name, or says that it may still lie there.
Future<void> _takeAway(
  BroughtIdentity brought,
  Map<String, String> options, {
  required void Function(Step step) emit,
  Remote? remote,
  Future<void> Function(String address, String hostKey)? trust,
  Future<Process> Function(String, List<String>)? startSsh,
  Map<String, String>? environment,
}) async {
  final HostPlan plan;
  final OpenSsh ssh;
  final address = options['given'] ?? '';
  final hostKey = options['host-key'] ?? '';
  try {
    plan = HostPlan(hostName: options['host-name'] ?? '', publicKey: options['public-key'] ?? '')..check();
    PreparedHost.read({
      'name': plan.hostName,
      'address': address,
      'ssh_port': 22,
      'ssh_host_key': hostKey,
      'services': const HostPreparationSettings().localServices,
    });
    HostFiles.signingFingerprint(plan.publicKey);
    final lock = poreloHostProjectLock(HostPlan.lockNameFor(plan.hostName), environment: environment);
    ssh = OpenSsh(
      knownHosts: File('$lock.known_hosts'),
      identity: '',
      agentOnly: true,
      agentPublicKey: plan.publicKey,
      start: startSsh,
    );
  } on Exception {
    // What names the server is itself what was refused.
    emit(const Step('note', StepState.note, words: identityMayBeLeft));
    return;
  }
  await HostRun(
    server: GivenServer(address: address, hostKey: hostKey),
    remote: remote ?? ssh,
    trust: remote == null ? ssh.trust : trust,
    environment: environment,
    emit: emit,
  ).takeAway(plan, brought);
}

/// `setup-script`: Porelo's setup script out of the carried collection.
Future<int> _setupScript(
  List<String> arguments, {
  required StringSink output,
  required StringSink errors,
  String? resolvedExecutable,
}) async {
  final named = arguments.length == 4 && arguments[0] == '--collection' && arguments[2] == '--collection-sha256';
  if (arguments.isNotEmpty && !named) {
    return _wrong('setup-script takes only --collection FILE --collection-sha256 HEX', errors: errors);
  }
  final carried = await readCarriedSetupScript(
    collection: named ? arguments[1] : null,
    collectionSha256: named ? arguments[3] : null,
    resolvedExecutable: resolvedExecutable,
  );
  if (carried.script case final script?) {
    output.write(script);
    return Exit.done;
  }
  errors.writeln(carried.why);
  return hostCheckNotCarried;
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
          '--people',
          '--features',
          '--vm-pool-systems',
          '--vm-pool-accounts',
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
      await askHostCheck(files, choices: hostCheckChoices(choices), send: hostCheckSender(remote ?? ssh, address)),
    );
  } finally {
    await pinned.delete(recursive: true);
  }
}

/// `key forget FORGE`: removes the token kept here for one forge, with replaceable storage.
Future<int> runKeyCommand(List<String> arguments, {SecretStore Function()? openStore, StringSink? errors}) async {
  final err = errors ?? stderr;
  // No forge's token is taken in here: only one kept earlier is removed.
  if (arguments.length != 2 || arguments.first != 'forget') return _wrong('key forget FORGE', errors: err);
  final String name;
  try {
    name = forgeTokenName(arguments[1]);
  } on FormatException catch (error) {
    return _wrong(error.message, errors: err);
  }
  try {
    final SecretStore store;
    try {
      store = (openStore ?? SecretStore.forThisSystem)();
    } on UnsupportedError {
      // Said of the system alone: a store that opened and then refuses is a fault, never "none is kept".
      err.writeln('porelo-host: no key for ${arguments[1]} is kept here, as porelo-host keeps none on this system');
      return Exit.done;
    }
    try {
      await store.remove(name);
      err.writeln('porelo-host: the key for ${arguments[1]} is forgotten');
      return Exit.done;
    } finally {
      await store.close();
    }
  } on Exception {
    err.writeln('porelo-host: the key could not be forgotten; check the system secret store');
    return Exit.refused;
  }
}

int _wrong(String why, {StringSink? errors}) {
  (errors ?? stderr).writeln('porelo-host: $why\n\n$_usage');
  return Exit.usage;
}
