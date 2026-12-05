/// The files, names and environment of this computer, so the interface's widgets reach them without `dart:io`.
library;

import 'dart:io';

/// Reads the text file at [path] whole.
Future<String> readTextFile(String path) => File(path).readAsString();

/// Reads the text file at [path] whole and at once: a widget test cannot wait on real I/O.
String readTextFileNow(String path) => File(path).readAsStringSync();

/// Writes [text] to the file at [path], replacing what it held.
Future<void> writeTextFile(String path, String text) => File(path).writeAsString(text);

/// What the system said of a file that could not be read or written, or null when [error] is no such refusal.
String? fileRefusal(Object error) => error is FileSystemException ? error.osError?.message ?? error.message : null;

/// What the system said when a program could not be run, or null when [error] is no such refusal.
String? processRefusal(Object error) => error is ProcessException ? error.message : null;

/// What the system said when a program could not be started or its file not opened, or null for any other error.
String? startRefusal(Object error) => switch (error) {
  FileSystemException(:final message, :final osError) => osError == null ? message : '$message: ${osError.message}',
  ProcessException(:final message, :final executable) => message.isEmpty ? '$executable did not start' : message,
  _ => null,
};

/// This computer's own name, or empty when the system will not say it.
String localHostname() {
  try {
    return Platform.localHostname;
  } on Object {
    return '';
  }
}

/// The operating system's name, as `dart:io` gives it.
String get operatingSystem => Platform.operatingSystem;

/// The operating system's version, as `dart:io` gives it.
String get operatingSystemVersion => Platform.operatingSystemVersion;

/// The environment this program runs in.
Map<String, String> get localEnvironment => Platform.environment;

/// The person's login shell when `SHELL` names one that exists by its whole path, `/bin/sh` otherwise.
String loginShell() => switch (Platform.environment['SHELL']) {
  final given? when given.startsWith('/') && FileSystemEntity.isFileSync(given) => given,
  _ => '/bin/sh',
};
