import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_frontend/src/app/connection_trial.dart';
import 'package:porelo_frontend/src/app/lima.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:yaml/yaml.dart';

import 'lima.dart' show FakeLima, lima231;

/// A `limactl` that does what it is told and answers as Lima 2.3.1 did on a Mac. What a test needs different it sets.
class LimaStandIn {
  /// Constructor taking the folder that stands for the person's home.
  LimaStandIn(this.home);

  /// The person's home.
  final String home;

  /// Whether Lima is installed.
  bool installed = true;

  /// The version it says.
  String version = '2.3.1';

  /// Each VM's status by name.
  final Map<String, String> status = <String, String>{};

  /// What the person's own Lima files add to every VM each time Lima reads one, by the key of the definition.
  Map<String, Object?> added = const <String, Object?>{};

  /// Each VM's configuration by name, without what is [added].
  final Map<String, Map<String, Object?>> configs = <String, Map<String, Object?>>{};

  /// The system inside every VM.
  String os = 'PRETTY_NAME="Ubuntu 26.04.1 LTS"\nID=ubuntu\nVERSION_ID="26.04"\n';

  /// Who `id -un` says the user of a VM is, by its name; `alice` where none is given, no answer where it is empty.
  final Map<String, String> users = <String, String>{};

  /// Whether Porelo is in it.
  bool porelo = false;

  /// Whether Porelo was set up in it.
  bool isSetUp = false;

  /// Whether its daemon answers.
  bool daemon = false;

  /// What `porelo doctor` says of its network block.
  String networkWords = 'no task image is built here yet, so no throwaway task could be probed';

  /// What its network block is found as.
  String network = 'UNKNOWN';

  /// What `gpg --show-keys` says of the key the repository serves.
  String key = keyOf(<String>[poreloKeyFingerprint]);

  /// What that `gpg` ends with.
  int gpgEnds = 0;

  /// A command that fails, as its first words name it, with its exit code.
  ({String words, int code, String said})? fails;

  /// A command that ends only once this completes, as its first words name it.
  ({String words, Future<void> until})? waits;

  /// This Mac's memory in bytes, as `sysctl` says it.
  String memory = '34359738368';

  /// Every command, in order.
  final List<String> ran = <String>[];

  /// Every line kept in the record.
  final List<String> recorded = <String>[];

  /// The Lima that asks this.
  late final Lima lima = Lima(
    run: _run,
    live: live,
    isThere: (path) => installed && path == '/opt/homebrew/bin/limactl',
    read: (_) => lima231,
  );

  /// A setup that asks this; [wayIn] null for a line that names the VM and its command alone.
  LimaSetup setup({WayIn? wayIn}) => LimaSetup(
    lima: lima,
    run: _run,
    trying: (_) async => Trial(reached: daemon, words: daemon ? 'Reached.' : 'Nothing.', nothingServing: !daemon),
    cpus: 12,
    home: home,
    wayIn: wayIn ?? (vm, command, run) => run(<String>['ssh', vm, ...command]),
    record: (line, said) => recorded.add(line),
  );

