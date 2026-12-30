import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart' show pinnedHostSshOptions, withEmptySshConfig;

import 'connections.dart' show quoteForAShell;
import '../wire/limit_factors.dart';
import 'desk.dart';
import 'installation_run.dart' show StartEntry;
import 'machine_setup.dart' show HostPin;
import 'machines.dart';
import 'tunnel/ssh_command.dart' show limaRootCommand;
import 'owned_process.dart';
import 'settings.dart';
import 'ssh_console.dart' show ownConnection;

/// How a program run as root ended: its exit, null where it did not start, what it printed on standard output, byte
/// for byte, and what it said on standard error.
typedef RootEnded = ({int? code, List<int> printed, String said});

/// Porelo's setup script, as its package puts it on a machine.
const packagedSetupScript = '/usr/share/porelo/setup/porelo-setup.sh';

/// Whether [ended] says that the setup script a machine has knows nothing of what was asked, or is not there at all: its
/// Porelo is older than this window's.
bool isOlderPorelo(RootEnded ended) => ended.code == 2 || ended.code == 127;

/// What a person does about a Porelo on a machine that is too old for [what].
String olderPorelo(String what) =>
    'The Porelo on this machine is too old $what: update it there first, then try again.';

/// How this window runs a program as root on a machine: under `pkexec` on this computer, as WSL's root, by `sudo` in a
/// Lima VM and on a machine reached over ssh, and as root itself on a server Porelo set up.
///
/// **No secret is in a command line**: sudo's password goes on standard input, once for each run, and is not kept here.
class RootWay {
  RootWay._(this._line, {this.mayAsk = false, this.mayAskForALogin = false, this._files});

  /// The command that runs a program as root; the folder is the one its files lie in, for a way that has any.
  final List<String> Function(List<String> program, {required bool withPassword, required String folder}) _line;

  /// Whether sudo may want a password there: a run without one ends with [wantsPassword] then, and nothing ran.
  final bool mayAsk;

  /// Whether another login may be needed there: the one used may not become root, or is not let in.
  final bool mayAskForALogin;

  /// Public files the command names, written for each run into a private folder that is gone with it.
  final Map<String, String>? _files;

  /// What a run without a password ends with where sudo wants one.
  static const wantsPassword = 93;

  /// What it ends with where the login is in no group that may use sudo, so no password would help; nothing ran.
  static const wantsALogin = 94;

  /// What a run that only reads ends with where no answer came in its time.
  static const noAnswer = 95;

  /// The way to root on [machine], or why there is none, for a person.
  ///
  /// [record] is what setting a server up kept here, and [rootOffered] says whether the organization names this person
  /// as the server's Machine Admin, whose card root's login takes.
  static ({RootWay? way, String? why}) to(Machine machine, {HostUpRecord? record, bool rootOffered = false, Desk? on}) {
    final here = on ?? desk;
    ({RootWay? way, String? why}) no(String why) => (way: null, why: why);
    if (machine.host.startsWith('-')) return no('its address starts with a dash, which ssh would read as an option');
    if (machine.kind == 'host') {
      // A server with no project account has no connection to refuse, and its root is there all the same.
      if (!machine.serverOnly) {
        if (machine.whyNotReachableOn(windows: here.isWindows) case final why?) return no(why);
      }
      if (machine.hostCard != null && rootOffered) return (way: _overSsh(machine, asRoot: true), why: null);
      if (record != null) return (way: RootWay.ofServer(record), why: null);
      return no(
        machine.hostCard == null
            ? 'nothing was kept from setting it up, so this window has no login as root there'
            : 'only a Machine Admin of ${machine.hostCard!.name} logs in there as root',
      );
    }
    if (machine.whyNotReachableOn(windows: here.isWindows) case final why?) return no(why);
    if (machine.kind == 'wsl') {
      return (
        way: RootWay._(
          (program, {required withPassword, required folder}) => [
            ...['wsl.exe', '-d', machine.distribution, '-u', 'root', '--exec'],
            ...program,
          ],
        ),
        why: null,
      );
    }
    if (machine.isLima && machine.account.isNotEmpty) {
      return (
        way: RootWay._((program, {required withPassword, required folder}) => limaRootCommand(machine, program)),
        why: null,
      );
    }
    if (machine.isLima) return (way: _overSsh(machine), why: null);
    if (machine.needsATunnel) {
      return (way: _overSsh(machine.asRootLogin, sudoMayAsk: true, given: machine.rootLogin.isNotEmpty), why: null);
    }
    if (machine.isThisComputer && !here.isWindows && !here.isMac) {
      return (way: RootWay._((program, {required withPassword, required folder}) => ['pkexec', ...program]), why: null);
    }
    return no('this window reaches it through a socket somebody else forwards, and can run nothing there as root');
  }

