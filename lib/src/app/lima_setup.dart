import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:yaml/yaml.dart';

import '../wire/limit_factors.dart';
import 'connection_trial.dart' show Trial;
import 'connections.dart' show onTheMachine;
import 'desk.dart';
import 'lima.dart';
import 'lima_checks.dart';
import 'machines.dart' show Machine;
import 'porelo_setup.dart';
import 'run_here.dart' show RunHere, WorkspaceRefused, runHere;
import 'tunnel.dart' show TunnelState, Tunnels;

export 'lima_checks.dart';
export 'porelo_setup.dart';

/// The name of the VM the window makes.
const limaVmName = 'porelo';

/// An image a VM is made from: the processor it is for in Lima's word, its address, and what that must hold, since Lima
/// refuses an image with another digest.
typedef LimaImage = ({String arch, String address, String digest});

/// Ubuntu 26.04 for Apple silicon, the dated release: its address keeps naming the same file.
const limaImageArm = (
  arch: 'aarch64',
  address: 'https://cloud-images.ubuntu.com/releases/resolute/release-20261212/ubuntu-26.04-server-cloudimg-arm64.img',
  digest: 'sha256:7fd0f52ad740e2ab1b174b3019eded655ed9334a5815098eb0e8c0056b9ee950',
);

/// The same for a Mac with an Intel processor.
const limaImageIntel = (
  arch: 'x86_64',
  address: 'https://cloud-images.ubuntu.com/releases/resolute/release-20261212/ubuntu-26.04-server-cloudimg-amd64.img',
  digest: 'sha256:3deac6366b7ab3a2f0c60e96292362ec707ea245c8a5d3cbdff02f5afaa6f1c0',
);

/// The image for a Mac whose programs are built for [abi].
LimaImage limaImageFor(Abi abi) => abi == Abi.macosX64 ? limaImageIntel : limaImageArm;

/// The definition the VM is made from, with [image], [cpus] processors and [memoryGb] GB of memory: no folder of the Mac in it,
/// and none of its ports on the Mac.
///
/// [closesTheMacsLoopback] is whether this Lima knows `hostLoopback`, which it does from 2.3 on; an older one only
/// warns about the word and leaves the Mac's loopback open to the VM.
String limaDefinition({
  required LimaImage image,
  required int cpus,
  required int memoryGb,
  required bool closesTheMacsLoopback,
}) => <String>[
  'vmType: vz',
  'images:',
  '- location: ${image.address}',
  '  arch: ${image.arch}',
  '  digest: ${image.digest}',
  'cpus: $cpus',
  'memory: ${memoryGb}GiB',
  'disk: 80GiB',
  // Lima gives the Mac account's number, 501 and up, and Porelo refuses one below 1000.
  'user:',
  '  uid: 1000',
  'mounts: []',
  // Lima sets up a container engine of its own unless told not to.
  'containerd:',
  '  system: false',
  '  user: false',
  'portForwards:',
  '- guestIP: 0.0.0.0',
  // Without it the rule holds only for ports bound to 0.0.0.0, and Lima forwards those on the VM's loopback.
  '  guestIPMustBeZero: false',
  '  proto: any',
  '  ignore: true',
  if (closesTheMacsLoopback) ...<String>['networkOpts:', '  hostLoopback: false'],
  '',
].join('\n');

/// Has [run] run [command] in [vm] over a connection that checked the VM's own host key: it is given the program with its
/// arguments, and the connection stands until it is done.
///
/// **What a secret is typed into takes no other way**: `limactl shell` of an older Lima checks no host key, and another
/// account of the Mac may hold the port of a VM that stopped.
typedef WayIn = Future<int?> Function(String vm, List<String> command, Future<int?> Function(List<String> overSsh) run);

/// Refuses: for a setup that was given no connection, so no secret goes another way.
Future<int?> noLimaWayIn(String vm, List<String> command, Future<int?> Function(List<String> overSsh) run) async =>
    throw WorkspaceRefused('There is no checked connection to $vm, so nothing that asks for a passphrase runs there.');

