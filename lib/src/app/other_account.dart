import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../wire/backend.dart' show NotNow;
import 'connection_trial.dart';
import 'lima.dart';
import 'machines.dart';
import 'run_here.dart';
import 'tunnel.dart';

/// Has this window sign in to the Lima VM [vm] as [account], another one than Lima does, in which a person set Porelo up
/// and for which they said yes.
///
/// Everything goes over connections of this window's own, held to [hostKey]. What needs another account's rights runs
/// as that account and never as root, so what lies in its home leads nowhere that account could not go itself.
class OtherAccount {
  /// Constructor taking the connections, the VM with its host key, and the account.
  OtherAccount(this._tunnels, {required this.vm, required this.hostKey, required this.account})
    : _mark = 'porelo-window-${_random()}';

  final Tunnels _tunnels;

  /// The VM, which runs.
  final LimaVm vm;

  /// The one host key it is accepted with.
  final String hostKey;

  /// The account chosen.
  final String account;

  /// What the line of this one attempt ends with, so it alone is taken out again.
  final String _mark;

  static String _random() {
    final from = Random.secure();
    return sha256.convert([for (var i = 0; i < 32; i++) from.nextInt(256)]).toString().substring(0, 16);
  }

  Machine _entry({required bool asLima}) => Machine.lima(
    // A name of this attempt alone: another window that tries the same account gets sockets of its own.
    name: '${asLima ? 'lima' : 'account'} $_mark',
    vm: vm.name,
    account: asLima ? '' : account,
    hostKey: hostKey,
  );

  /// Looks whether Porelo is set up in the account, lets this window in, tries it by [trying] and has [keep] keep it.
  /// Where any of it fails the key is out again before the reason is thrown, as a [WorkspaceRefused].
  Future<T> use<T>({
    required Future<Trial> Function(Machine machine) trying,
    required Future<T> Function() keep,
  }) async {
    if (!isLinuxAccount(account)) throw WorkspaceRefused('"$account" is no name of an account. $_unchanged');
    final key = _tunnels.lima.publicKey(vm);
    await _whetherSetUp();
    var added = <String>{};
    var known = false;
    try {
      final said = (await _inside(['sh', '-c', _letIn, 'porelo', key, _mark])).split(' ').toSet();
      if (!said.contains('added') && !said.contains('there')) throw LimaRefused('$account did not take the key.');
      added = said..remove('there');
      known = true;
      final trial = await trying(_entry(asLima: false));
      // A daemon that does not run is started from the machine's page; the sign-in is what was to be shown.
      if (!trial.reached && !trial.nothingServing) throw WorkspaceRefused(trial.words);
      return await keep();
    } on Object catch (failed) {
      throw WorkspaceRefused('${_sentence(failed)} ${await _undone(known: known, added: added)}');
    }
  }

  Future<void> _whetherSetUp() async {
    final PoreloInVm has;
    try {
      // Its login shell, since Porelo may be installed for that account alone.
      has = Lima.poreloSaid(account, (code: 0, out: await _inside(['sh', '-lc', Lima.whetherSetUp]), err: ''));
    } on Object catch (failed) {
      throw WorkspaceRefused('${_sentence(failed)} $_unchanged');
    }
    if (has != PoreloInVm.setUp) {
      throw WorkspaceRefused('Porelo is not set up in the account $account of ${vm.name}. $_unchanged');
    }
  }

  // Takes out what this attempt added. Where it is not [known] what it did, as after a connection that broke, the line is
  // looked for all the same.
  Future<String> _undone({required bool known, required Set<String> added}) async {
    if (known && added.isEmpty) return _unchanged;
    try {
      final said = await _inside(['sh', '-c', _takeOut, 'porelo', _mark, added.join(' ')]);
      if (said == 'out' || known && said == 'absent') return _unchangedAgain;
    } on Object {
      // Said below.
    }
    return "Whether this window's key was taken out of the account again is not known. It is the line that ends in "
        '$_mark in ~/.ssh/authorized_keys of $account.';
  }

  static const _unchanged = 'Nothing was changed.';
  static const _unchangedAgain = "This window's key was taken out of the account again.";

  String _sentence(Object failed) {
    final words = switch (failed) {
      WorkspaceRefused(:final words) => words,
      NotNow(:final message) => message,
      TimeoutException() => '${vm.name} did not answer in time.',
      _ => '$failed',
    }.trim();
    return RegExp(r'[.!?]$').hasMatch(words) ? words : '$words.';
  }

  /// The accounts offered instead of [account], read from the VM's list alone, as Lima's own account.
  Future<List<String>> others() => _tunnels.overLima(
    _entry(asLima: true),
    (run) async => Lima.accountsSaid(vm.name, await run(Lima.accountsQuestion)),
  );

