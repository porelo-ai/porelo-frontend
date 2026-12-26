import 'dart:io';

import 'package:path/path.dart' as path;

import 'programs.dart';
import 'windows_security.dart';

/// One place a secret's program is taken from, and the proof that nobody else could have put another one there.
///
/// Every step from the root down to the program is looked at: a link is refused, and so is a step others may write.
class ProgramPlace {
  /// Names [program] on [system], as `Platform.operatingSystem` names it.
  ///
  /// The steps are looked at from [from] down, and each belongs to one of [owners]: a test names a folder and an account
  /// of its own.
  ProgramPlace(
    this.program, {
    String? system,
    this.from = '/',
    this.owners = const {0},
    this.programFolder = '',
    this.securityOf = windowsSecurityOf,
    Future<ProcessResult> Function(String executable, List<String> arguments)? run,
  }) : system = system ?? Platform.operatingSystem,
       _run = run ?? Process.run;

  /// KeePassXC's command line at its one place on this system.
  factory ProgramPlace.keepassxc() {
    if (Platform.isMacOS) return ProgramPlace(keepassxcOnMacos);
    if (!Platform.isWindows) return ProgramPlace(keepassxcOnLinux);
    final String folder;
    try {
      folder = windowsProgramFolder();
    } on Exception catch (error) {
      throw ProgramRefused('Windows does not name its program folder: $error');
    }
    return ProgramPlace(keepassxcOnWindows(folder), programFolder: folder);
  }

  /// The program's full path.
  final String program;

  /// The system the program lies on.
  final String system;

  /// The first step looked at.
  final String from;

  /// The accounts a step may belong to.
  final Set<int> owners;

  /// Windows' program folder, from which down only the system, the administrators and the installer may write.
  final String programFolder;

  /// Who owns a path on Windows and who may write it, in Windows' text form.
  final String Function(String path) securityOf;

  final Future<ProcessResult> Function(String executable, List<String> arguments) _run;

  /// Whether a file stands there at all.
  bool get isThere => File(program).existsSync();

  /// Throws a [ProgramRefused] naming the first step that is a link or that others may write.
  Future<void> check() => system == 'windows' ? _checkWindows() : _checkPosix();

  List<String> _steps(path.Context paths, String from) {
    final steps = [from];
    for (final part in paths.split(paths.relative(program, from: from))) {
      steps.add(paths.join(steps.last, part));
    }
    return steps;
  }

  Future<void> _checkWindows() async {
    for (final step in _steps(path.windows, path.windows.rootPrefix(program))) {
      if (FileSystemEntity.typeSync(step, followLinks: false) == FileSystemEntityType.link) {
        throw ProgramRefused('$step is a link');
      }
    }
    for (final step in _steps(path.windows, programFolder)) {
      final String? writer;
      try {
        writer = foreignWindowsWriter(securityOf(step));
      } on Exception catch (error) {
        throw ProgramRefused('Windows does not say who may write $step: $error');
      }
      if (writer != null) throw ProgramRefused('$step may be written by others ($writer)');
    }
  }

  Future<void> _checkPosix() async {
    final mac = system == 'macos';
    final steps = _steps(path.posix, from);
    // Asked of the system's own stat, which follows no link, since Dart's names no owner.
    final said = await _answer('/usr/bin/stat', [
      ...mac ? const ['-f', '%p %u %g'] : const ['-c', '%f %u %g'],
      ...steps,
    ]);
    final lines = said.trim().split('\n');
    if (lines.length != steps.length) throw ProgramRefused('/usr/bin/stat does not say who may write $program');
    for (final (at, step) in steps.indexed) {
      final match = RegExp(r'^([0-9a-f]+) (\d+) (\d+)$').firstMatch(lines[at]);
      if (match == null) throw ProgramRefused('/usr/bin/stat does not say who may write $step');
      final mode = int.parse(match.group(1)!, radix: mac ? 8 : 16);
      final owner = int.parse(match.group(2)!);
      final group = int.parse(match.group(3)!);
      final kind = mode & 0xf000;
      if (kind == 0xa000) throw ProgramRefused('$step is a link');
      final last = at == steps.length - 1;
      if (kind != (last ? 0x8000 : 0x4000)) throw ProgramRefused('$step is no ${last ? 'file' : 'folder'}');
      if (!owners.contains(owner) && !(mac && await _mayOwnOnMac(owner))) {
        throw ProgramRefused('$step belongs to another account ($owner)');
      }
      // Every administrator of a Mac may put a program into /Applications; that is how one is installed there.
      final administrators = mac && step == '/Applications' && group == _macAdministrators;
      if (mode & 0x2 != 0 || (mode & 0x10 != 0 && !administrators)) {
        throw ProgramRefused('$step may be written by others');
      }
    }
    if (mac) await _checkMacLists(steps);
  }

  /// The group `admin` of every Mac.
  static const _macAdministrators = 80;

  /// Whether [account] may put a program on a Mac: this person, or an administrator.
  Future<bool> _mayOwnOnMac(int account) async =>
      account == (_person ??= await _account(const [])) || await _isAdministrator(account);

  int? _person;

  /// The number of the account [name] names, or of this one.
  Future<int> _account(List<String> name) async =>
      int.tryParse((await _answer('/usr/bin/id', ['-u', ...name])).trim()) ??
      (throw const ProgramRefused('/usr/bin/id does not number an account'));

  Future<bool> _isAdministrator(int account) async =>
      (await _answer('/usr/bin/id', ['-G', '$account'])).trim().split(' ').contains('$_macAdministrators');

  /// A Mac's access lists grant beside the mode, which does not show them: each grant to write is judged as the mode's
  /// and the owner are.
  Future<void> _checkMacLists(List<String> steps) async {
    final said = await _answer('/bin/ls', ['-lde', ...steps]);
    String? step;
    for (final line in said.split('\n')) {
      if (!RegExp(r'^ *\d+: ').hasMatch(line)) {
        step = steps.where((each) => line.endsWith(' $each')).firstOrNull;
        continue;
      }
      if (!_macWriteGrant.hasMatch(line)) continue;
      if (!await _isTrustedGrant(line, step)) {
        throw ProgramRefused('an access list on the way to $program lets others write (${line.trim()})');
      }
    }
  }

  static final _macWriteGrant = RegExp(
    r' allow .*\b(write|append|delete|delete_child|add_file|add_subdirectory|writeattr|writeextattr|writesecurity|chown)\b',
  );

  /// Whether [grant] on [step] names an account that may own a step, or the administrators on /Applications.
  Future<bool> _isTrustedGrant(String grant, String? step) async {
    final named = RegExp(r'^ *\d+: (user|group):([A-Za-z0-9_][A-Za-z0-9_.-]*)( inherited)? allow ').firstMatch(grant);
    if (named == null) return false;
    final name = named.group(2)!;
    if (named.group(1) == 'group') return name == 'admin' && step == '/Applications';
    final account = await _account([name]);
    return owners.contains(account) || await _mayOwnOnMac(account);
  }

  Future<String> _answer(String executable, List<String> arguments) async {
    final ProcessResult result;
    try {
      result = await _run(executable, arguments);
    } on ProcessException catch (error) {
      throw ProgramRefused('$executable does not start: ${error.message}');
    }
    if (result.exitCode != 0) throw ProgramRefused('$executable failed: ${'${result.stderr}'.trim()}');
    return '${result.stdout}';
  }
}