/// The way in over an ssh connection of this window's own, raised by [tunnels] for this alone, held to the key [lima]
/// reads in the VM and dropped at the end.
WayIn limaWayIn(Tunnels tunnels, Lima lima) => (vm, command, run) async {
  final machine = Machine.lima(name: 'setup $vm', vm: vm, hostKey: await lima.hostKey(await lima.running(vm)));
  final tunnel = await tunnels.trial(machine);
  try {
    if (tunnel.state != TunnelState.up) throw WorkspaceRefused(tunnel.problem ?? '$vm was not reached.');
    return await run(onTheMachine(machine, command, terminal: true)!);
  } finally {
    await tunnel.drop();
  }
};

/// The way to a Porelo in a Lima VM on this Mac: the checks in their order, the VM made where there is none, and Porelo
/// set up in one that lacks it.
///
/// **A VM is started only right after it was made here**, and none is ever deleted. After this is disposed the line
/// under way ends by itself, since a package installation broken off leaves the VM's packages broken; none follows it.
class LimaSetup extends PoreloSetup {
  /// Constructor taking Lima, how a machine is tried and reached, the record and, for a test, how a program is run, this
  /// Mac's processors, what its programs are built for, and its home.
  LimaSetup({
    required this.lima,
    required Future<Trial> Function(Machine machine) trying,
    this.record,
    this._run = runHere,
    this.wayIn = noLimaWayIn,
    int? cpus,
    Abi? abi,
    String? home,
  }) : checks = LimaChecks(lima: lima, trying: trying),
       cpus = cpus ?? Platform.numberOfProcessors,
       _abi = abi ?? Abi.current(),
       _home = home ?? desk.home {
    checks.addListener(notifyListeners);
  }

  /// Lima on this Mac.
  final Lima lima;

  /// The checks of the VM chosen.
  final LimaChecks checks;

  @override
  final void Function(String line, String said)? record;

  /// How `porelo setup`, which asks for the vault's passphrase, reaches the VM.
  final WayIn wayIn;

  final RunHere _run;
  final Abi _abi;
  final String _home;

  // Done once this is disposed: whatever is waited for then is waited for no longer.
  final _closed = Completer<void>();

  @override
  void dispose() {
    _closed.complete();
    checks
      ..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }

  /// This Mac's processors, all of which the VM gets.
  final int cpus;

  /// This Mac's memory in GB, or null where it could not be read.
  int? macMemoryGb;

  /// Every VM of Lima, or null while not read.
  List<LimaVm>? vms;

  /// The VM the checks and the setup are about, or null.
  String? get chosen => checks.chosen;

  @override
  OsRelease? get system => checks.system;

  /// What was found before a VM could be chosen, in order.
  final List<LimaFinding> findings = <LimaFinding>[];

  /// Whether a task's network is shut off, as `porelo doctor` found it after a setup here, or null while not asked.
  ({bool? passed, String words})? network;

  /// Whether the VM is being made now.
  bool making = false;

  /// Whether the lines that set Porelo up run now.
  bool settingUp = false;

  /// Whether making the VM ended without a VM that runs.
  bool makingFailed = false;

  /// The VM's own user, or empty while not known.
  String get user => checks.user;

  String _version = '';

  /// The definition the VM was made from here, or null.
  String? _madeFrom;

  /// Whether the VM made here was not yet shown to be the one of [_madeFrom].
  bool _unproven = false;

  static const _notTheOneShown = 'The VM $limaVmName is not the one shown.';

  /// Whether this Lima can close the Mac's loopback to the VM: from 2.3 on. A version that names no number is a build of
  /// Lima's newest source.
  bool get closesTheMacsLoopback {
    final parts = RegExp(r'^(\d+)\.(\d+)').firstMatch(_version);
    if (parts == null) return true;
    final major = int.parse(parts[1]!);
    return major > 2 || (major == 2 && int.parse(parts[2]!) >= 3);
  }