  // The last line [command] prints, run in the account.
  Future<String> _inside(List<String> command) => _tunnels.overLima(_entry(asLima: true), (run) async {
    final ran = await run(asItself(account, command));
    if (ran.code == notAnAccount) {
      throw LimaRefused('$account is no account of ${vm.name} that this window may sign in as.');
    }
    final said = const LineSplitter().convert(ran.out).where((line) => line.trim().isNotEmpty).lastOrNull?.trim();
    if (ran.code != 0 || said == null) {
      final why = const LineSplitter().convert(ran.err).where((line) => line.trim().isNotEmpty).lastOrNull;
      throw LimaRefused('$account of ${vm.name} did not answer: ${why?.trim() ?? 'exit code ${ran.code}'}');
    }
    return said;
  });

  /// What [asItself] and [asRootFor] end with where the account is none a person has there: nothing ran.
  static const notAnAccount = 41;

  // Judged by the VM each time, as root: a name kept or handed in may be root's by now, a service's or Lima's own.
  static const _guard = r'''
a=$1; shift
u=$(id -u -- "$a") && g=$(id -g -- "$a") || exit 41
l=$(getent passwd -- "$a") || exit 41
h=$(echo "$l" | cut -d: -f6)
case "$l" in *:*/nologin | *:*/false) exit 41 ;; esac
if [ "$u" -lt 1000 ] || [ "$u" -ge 60000 ] || [ "$u" = "${SUDO_UID:-0}" ] || [ -z "$h" ]; then exit 41; fi
''';

  /// The command, for Lima's own account, that runs [command] as [account] with nothing of Lima's environment.
  static List<String> asItself(String account, List<String> command) => _rooted(
    account,
    // Ended by the VM itself before this window stops waiting, so nothing is written once it was looked for.
    r'cd / && exec timeout -k 2 20 sudo -n -H -u "$a" -- env -i HOME="$h" USER="$a" LOGNAME="$a" '
    r'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin "$@"',
    command,
  );

  /// The command, for Lima's own account, that runs [command] as root for [account], as if that one had called `sudo`.
  static List<String> asRootFor(String account, List<String> command) =>
      _rooted(account, r'export SUDO_USER="$a" SUDO_UID="$u" SUDO_GID="$g"; exec "$@"', command);

  static List<String> _rooted(String account, String then, List<String> command) => [
    ...const ['sudo', '-n', 'sh', '-c'],
    '$_guard$then',
    'porelo',
    account,
    ...command,
  ];

  // Adds the key $1 with the mark $2 where that key is not accepted yet, and says what it made: no other line changes. A
  // line a full disk cut short goes again at once, since its key may be whole and its mark not.
  static const _letIn = r'''
umask 077
d=$HOME/.ssh; f=$d/authorized_keys; made=
if [ -f "$f" ] && grep -q "^$1" "$f"; then echo there; exit 0; fi
if [ ! -d "$d" ]; then mkdir "$d" || exit 1; made="$made folder"; fi
if [ ! -e "$f" ]; then : > "$f" || exit 1; made="$made file"; fi
if [ -s "$f" ] && [ -n "$(tail -c 1 "$f")" ]; then echo >> "$f" || exit 1; fi
was=$(wc -c < "$f") || exit 1
if ! echo "$1 $2" >> "$f"; then truncate -s "$((was))" "$f"; exit 1; fi
echo "added$made"
''';

  // Takes out the line with the mark $1, and of what $2 names as made here what is empty again. Written beside and put in
  // place at once, and only while nobody changed the file meanwhile, so that account loses none of its own keys. `absent`
  // where there is no such line, which says nothing of a command that may still run.
  static const _takeOut = r'''
umask 077
d=$HOME/.ssh; f=$d/authorized_keys
if [ ! -e "$f" ] || ! grep -qF -- " $1" "$f"; then echo absent; exit 0; fi
f=$(readlink -f "$f") && t=$(mktemp "$f.XXXXXX") && was=$(mktemp "$f.XXXXXX") || exit 1
trap 'rm -f "$t" "$was"' EXIT
cat "$f" > "$was" || exit 1
grep -vF -- " $1" "$was" > "$t"
if [ $? -gt 1 ] || ! chmod --reference="$f" "$t" || ! cmp -s "$was" "$f" || ! mv "$t" "$f"; then exit 1; fi
rm -f "$was"
f=$d/authorized_keys
if [ -e "$f" ] && grep -qF -- " $1" "$f"; then exit 1; fi
case " $2 " in *" file "*) [ -s "$f" ] || rm -f "$f" ;; esac
case " $2 " in *" folder "*) rmdir "$d" 2>/dev/null ;; esac
echo out
''';

  /// The script that adds the key, for a test that runs it.
  static String get letInScript => _letIn;

  /// The script that takes it out again, for a test that runs it.
  static String get takeOutScript => _takeOut;
}
