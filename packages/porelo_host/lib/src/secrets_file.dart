import 'dart:io' show Platform;

import 'package:path/path.dart' as paths;

import 'host_file_name.dart' show HostFilesRefused;

/// The person's `secrets.kdbx`, opened only by `keepassxc-cli` in a terminal on this desktop, and the validation
/// shared by encrypted-storage references and the kept setups of servers.
///
/// This names the file and holds no secret: `porelo-host give-token` asks for the master password in that terminal.
final class SecretsFile extends CentralToken {
  /// Names the file.
  SecretsFile(this.file, {bool? windows}) {
    checkPath(file, windows: windows);
  }

  /// The file, an absolute path on this desktop.
  final String file;

  /// Refuses a name that could not stand safely in a path or a shell word.
  static void checkHost(String host) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(host) || host == '.' || host == '..') {
      throw const HostFilesRefused('A project name holds only letters, digits, ".", "_" and "-".');
    }
  }

  /// Refuses what is no [isPath].
  static void checkPath(String value, {bool? windows}) {
    if (!isPath(value, windows: windows)) {
      throw const FormatException('An absolute path of this computer, without control characters, is required.');
    }
  }

  /// Whether [value] is an absolute path of the system the window runs on, which a terminal can show as it is.
  static bool isPath(String value, {bool? windows}) {
    final system = (windows ?? Platform.isWindows) ? paths.windows : paths.posix;
    return system.isAbsolute(value) &&
        // A path from the current drive's root names another file with each drive.
        !system.isRootRelative(value) &&
        value != system.rootPrefix(value) &&
        !value.contains(controlCharacters);
  }

  /// What a terminal obeys rather than shows.
  static final controlCharacters = RegExp(r'[\x00-\x1f\x7f-\x9f]');

  /// Refuses unsafe vault entry names.
  static void checkKeyName(String name) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(name)) {
      throw const HostFilesRefused('A vault entry name holds only letters, digits, ".", "_" and "-".');
    }
  }

  /// The current interface instance's central transfer entry below the root group.
  static const centralTransferToken = 'forge-central-token';

  @override
  List<String> get arguments => ['--keepassxc', file];
}

/// Where a terminal takes the central token from, with no secret returned to Dart.
sealed class CentralToken {
  /// For the kinds of source below.
  const CentralToken();

  /// What names this source to `porelo-host give-token`; public values only.
  List<String> get arguments;
}

/// The central token of an instance started with it in [variable], read by `give-token` from its own
/// environment, by that name, and left out of what it starts.
final class EnvironmentCentralToken extends CentralToken {
  /// Names the variable, which must be a plain name.
  EnvironmentCentralToken(this.variable) {
    if (!RegExp(r'^[A-Z_][A-Z0-9_]*$').hasMatch(variable)) {
      throw const FormatException('An environment variable holds only capital letters, digits and "_".');
    }
  }

  /// The variable's name.
  final String variable;

  @override
  List<String> get arguments => ['--variable', variable];
}

/// The organization owner's admin token for [forge], typed at the terminal's prompt without echo and fed to the host;
/// the window and every file stay without it.
final class TypedCentralToken extends CentralToken {
  /// Names the forge the prompt asks for.
  TypedCentralToken(this.forge) {
    if (forge.contains(SecretsFile.controlCharacters)) {
      throw const FormatException("The forge's name holds characters a terminal would obey.");
    }
  }

  /// The forge's name as the person reads it.
  final String forge;

  @override
  List<String> get arguments => ['--typed', forge];
}