  /// The way to run a program on [machine] as the account this window is logged in as there, not as root.
  factory RootWay.asItsLogin(Machine machine) => RootWay._(
    (program, {required withPassword, required folder}) => machine.kind == 'wsl'
        ? ['wsl.exe', '-d', machine.distribution, '--exec', ...program]
        : machine.needsATunnel
        ? [
            openSsh('ssh'),
            ...machine.loginSshOptions,
            '-T',
            ...['-o', 'BatchMode=yes'],
            ...['-o', 'ForwardAgent=no'],
            machine.host,
            _words(program),
          ]
        : program,
  );

  /// Where the server [record] was kept of is reached, and the host keys that are trusted there.
  static HostPin pinOf(HostUpRecord record) => (
    address: record.givenAddress,
    keys: {
      ?record.identity.brought?.sshHostKey,
      if (record.preparedHost?.values['ssh_host_key'] case final String key) key,
      if (record.givenHostKey.isNotEmpty) record.givenHostKey,
    }.toList(),
  );

  /// The way to root on the server [record] was kept of, as its setup reached it: only the host keys it names are
  /// trusted, and only the person's key is offered.
  factory RootWay.ofServer(HostUpRecord record) {
    final (:address, :keys) = pinOf(record);
    if (address.startsWith('-')) throw const FormatException('An address must not start with a dash.');
    // A setup kept either the public key itself or the file it lies in.
    final kept = record.publicKey.trim();
    final key = kept.startsWith('ssh-') ? kept.split(RegExp(r'\s+')).take(2).join(' ') : '';
    return RootWay._(
      (program, {required withPassword, required folder}) {
        String file(String name) => '$folder${Platform.pathSeparator}$name';
        return [
          openSsh('ssh'),
          ...pinnedHostSshOptions(file('known_hosts'), key.isEmpty ? kept : file('identity.pub')),
          ...['-F', file('config')],
          ...['-o', 'PreferredAuthentications=publickey'],
          ...['-o', 'Port=22'],
          '-T',
          'root@$address',
          _words(program),
        ];
      },
      files: {
        'known_hosts': [for (final each in keys) '$address $each\n'].join(),
        if (key.isNotEmpty) 'identity.pub': '$key\n',
      },
    );
  }

  static RootWay _overSsh(Machine machine, {bool asRoot = false, bool sudoMayAsk = false, bool given = false}) =>
      RootWay._(
        (program, {required withPassword, required folder}) {
          final login = machine.loginSshOptions;
          return [
            openSsh('ssh'),
            // A card's login goes through its shared connection, which names no login: root's gets one of its own.
            ...asRoot ? ownConnection(login) : login,
            '-T',
            ...['-o', 'BatchMode=yes'],
            ...['-o', 'ForwardAgent=no'],
            asRoot ? 'root@${machine.host}' : machine.host,
            asRoot
                ? _words(program)
                : withPassword
                // The password comes on standard input with no prompt of sudo's own.
                ? _words(['sudo', '-S', '-p', '', '--', ...program])
                : _words(['sh', '-c', given ? _withoutAPassword : _asAnAccount, 'porelo', ...program]),
          ];
        },
        mayAsk: sudoMayAsk,
        mayAskForALogin: sudoMayAsk,
      );

  /// Runs the program as root where the login is root's already or sudo asks nothing, and nothing otherwise.
  static const _withoutAPassword = '${_whereNothingIsAsked}exit $wantsPassword';

