import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../wire/backend.dart' show NotNow;
import '../wire/limit_factors.dart';
import 'mac_sockets.dart' show macAccountUid;
import 'run_here.dart';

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

  /// Whether it runs now. **A stopped one is never started by the window.**
  bool get running => status == 'Running';

  /// The ssh configuration Lima writes anew at each start of the VM, with the port it has since.
  String get sshConfig => '$folder/ssh.config';
}

/// What Lima could not be asked, or did not answer, in words.
class LimaRefused extends WorkspaceRefused {
  /// Keeps a sentence that is safe to show.
  const LimaRefused(super.words);
}

/// The Lima VMs of this account on a Mac, read through `limactl` without starting any of them.
class Lima {
  /// Constructor taking, for a test, how a program is run, whether a file is there, and how one is read.
  Lima({this._run = runHere, bool Function(String path)? isThere, String Function(String path)? read})
    : _isThere = isThere ?? ((path) => File(path).existsSync()),
      _read = read ?? ((path) => File(path).readAsStringSync());

  final RunHere _run;
  final bool Function(String path) _isThere;
  final String Function(String path) _read;

  /// Where `limactl` is, or null where there is none. An app started from Finder has only the system's own `PATH`, so
  /// Homebrew's two folders are looked at too.
  String? get limactl {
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
  Future<Ran> asked(String vm, List<String> command) => _soon(inside(vm, command));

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
  static String stoppedWords(String name) =>
      '$name is stopped, and this window does not start it. Start it yourself with limactl start $name';

  /// That [name] runs without a Porelo that answers, and the line that starts it.
  static String withoutDaemonWords(String name) =>
      '$name runs, and Porelo does not run in it. Start it there with systemctl --user start porelod; it is then '
      'reached again by itself.';

  /// Of the VMs that run and have a `porelo`, the one named `default`, else the first Lima lists; null where none has
  /// one. Throws where a VM before it did not say, since the choice is kept.
  Future<LimaVm?> withPorelo() async {
    final running = (await list()).where((each) => each.running).toList();
    for (final each in [
      ...running.where((each) => each.name == 'default'),
      ...running.where((each) => each.name != 'default'),
    ]) {
      final asked = await _soon(
        inside(each.name, const ['sh', '-c', 'command -v porelo >/dev/null && echo yes || echo no']),
      );
      final said = asked.out.trim().split('\n').last;
      if (said == 'yes') return each;
      if (asked.code != 0 || said != 'no') {
        throw LimaRefused('${each.name} did not say whether it has a Porelo: ${_said(asked)}');
      }
    }
    return null;
  }

  /// The ed25519 host key of [vm], type and key, read inside it.
  ///
  /// `limactl` reads it over Lima's own ssh. Where Lima's configuration checks the host key itself, that is trusted.
  /// An older Lima checks nothing, and another account of the Mac could hold the port of a VM that just stopped: there
  /// the key is taken only while the port's listener is a process of this account, the same before and after.
  Future<String> hostKey(LimaVm vm) async {
    final String config;
    try {
      config = _read(vm.sshConfig);
    } on FileSystemException {
      throw LimaRefused('The ssh configuration Lima keeps for ${vm.name} could not be read, so its key was not taken.');
    }
    final checked = checksTheHostKey(config);
    final before = checked ? null : await _listener(vm.name, config);
    final ran = await _soon(inside(vm.name, const ['cat', '/etc/ssh/ssh_host_ed25519_key.pub']));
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

  // The processes of this account that listen on the VM's ssh port; refused where there is none.
  Future<String> _listener(String vm, String config) async {
    final port = int.tryParse(_valueIn(config, 'Port') ?? '');
    if (port == null) throw LimaRefused('Lima names no ssh port for $vm, so its key was not taken.');
    final Ran ran;
    try {
      // Without rights lsof names this account's processes alone; the uid says so for one that has them.
      ran = await _soon(
        _run('/usr/sbin/lsof', ['-nP', '-a', '-u', '${macAccountUid()}', '-iTCP:$port', '-sTCP:LISTEN', '-Fp']),
      );
    } on ProcessException {
      throw LimaRefused(_notOurs(vm));
    }
    final pids = [
      for (final line in const LineSplitter().convert(ran.out))
        if (RegExp(r'^p\d+$').hasMatch(line)) line,
    ];
    if (ran.code != 0 || pids.isEmpty) throw LimaRefused(_notOurs(vm));
    return (pids..sort()).join(' ');
  }

  static String _notOurs(String vm) =>
      'Whether $vm itself answers on its ssh port could not be told, so its key was not taken. Lima 2.3 and later '
      'checks that key itself: update Lima, start $vm again, and try again.';

  Future<Ran> _asked(List<String> arguments) => _soon(_limactl(arguments));

  Future<Ran> _limactl(List<String> arguments) async {
    final program = limactl;
    if (program == null) throw const LimaRefused('Lima is not installed on this Mac: limactl was not found.');
    try {
      return await _run(program, arguments);
    } on ProcessException catch (failed) {
      throw LimaRefused('limactl could not be started: ${failed.message}');
    }
  }

  // A question is not waited for as long as an installation: a VM that hangs says so.
  static Future<Ran> _soon(Future<Ran> asked) => asked.timeout(
    machineWait(const Duration(seconds: 30)),
    onTimeout: () => throw const LimaRefused('Lima did not answer in time.'),
  );

  static String _said(Ran ran) {
    final lines = const LineSplitter().convert('${ran.err}\n${ran.out}').where((line) => line.trim().isNotEmpty);
    return lines.isEmpty ? 'exit code ${ran.code}.' : lines.last.trim();
  }
}
