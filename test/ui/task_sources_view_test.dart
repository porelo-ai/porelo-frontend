import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/task_sources_view.dart';

import '../support/said.dart';

/// Every repository of a task keeps its own row and its own credential prompt, whole on a phone-wide window.
void main() {
  Map<String, dynamic> source(String directory, {Map<String, dynamic> more = const <String, dynamic>{}}) =>
      <String, dynamic>{
        'directory': directory,
        'address': 'https://tok:s3cret@forge.example.org/acme/a-repository-with-a-rather-long-name-of-its-own.git',
        'branch': 'porelo/fix',
        'builds': <dynamic>[],
        'buildReader': 'forgejo',
        'buildProblem': '',
        ...more,
      };

  Future<void> show(
    WidgetTester tester,
    List<dynamic> sources, {
    String securityClass = 'online',
    Future<bool> Function(MissingCredential)? onStore,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final task = Task.from(
      said(contract.Task.fromJson, <String, dynamic>{
        'name': 'porelo-checkout-fix',
        'securityClass': securityClass,
        'sources': sources,
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TaskSourcesView(task: task, machine: 'build', onStoreTheBuildsCredential: onStore),
          ),
        ),
      ),
    );
  }

  const missing = <String, dynamic>{
    'for': 'builds',
    'storeCommand': <String>['porelo', 'credentials', 'add'],
    'afterStore': 'restart',
  };

  // Harm: what storing the one did is shown for the other, which still misses it.
  testWidgets('two repositories on one forge each keep their own prompt', (tester) async {
    final ends = <Completer<bool>>[];
    await show(tester, <dynamic>[
      source('libs/core', more: const <String, dynamic>{'buildsCredential': missing}),
      source('apps/web', more: const <String, dynamic>{'buildsCredential': missing}),
    ], onStore: (_) => (ends..add(Completer<bool>())).last.future);
    final prompts = find.byKey(const Key('store-builds-credential'));
    expect(prompts, findsNWidgets(2));
    await tester.ensureVisible(prompts.last);
    await tester.tap(prompts.last);
    ends.single.complete(true);
    await tester.pump();
    await tester.pump();
    final ended = find.byKey(const Key('builds-credential-stored'));
    expect(ended, findsOneWidget);
    final second = find.byKey(const ValueKey<String>('task-source 1 apps/web'));
    expect(find.descendant(of: second, matching: ended), findsOneWidget);
  });

  testWidgets('a directory named twice and one not named are three rows, whole at 390 wide and without a token', (
    tester,
  ) async {
    await show(tester, <dynamic>[source('libs/core'), source('libs/core'), source('')]);
    expect(tester.takeException(), isNull);
    expect(find.text('libs/core'), findsNWidgets(2));
    expect(find.text('Repository 3, no directory named'), findsOneWidget);
    expect(
      find.text('https://forge.example.org/acme/a-repository-with-a-rather-long-name-of-its-own.git'),
      findsNWidgets(3),
    );
    expect(find.textContaining('s3cret'), findsNothing);
  });

  testWidgets('outside an online project no build and no prompt for one is shown', (tester) async {
    await show(tester, <dynamic>[
      source('libs/core', more: const <String, dynamic>{'buildsCredential': missing, 'buildProblem': 'not reachable'}),
    ], securityClass: 'guarded');
    expect(find.textContaining('Builds'), findsNothing);
    expect(find.byKey(const Key('builds-credential')), findsNothing);
  });
}