  /// The same for a login nobody named as one that becomes root: sudo asks also those it never lets, so its groups say
  /// whether a password would help.
  static const _asAnAccount =
      '$_whereNothingIsAsked'
      r'case " $(id -Gn) " in *" sudo "*|*" wheel "*|*" admin "*) '
      'exit $wantsPassword;; esac; exit $wantsALogin';

  static const _whereNothingIsAsked =
      r'if [ "$(id -u)" = 0 ]; then exec "$@"; fi; '
      r'if sudo -n true 2>/dev/null; then exec sudo -n -- "$@"; fi; ';

  static String _words(List<String> command) => command.map(quoteForAShell).join(' ');

  static Future<Process> _startHere(List<String> command) => Process.start(command.first, command.sublist(1));

  /// Whether [ended] says that sudo wants the password, or did not take the one [given].
  bool asksForPassword(RootEnded ended, {required bool given}) =>
      mayAsk &&
      (given ? ended.code == 1 && ended.printed.isEmpty && ended.said.contains('sudo:') : ended.code == wantsPassword);

  /// Whether [ended] says that another login is needed: this one may not become root, or the machine does not let it in.
  bool asksForALogin(RootEnded ended) =>
      mayAskForALogin && (ended.code == wantsALogin || ended.code == 255 && ended.said.contains('Permission denied'));

  /// Runs [program] as root and answers how it ended, with [password] for sudo where it wanted one.
  ///
  /// [onSaid] gets each line of standard error as it comes. Of standard output [most] bytes and one more are kept, so
  /// that more than that is seen as more. For a program that only reads, [cancelled] ends it, and so does [limit], with
  /// [noAnswer].
  Future<RootEnded> run(
    List<String> program, {
    required int most,
    String? password,
    void Function(String line)? onSaid,
    Future<void>? cancelled,
    Duration? limit,
    StartEntry? start,
  }) async {
    Future<RootEnded> go(String folder) async {
      final Process process;
      try {
        process = await (start ?? _startHere)(_line(program, withPassword: password != null, folder: folder));
      } on ProcessException catch (failed) {
        return (code: null, printed: const <int>[], said: failed.message);
      }
      final printed = <int>[];
      final said = <String>[];
      final reading = Future.wait([
        process.stdout.forEach((chunk) => printed.addAll(chunk.take(most + 1 - printed.length))),
        process.stderr.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).forEach((
          line,
        ) {
          final plain = line.replaceAll(RegExp(r'[\x00-\x08\x0b-\x1f\x7f-\x9f]'), '');
          // The last lines say how it ended; a machine that never stops talking fills no memory here.
          if (said.length == 400) said.removeAt(0);
          said.add(plain);
          onSaid?.call(plain);
        }),
      ])..ignore();
      final stopped = Completer<int>();
      Future<void> stop() async {
        await stopOwnedProcess(process).catchError((Object _) {});
        if (!stopped.isCompleted) stopped.complete(noAnswer);
      }

      var late = false;
      final clock = limit == null
          ? null
          : Timer(machineWait(limit), () {
              late = true;
              unawaited(stop());
            });
      unawaited(cancelled?.then((_) => stop()));
      if (password != null) process.stdin.write('$password\n');
      // An ssh that ended early closes the pipe: its exit and its words say why.
      unawaited(process.stdin.close().then<void>((_) {}, onError: (Object _) {}));
      final ended = await Future.any([process.exitCode, stopped.future]);
      clock?.cancel();
      final code = late ? noAnswer : ended;
      await reading.timeout(const Duration(seconds: 5), onTimeout: () => const []);
      return (code: code, printed: printed, said: said.join('\n').trim());
    }

    try {
      final files = _files;
      if (files == null) return await go('');
      return await withEmptySshConfig(prefix: 'porelo-root-', (config) async {
        for (final MapEntry(key: name, value: text) in files.entries) {
          await File('${config.parent.path}${Platform.pathSeparator}$name').writeAsString(text);
        }
        return go(config.parent.path);
      });
    } on FormatException catch (refused) {
      return (code: null, printed: const <int>[], said: refused.message);
    } on StateError catch (refused) {
      return (code: null, printed: const <int>[], said: refused.message);
    } on FileSystemException catch (refused) {
      return (code: null, printed: const <int>[], said: refused.message);
    }
  }
}
