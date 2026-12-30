import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../wire/backend.dart' show NotNow;
import '../wire/limit_factors.dart';
import 'desk.dart';
import 'mac_sockets.dart' show macAccountUid;
import 'owned_process.dart';
import 'run_here.dart';

/// Runs one program on this Mac without a time limit, telling [onLine] each line as it comes, and answers its exit code.
typedef RunLive = Future<int> Function(
  String program,
  List<String> arguments, {
  required void Function(String line) onLine,
});

/// A Lima VM of this account, as `limactl list` names it.
class LimaVm {
  /// Constructor taking each field as `limactl list --json` gives it.
  const LimaVm({required this.name, required this.status, required this.folder, this.config = const {}});

  /// Its name, as `limactl` takes it.
  final String name;

  /// Its state in Lima's own word: `Running`, `Stopped`, `Broken`.
  final String status;

  /// Where Lima keeps it, its `ssh.config` among the rest.
  final String folder;

  /// The VM's configuration.
  final Map<String, Object?> config;

  /// Whether it runs now. Starting a stopped one needs the person's press.
  bool get running => status == 'Running';

  /// The ssh configuration Lima writes anew at each start of the VM, with the port it has since.
  String get sshConfig => '$folder/ssh.config';
}

/// How far Porelo is in the account of a VM.
enum PoreloInVm {
  /// Not installed.
  none,

  /// Installed, and never set up.
  installed,

  /// Set up, whether its daemon runs or not.
  setUp,
}

/// What Lima could not be asked, or did not answer, in words.
class LimaRefused extends WorkspaceRefused {
  /// Keeps a sentence that is safe to show.
  const LimaRefused(super.words);
}

/// A Lima VM whose Porelo is not set up in `account`, the one Lima signs in with.
typedef PoreloElsewhere = ({String vm, String account});

/// Whether [name] is written as an account of a Linux system is, so that no program takes it for an option, a number or
/// more than one word.
bool isLinuxAccount(String name) => RegExp(r'^[A-Za-z_][A-Za-z0-9._-]{0,63}$').hasMatch(name);

/// The Lima VMs of this account on a Mac, read through `limactl` without starting any of them.
class Lima {
  /// Constructor taking, for a test, how a program is run, also one without a limit, how long a question may take, whether
  /// a file is there, and how one is read.
  Lima({
    this._run,
    this.live = runLive,
    this._answersWithin = const Duration(seconds: 30),
    bool Function(String path)? isThere,
    String Function(String path)? read,
  }) : _isThere = isThere ?? ((path) => File(path).existsSync()),
       _read = read ?? ((path) => File(path).readAsStringSync()),
       _of = null;

  Lima._own(Lima this._of)
    : _answersWithin = _of._answersWithin,
      _run = _of._run,
      live = _of.live,
      _isThere = _of._isThere,
      _read = _of._read;

  /// The same Lima for one asker alone, who ends what it still asks with [endPending] and nobody else's.
  Lima own() => Lima._own(this);

  final Lima? _of;
  final Duration _answersWithin;
  final RunHere? _run;

  /// Runs a program of this Mac that is not Lima's own, as the one that says how much memory it has.
  RunHere get beside => _run ?? runHere;

  /// Runs a program that may take long, as an installation.
  final RunLive live;
  final bool Function(String path) _isThere;
  final String Function(String path) _read;

  /// Where `limactl` is, or null where there is none. An app started from Finder has only the system's own `PATH`, so
  /// Homebrew's two folders are looked at too.
  String? get limactl {
    if (_of case final of?) return of.limactl;
    final folders = {
      ...(Platform.environment['PATH'] ?? '').split(':').where((each) => each.startsWith('/')),
      '/opt/homebrew/bin',
      '/usr/local/bin',
    };
    for (final folder in folders) {
      if (_isThere('$folder/limactl')) return '$folder/limactl';
    }
    return null;
  }

