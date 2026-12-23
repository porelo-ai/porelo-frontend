import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/forge_records.dart';
import 'package:porelo_frontend/src/ui/forges_page.dart';

import '../features/support/world.dart';

/// A review instance of the github adapter at [host], its comments read as [comments].
AdapterInstance _at(String host, {String comments = 'EXTENDED'}) =>
    AdapterInstance(service: 'review', address: 'https://$host/', comments: comments);

class _Keeps extends Fake implements FleetBackend {
  _Keeps(this.kept, {this.older = false, this.refusal, this.neverAnswers = false});
  final List<AdapterInstance> kept;
  final bool older, neverAnswers;
  final DaemonRefusal? refusal;

  @override
  Future<List<AdapterInfo>> adapters() async {
    if (neverAnswers) throw const Disconnected('the tunnel is down');
    if (older) throw const FeatureNotSupported('Adapters');
    if (refusal case final refused?) throw refused;
    return [AdapterInfo(adapter: 'github', instances: kept)];
  }
}

void main() {
  late Map<String, FleetBackend> machines;
  late ForgeRecords records;

  var ended = false;

  /// Ends the records once: a test whose machines were not read ends them itself, before the test's own end checks
  /// that no retry of theirs is left waiting.
  void end() {
    if (ended) return;
    ended = true;
    records.dispose();
  }

  setUp(() {
    machines = {};
    records = ForgeRecords(
      machines: () => [for (final MapEntry(:key, :value) in machines.entries) (name: key, backend: value)],
    );
    ended = false;
    addTearDown(end);
  });

  Future<void> show(
    WidgetTester tester, {
    required double width,
    List<CredentialRecord>? held = const <CredentialRecord>[],
    List<String> watched = const ['a-machine-with-a-long-name', 'older', 'refused', 'silent', 'unasked'],
  }) async {
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    records.look();
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgesPage(
            shown: watched.first,
            onOpen: (_, _) {},
            vaultOf: (_) => null,
            onConnect: ({address, machine}) async {},
            kept: records,
            held: held,
            watched: watched,
          ),
        ),
      ),
    );
    await World.settle(tester);
  }

  // Harm: a person connects a forge again that a machine already keeps, or takes "0 forges" for none where a machine
  // was not read, refused, or is older.
  testWidgets('a machine\'s forge is listed as kept by it, and a machine not read is never listed as none', (
    tester,
  ) async {
    machines = {
      'a-machine-with-a-long-name': _Keeps([_at('forge.example.org', comments: 'TRUSTED')]),
      'older': _Keeps([], older: true),
      'refused': _Keeps([], refusal: DaemonRefusal('x.SomethingNew', {'reason': 'permission denied'})),
      'silent': _Keeps([], neverAnswers: true),
    };
    await show(tester, width: 1280);

    final row = find.byKey(const ValueKey('forges-row forge.example.org'));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('kept by a-machine-with-a-long-name')), findsWidgets);
    expect(find.descendant(of: row, matching: find.textContaining('comments trusted')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('github')), findsWidgets);
    expect(find.descendant(of: row, matching: find.byType(PopupMenuButton)), findsNothing);
    expect(find.textContaining('cannot list its adapters'), findsWidgets);
    expect(find.textContaining('permission denied'), findsOneWidget);
    expect(find.textContaining('was not reached'), findsOneWidget);
    expect(find.byKey(const ValueKey('forges-row machine unasked')), findsOneWidget);
    expect(find.text('not read yet'), findsNWidgets(2), reason: 'the machine never asked and the silent one say so');
    expect(find.text('1 forge · 4 machines not read'), findsOneWidget);
    end();
  });

  // Harm: accounts nobody could read are shown as none, or a page with nothing read as one without forges.
  testWidgets('accounts not read are said as that, and nothing read is never no forge', (tester) async {
    machines = {
      'a-machine-with-a-long-name': _Keeps([_at('github.com')]),
    };
    await show(tester, width: 1280, held: null, watched: const ['a-machine-with-a-long-name']);
    final row = find.byKey(const ValueKey('forges-row github.com'));
    expect(find.descendant(of: row, matching: find.textContaining('no account')), findsNothing);
    expect(find.descendant(of: row, matching: find.text('account not read')), findsOneWidget);

    await show(tester, width: 1280, held: null, watched: const ['unasked']);
    expect(find.textContaining('0 forges'), findsNothing);
  });

  // Harm: a long machine name and a host are cut off on a phone, so the person cannot tell which machine keeps what.
  testWidgets('at 390 wide the machine and the host stay whole', (tester) async {
    machines = {
      'a-machine-with-a-long-name': _Keeps([_at('forge.example.org', comments: 'TRUSTED')]),
    };
    await show(tester, width: 390);

    expect(tester.takeException(), isNull);
    final row = find.byKey(const ValueKey('forges-row forge.example.org'));
    expect(find.descendant(of: row, matching: find.text('forge.example.org')), findsOneWidget);
    final words = find.descendant(
      of: row,
      matching: find.textContaining('kept by a-machine-with-a-long-name: github, comments trusted'),
    );
    expect(words, findsOneWidget);
    final text = tester.widget<Text>(words);
    expect(text.maxLines, isNull);
  });

  // Harm: a forge a machine declares a credential for and also keeps is listed twice and counted twice.
  testWidgets('a forge listed only through a machine\'s declared credential and also kept shows once', (tester) async {
    machines = {
      'a-machine-with-a-long-name': _Keeps([_at('github.com')]),
    };
    await show(
      tester,
      width: 1280,
      watched: const ['a-machine-with-a-long-name'],
      held: const [
        CredentialRecord(
          id: 'token-github-com',
          instance: CredentialInstance(adapter: 'github', address: 'https://github.com/', path: 'porelo-ai/'),
          holder: CredentialHolder.person,
          kind: 'token',
          source: 'VAULT',
          present: true,
        ),
      ],
    );

    expect(find.byKey(const ValueKey('forges-row github.com')), findsOneWidget);
    final row = find.byKey(const ValueKey('forges-row github.com'));
    expect(
      find.descendant(of: row, matching: find.textContaining('kept by a-machine-with-a-long-name')),
      findsOneWidget,
    );
    expect(find.text('1 forge'), findsOneWidget, reason: 'one host is one forge in the count');
  });

  // Harm: at 390 wide a long host or machine name is cut to one line in a title and appears nowhere else.
  testWidgets('at 390 wide a long host and a long machine name stand whole in the subtitle', (tester) async {
    const host = 'git.eu-central.production.example.org';
    const name = 'a-machine-with-a-long-name';
    machines = {
      name: _Keeps([_at(host)]),
      'older': _Keeps([], older: true),
    };
    await show(tester, width: 390, watched: const [name, 'older']);

    final kept = find.byKey(const ValueKey('forges-row $host'));
    final words = find.descendant(of: kept, matching: find.textContaining('$host · '));
    expect(words, findsOneWidget);
    expect(tester.widget<Text>(words).data, contains('kept by $name'));
    expect(tester.widget<Text>(words).maxLines, isNull);
    final older = find.descendant(
      of: find.byKey(const ValueKey('forges-row machine older')),
      matching: find.textContaining('older cannot list its adapters'),
    );
    expect(older, findsOneWidget);
    expect(tester.widget<Text>(older).maxLines, isNull);
    expect(tester.takeException(), isNull);
  });
}
