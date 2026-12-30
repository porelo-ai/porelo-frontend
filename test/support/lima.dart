import 'dart:async';
import 'dart:convert';

import 'package:porelo_frontend/src/app/lima.dart';
import 'package:porelo_frontend/src/app/run_here.dart';

/// What a program answered.
Ran ranWith(int code, String out, String err) => (code: code, out: out, err: err);

/// The `ssh.config` Lima 2.2.1 writes for a VM called `work`: three options switch the check of the host key off.
const lima221 = '''
# This SSH config file can be passed to 'ssh -F'.
Host lima-work
  IdentityFile "/Users/alice/.lima/_config/user"
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
  NoHostAuthenticationForLocalhost yes
  PreferredAuthentications publickey
  Compression no
  BatchMode yes
  IdentitiesOnly yes
  GSSAPIAuthentication no
  Ciphers "^aes128-gcm@openssh.com,aes256-gcm@openssh.com"
  User alice
  ControlMaster auto
  ControlPath "/Users/alice/.lima/work/ssh.sock"
  ControlPersist yes
  Hostname 127.0.0.1
  Port 52700
''';

/// The same of Lima 2.3.1, which pins the key in a file of its own.
const lima231 = '''
# This SSH config file can be passed to 'ssh -F'.
Host lima-work
  IdentityFile "~/.lima/_config/user"
  PreferredAuthentications publickey
  Compression no
  BatchMode yes
  IdentitiesOnly yes
  GSSAPIAuthentication no
  Ciphers "^aes128-gcm@openssh.com,aes256-gcm@openssh.com"
  StrictHostKeyChecking yes
  UserKnownHostsFile "~/.lima/work/ssh.known_hosts"
  HostKeyAlias lima-work
  User alice
  ControlMaster auto
  ControlPath "~/.lima/work/ssh.sock"
  ControlPersist yes
  Hostname 127.0.0.1
  Port 52700
''';

/// A `limactl` with VMs of a test's choosing, answering as the real one does and starting nothing.
class FakeLima {
  /// The host key a VM answers with, and another one.
  static const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

  /// Another key than [key].
  static const otherKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEB';

  /// Every VM with its state.
  Map<String, String> vms = {};

  /// The VMs with a Porelo.
  Set<String> withPorelo = {};

  /// Of [withPorelo], the VMs where Porelo is installed and was never set up.
  Set<String> neverSetUp = {};

  /// The accounts `getent passwd` lists in every VM beside Lima's `alice`, whole lines.
  List<String> accounts = ['journey:x:1000:1000::/home/journey:/bin/bash'];

  /// The VMs that do not answer a question.
  Set<String> silent = {};

  /// What `limactl list` answers instead of [vms].
  Ran? listAnswer;

  /// The host key every VM answers with.
  String answersWith = key;

  /// Where the VMs lie: `<folder>/<name>`.
  String folder = '/Users/alice/.lima';

  /// The `ssh.config` of every VM.
  String config = lima231;

  /// What `lsof` names of this account's on the ssh port at each look; the last one stays.
  List<String> listeners = [ownListener];

  /// This account's process 41 at the address [lima221] names.
  static const ownListener = 'p41\nf9\nn127.0.0.1:52700\n';

  /// Every account's listeners, as `netstat` names them.
  String allListeners = listening(['127.0.0.1.52700', '*.22']);

  /// What `netstat` says where [addresses] are listened on.
  static String listening(List<String> addresses) => [
    'Active Internet connections (including servers)',
    'Proto Recv-Q Send-Q  Local Address          Foreign Address        (state)',
    'tcp4       0      0  192.0.2.7.61234        192.0.2.9.52700        ESTABLISHED',
    for (final each in addresses) 'tcp4       0      0  $each        *.*                    LISTEN',
    '',
  ].join('\n');

  /// Every command run, its program first.
  final asked = <List<String>>[];

  /// What was run inside [vm].
  List<List<String>> insideOf(String vm) => [
    for (final each in asked)
      if (each.length > 4 && each[1] == 'shell' && each[4] == vm) each.sublist(5),
  ];

  /// The Lima over this `limactl`.
  late final Lima lima = Lima(
    run: _run,
    isThere: (path) => path == '/opt/homebrew/bin/limactl',
    read: (path) => path.endsWith('.pub') ? '$key lima\n' : config,
  );

  Future<Ran> _run(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const {},
    String? input,
  }) async {
    asked.add([program, ...arguments]);
    if (program.endsWith('netstat')) return ranWith(0, allListeners, '');
    if (program.endsWith('lsof')) {
      final now = listeners.length > 1 ? listeners.removeAt(0) : listeners.single;
      return ranWith(now.isEmpty ? 1 : 0, now, '');
    }
    switch (arguments) {
      case ['--version']:
        return ranWith(0, 'limactl version 2.2.1\n', '');
      case ['list', '--json']:
        return listAnswer ??
            ranWith(
              0,
              [
                for (final MapEntry(:key, :value) in vms.entries)
                  '${jsonEncode({'name': key, 'status': value, 'dir': '$folder/$key', 'config': <String, Object?>{}})}\n',
              ].join(),
              '',
            );
      case ['shell', '--workdir', '/', final vm, ...final command]:
        if (silent.contains(vm) || vms[vm] != 'Running') return ranWith(255, '', 'no answer');
        final line = command.join(' ');
        final has = withPorelo.contains(vm);
        if (line.contains('ssh_host_ed25519_key.pub')) return ranWith(0, '$answersWith root@$vm\n', '');
        if (line.contains('os-release')) {
          return ranWith(0, 'ID=ubuntu\nVERSION_ID="26.04"\nPRETTY_NAME="Ubuntu 26.04 LTS"\n', '');
        }
        if (line.contains('porelo --version')) return has ? ranWith(0, 'porelo 0.5.2\n', '') : ranWith(44, '', '');
        if (line == 'id -un') return ranWith(0, 'alice\n', '');
        if (line.contains('getent passwd')) {
          return ranWith(
            0,
            [
              '502',
              'root:x:0:0:root:/root:/bin/bash',
              'daemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin',
              'alice:x:502:1000::/home/alice.guest:/bin/bash',
              'nobody:x:65534:65534:nobody:/nonexistent:/usr/sbin/nologin',
              ...accounts,
              '',
            ].join('\n'),
            '',
          );
        }
        if (command.last == Lima.whetherSetUp) {
          return ranWith(
            0,
            !has
                ? 'none\n'
                : neverSetUp.contains(vm)
                ? 'installed\n'
                : 'set up\n',
            '',
          );
        }
    }
    return ranWith(1, '', 'not known to this stand-in');
  }
}