  /// Every VM, in Lima's order. Throws a [LimaRefused] where Lima cannot be asked or its answer does not read, so a
  /// failure never reads as a Mac without a VM.
  Future<List<LimaVm>> list() async {
    final ran = await _asked(const ['list', '--json']);
    if (ran.code != 0) throw LimaRefused('Lima did not list its VMs: ${_said(ran)}');
    final all = <LimaVm>[];
    for (final line in const LineSplitter().convert(ran.out)) {
      if (line.trim().isEmpty) continue;
      final Object? read;
      try {
        read = jsonDecode(line);
      } on FormatException {
        throw const LimaRefused('Lima listed its VMs in a form this window does not read.');
      }
      if (read case {'name': final String name, 'status': final String status, 'dir': final String folder}) {
        final config = read['config'];
        all.add(
          LimaVm(
            name: name,
            status: status,
            folder: folder,
            config: config is Map<String, Object?> ? config : const {},
          ),
        );
      } else {
        throw const LimaRefused('Lima listed a VM without its name, its state or its folder.');
      }
    }
    return all;
  }

  /// Runs [command] in the VM [vm], as its user or [asRoot]; from `/`, since the folder this window runs in need not
  /// be there. For a VM that runs alone.
  Future<Ran> inside(String vm, List<String> command, {bool asRoot = false}) =>
      _limactl(['shell', '--workdir', '/', vm, if (asRoot) 'sudo', ...command]);

  /// [inside] for a question, which is not waited for longer than one takes.
  Future<Ran> asked(String vm, List<String> command) => _asked(['shell', '--workdir', '/', vm, ...command]);

  /// Lima's version, as `limactl --version` says it.
  Future<String> version() async {
    final ran = await _asked(const ['--version']);
    final said = ran.out.trim();
    if (ran.code != 0 || said.isEmpty) throw LimaRefused('Lima did not say its version: ${_said(ran)}');
    return said.split(' ').last;
  }

  /// The VM [name] while it runs; a [NotNow] in words where it is stopped or there is none of that name.
  Future<LimaVm> running(String name) async {
    final found = (await list()).where((each) => each.name == name).firstOrNull;
    if (found == null) throw NotNow('There is no Lima VM called $name on this Mac any more.');
    if (found.running) return found;
    if (found.status == 'Stopped') {
      throw NotNow('${stoppedWords(name)}; it is then reached again by itself.', stopped: true);
    }
    throw NotNow('Lima lists $name as ${found.status}, and not as running. See to it with limactl.');
  }

  /// That [name] is stopped, and the line that starts it.
  static String stoppedWords(String name) => '$name is stopped. Start it in Terminal with limactl start $name';

  /// That [name] runs without a Porelo that answers, and the line that starts it.
  static String withoutDaemonWords(String name) =>
      '$name runs, and Porelo does not run in it. Start it there with systemctl --user start porelod; it is then '
      'reached again by itself.';

  /// That a VM has no Porelo.
  static const notInstalledWords = 'Porelo is not installed in it.';

  /// That a VM has a Porelo whose daemon nobody set up or that does not run.
  static const notSetUpWords =
      'Porelo is installed, and its daemon does not answer. Setting it up as its user starts it.';

  /// Of the VMs that run and in whose account Porelo was set up, the one named `default`, else the first Lima lists;
  /// null where it was in none. One whose Porelo is installed and no more is passed by: kept as this computer it would
  /// be a machine that cannot answer. Where none was set up those are answered, each with the account Lima signs in
  /// with, since Porelo may be set up in another one; no other account is looked at for that. Throws where a VM before
  /// the one found did not say, since the choice is kept.
  Future<({LimaVm? setUp, List<PoreloElsewhere> elsewhere})> lookForPorelo() async {
    final installed = <LimaVm>[];
    final running = (await list()).where((each) => each.running).toList();
    for (final each in [
      ...running.where((each) => each.name == 'default'),
      ...running.where((each) => each.name != 'default'),
    ]) {
      switch (await poreloIn(each.name)) {
        case PoreloInVm.setUp:
          return (setUp: each, elsewhere: const <PoreloElsewhere>[]);
        case PoreloInVm.installed:
          installed.add(each);
        case PoreloInVm.none:
      }
    }
    return (
      setUp: null,
      elsewhere: [for (final each in installed) (vm: each.name, account: await _itsAccount(each.name))],
    );
  }

