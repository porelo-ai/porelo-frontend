import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;
import 'package:porelo_frontend/src/app/host_pull_requests.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/command_to_copy.dart';

import '../features/support/world.dart';
import '../support/expand_list_rows.dart';
import '../support/said.dart' as answers;

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// The host `elsewhere`, its forge forwarded to this computer at port 3000.
final _host = Machine.fromHostCard(
  HostCardSsh(
    name: 'elsewhere',
    address: 'elsewhere.example.org',
    sshPort: 22,
    hostKey: _key,
    login: 'hana',
    publicKey: _key,
    webPort: 3000,
  ),
  socketPath: '/tmp/elsewhere.sock',
  sshConfig: '/tmp/elsewhere.config',
);

final _foo = Project.from(
  answers.said(contract.Project.fromJson, const <String, dynamic>{
    'name': 'foo',
    'file': '/srv/foo/project.yml',
    'repositories': <Map<String, dynamic>>[
      <String, dynamic>{
        'name': 'foo-1',
        'own': true,
        'upstream': 'http://127.0.0.1:3001/foo/foo-1.git',
        'carriedHere': true,
      },
    ],
  }),
);

const _made = HostPullRequest(
  repository: 'foo-1',
  number: 1,
  title: 'Make the parser strict',
  head: '0123456789abcdef0123456789abcdef01234567',
  author: 'Agent Pi <pi@example.org>',
  committer: 'Hana <hana@example.org>',
  trailers: <String>['Assisted-by: Claude Code, claude-opus-5-5'],
  state: 'open',
);

/// One whose makers the machine does not report.
const _unsaid = HostPullRequest(
  repository: 'foo-1',
  number: 2,
  title: 'Say less',
  head: '89abcdef0123456789abcdef0123456789abcdef',
  state: 'open',
);

Finder _row(int number) => find.byKey(ValueKey<String>('attention-row pull request elsewhere/foo/foo-1#$number'));

Future<FakePullRequestWatch> _watched(WidgetTester tester) async {
  final askAgainAfter = HostPullRequests.askAgainAfter;
  HostPullRequests.askAgainAfter = const Duration(seconds: 1);
  addTearDown(() => HostPullRequests.askAgainAfter = askAgainAfter);
  await World.startBackend(World.work);
  await World.startApp(tester);
  World.elsewhere.theProjectsItHas = <Project>[_foo];
  await World.machines.add(_host);
  await World.settle(tester);
  World.shell.goTo(Section.attention);
  await World.settle(tester);
  return World.elsewhere.pullRequestWatches.single;
}

