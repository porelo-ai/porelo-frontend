import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'host_command.dart';
import 'remote.dart';
import 'ssh.dart';

/// Root's steps on a host whose admins are admitted, where root no longer logs in: each logs in as [login] and runs
/// through sudo that never asks, so a password it wants ends the step with sudo's own words and nothing falls back to
/// root's login. Steps of any other user go to [inner] as they are.
class SudoRemote implements Remote {
  /// Takes the remote that logs in, and the admin's login on the host.
  SudoRemote(this.inner, this.login) {
    if (!RegExp(r'^[a-z][a-z0-9-]{0,31}$').hasMatch(login) || login == 'root') {
      throw const FormatException('An admin login is a lower-case name, never root.');
    }
  }

  /// The remote that logs in.
  final Remote inner;

  /// The admin's login on the host, which sudo lets become root.
  final String login;

  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String line)? onLine,
  }) {
    if (user != 'root') return inner.run(host, user, command, input: input, onLine: onLine);
    // sh -c keeps the step's own shell syntax, its pipes and here-strings, as root's login shell ran it.
    return inner.run(host, login, bySudo('sh -c ${quoteForAShell(command)}'), input: input, onLine: onLine);
  }

  /// Installs [from] at [to] as root's, read and written by root alone, handed over on the standard input of one
  /// login: a host that limits how often an address may open SSH connections counts the copy once, as root's own.
  @override
  Future<RemoteResult> copy(String host, String user, String from, String to) async {
    if (user != 'root') return inner.copy(host, user, from, to);
    final List<int> bytes;
    try {
      bytes = await File(from).readAsBytes();
    } on FileSystemException catch (error) {
      return RemoteResult(1, 'The file for $to could not be read: ${error.message}');
    }
    final encoded = base64.encode(bytes);
    final lines = [for (var at = 0; at < encoded.length; at += 76) encoded.substring(at, min(at + 76, encoded.length))];
    final step =
        r'''set -e; d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; base64 -d > "$d/copy"; '''
        'install -o root -g root -m 0600 "\$d/copy" ${quoteForAShell(to)}';
    return inner.run(host, login, bySudo('sh -c ${quoteForAShell(step)}'), input: '${lines.join('\n')}\n');
  }
}