  /// Whether Lima has no VM, so one can be made.
  bool get offersAVm => (vms?.isEmpty ?? false) && !making && !makingFailed;

  /// Whether the chosen VM lacks a Porelo that answers and its user is known, so Porelo can be set up there.
  bool get offersTheSetup => checks.lacksPorelo && user.isNotEmpty;

  /// The VM with a Porelo that answers and the host key it did so with, or null.
  ({String vm, String hostKey})? get ready => checks.ready;

  @override
  bool get stopsHere => isDisposed;

  // The key is compared only once gpg ended well, and `fpr` follows its `pub` only once the other records are gone: a
  // key's revokers stand between them. A second key in the file makes two lines, which are not the one carried.
  @override
  SetupLine get keyCheck => const SetupLine(
    <String>[
      'sh',
      '-c',
      r'keys=$(gpg --show-keys --with-colons /tmp/porelo.asc) && '
          r'came=$(printf %s "$keys" | grep -e ^pub: -e ^fpr: | grep -A1 ^pub: | grep ^fpr: | cut -d: -f10) && '
          'test "\$came" = $poreloKeyFingerprint || '
          r'{ echo "Not the key of Porelo: $came"; exit 1; }',
    ],
    asRoot: true,
    why: "Stops here unless the key fetched is Porelo's own.",
  );

  @override
  String wrongKey(String? came) =>
      "The key fetched is not Porelo's: ${came == null ? 'no fingerprint could be read from it' : 'its fingerprint is ${_inFours(came)}'}. "
      'Nothing was written, and nothing after it ran.';

  static String _inFours(String words) =>
      words.replaceAllMapped(RegExp('[0-9A-F]{4}(?=[0-9A-F])'), (four) => '${four[0]} ');

  void _found(LimaCheck check, bool passed, [String words = '']) {
    findings.add((check: check, passed: passed, words: words));
    notifyListeners();
  }