void main() {
  // Harm: a pull request waiting for the person's merge is not said where they look, opens somewhere other than the
  // pull request on the host's forge, or reads as a task's tile with that task's actions on it.
  testWidgets("an open pull request is one row with its one action, opening it on the host's forge", (tester) async {
    final watch = await _watched(tester);
    watch.answer(<HostPullRequest>[_made]);
    await World.settle(tester);

    expect(_row(1), findsOneWidget);
    expect(
      find.descendant(
        of: _row(1),
        matching: find.textContaining('Pull request 1 of foo-1 waits for your approval and merge'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _row(1),
        matching: find.byWidgetPredicate((widget) => '${widget.key}'.startsWith("[<'tile ")),
      ),
      findsNothing,
    );

    World.opened.clear();
    await tester.tap(find.descendant(of: _row(1), matching: find.text('Open the pull request')));
    await World.settle(tester);
    expect(World.opened, <Uri>[Uri.parse('http://elsewhere.localhost:3000/foo/foo-1/pulls/1')]);
  });

  // Harm: the makers of the commit asked to be merged are not seen, or makers the machine never reported read as
  // none, which the trailer check would then pass or fail.
  testWidgets("its row shows the head commit's makers through the trailer check, and says what is not reported", (
    tester,
  ) async {
    final watch = await _watched(tester);
    watch.answer(<HostPullRequest>[_made, _unsaid]);
    await World.settle(tester);
    await expandListRows(tester, within: _row(1));
    await expandListRows(tester, within: _row(2));
    await World.settle(tester);

    for (final said in <String>['Agent Pi <pi@example.org>', 'Hana <hana@example.org>', _made.trailers!.single]) {
      expect(
        find.descendant(of: _row(1), matching: find.text(said)),
        findsOneWidget,
        reason: said,
      );
    }
    expect(
      find.descendant(of: _row(1), matching: find.byKey(const ValueKey<String>('review-trailer-check unknown'))),
      findsOneWidget,
      reason: 'without the whole message a co-author outside the trailer block cannot be ruled out',
    );
    expect(find.descendant(of: _row(2), matching: find.text('not reported by the machine')), findsNWidgets(3));
  });

  // Harm: a missing token or a refused read is said as the daemon's token, or the store command is run from here;
  // and rows a failed watch said are dropped as if their pull requests had ended.
  testWidgets('a refused read is said in words, the store command to copy, and the rows stay as stale', (tester) async {
    final watch = await _watched(tester);
    watch.answer(<HostPullRequest>[_made]);
    await World.settle(tester);
    watch.fail(
      MissingHostForgeToken(
        const DaemonRefusal('MissingHostForgeToken', <String, dynamic>{
          'credential': 'forge.person',
          'storeCommand': <String>['porelo', 'host', 'forge-token'],
        }),
      ),
    );
    await World.settle(tester);

    expect(_row(1), findsOneWidget, reason: 'an error never closes a row');
    expect(find.descendant(of: _row(1), matching: find.textContaining('out of date')), findsWidgets);
    final refused = find.byKey(const ValueKey<String>('attention-row pull requests refused elsewhere/foo'));
    expect(refused, findsOneWidget);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    expect(find.descendant(of: refused, matching: find.textContaining('no forge token of yours')), findsWidgets);
    expect(
      tester.widget<CommandToCopy>(find.descendant(of: refused, matching: find.byType(CommandToCopy))).command,
      'porelo host forge-token',
    );
    expect(find.textContaining('MissingHostForgeToken'), findsNothing);
    expect(World.terminals, isEmpty, reason: 'no terminal is opened for the store command');

    await tester.pump(const Duration(seconds: 1));
    World.elsewhere.pullRequestWatches.last.fail(
      HostPullRequestsRefused(
        const DaemonRefusal('HostPullRequestsRefused', <String, dynamic>{
          'reason': 'vault-unreadable',
          'message': 'the vault is locked or unreadable; unlock or repair it before reading reviews',
        }),
      ),
    );
    await World.settle(tester);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    expect(find.descendant(of: refused, matching: find.textContaining('locked or cannot be read')), findsWidgets);
    expect(find.textContaining('vault-unreadable'), findsNothing);
    expect(find.descendant(of: refused, matching: find.byType(CommandToCopy)), findsNothing);
  });

  // Harm: one repository the forge refuses hides the others' pull requests or its own as if merged, or is said
  // without which repository, what the forge answered or the path it was asked.
  testWidgets("a refused repository is a row of its own with the forge's status and path, the others still shown", (
    tester,
  ) async {
    const other = HostPullRequest(
      repository: 'foo-2',
      number: 7,
      title: 'Pin the parser',
      head: '89abcdef0123456789abcdef0123456789abcdef',
      state: 'open',
    );
    final watch = await _watched(tester);
    watch.answer(<HostPullRequest>[_made, other]);
    await World.settle(tester);
    watch.answer(
      <HostPullRequest>[_made],
      refused: const <HostPullRequestRefusal>[
        HostPullRequestRefusal(
          repository: 'foo-2',
          reason: 'forge-access',
          status: 403,
          path: '/api/v1/repos/foo/foo-2/pulls',
          message: 'the host forge answers 403 to /api/v1/repos/foo/foo-2/pulls',
        ),
      ],
    );
    await World.settle(tester);

    expect(_row(1), findsOneWidget);
    expect(find.descendant(of: _row(1), matching: find.textContaining('out of date')), findsNothing);
    final kept = find.byKey(const ValueKey<String>('attention-row pull request elsewhere/foo/foo-2#7'));
    expect(kept, findsOneWidget, reason: 'a refused repository is not its pull requests merged');
    expect(find.descendant(of: kept, matching: find.textContaining('out of date')), findsWidgets);
    final refused = find.byKey(const ValueKey<String>('attention-row pull requests refused elsewhere/foo/foo-2'));
    expect(refused, findsOneWidget);
    expect(
      find.descendant(of: refused, matching: find.text('Pull requests of foo-2 in foo cannot be read · elsewhere')),
      findsWidgets,
    );
    expect(find.descendant(of: refused, matching: find.textContaining('administrator of elsewhere')), findsWidgets);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    expect(
      find.descendant(
        of: refused,
        matching: find.textContaining('The forge answered HTTP 403 when asked for /api/v1/repos/foo/foo-2/pulls.'),
      ),
      findsWidgets,
    );
    expect(find.descendant(of: refused, matching: find.textContaining('not made yet')), findsWidgets);
    expect(find.textContaining('forge-access'), findsNothing);
  });

  // Harm: a forge that refuses the person's token reads as an unknown refusal, and nobody renews it.
  testWidgets('a refused person token is labelled so and says to renew it on the host', (tester) async {
    final watch = await _watched(tester);
    watch.fail(
      HostPullRequestsRefused(
        const DaemonRefusal('HostPullRequestsRefused', <String, dynamic>{
          'reason': 'forge-token',
          'message': 'the host forge answers 401 to /api/v1/repos/foo/foo-1/pulls: it refuses the person token',
        }),
      ),
    );
    await World.settle(tester);

    final refused = find.byKey(const ValueKey<String>('attention-row pull requests refused elsewhere/foo'));
    expect(find.descendant(of: refused, matching: find.text('Forge token refused')), findsWidgets);
    expect(find.descendant(of: refused, matching: find.textContaining('porelo host forge-token')), findsWidgets);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    expect(find.descendant(of: refused, matching: find.textContaining('refuses your person token')), findsWidgets);
    expect(find.descendant(of: refused, matching: find.byType(CommandToCopy)), findsNothing);
    expect(World.setup.ranOnTheMachine, isEmpty, reason: 'the machine names no command, so none is run');
  });

  // Harm: a token missing reads as a refusal, or the words send the person to a command that is not shown.
  testWidgets('a missing token with no safe command is labelled as missing, with no command to copy', (tester) async {
    final watch = await _watched(tester);
    watch.fail(
      MissingHostForgeToken(
        const DaemonRefusal('MissingHostForgeToken', <String, dynamic>{
          'credential': 'forge.person',
          'storeCommand': <String>['porelo', 'host', 'forge-token\necho marker'],
        }),
      ),
    );
    await World.settle(tester);

    final refused = find.byKey(const ValueKey<String>('attention-row pull requests refused elsewhere/foo'));
    expect(find.descendant(of: refused, matching: find.text('Forge token missing')), findsWidgets);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    expect(find.descendant(of: refused, matching: find.byType(CommandToCopy)), findsNothing);
    expect(find.descendant(of: refused, matching: find.textContaining('command below')), findsNothing);
  });

  MissingHostForgeToken missing() => MissingHostForgeToken(
    const DaemonRefusal('MissingHostForgeToken', <String, dynamic>{
      'credential': 'forge.person',
      'storeCommand': <String>['porelo', 'host', 'forge-token'],
    }),
  );
  const refusedRow = ValueKey<String>('attention-row pull requests refused elsewhere/foo');
  const storeIt = 'Store my forge token on elsewhere now';

  // Harm: every pull request waiting for the person on a host stays unseen until they run by hand a command the host
  // names and the window could run itself, or the host is given new tokens again and again, each revoking the last.
  testWidgets('a missing forge token is stored by the host\'s own command once by itself, then asked for again', (
    tester,
  ) async {
    final watch = await _watched(tester);
    final watches = World.elsewhere.pullRequestWatches.length;
    watch.fail(missing());
    await World.settle(tester);

    expect(World.setup.ranOnTheMachine, hasLength(1), reason: 'stored by itself, the first time the host says so');
    expect(World.setup.ranOnTheMachine.single.first, 'ssh');
    expect(World.setup.ranOnTheMachine.single.join(' '), contains("'porelo host forge-token'"));
    expect(World.elsewhere.pullRequestWatches.length, greaterThan(watches), reason: 'asked again once stored');

    World.elsewhere.pullRequestWatches.last.fail(missing());
    await World.settle(tester);
    expect(World.setup.ranOnTheMachine, hasLength(1), reason: 'by itself only once in the window\'s run');

    final refused = find.byKey(refusedRow);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    World.setup.onTheMachine = (_) async => (code: 1, said: 'the forge refused to mint a token for hana');
    await tester.tap(find.descendant(of: refused, matching: find.text(storeIt)).first);
    await World.settle(tester);
    expect(World.setup.ranOnTheMachine, hasLength(2), reason: 'the press stores it again');
    expect(
      find.descendant(of: refused, matching: find.textContaining('the forge refused to mint a token for hana')),
      findsWidgets,
    );

    World.setup.onTheMachine = (_) async => (code: 0, said: '');
    await tester.tap(find.descendant(of: refused, matching: find.text(storeIt)).first);
    await World.settle(tester);
    World.elsewhere.pullRequestWatches.last.answer(<HostPullRequest>[_made]);
    await World.settle(tester);
    expect(_row(1), findsOneWidget, reason: 'the machine\'s answer after the run is the verdict');
    expect(find.descendant(of: refused, matching: find.text('Forge token missing')), findsNothing);
  });

  // Harm: a second run while one stores the token mints another and revokes the first.
  testWidgets('a press while the token is being stored stores nothing a second time', (tester) async {
    final held = Completer<({int code, String said})>();
    final watch = await _watched(tester);
    World.setup.onTheMachine = (_) => held.future;
    watch.fail(missing());
    await World.settle(tester);
    expect(World.setup.ranOnTheMachine, hasLength(1));

    final refused = find.byKey(refusedRow);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    expect(find.descendant(of: refused, matching: find.text('Storing the token')), findsWidgets);
    final press = find.descendant(of: refused, matching: find.text(storeIt));
    if (press.evaluate().isNotEmpty) await tester.tap(press.first, warnIfMissed: false);
    await World.settle(tester);
    expect(World.setup.ranOnTheMachine, hasLength(1));
    held.complete((code: 0, said: ''));
    await World.settle(tester);
  });

  // Harm: a host whose vault is locked is said so with no way to unlock it from where it is said.
  testWidgets('a pull request read refused by a locked vault offers to unlock it', (tester) async {
    final watch = await _watched(tester);
    // Only the unlock asks again here, not the pause after a refusal.
    HostPullRequests.askAgainAfter = const Duration(hours: 1);
    watch.fail(
      HostPullRequestsRefused(
        const DaemonRefusal('HostPullRequestsRefused', <String, dynamic>{
          'reason': 'vault-unreadable',
          'message': 'the vault is locked',
        }),
      ),
    );
    await World.settle(tester);
    final refused = find.byKey(refusedRow);
    await expandListRows(tester, within: refused);
    await World.settle(tester);
    final unlock = find.descendant(of: refused, matching: find.text('Unlock the vault on elsewhere'));
    expect(unlock, findsWidgets);
    expect(World.setup.ranOnTheMachine, isEmpty);
    final watches = World.elsewhere.pullRequestWatches.length;
    World.forwardsHeld.clear();
    await tester.tap(unlock.first);
    await World.settle(tester);
    expect(
      World.forwardsHeld,
      contains('elsewhere'),
      reason: "a host's vault opens by Core's unlock over its connection",
    );
    expect(World.elsewhere.pullRequestWatches.length, greaterThan(watches), reason: 'asked for again once opened');
  });
}