  Future<String> _itsAccount(String vm) async {
    final ran = await asked(vm, const ['id', '-un']);
    final name = ran.out.trim().split('\n').last;
    if (ran.code != 0 || name.isEmpty) throw LimaRefused('$vm did not say which account Lima signs in with.');
    return name;
  }

  /// The ordinary accounts of the VM [vm] by name, but for the one Lima signs in with: those of a person, never root
  /// nor a system account. Read from the VM's list of accounts alone; nothing in any of them is looked at.
  Future<List<String>> otherAccounts(String vm) async {
    await running(vm);
    return accountsSaid(vm, await asked(vm, accountsQuestion));
  }

  /// The question whose answer [accountsSaid] reads.
  static const accountsQuestion = ['sh', '-c', 'id -u && getent passwd'];

  /// The accounts [ran], the answer of [vm] to [accountsQuestion], names. Throws where it names none.
  static List<String> accountsSaid(String vm, Ran ran) {
    final lines = const LineSplitter().convert(ran.out);
    final own = lines.indexWhere((line) => RegExp(r'^\d+$').hasMatch(line.trim()));
    if (ran.code != 0 || own < 0) throw LimaRefused('$vm did not name its accounts: ${_said(ran)}');
    final names = <String>{};
    for (final line in lines.skip(own + 1)) {
      final fields = line.split(':');
      final uid = fields.length == 7 ? int.tryParse(fields[2]) : null;
      if (uid == null || uid < 1000 || uid >= 60000 || uid == int.parse(lines[own].trim())) continue;
      if (RegExp(r'/(nologin|false)$').hasMatch(fields[6].trim()) || !isLinuxAccount(fields[0])) continue;
      names.add(fields[0]);
    }
    return names.toList()..sort();
  }

  /// The public half of the key Lima signs in to [vm] with, type and key.
  String publicKey(LimaVm vm) {
    try {
      var file = _valueIn(_read(vm.sshConfig), 'IdentityFile') ?? '';
      if (file.startsWith('~/')) file = '${desk.home}${file.substring(1)}';
      final key = RegExp(r'^(ssh|ecdsa)-[a-z0-9-]+ [A-Za-z0-9+/]+={0,2}(?=\s|$)')
          .stringMatch(_read('$file.pub').trim());
      if (key != null) return key;
    } on FileSystemException {
      // Said below: a key that cannot be read is as good as none.
    }
    throw LimaRefused('The key Lima signs in to ${vm.name} with could not be read.');
  }

  /// How far Porelo is in the VM [name], which runs. Throws where it did not say.
  Future<PoreloInVm> poreloIn(String name) async =>
      poreloSaid(name, await asked(name, const ['sh', '-c', whetherSetUp]));

  /// What [asked], the answer of the VM [name] to [whetherSetUp], says. Throws where it says nothing of it.
  static PoreloInVm poreloSaid(String name, Ran asked) {
    return switch (asked.out.trim().split('\n').last) {
      'none' when asked.code == 0 => PoreloInVm.none,
      'installed' when asked.code == 0 => PoreloInVm.installed,
      'set up' when asked.code == 0 => PoreloInVm.setUp,
      _ => throw LimaRefused('$name did not say whether it has a Porelo: ${_said(asked)}'),
    };
  }

  /// The one question whether Porelo is in a VM and was set up in its account, for `sh`: it says `none`, `installed`
  /// or `set up`, and fails where a folder on the way does not let itself be looked into.
  ///
  /// `porelo setup` leaves the vault and the account's own start of the daemon, in that account's folders; either tells,
  /// also while the daemon does not run. An install leaves neither.
  static const whetherSetUp = r'''
command -v porelo >/dev/null || { echo none; exit 0; }
there() {
  if [ -e "$1" ] || [ -L "$1" ]; then return 0; fi
  up=${1%/*}
  while [ -n "$up" ] && [ ! -e "$up" ]; do up=${up%/*}; done
  if [ ! -d "${up:-/}" ] || [ ! -x "${up:-/}" ]; then echo "${up:-/} cannot be looked into" >&2; exit 1; fi
  return 1
}
if [ -z "$HOME" ]; then echo "the account has no HOME" >&2; exit 1; fi
if there "${XDG_DATA_HOME:-$HOME/.local/share}/porelo/vault.bin" ||
  there "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/default.target.wants/porelod.service"; then
  echo set up
else
  echo installed
fi
''';