  Future<Ran> _run(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const <String, String>{},
    String? input,
  }) async => _answer(program, arguments);

  /// Runs a program as [runLive] does.
  Future<int> live(String program, List<String> arguments, {required void Function(String line) onLine}) async {
    final answer = await _answer(program, arguments);
    const LineSplitter().convert('${answer.out}\n${answer.err}').where((line) => line.isNotEmpty).forEach(onLine);
    return answer.code;
  }

  Future<Ran> _answer(String program, List<String> arguments) async {
    final words = arguments.join(' ');
    if (program != '/usr/sbin/sysctl') ran.add(words);
    if (waits case final wait? when words.contains(wait.words)) await wait.until;
    if (fails case final fail? when words.contains(fail.words)) return (code: fail.code, out: '', err: fail.said);
    return switch (arguments) {
      ['-n', 'hw.memsize'] => (code: 0, out: '$memory\n', err: ''),
      ['--version'] => (code: 0, out: 'limactl version $version\n', err: ''),
      ['list', '--json'] => (
        code: 0,
        out: status.keys.map(_listed).join('\n'),
        err: status.isEmpty ? 'level=warning msg="No instance found. Run `limactl create` to create an instance."' : '',
      ),
      ['create', '--name=porelo', '--tty=false', final file] => _create(file),
      ['delete', final vm] when status.remove(vm) != null => (code: 0, out: '', err: ''),
      ['start', final vm] when status.containsKey(vm) => _start(vm),
      ['stop', final vm] when status[vm] == 'Running' => _stop(vm),
      ['shell', '--workdir', '/', final vm, ...final command] when status[vm] == 'Running' => _inside(vm, command),
      _ => (code: 1, out: '', err: 'level=fatal msg="the stand-in does not know $words"'),
    };
  }

  String _listed(String vm) => jsonEncode(<String, Object?>{
    'name': vm,
    'status': status[vm],
    'dir': '$home/.lima/$vm',
    'config': _merged(configs[vm] ?? const <String, Object?>{}),
  });

  Ran _create(String file) {
    final given = jsonDecode(jsonEncode(loadYaml(File(file).readAsStringSync()))) as Map<String, Object?>;
    final config = <String, Object?>{
      ...jsonDecode(limaAnswered(mustBeZero: false, hostLoopback: false)) as Map<String, Object?>,
      ...given,
    };
    // Lima fills in every range, and leaves an empty list out.
    if ((config['mounts'] as List<Object?>?)?.isEmpty ?? false) config.remove('mounts');
    configs['porelo'] = config;
    status['porelo'] = 'Stopped';
    return (
      code: 0,
      out: '',
      err:
          'time="2026-01-01T00:00:00+01:00" level=info msg="Terminal is not available, proceeding without opening an '
          'editor"\ntime="2026-01-01T00:00:00+01:00" level=info msg="Attempting to download the image" arch=aarch64',
    );
  }

  Ran _stop(String vm) {
    status[vm] = 'Stopped';
    return (code: 0, out: '', err: 'time="2026-01-01T00:00:00+01:00" level=info msg="Waiting for the VM to shut down"');
  }

  Ran _start(String vm) {
    status[vm] = 'Running';
    return (
      code: 0,
      out: '',
      err: 'time="2026-01-01T00:00:00+01:00" level=info msg="READY. Run `limactl shell $vm` to open the shell."',
    );
  }

  /// [made] as Lima reads it: what the person's own files say now is put beside what a list holds.
  Map<String, Object?> _merged(Map<String, Object?> made) => <String, Object?>{
    ...made,
    for (final MapEntry(:key, :value) in added.entries)
      // What Lima answers of a VM names no kind of mount where nothing is mounted.
      if (key != 'mountType')
        key: value is List<Object?> ? <Object?>[...value, ...?(made[key] as List<Object?>?)] : value,
  };

  /// Runs [script], which only reads, in a real shell with a `gpg` that answers [key].
  Ran _shell(String script) {
    program('gpg', "cat <<'KEY'\n${key}KEY\nexit $gpgEnds");
    final ran = Process.runSync('/bin/sh', <String>['-c', script], environment: path);
    return (code: ran.exitCode, out: '${ran.stdout}', err: '${ran.stderr}');
  }

  /// The search path with what [program] wrote first.
  Map<String, String> get path => <String, String>{'PATH': '$home/bin:/usr/bin:/bin'};

  /// Writes a program [name] that runs [script].
  void program(String name, String script) {
    final file = File('$home/bin/$name')..createSync(recursive: true);
    file.writeAsStringSync('#!/bin/sh\n$script\n');
    Process.runSync('chmod', <String>['700', file.path]);
  }

  Ran _inside(String vm, List<String> command) {
    final root = command.first == 'sudo';
    final line = (root ? command.skip(1) : command).join(' ');
    if (line.contains('apt-get install -y porelo')) porelo = true;
    return switch (line) {
      'cat /etc/os-release' => (code: 0, out: os, err: ''),
      'id -un' => switch (users[vm] ?? 'alice') {
        '' => (code: 1, out: '', err: 'no answer'),
        final name => (code: 0, out: '$name\n', err: ''),
      },
      'cat /etc/ssh/ssh_host_ed25519_key.pub' => (code: 0, out: '${FakeLima.key} root@$vm\n', err: ''),
      _ when command.last == Lima.whetherSetUp => (
        code: 0,
        out: !porelo
            ? 'none\n'
            : isSetUp
            ? 'set up\n'
            : 'installed\n',
        err: '',
      ),
      _ when line.endsWith('porelo --version') =>
        porelo ? (code: 0, out: 'porelo 0.5.2\n', err: '') : (code: 44, out: '', err: ''),
      'porelo doctor --json' => (
        code: 69,
        out:
            '{"version":"0.5.2","findings":[{"check":"podman","state":"OK","detail":"5.7.0","remedy":null},'
            '{"check":"network block","state":"$network","detail":"$networkWords",'
            '"remedy":"start a task once, then run \'porelo doctor\' again"}],"notes":[]}',
        err: '',
      ),
      _ when line.startsWith('sh -c keys=') => _shell(command.last),
      _ => (code: 0, out: '', err: ''),
    };
  }
}

