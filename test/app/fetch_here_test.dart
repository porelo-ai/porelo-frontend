import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fetch_here.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// What git would override `-C` and `core.sshCommand` with, or add config from, were it left in the environment.
const _overriding = <String>[
  'GIT_SSH_COMMAND',
  'GIT_SSH',
  'GIT_SSH_VARIANT',
  'GIT_DIR',
  'GIT_WORK_TREE',
  'GIT_CONFIG_PARAMETERS',
  'GIT_CONFIG_COUNT',
];

/// [command]'s git arguments, once its `/usr/bin/env` prefix is seen to clear every one of [_overriding].
List<String> _git(String program, List<String> command) {
  expect(program, '/usr/bin/env');
  final cleared = <String>[];
  var at = 0;
  while (command[at] == '-u') {
    cleared.add(command[at + 1]);
    at += 2;
  }
  expect(cleared, containsAll(_overriding));
  expect(command[at], 'git');
  return command.sublist(at + 1);
}

/// A machine reached through its card, whose config lies at [config].
Machine _card(String config) => Machine.fromHostCard(
  HostCardSsh(name: 'build', address: '203.0.113.7', sshPort: 22, hostKey: _key, login: 'mia', publicKey: _key),
  socketPath: '/run/person/daemon.sock',
  sshConfig: config,
);