  /// The ed25519 host key of [vm], type and key, read inside it.
  ///
  /// `limactl` reads it over Lima's own ssh. Where Lima's configuration checks the host key itself, that is trusted.
  /// An older Lima checks nothing, and another account of the Mac could hold the port of a VM that just stopped: there
  /// the key is taken only while the one listener on that port, on any address, is a process of this account at the
  /// very address Lima names, the same before and after.
  Future<String> hostKey(LimaVm vm) async {
    final String config;
    try {
      config = _read(vm.sshConfig);
    } on FileSystemException {
      throw LimaRefused('The ssh configuration Lima keeps for ${vm.name} could not be read, so its key was not taken.');
    }
    final checked = checksTheHostKey(config);
    final before = checked ? null : await _listener(vm.name, config);
    final ran = await asked(vm.name, const ['cat', '/etc/ssh/ssh_host_ed25519_key.pub']);
    if (ran.code != 0) throw LimaRefused('${vm.name} did not give its host key: ${_said(ran)}');
    if (!checked && await _listener(vm.name, config) != before) throw LimaRefused(_notOurs(vm.name));
    for (final line in const LineSplitter().convert(ran.out)) {
      final key = RegExp(r'^ssh-ed25519 [A-Za-z0-9+/]+={0,2}(?=\s|$)').stringMatch(line.trim());
      if (key != null) return key;
    }
    throw LimaRefused('${vm.name} gave no ed25519 host key, so it cannot be told from another program.');
  }

  /// Whether ssh with [config], a `ssh.config` of Lima's, refuses a VM that answers with another host key.
  static bool checksTheHostKey(String config) =>
      _valueIn(config, 'StrictHostKeyChecking')?.toLowerCase() == 'yes' &&
      _valueIn(config, 'NoHostAuthenticationForLocalhost')?.toLowerCase() != 'yes' &&
      !const {null, '/dev/null'}.contains(_valueIn(config, 'UserKnownHostsFile'));

  /// The first value of [option] in [config], as ssh takes it, or null.
  static String? _valueIn(String config, String option) {
    for (final line in const LineSplitter().convert(config)) {
      final words = RegExp(r'^\s*(\w+)[\s=]+(.*?)\s*$').firstMatch(line);
      if (words != null && words.group(1)!.toLowerCase() == option.toLowerCase()) {
        return words.group(2)!.replaceAll('"', '');
      }
    }
    return null;
  }

  // The process of this account that alone listens on the VM's ssh port, at the address Lima names; refused otherwise.
  Future<String> _listener(String vm, String config) async {
    final host = _valueIn(config, 'Hostname');
    final port = int.tryParse(_valueIn(config, 'Port') ?? '');
    if (host == null || port == null) {
      throw LimaRefused('Lima names no ssh address and port for $vm, so its key was not taken.');
    }
    final Ran own;
    final Ran all;
    try {
      // Without rights lsof names this account's processes alone, netstat every account's listeners without whose.
      own = await _program('/usr/sbin/lsof', [
        '-nP',
        '-a',
        '-u',
        '${macAccountUid()}',
        '-iTCP:$port',
        '-sTCP:LISTEN',
        '-Fpn',
      ]);
      all = await _program('/usr/sbin/netstat', const ['-anlW', '-p', 'tcp']);
    } on ProcessException {
      throw LimaRefused(_notOurs(vm));
    }
    final listening = <String>{};
    var pid = '';
    for (final line in const LineSplitter().convert(own.out)) {
      if (line.startsWith('p')) pid = line;
      if (line.startsWith('n')) listening.add('$pid ${line.substring(1)}');
    }
    final there = all.code == 0 ? _listenersOn(port, all.out) : null;
    if (own.code != 0 ||
        listening.length != 1 ||
        !RegExp('^p\\d+ ${RegExp.escape('$host:$port')}\$').hasMatch(listening.single) ||
        there == null ||
        there.length != 1 ||
        there.single != '$host.$port') {
      throw LimaRefused(_notOurs(vm));
    }
    return listening.single;
  }

