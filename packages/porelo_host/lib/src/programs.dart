import 'dart:io';

import 'windows_security.dart';

/// A program that is given a secret is not taken from where it lies, with why.
class ProgramRefused implements Exception {
  /// Keeps why.
  const ProgramRefused(this.message);

  /// Why, naming the step where one stands in the way.
  final String message;

  @override
  String toString() => message;
}

/// Where the system's own OpenSSH keeps [program] (`ssh`, `ssh-keygen`, …), so that no `PATH` chooses the program a
/// token or a key is given to.
///
/// On Windows it lies below the folder Windows itself names, never one a variable names; throws a [ProgramRefused]
/// where Windows names none. Asked for [windows] on another system, as a test does, it is the usual folder.
String systemOpenSsh(String program, {bool? windows}) {
  if (!(windows ?? Platform.isWindows)) return '/usr/bin/$program';
  if (!Platform.isWindows) return 'C:\\Windows\\System32\\OpenSSH\\$program.exe';
  try {
    return '${windowsSystemFolder()}\\OpenSSH\\$program.exe';
  } on Exception catch (error) {
    throw ProgramRefused('Windows does not name the folder of its own programs: $error');
  }
}

/// OpenSSH's [program] as a run over ssh starts it: by its name on Linux, where the person's `PATH` chooses, and from
/// its one place elsewhere, where another one, such as Git's on Windows, does not reach the system's ssh agent.
String openSshOf(String program, {String? system}) => switch (system ?? Platform.operatingSystem) {
  'linux' => program,
  final other => systemOpenSsh(program, windows: other == 'windows'),
};

/// The one place KeePassXC's command line is taken from on Linux.
const keepassxcOnLinux = '/usr/bin/keepassxc-cli';

/// The one place KeePassXC's command line is taken from on macOS.
const keepassxcOnMacos = '/Applications/KeePassXC.app/Contents/MacOS/keepassxc-cli';

/// The one place KeePassXC's command line is taken from on Windows, below [programFolder] as Windows itself names it.
String keepassxcOnWindows(String programFolder) => '$programFolder\\KeePassXC\\keepassxc-cli.exe';