/// A waiting push's fetch run on this computer: only the one shape, its two arguments never read as options or a
/// second command, and a folder that is no clone of the push's repository refused.
void main() {
  const url = 'ssh://porelo@build-01/srv/checkout/.porelo/mirror';
  const refspec = 'refs/porelo/incoming/migrate:refs/remotes/porelo/migrate';
  const forced = '+$refspec';

  test('the line is taken apart into its address and refspec', () {
    final fetch = PushFetch.parse('git fetch $url $refspec');
    expect(fetch.url, url);
    // Forced, as a push sent again under its name is no fast-forward of the one fetched before; built here, never read.
    expect(fetch.refspec, forced);
    expect(fetch.lands, 'refs/remotes/porelo/migrate');
  });

  // Harm: approving, trying a key for or taking a rescue names a ref where its work does not wait.
  test("a waiting push's ref: a rescue's own, every other under incoming", () {
    expect(waitingRef('migrate'), 'refs/porelo/incoming/migrate');
    expect(waitingRef('migrate-rescued'), 'refs/porelo/rescued/migrate');
    expect(waitingRef('team/migrate-rescued'), 'refs/porelo/rescued/team/migrate');
    expect(waitingRef('rescued'), 'refs/porelo/incoming/rescued');
  });

  // Harm: a rescue's fetch line is refused, or fetched from a ref where its work never waits.
  test("a rescue's line fetches its own ref under the rescue's name", () {
    final fetch = PushFetch.parse('git fetch $url refs/porelo/rescued/migrate:refs/remotes/porelo/migrate-rescued');
    expect(fetch.name, 'migrate-rescued');
    expect(fetch.refspec, '+refs/porelo/rescued/migrate:refs/remotes/porelo/migrate-rescued');
    expect(fetch.lands, 'refs/remotes/porelo/migrate-rescued');
  });

  // The harm: a line from the machine runs as something other than one fetch on this computer, with the person's rights.
  test('a line of another shape is refused', () {
    for (final line in <String>[
      'git fetch $url',
      'git fetch $url $refspec extra',
      'git  fetch $url $refspec',
      'git -c core.sshCommand=sh fetch $url $refspec',
      'git fetch --upload-pack=touch $url $refspec',
      'git pull $url $refspec',
      "GIT_SSH_COMMAND='ssh -F x' git fetch $url $refspec",
      'sh -c fetch $url $refspec',
    ]) {
      expect(() => PushFetch.parse(line), throwsA(isA<FetchRefused>()), reason: line);
    }
  });

  test('an address with a leading dash, a metacharacter or another protocol is refused', () {
    for (final address in <String>[
      '-oProxyCommand=touch',
      '--upload-pack=touch',
      'ssh://-oProxyCommand=touch/x',
      'ssh://porelo@-oProxyCommand/x',
      'ssh://-x@build-01/x',
      'ssh://porelo@build-01/srv/\$(touch)',
      'ssh://porelo@build-01/srv/a;touch',
      'ssh://porelo@build-01/srv/a|touch',
      'ssh://porelo@build-01/srv/`touch`',
      'ext::sh -c touch',
      'ext::sh',
      'file:///srv/checkout/.porelo/mirror',
      'https://example.com/x',
      '/srv/checkout/.porelo/mirror',
    ]) {
      expect(() => PushFetch.parse('git fetch $address $refspec'), throwsA(isA<FetchRefused>()), reason: address);
    }
  });

  test('a refspec with a leading dash, a metacharacter or another target is refused', () {
    for (final spec in <String>[
      '-c',
      '--upload-pack=touch',
      '+refs/porelo/incoming/migrate:refs/remotes/porelo/migrate',
      'refs/porelo/incoming/migrate:refs/heads/main',
      'refs/porelo/incoming/main:refs/remotes/origin/main',
      'refs/porelo/incoming/migrate:refs/remotes/porelo/other',
      'refs/porelo/incoming/migrate/:refs/remotes/porelo/migrate/',
      'refs/heads/main:refs/remotes/porelo/main',
      'refs/porelo/incoming/m;touch:refs/remotes/porelo/m',
      r'refs/porelo/incoming/$(touch):refs/remotes/porelo/m',
      'refs/porelo/incoming/../x:refs/remotes/porelo/x',
      'refs/porelo/incoming/migrate',
      'refs/porelo/incoming/migrate-rescued:refs/remotes/porelo/migrate-rescued',
      'refs/porelo/rescued/migrate:refs/remotes/porelo/migrate',
      'refs/porelo/rescued/../x:refs/remotes/porelo/../x-rescued',
      'refs/porelo/rescued/a/:refs/remotes/porelo/a/-rescued',
      'refs/porelo/rescued/a.lock:refs/remotes/porelo/a.lock-rescued',
    ]) {
      expect(() => PushFetch.parse('git fetch $url $spec'), throwsA(isA<FetchRefused>()), reason: spec);
    }
  });

  // The harm: objects land in a clone of another repository, or a folder that is no clone at all.
  test('a folder that is no clone of the push repository is refused, naming the one expected', () async {
    final asked = <String>[];
    final fetching = FetchHere(
      run: (program, arguments, {inDirectory, environment = const <String, String>{}, input}) async {
        arguments = _git(program, arguments);
        asked.add('${arguments.join(' ')} in $inDirectory');
        return arguments.first == 'rev-parse'
            ? (code: 0, out: 'true\n', err: '')
            : (code: 0, out: 'origin\tgit@github.com:acme/other.git (fetch)\n', err: '');
      },
    );
    final why = await fetching.whyNot('/home/me/other', <String>['git@github.com:acme/checkout.git', url]);
    expect(why, contains('git@github.com:acme/checkout.git'));
    expect(asked, <String>['rev-parse --is-inside-work-tree in /home/me/other', 'remote -v in /home/me/other']);
  });

  test('a folder that is no git work tree is refused', () async {
    final fetching = FetchHere(
      run: (program, arguments, {inDirectory, environment = const <String, String>{}, input}) async =>
          (code: 128, out: '', err: 'fatal: not a git repository'),
    );
    expect(await fetching.whyNot('/home/me', <String>[url]), contains('not a git clone'));
  });

  // The harm: the environment points git at another repository, another ssh, or config of its own.
  test('the command carries the two arguments whole, with what would override them cleared', () {
    final fetch = PushFetch.parse('git fetch $url $refspec');
    final command = FetchHere(windows: false).command('/home/me/a b', fetch);
    expect(_git(command.first, command.sublist(1)), <String>['-C', '/home/me/a b', 'fetch', url, forced]);
  });

  test('on Windows, which has no env, a fetch is refused while one of them is set', () {
    final fetch = PushFetch.parse('git fetch $url $refspec');
    expect(FetchHere(windows: true, environment: const <String, String>{}).command(r'C:\c', fetch), <String>[
      'git',
      '-C',
      r'C:\c',
      'fetch',
      url,
      forced,
    ]);
    expect(
      () => FetchHere(windows: true, environment: const <String, String>{'GIT_DIR': 'x'}).command(r'C:\c', fetch),
      throwsA(isA<FetchRefused>()),
    );
  });

  // The harm: a card's alias resolved by the person's own ssh config or DNS, their keys offered to another host.
  test('a card machine is fetched from through its own ssh options, the config path whole', () {
    final machine = _card('/home/me/my configs/build.config');
    final ssh = FetchHere.sshOptionsFor(machine, windows: false, environment: const <String, String>{});
    expect(ssh, <String>[
      '-F',
      '/home/me/my configs/build.config',
      '-o',
      'ControlMaster=no',
      '-o',
      'ProxyCommand=false',
    ]);
    final command = FetchHere(windows: false).command('/c', PushFetch.parse('git fetch $url $refspec'), ssh: ssh);
    expect(_git(command.first, command.sublist(1)), <String>[
      '-C',
      '/c',
      '-c',
      "core.sshCommand=ssh -F '/home/me/my configs/build.config' -o ControlMaster=no -o ProxyCommand=false",
      'fetch',
      url,
      forced,
    ]);
  });

  test('a machine behind ssh with no card config of its own is refused, one reached here is fetched as named', () {
    final legacy = Machine(name: 'old', kind: 'host', host: 'old', socketPath: '/s', remoteSocket: '/r');
    expect(
      () => FetchHere.sshOptionsFor(legacy, windows: false, environment: const <String, String>{}),
      throwsA(isA<FetchRefused>()),
    );
    final emptyCard = _card('');
    expect(
      () => FetchHere.sshOptionsFor(emptyCard, windows: false, environment: const <String, String>{}),
      throwsA(isA<FetchRefused>()),
    );
    // Reached by the window itself through the person's own ssh, with no options of its own: the fetch goes the same way.
    final plain = Machine(name: 'ssh', host: 'me@192.0.2.1', socketPath: '/s', remoteSocket: '/r');
    expect(FetchHere.sshOptionsFor(plain, windows: false, environment: const <String, String>{}), isEmpty);
    final here = Machine(name: 'here', socketPath: '/s');
    expect(FetchHere.sshOptionsFor(here, windows: false, environment: const <String, String>{}), isEmpty);
  });

  test('a fetch is said done only where the clone holds the commit waiting', () async {
    Ran answer = (code: 0, out: 'abc\n', err: '');
    final fetching = FetchHere(
      run: (program, arguments, {inDirectory, environment = const <String, String>{}, input}) async {
        _git(program, arguments);
        return answer;
      },
    );
    final fetch = PushFetch.parse('git fetch $url $refspec');
    Future<String> after(int? code, {String commit = 'abc'}) =>
        fetching.after('/c', fetch, repository: 'checkout', commit: commit, code: code, lastLine: 'fatal: no');
    expect(await after(0), contains('now holds the push'));
    expect(fetching.folderOf('checkout'), '/c');
    expect(await after(0, commit: 'def'), contains('not the commit waiting'));
    expect(await after(128), contains('fatal: no'));
    expect(await after(null), contains('ended before'));
    answer = (code: 1, out: '', err: '');
    expect(await after(0), contains('holds nothing'));
  });

  test('a source level or risk class not named is unknown and warns', () {
    PendingPush push({String? source, String? risk}) =>
        PendingPush(name: 'x', commit: '', subject: '', waiting: '', at: '', sourceLevel: source, riskClass: risk);
    expect(pushTrust(push()), (source: 'unknown', risk: 'unknown', warn: true));
    expect(pushTrust(push(source: 'E1', risk: 'C0')), (source: 'E1', risk: 'C0', warn: false));
    expect(pushTrust(push(source: 'E0', risk: 'C0')).warn, isTrue);
    expect(pushTrust(push(source: 'A', risk: 'C2')).warn, isTrue);
    expect(pushTrust(push(source: 'I1', risk: 'C3')).warn, isTrue);
    expect(pushTrust(push(source: 'unknown', risk: 'C1')).warn, isTrue);
    expect(pushTrust(push(source: 'Z9', risk: 'C1')), (source: 'unknown', risk: 'C1', warn: true));
  });
}