  // The address of every listener on [port] that netstat's [table] names, as `127.0.0.1.52700`; null where one is
  // named without a port that reads, since it may be this one.
  static List<String>? _listenersOn(int port, String table) {
    final found = <String>[];
    for (final line in const LineSplitter().convert(table)) {
      final words = line.trim().split(RegExp(r'\s+'));
      if (!words.first.startsWith('tcp') || !words.contains('LISTEN')) continue;
      final named = RegExp(r'\.(\d+)$').firstMatch(words.elementAtOrNull(3) ?? '')?.group(1);
      if (named == null) return null;
      if (named == '$port') found.add(words[3]);
    }
    return found;
  }

  static String _notOurs(String vm) =>
      'Whether $vm itself answers on its ssh port could not be told, so its key was not taken. Lima 2.3 and later '
      'checks that key itself: update Lima, start $vm again, and try again.';

  // A question is not waited for as long as an installation: a VM that hangs says so.
  Future<Ran> _asked(List<String> arguments) => _limactl(arguments, within: machineWait(_answersWithin));

  Future<Ran> _limactl(List<String> arguments, {Duration? within}) async {
    final program = limactl;
    if (program == null) throw const LimaRefused('Lima is not installed on this Mac: limactl was not found.');
    try {
      return await _ran(program, arguments, within: within);
    } on ProcessException catch (failed) {
      throw LimaRefused('limactl could not be started: ${failed.message}');
    }
  }

  Future<Ran> _program(String program, List<String> arguments) =>
      _ran(program, arguments, within: machineWait(_answersWithin));

  // What still runs for this asker, and, at the Lima every asker's comes from, for all of them.
  final _pending = <Process>{};

  /// Ends every command that has not answered yet, with what it started; whoever waits for one hears that it failed.
  Future<void> endPending() => Future.wait([for (final each in _pending.toList()) stopWithItsChildren(each)]);

  Future<Ran> _ran(String program, List<String> arguments, {Duration? within}) async {
    Process? process;
    final asking = _run == null
        ? runHere(
            program,
            arguments,
            started: (it) {
              process = it;
              _pending.add(it);
              _of?._pending.add(it);
            },
          )
        : _run(program, arguments);
    try {
      return await (within == null ? asking : asking.timeout(within));
    } on TimeoutException {
      if (process case final late?) await stopWithItsChildren(late);
      throw const LimaRefused('Lima did not answer in time.');
    } finally {
      _pending.remove(process);
      _of?._pending.remove(process);
    }
  }

  static String _said(Ran ran) {
    final lines = const LineSplitter().convert('${ran.err}\n${ran.out}').where((line) => line.trim().isNotEmpty);
    return lines.isEmpty ? 'exit code ${ran.code}.' : lines.last.trim();
  }
}

/// Runs [program] with no input, telling [onLine] each line of its output and its errors as it comes. A line is ended by a
/// carriage return too, by which a program draws over what it drew.
Future<int> runLive(String program, List<String> arguments, {required void Function(String line) onLine}) async {
  final process = await Process.start(program, arguments);
  unawaited(process.stdin.close().catchError((Object _) {}));
  final reads = <StreamSubscription<String>>[];
  Future<void> read(Stream<List<int>> bytes) {
    final ended = Completer<void>();
    reads.add(
      bytes
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .where((line) => line.trim().isNotEmpty)
          .listen(onLine, onDone: ended.complete, onError: (Object _) {}),
    );
    return ended.future;
  }

  final reading = Future.wait(<Future<void>>[read(process.stdout), read(process.stderr)]);
  final code = await process.exitCode;
  // A child left behind, as the VM's own process, can hold the output open long after: it is let go of then.
  await reading.timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
  for (final each in reads) {
    unawaited(each.cancel());
  }
  return code;
}