  Future<void> _whileBusy(Future<void> Function() work) async {
    if (busy) return;
    busy = true;
    notifyListeners();
    try {
      await work();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Looks whether Lima is there and which VMs it has.
  Future<void> look() => _whileBusy(_look);

  Future<void> _look() async {
    findings.clear();
    said.clear();
    stopped = null;
    network = null;
    makingFailed = false;
    vms = null;
    checks.choose(null);
    if (lima.limactl == null) return _found(LimaCheck.installed, false, 'Lima is not installed on this Mac.');
    var asking = LimaCheck.installed;
    try {
      _version = await lima.version();
      _found(asking, true, 'version $_version');
      asking = LimaCheck.there;
      vms = await lima.list();
    } on Exception catch (failed) {
      return _found(asking, false, '$failed');
    }
    if (isDisposed || _unproven && await _comparedAgain()) return;
    if (vms!.isNotEmpty) return notifyListeners();
    await _readMemory();
    _found(LimaCheck.there, false, 'Lima has no VM yet.');
  }

  /// Compares the VM made here, by this window or by the line copied, where it stands and was not shown to be the one of
  /// the definition: refused again, or checked, which says how it is started. False where there is nothing to compare.
  Future<bool> _comparedAgain() async {
    final it = vms!.where((each) => each.name == limaVmName).firstOrNull;
    if (it == null) return false;
    stopped = await _otherThanShown();
    if (stopped != null) {
      makingFailed = true;
      _found(LimaCheck.there, false, _notTheOneShown);
    } else if (!isDisposed) {
      checks.choose(limaVmName);
      await checks.check();
    }
    return true;
  }

  Future<void> _readMemory() async {
    int? bytes;
    try {
      final ran = await _run('/usr/sbin/sysctl', const <String>['-n', 'hw.memsize']).timeout(_questionLimit);
      if (ran.code == 0) bytes = int.tryParse(ran.out.trim());
    } on Exception {
      // Not known: no memory is proposed, and none typed is taken.
    }
    macMemoryGb = bytes == null ? null : bytes ~/ (1024 * 1024 * 1024);
  }

  static Duration get _questionLimit => machineWait(const Duration(seconds: 30));

  /// Why [typed] is no memory for the VM, in words, or null where it is one.
  String? memoryRefused(String typed) {
    final gb = int.tryParse(typed.trim());
    if (gb == null || gb < 1) return 'Type a whole number of GB.';
    final has = macMemoryGb;
    if (has == null) return "This Mac's memory could not be read, so nothing is made.";
    return gb > has ? 'This Mac has $has GB.' : null;
  }

  /// The definition of the VM with [memoryGb] GB, as this Lima takes it.
  String definition(int memoryGb) => limaDefinition(
    image: limaImageFor(_abi),
    cpus: cpus,
    memoryGb: memoryGb,
    closesTheMacsLoopback: closesTheMacsLoopback,
  );

  static const _definitionPlace = 'Library/Application Support/porelo/lima';

  /// The lines that make the VM, as a person would type them. One who runs them copies the first alone: what Lima made of
  /// it is compared before the second is named.
  static const makes = <String>[
    'limactl create --name=$limaVmName --tty=false "\$HOME/$_definitionPlace/porelo.yaml"',
    'limactl start $limaVmName',
  ];

  /// Writes [definition] where the line that makes the VM reads it; answers why it could not, or null.
  Future<String?> writeDefinition(String definition) async {
    try {
      final folder = await Directory('$_home/$_definitionPlace').create(recursive: true);
      final beside = File('${folder.path}/porelo.yaml.new');
      await beside.writeAsString(definition, flush: true);
      await beside.rename('${folder.path}/porelo.yaml');
      return null;
    } on FileSystemException catch (failed) {
      return "The VM's definition could not be written: $failed. Nothing after it ran.";
    }
  }

  /// [writeDefinition] for a person who makes the VM; whether it was written, [stopped] saying why not.
  Future<bool> keepDefinition(String definition) async {
    stopped = await writeDefinition(definition);
    if (stopped == null) {
      _madeFrom = definition;
      _unproven = true;
    }
    notifyListeners();
    return stopped == null;
  }

  /// Takes [vm] as the one to check; what was found of another is gone.
  void choose(String? vm) {
    said.clear();
    stopped = null;
    network = null;
    checks.choose(vm);
  }

  /// Makes the VM from [definition] and starts it, after a yes to exactly that; then checks it.
  Future<void> make(String definition) => _whileBusy(() async {
    making = true;
    said.clear();
    stopped = null;
    findings.removeWhere((each) => each.check != LimaCheck.installed);
    notifyListeners();
    final String? failed;
    try {
      failed = await _made(definition);
    } finally {
      making = false;
    }
    if (failed != null) {
      makingFailed = true;
      _found(LimaCheck.there, false, failed);
      return;
    }
    if (isDisposed) return;
    await _look();
    if (vms?.any((each) => each.name == limaVmName) ?? false) {
      checks.choose(limaVmName);
      await checks.check();
    }
  });

  /// Makes and starts the VM; answers what became of it where it does not run, with [stopped] saying why.
  Future<String?> _made(String definition) async {
    const notMade = 'The VM $limaVmName was not made.';
    if ((stopped = await writeDefinition(definition)) != null) return notMade;
    if (isDisposed) return notMade;
    final file = '$_home/$_definitionPlace/porelo.yaml';
    if (!await _limactl(makes.first, <String>['create', '--name=$limaVmName', '--tty=false', file])) return notMade;
    _madeFrom = definition;
    _unproven = true;
    if ((stopped = await _otherThanShown()) != null) return _notTheOneShown;
    if (isDisposed) return 'The VM $limaVmName was not started.';
    if (!await _limactl(makes.last, const <String>['start', limaVmName])) return 'The VM $limaVmName did not start.';
    return null;
  }

  Future<bool> _limactl(String shown, List<String> arguments) async {
    said.add('\$ $shown');
    notifyListeners();
    final answer = await _gathered(
      lima.limactl ?? 'limactl',
      arguments,
      onLine: (line) {
        said.add(line);
        notifyListeners();
      },
    );
    record?.call(shown, answer.said);
    if (answer.code == 0) return true;
    stopped = 'limactl ${arguments.first} ended with ${answer.code}. Nothing after it ran.';
    return false;
  }

  /// Why the VM made here is not the one of the definition shown, or null. Lima merges the person's own `default.yaml` and
  /// `override.yaml` into every VM, and neither is in what was shown.
  Future<String?> _otherThanShown() async {
    const untouched = 'The VM was neither started nor deleted, and your own files were not touched.';
    const own = 'A VM you make yourself can still be connected as a machine.';
    const left = '$untouched $own';
    final LimaVm? made;
    try {
      made = (await lima.list()).where((each) => each.name == limaVmName).firstOrNull;
    } on Exception catch (failed) {
      return 'How the VM was made could not be read: $failed $left';
    }
    if (made == null) return 'Lima does not list the VM it made, so nothing was started.';
    final shown = _plain(loadYaml(_madeFrom!))! as Map<String, Object?>;
    final changed = notShown(made.config, shown);
    final whys = <String>[];
    var fromAFile = false;
    for (final name in const <String>['override.yaml', 'default.yaml']) {
      final file = File('${File(made.folder).parent.path}/_config/$name');
      final List<String> added;
      try {
        if (!await file.exists()) continue;
        added = addedByFile(_plain(loadYaml(await file.readAsString())), shown, changed);
      } on Exception {
        whys.add('${file.path} could not be read, so what it adds to the VM is not known.');
        continue;
      }
      if (added.isEmpty) continue;
      fromAFile = true;
      whys.add('${file.path} added ${added.join(', ')}.');
    }
    if (whys.isEmpty && changed.isNotEmpty) {
      whys.add('The VM has something the definition shown has not: ${changed.values.join(', ')}.');
    }
    if (whys.isEmpty) {
      _unproven = false;
      return null;
    }
    return <String>[
      ...whys,
      made.running ? 'This window did not start it, and your own files were not touched.' : untouched,
      'To have it made as shown, ${fromAFile ? 'take that out of the file, ' : ''}run '
          '${made.running ? 'limactl stop $limaVmName and ' : ''}limactl delete $limaVmName and check again.',
      own,
    ].join(' ');
  }

  /// Why the [chosen] VM cannot be set up now, or null: it is looked at again, since it may have gone, stopped or changed
  /// after it was checked.
  Future<String?> _goneOrChanged() async {
    final vm = chosen;
    try {
      final it = (await lima.list()).where((each) => each.name == vm).firstOrNull;
      if (it == null) return 'Lima has no VM $vm any more. Nothing ran.';
      if (!it.running) return '$vm is ${it.status.toLowerCase()} now. Nothing ran.';
      if (_madeFrom == null || vm != limaVmName) return null;
      final changed = notShown(it.config, _plain(loadYaml(_madeFrom!))! as Map<String, Object?>);
      return changed.isEmpty
          ? null
          : '$vm is not the VM made here any more: ${changed.values.join(', ')}. Nothing ran.';
    } on Exception catch (failed) {
      return '$failed Nothing ran.';
    }
  }

  /// Runs the checks of the [chosen] VM in order and stops at the first that fails.
  Future<void> check() {
    said.clear();
    stopped = null;
    network = null;
    return checks.check();
  }

  /// How long `porelo doctor` may take: once a task image is there it starts a throwaway task to look from.
  static Duration get _doctorLimit => machineWait(const Duration(minutes: 2));

  // `porelo doctor` gives this answer no code of its own, so it is told by how its words begin.
  static const _noImageYet = 'no task image is built here yet';

  Future<void> _checkNetwork(String vm) async {
    ({bool? passed, String words}) found;
    try {
      // Its exit code says only that some finding is not good; what it found is in the answer.
      final ran = await lima.inside(vm, const <String>['porelo', 'doctor', '--json']).timeout(_doctorLimit);
      final findings = (jsonDecode(ran.out) as Map<String, Object?>)['findings']! as List<Object?>;
      final block = findings.cast<Map<String, Object?>>().firstWhere((each) => each['check'] == 'network block');
      final words = <Object?>[block['detail'], block['remedy']].nonNulls.join('. ');
      found = switch (block['state']) {
        'OK' => (passed: true, words: ''),
        'UNKNOWN' when '${block['detail']}'.startsWith(_noImageYet) => (
          passed: null,
          words: 'not known yet. Porelo tells once the first task image is built.',
        ),
        'UNKNOWN' => (passed: null, words: 'not known yet: $words'),
        _ => (passed: false, words: words),
      };
    } on TimeoutException {
      found = (passed: null, words: 'not known: porelo doctor did not answer in time.');
    } on Object {
      found = (passed: null, words: 'not known: porelo doctor could not be read.');
    }
    if (isDisposed || chosen != vm) return;
    network = found;
    notifyListeners();
  }

  /// Runs [lines], shown and said yes to, but for the last one, `porelo setup`: it asks for the vault's passphrase, so
  /// [inATerminal] runs it where a person types, and answers its exit code, or null where it was put away before.
  Future<void> setUp(List<SetupLine> lines, {required Future<int?> Function(SetupLine line) inATerminal}) async {
    if (busy || !offersTheSetup) return;
    settingUp = true;
    busy = true;
    notifyListeners();
    try {
      final why = await _goneOrChanged();
      if (why != null) {
        stopped = why;
        return;
      }
      await runSetup(lines.sublist(0, lines.length - 1));
      if (stopped != null || isDisposed) return;
      final last = lines.last;
      busy = true;
      said.add('\$ ${last.shown}');
      notifyListeners();
      final int? code;
      try {
        code = await inATerminal(last);
      } on Exception catch (failed) {
        stopped = '$failed';
        return;
      }
      record?.call(last.shown, code == null ? 'put away before it ended' : 'exit $code');
      if (code != 0) {
        stopped = code == null ? '"${last.shown}" was put away before it ended.' : '"${last.shown}" ended with $code.';
      }
    } finally {
      settingUp = false;
      busy = false;
      notifyListeners();
    }
    if (stopped != null || isDisposed) return;
    await check();
    if (ready?.vm case final vm? when !isDisposed) await _checkNetwork(vm);
  }

  List<String> _inside(List<String> command, {required bool asRoot}) => <String>[
    ...<String>['shell', '--workdir', '/', chosen!, if (asRoot) 'sudo'],
    ...command,
  ];

  @override
  Future<({int code, String said})> runLine(
    List<String> command, {
    required bool asRoot,
    void Function(String words)? onSaid,
  }) => _gathered(lima.limactl ?? 'limactl', _inside(command, asRoot: asRoot), onLine: onSaid);

  /// Runs what may take long and so has no time limit: a download, an installation, the first start of a VM. The wait ends
  /// with the dialog. The program itself is left to end, since an installation broken off leaves the VM's packages
  /// broken, and nothing follows it.
  Future<({int code, String said})> _gathered(
    String program,
    List<String> arguments, {
    void Function(String line)? onLine,
  }) async {
    final lines = <String>[];
    void take(String line) {
      if (isDisposed) return;
      lines.add(line);
      onLine?.call(line);
    }

    int code;
    try {
      code = await Future.any(<Future<int>>[
        lima.live(program, arguments, onLine: take),
        _closed.future.then((_) {
          lines.add('The dialog was closed while this ran.');
          return -1;
        }),
      ]);
    } on ProcessException catch (failed) {
      take('$program could not be started: ${failed.message}');
      code = 127;
    }
    return (code: code, said: lines.join('\n').trim());
  }
}

Object? _plain(Object? value) => switch (value) {
  final Map<Object?, Object?> map => <String, Object?>{
    for (final MapEntry(:key, value: each) in map.entries) '$key': _plain(each),
  },
  final List<Object?> list => <Object?>[for (final each in list) _plain(each)],
  _ => value,
};

/// What a VM of [config], as Lima filled it in, has other than the definition [shown]: each key, with what it is in words.
///
/// Whatever is shown must be there as shown, a list with nothing more in it. Of the rest, Lima's own defaults fill in no
/// list, no environment and no way for the person's keys.
Map<String, String> notShown(Map<String, Object?> config, Map<String, Object?> shown) => <String, String>{
  for (final MapEntry(:key, :value) in shown.entries)
    if (!_holds(value, config[key])) key: _inWords(key, config[key], shown: value),
  for (final MapEntry(:key, :value) in config.entries)
    if (!shown.containsKey(key) && _addsToTheVm(key, value)) key: _inWords(key, value),
};

/// What the person's own Lima file, read as [file], added to a VM of the definition [shown] whose difference is
/// [changed]: everything it says that is not shown, and whatever of the shown it changed.
List<String> addedByFile(Object? file, Map<String, Object?> shown, Map<String, String> changed) => <String>[
  if (file is Map<String, Object?>)
    for (final MapEntry(:key, :value) in file.entries)
      if (_says(value))
        if (!shown.containsKey(key) || changed.containsKey(key))
          _inWords(key, value, shown: shown[key])
        else if ((value, shown[key]) case (final Map<String, Object?> said, final Map<String, Object?> known))
          for (final sub in said.keys)
            if (!known.containsKey(sub) && _says(said[sub])) 'the setting $key.$sub',
];

bool _holds(Object? shown, Object? has) => switch (shown) {
  final Map<String, Object?> map =>
    has is Map<String, Object?> && map.entries.every((each) => _holds(each.value, has[each.key])),
  final List<Object?> list =>
    (has == null && list.isEmpty) ||
        (has is List<Object?> &&
            has.length == list.length &&
            Iterable<int>.generate(list.length).every((at) => _holds(list[at], has[at]))),
  _ => '$shown' == '$has',
};

bool _addsToTheVm(String key, Object? value) => switch (key) {
  'env' => _says(value),
  'ssh' =>
    value is Map<String, Object?> &&
        const <String>[
          'forwardAgent',
          'forwardX11',
          'forwardX11Trusted',
          'loadDotSSHPubKeys',
        ].any((each) => value[each] == true),
  _ => value is List<Object?> && value.isNotEmpty,
};

/// Whether [value] says anything: not nothing, off or empty.
bool _says(Object? value) => switch (value) {
  null || false || '' => false,
  final Map<String, Object?> map => map.values.any(_says),
  final List<Object?> list => list.isNotEmpty,
  _ => true,
};

/// What [value] of the key [key] is, in words, but for the entries that are in [shown] too.
String _inWords(String key, Object? value, {Object? shown}) {
  final entries = value is List<Object?> ? value : const <Object?>[];
  final known = shown is List<Object?> ? shown : const <Object?>[];
  final words = <String>{
    for (final each in entries)
      if (each is Map<String, Object?> && !known.any((it) => _holds(it, each)))
        switch (key) {
          'mounts' => 'the folder ${each['location']}',
          'portForwards' => _forwarded(each),
          'images' => 'the image ${each['location']}',
          'provision' => 'a script that runs in it',
          'copyToHost' => 'the file ${each['host']}',
          _ => 'the setting $key',
        },
  };
  return words.isEmpty ? 'the setting $key' : words.join(', ');
}

/// A rule for ports or a socket, as the person's file or as Lima filled it in.
String _forwarded(Map<String, Object?> rule) {
  if (rule['guestSocket'] case final String socket when socket.isNotEmpty) return 'the socket $socket';
  return switch (rule['guestPortRange']) {
    [final first, final last] when first == last => 'the port $first',
    [final first, final last] => 'the ports $first to $last',
    _ => rule['guestPort'] == null ? 'ports' : 'the port ${rule['guestPort']}',
  };
}
