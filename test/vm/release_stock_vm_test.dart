@Tags(<String>['live'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart' show BlockCertifyOrder, BlockRelease;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/task_certifying.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';

/// Against a real machine named by `PORELO_VM_HOST` (an ssh host): the daemon takes the keys the window signs with a
/// release, starts tasks from them only in the repositories the release names, and reads the window's release in the
/// same form Porelo's own command line writes.
///
/// The machine is added as the window's machine list adds one reached over plain ssh, and its stock is filled through
/// the window's own path: `KeyStock` with the release, [whyNotStock], [certifyStockKey] with [BlockRelease.value], and
/// `CertifyStock`. What the window has no call for (`StockLeft`, a start drawn from a stock, the command line's
/// certify) is asked on the machine over ssh, as Core's acceptance scenarios ask it.
///
/// Everything it makes on the machine lies under `~/porelo-release-vm-test/<id>`, beside a link to it among the
/// account's projects and one among its organization's placed projects; it is named by a random id and never cleared
/// here, so a later run never meets it.
void main() {
  final host = Platform.environment['PORELO_VM_HOST'] ?? '';
  const wait = Duration(seconds: 30);
  const name = 'vm-release';

  void say(String what, Object? value) {
    // ignore: avoid_print
    print('VM: $what = $value');
  }

  /// Polls [ready] until it holds, for at most [limit].
  Future<bool> within(FutureOr<bool> Function() ready, {Duration limit = wait}) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < limit) {
      if (await ready()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return ready();
  }

  /// [text] as one word of a POSIX shell.
  String quoted(String text) => "'${text.replaceAll("'", "'\\''")}'";

  /// The key's type and blob, without its comment, as a project names a certifier.
  String bare(String key) => key.trim().split(' ').take(2).join(' ');

  test(
    'the daemon takes the keys the window signs with a release, and starts tasks from them only where it releases',
    () async {
      // ---------------------------------------------------------------- this computer: a throwaway certifier key
      final scratch = await Directory.systemTemp.createTemp('porelo-release-vm-');
      addTearDown(() => scratch.delete(recursive: true));
      final keyPath = '${scratch.path}/certifier';
      final made = await Process.run('ssh-keygen', ['-q', '-t', 'ed25519', '-N', '', '-C', 'certifier', '-f', keyPath]);
      expect(made.exitCode, 0, reason: 'ssh-keygen made no key here: ${made.stderr}');
      final certifier = bare(await File('$keyPath.pub').readAsString());
      final agentSocket = '${scratch.path}/agent.sock';
      final agentProcess = await Process.start('ssh-agent', ['-D', '-a', agentSocket]);
      addTearDown(agentProcess.kill);
      expect(await within(() => File(agentSocket).existsSync()), isTrue, reason: 'no ssh-agent answered here');
      final agent = <String, String>{'SSH_AUTH_SOCK': agentSocket};
      final added = await Process.run('ssh-add', [keyPath], environment: agent);
      expect(added.exitCode, 0, reason: 'ssh-add did not take the key: ${added.stderr}');
      say('certifier', certifier);

      /// Runs [script] in bash on the machine; no agent of this computer goes along.
      Future<({int code, String out, String err})> onMachine(
        String script, {
        Duration limit = const Duration(minutes: 2),
      }) async {
        final process = await Process.start('ssh', [
          '-o',
          'BatchMode=yes',
          '-o',
          'ForwardAgent=no',
          host,
          'bash',
          '-s',
        ]);
        final out = process.stdout.transform(utf8.decoder).join();
        final err = process.stderr.transform(utf8.decoder).join();
        process.stdin.write('set -eu\nPATH="\$HOME/.local/bin:\$PATH"\n$script');
        await process.stdin.close();
        final code = await process.exitCode.timeout(
          limit,
          onTimeout: () {
            process.kill();
            return -1;
          },
        );
        return (code: code, out: await out, err: await err);
      }

      final random = Random.secure();
      final id = List<String>.generate(8, (_) => random.nextInt(16).toRadixString(16)).join();
      final project = 'release-$id';
      final purpose = 'planner/test-$id';
      final cliPurpose = 'planner/test-$id-cli';
      const repositories = <String>['alpha', 'beta'];
      final base = '\$HOME/porelo-release-vm-test/$id';
      final names = 'ID=${quoted(id)}\nPROJECT=${quoted(project)}\nbase="$base"\n';
      say('project', project);

      /// The machine's `StockLeft` for [of], read over `porelo daemon connect` there: each certified key left, with
      /// its end and the release read from its certificate.
      Future<List<Map<String, dynamic>>> stockLeft(String of) async {
        final call = jsonEncode({
          'method': 'org.fuin.porelo.Tasks1.StockLeft',
          'parameters': {'project': project, 'purpose': of},
        });
        final read = await onMachine(
          'printf \'%s\\0\' ${quoted(call)} | timeout 60 porelo daemon connect 2>/dev/null | tr \'\\0\' \'\\n\' '
          '| head -n 1\n',
        );
        final line = read.out.trim();
        expect(line, isNotEmpty, reason: 'StockLeft gave no answer on $host (exit ${read.code}): ${read.err}');
        final reply = jsonDecode(line) as Map<String, dynamic>;
        expect(reply['error'], isNull, reason: 'StockLeft for "$of" was refused: $line');
        return ((reply['parameters'] as Map<String, dynamic>)['left'] as List<dynamic>).cast<Map<String, dynamic>>();
      }

      // ---------------------------------------------------------------- 1. a throwaway project on the machine
      // Three repositories of its own, each a bare repository on the machine with one commit; the release names two.
      // A project's certifiers are only ever its organization's members, as a start places them; with no forge here,
      // the placement is written as Core's acceptance scenario `task-certified-by-the-person` writes it, naming this
      // test's key and a second one made on the machine for the command line, whose private half never leaves it.
      final setUpProject = await onMachine(
        '$names'
        'CERTIFIER=${quoted(certifier)}\n'
        r'''
mkdir -p "$base"
for repo in alpha beta gamma; do
  git init -q --bare -b main "$base/$repo.git"
  git init -q -b main "$base/seed-$repo"
  git -C "$base/seed-$repo" -c user.name=T -c user.email=t@example.com commit -q --allow-empty -m first
  git -C "$base/seed-$repo" push -q "$base/$repo.git" HEAD:main
done
checkout="$base/$PROJECT"
git init -q -b main "$checkout"
{
  printf '%s\n' 'project:' "  name: \"$PROJECT\"" '  security_class: "guarded"'
  printf '%s\n' 'image:' '  from: "ubuntu:24.04"' 'egress:' '  sets: []' 'repositories:'
  for repo in alpha beta gamma; do
    printf '%s\n' "  $repo:" "    upstream: \"file://$base/$repo.git\"" '    agent: "stub"'
  done
} > "$checkout/project.yml"
git -C "$checkout" add project.yml
git -C "$checkout" -c user.name=T -c user.email=t@example.com commit -q -m project
projects="${XDG_CONFIG_HOME:-$HOME/.config}/porelo/projects"
mkdir -p "$projects"
ln -sT "$checkout" "$projects/$PROJECT"
places="${XDG_STATE_HOME:-$HOME/.local/state}/porelo/organization-projects"
mkdir -p "$places"
ln -sT "$checkout" "$places/$PROJECT.git"
revision=$(git -C "$checkout" rev-parse HEAD)
ssh-keygen -q -t ed25519 -N '' -C vm-certifier -f "$base/vm-certifier"
VM_CERTIFIER=$(cut -d' ' -f1-2 "$base/vm-certifier.pub")
format='{"project":"%s","revision":"%s","address":"file://%s","fetch_from":null,'
format="$format"'"signing_keys":[{"login":"vm-test","role":"member","key":"%s",'
format="$format"'"valid_from":"2000-01-01","valid_until":"2999-01-01","revoked_since":null},'
format="$format"'{"login":"vm-test-here","role":"member","key":"%s",'
format="$format"'"valid_from":"2000-01-01","valid_until":"2999-01-01","revoked_since":null}]}\n'
printf "$format" "$PROJECT" "$revision" "$checkout" "$CERTIFIER" "$VM_CERTIFIER" > "$places/$PROJECT.json"
porelo project list </dev/null
''',
      );
      say('project set up (exit)', setUpProject.code);
      say('project list', setUpProject.out.trim());
      expect(setUpProject.code, 0, reason: 'the project was not made on $host: ${setUpProject.err}');

      // ---------------------------------------------------------------- the machine, as the window reaches it
      final store = MemorySettingsStore();
      final settings = Settings(store);
      await settings.load();
      addTearDown(settings.dispose);
      final machines = Machines(settings);
      addTearDown(() async {
        await machines.letGoOfTheTunnels();
        machines.dispose();
      });
      final remote = await machines.socketAt(host).timeout(wait);
      say('remote socket', remote ?? 'none: ${machines.tunnels.lastLoginRefusal}');
      expect(remote, isNotNull, reason: 'ssh $host did not say where Porelo is for its account');
      final machine = Machine(name: name, socketPath: Machine.endpointFor(name), host: host, remoteSocket: remote!);
      await machines.add(machine).timeout(wait);
      final connected = await within(() => machines.watching(machine)?.reachability == Reachability.connected);
      say('daemon reachability', machines.watching(machine)?.reachability);
      expect(connected, isTrue, reason: 'the daemon on $host was not reached the way the window reaches it');
      final backend = machines.watching(machine)!.backend;
      expect(backend, isA<CertifiesStock>(), reason: 'the window offers no stock on $host');
      final stock = backend as CertifiesStock;

      // This computer's own account settings, which bound a certificate here, are the machine account's: the test has
      // no daemon of its own.
      final account = await backend.accountSettings().timeout(wait);
      say('certificate days', account.certificateDays);
      final here = Machine.local(environment: const {}).name;
      final localBefore = machineLimits.local;
      machineLimits.local = here;
      machineSettings.keep(here, account);
      addTearDown(() {
        machineSettings.forget(here);
        machineLimits.local = localBefore;
      });

      // ---------------------------------------------------------------- 2. the window fills the stock of a release
      final now = DateTime.now().toUtc();
      final until = DateTime.fromMillisecondsSinceEpoch(
        (now.add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000) * 1000,
        isUtc: true,
      );
      final release = BlockRelease(
        work: 'plan “Round 13”',
        purpose: purpose,
        repositories: repositories,
        wholeProject: false,
        tasks: 3,
        until: until,
      );
      expect(BlockCertifyOrder.check(purpose, 3, until, release), isNull);
      say('release value', release.value);

      final answer = await stock
          .keyStock(
            project,
            purpose,
            3,
            until,
            release: StockRelease(work: release.work, repositories: release.repositories, wholeProject: false),
          )
          .timeout(wait);
      say('KeyStock wanted', answer.wanted.map((each) => '${each.name} ${each.principal} ${each.keyId}').toList());
      say('KeyStock left', answer.left);
      say('KeyStock certifiers', answer.certifiers);
      expect(answer.wanted, hasLength(3));
      expect(answer.certifiers.map(bare), contains(certifier));
      final why = whyNotStock(answer, project: project, count: 3);
      say('whyNotStock', why);
      expect(why, isNull);

      // ssh-keygen runs as the window runs it; what it is handed beside `-O` is kept, to show what was signed in.
      final signedIn = <String>[];
      Future<Ran> recording(
        String program,
        List<String> arguments, {
        String? inDirectory,
        Map<String, String> environment = const <String, String>{},
        String? input,
      }) {
        final option = arguments.indexOf('-O');
        if (option >= 0 && option + 1 < arguments.length) signedIn.add(arguments[option + 1]);
        return runHere(program, arguments, inDirectory: inDirectory, environment: environment, input: input);
      }

      final certificates = <String>[
        for (final key in answer.wanted)
          await certifyStockKey(
            key,
            project: project,
            certifiers: answer.certifiers,
            until: until,
            release: release.value,
            run: recording,
            environment: agent,
          ),
      ];
      say('signed in by the window', signedIn);
      expect(signedIn, List<String>.filled(3, 'extension:release@porelo=${release.value}'));
      final taken = await stock.certifyStock(project, purpose, certificates).timeout(wait);
      say('CertifyStock left', taken);
      expect(taken, 3);

      void expectReleased(List<Map<String, dynamic>> left, {required String work}) {
        for (final each in left) {
          final read = each['release'] as Map<String, dynamic>?;
          expect(read, isNotNull, reason: '${each['name']} carries no release');
          expect(read!['work'], work);
          expect(read['repositories'], repositories);
          expect(read['wholeProject'], isFalse);
          expect(DateTime.parse(each['until'] as String).isAtSameMomentAs(until), isTrue, reason: '${each['until']}');
        }
      }

      final filled = await stockLeft(purpose);
      say('StockLeft "$purpose"', filled);
      expect(filled, hasLength(3));
      expect(filled.map((each) => each['name']).toSet(), answer.wanted.map((each) => each.name).toSet());
      expectReleased(filled, work: release.work);

      /// Starts a task of the project on [repository] with the agent stub, drawing its key from [from]; answers the
      /// command's exit code and what it said.
      Future<({int code, String out, String err})> startFrom(String from, String repository, String callerKey) =>
          onMachine(
            '$names'
            'set +e\n'
            'porelo task start --project "\$PROJECT" --repository ${quoted(repository)} '
            '--certified-ahead ${quoted(from)} --caller-key ${quoted(callerKey)} '
            '--agent stub --detach --clearance deny --no-input </dev/null\n'
            'echo "exit \$?"\n',
            limit: const Duration(minutes: 20),
          );

      /// The exit code the command reported, or -1 where the script ended before it said one.
      int exitOf(({int code, String out, String err}) ran) =>
          switch (RegExp(r'^exit (\d+)$', multiLine: true).allMatches(ran.out).lastOrNull) {
            final said? => int.parse(said.group(1)!),
            null => -1,
          };

      Future<Task?> taskKeyed(String callerKey) async =>
          (await backend.tasks().timeout(wait)).where((each) => each.callerKey == callerKey).firstOrNull;

      // One task per story of the release, each in a repository it names: each draws one key.
      var expectedLeft = 3;
      for (final repository in repositories) {
        final callerKey = 'vm-$id-$repository';
        final started = await startFrom(purpose, repository, callerKey);
        say('start on $repository (said)', '${started.out.trim()} ${started.err.trim()}');
        expect(exitOf(started), 0, reason: 'the start on $repository was refused: ${started.err}');
        Task? task;
        await within(() async => (task = await taskKeyed(callerKey)) != null);
        say(
          'task on $repository',
          task == null
              ? 'none listed'
              : '${task!.name} project ${task!.project} repository ${task!.repository} certified ${task!.certified} '
                    'running ${task!.running} (${task!.state})',
        );
        expect(task, isNotNull, reason: 'no task with the caller key $callerKey is listed');
        // The task this test started is stopped and removed by its own name when the test ends, and nothing else.
        final startedName = task!.name;
        addTearDown(
          () => onMachine(
            'porelo task stop ${quoted(startedName)} </dev/null || true\n'
            'porelo task remove ${quoted(startedName)} </dev/null\n',
          ),
        );
        expect(task!.project, project);
        expect(task!.repository, repository);
        expect(task!.certified, isTrue);
        expect(filled.map((each) => each['name']), contains(task!.task), reason: 'its name is a key of the stock');
        expectedLeft--;
        final left = await stockLeft(purpose);
        say('StockLeft "$purpose" after the start on $repository', left.map((each) => each['name']).toList());
        expect(left, hasLength(expectedLeft));
        expect(left.map((each) => each['name']), isNot(contains(task!.task)));
      }

      // ---------------------------------------------------------------- 3. the same release by Porelo's command line
      // The command line signs no words for the work, so its release is this one with none; ssh-keygen is looked at
      // through a wrapper that writes down its arguments and then runs it. It signs with the machine's own second
      // certifier, in an agent that lives on the machine for this step only, since an ssh server may refuse to
      // forward an agent; the key's private half is removed with the agent.
      final byCommandLine = BlockRelease(
        work: '',
        purpose: cliPurpose,
        repositories: repositories,
        wholeProject: false,
        tasks: 3,
        until: until,
      );
      final untilText = '${until.toIso8601String().split('.').first}Z';
      final certified = await onMachine(
        '$names'
        'PURPOSE=${quoted(cliPurpose)}\nUNTIL=${quoted(untilText)}\n'
        r'''
real=$(command -v ssh-keygen)
mkdir -p "$base/bin"
cat > "$base/bin/ssh-keygen" <<WRAPPER
#!/bin/sh
printf '%s\n' "\$@" >> "$base/keygen-arguments"
exec "$real" "\$@"
WRAPPER
chmod 0755 "$base/bin/ssh-keygen"
eval "$(ssh-agent -a "$base/agent.sock" -s)" >/dev/null
trap 'kill "$SSH_AGENT_PID"; rm -f "$base/vm-certifier"' EXIT
ssh-add -q "$base/vm-certifier"
echo "agent here: $(ssh-add -L 2>&1 | cut -d' ' -f1-2)"
echo "certifier here: $(cut -d' ' -f1-2 "$base/vm-certifier.pub")"
set +e
PATH="$base/bin:$PATH" porelo task certify --stock "$PROJECT" --for "$PURPOSE" --count 3 --until "$UNTIL" \
  --repository alpha --repository beta </dev/null
echo "exit $?"
echo '--- arguments'
cat "$base/keygen-arguments"
''',
      );
      say('command line certify (said)', certified.out.trim());
      say('command line certify (errors)', certified.err.trim());
      final madeThere = RegExp(r'certifier here: (\S+ \S+)').firstMatch(certified.out)?.group(1);
      expect(madeThere, isNotNull, reason: 'no certifier was made on $host');
      expect(certified.out, contains('agent here: $madeThere'), reason: 'the agent on $host holds no certifier');
      expect(exitOf(certified), 0, reason: 'porelo task certify --stock was refused: ${certified.err}');
      final arguments = certified.out.split('--- arguments\n').last.split('\n');
      final signedByPorelo = <String>[
        for (var i = 0; i + 1 < arguments.length; i++)
          if (arguments[i] == '-O') arguments[i + 1],
      ];
      say('signed in by Porelo', signedByPorelo);
      say('the window\'s value for the same release', byCommandLine.value);
      expect(signedByPorelo, List<String>.filled(3, 'extension:release@porelo=${byCommandLine.value}'));
      final byPorelo = await stockLeft(cliPurpose);
      say('StockLeft "$cliPurpose"', byPorelo);
      expect(byPorelo, hasLength(3));
      expectReleased(byPorelo, work: '');

      // ---------------------------------------------------------------- 4. a start where the release does not reach
      final refusedKey = 'vm-$id-gamma';
      final refused = await startFrom(purpose, 'gamma', refusedKey);
      say('start on gamma (said)', '${refused.out.trim()} ${refused.err.trim()}');
      expect(exitOf(refused), 69);
      expect('${refused.out}${refused.err}', contains('gamma is not released for "$purpose"'));
      final afterRefusal = await stockLeft(purpose);
      say('StockLeft "$purpose" after the refused start', afterRefusal.map((each) => each['name']).toList());
      expect(afterRefusal, hasLength(expectedLeft));
      final none = await taskKeyed(refusedKey);
      say('task with the refused caller key', none?.name ?? 'none');
      expect(none, isNull);
    },
    timeout: const Timeout(Duration(minutes: 60)),
    skip: host.isEmpty ? 'PORELO_VM_HOST names no machine to check against' : false,
  );
}