/// The configuration of a VM as `limactl list --json` of Lima 2.3.1 answered it on a Mac for the window's definition with
/// 12 processors and 8 GB, with the two settings that open its ports and the Mac's loopback as given.
String limaAnswered({required bool mustBeZero, required bool hostLoopback}) =>
    '{"vmType":"vz","os":"Linux","arch":"aarch64","images":[{"location":"${limaImageArm.address}","arch":"aarch64",'
    '"digest":"${limaImageArm.digest}"}],"cpus":12,"memory":"8GiB","disk":"80GiB","mountInotify":false,"ssh":{"localPort":0,'
    '"loadDotSSHPubKeys":false,"forwardAgent":false,"forwardX11":false,"forwardX11Trusted":false},'
    '"firmware":{"legacyBIOS":false},"audio":{"device":"","interface":"","microphone":false},'
    '"video":{"display":"none"},"upgradePackages":false,"containerd":{"system":false,"user":false,"archives":'
    '[{"location":"https://github.com/containerd/nerdctl/releases/download/v2.4.3/nerdctl-full-2.4.3-linux-arm64.tar.gz",'
    '"arch":"aarch64","digest":"sha256:9f62470ce6ed42ec72db5389f861d7af35b67dfb66ff123c5827fac64eda6162"}]},'
    '"guestInstallPrefix":"/usr/local","portForwards":[{"guestIPMustBeZero":$mustBeZero,"guestIP":"0.0.0.0",'
    '"guestPortRange":[1,65535],"hostIP":"127.0.0.1","hostPortRange":[1,65535],"proto":"any","ignore":true}],'
    '"networkOpts":{"hostLoopback":$hostLoopback},"hostResolver":{"ipv6":false},"propagateProxyEnv":true,'
    '"caCerts":{"removeDefaults":false},"plain":false,"timezone":"Europe/Berlin","nestedVirtualization":false,'
    '"user":{"name":"alice","comment":"Alice","home":"/home/alice.guest","shell":"/bin/bash","uid":1000,'
    '"passwordlessSudo":true},"tpm":false}';

/// What `gpg --show-keys --with-colons` says of a file with a key of each of [fingerprints], each with a revoker and a
/// subkey.
String keyOf(List<String> fingerprints) => <String>[
  for (final each in fingerprints) ...<String>[
    'pub:-:4096:1:68D19D175D904415:::::',
    'rvk:::1::::::1111111111111111111111111111111111111111:80:',
    'fpr:::::::::$each:',
    'uid:-::::1::1::Porelo::::::::::0:',
    'sub:-:4096:1:2222222222222222:::::',
    'fpr:::::::::2222222222222222222222222222222222222222:',
  ],
  '',
].join('\n');
