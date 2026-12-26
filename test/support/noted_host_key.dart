import 'dart:io';

/// The file of its own an `ssh` run with [arguments] notes a server's host key in.
File keyFileOf(List<String> arguments) {
  const option = 'UserKnownHostsFile="';
  final value = arguments.singleWhere((argument) => argument.startsWith(option));
  return File(value.substring(option.length, value.length - 1).replaceAll('%%', '%'));
}

/// Notes [line] there, as `ssh` does for a server that showed its key.
void noteTheKey(List<String> arguments, String line) => keyFileOf(arguments).writeAsStringSync('$line\n');
