import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/clean_up.dart';
import 'package:porelo_frontend/src/app/host_readiness.dart';
import 'package:porelo_frontend/src/ui/host_readiness_view.dart';

import '../features/support/world.dart';

const _gone = Leftover(kind: 'PROJECT', name: 'old-shop');
const _image = Leftover(kind: 'IMAGE', name: 'localhost/porelo/old-shop');
const _late = Leftover(kind: 'BUILD', name: '/builds/just-ended');
const _held = Leftover(
  kind: 'TASK',
  name: 'porelo-old-shop-fix',
  holds: 'its workspace has changes nobody has looked at',
);

/// Shows the checks of a machine that has [state] leftovers, answered by the stand-in.
Future<FakeBackend> _show(
  WidgetTester tester, {
  String state = 'DEGRADED',
  Leftovers leftOver = const Leftovers(applied: false, removes: [_gone, _image], keeps: [_held]),
  bool stale = false,
  double width = 1280,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 800);
  addTearDown(tester.view.reset);
  final backend = FakeBackend(const [])
    ..leftOver = leftOver
    ..theHealthItReports = Health(
      ready: true,
      probes: [
        const Probe(name: 'git', state: 'OK', detail: 'git 2.51', action: ''),
        Probe(
          name: 'leftovers',
          state: state,
          detail: '3 left over from earlier',
          action: state == 'OK' ? '' : 'porelo prune shows them; --yes removes them',
        ),
      ],
    );
  final readiness = HostReadiness();
  final cleanUp = CleanUp();
  final filter = TextEditingController();
  addTearDown(readiness.dispose);
  addTearDown(cleanUp.dispose);
  addTearDown(filter.dispose);
  await readiness.look(backend);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: readiness,
          builder: (context, _) => HostReadinessView(
            readiness: readiness,
            machine: 'build',
            onCheckAgain: () {},
            cleanUp: cleanUp,
            onLookForLeftovers: () => cleanUp.look(backend),
            onRemoveLeftovers: (shown) async {
              await cleanUp.remove(backend, shown);
              await readiness.look(backend);
            },
            head: (
              id: 'health build',
              path: const [],
              pathKey: const Key('path'),
              notices: const [],
              stale: stale,
              filter: filter,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  // Harm: a person is offered to remove what is not there, or what the machine could not look for.
  for (final (state, offered) in [('DEGRADED', true), ('OK', false), ('UNKNOWN', false)]) {
    testWidgets('cleaning up is ${offered ? '' : 'not '}offered where the check says $state', (tester) async {
      await _show(tester, state: state);
      expect(find.byKey(const Key('clean-up')), offered ? findsOneWidget : findsNothing);
    });
  }

  // Harm: something goes for good that the person never saw, or before they said yes.
  for (final width in [390.0, 1280.0]) {
    testWidgets('the question names what goes and what stays with why, and a no removes nothing: $width', (
      tester,
    ) async {
      final backend = await _show(tester, width: width);
      await _tap(tester, 'clean-up');
      expect(backend.cleanUps, [false], reason: 'asked without removing');
      for (final words in [
        'Project old-shop',
        'Image localhost/porelo/old-shop',
        'Task porelo-old-shop-fix',
        'its workspace has changes nobody has looked at',
      ]) {
        expect(find.text(words), findsOneWidget, reason: words);
      }
      expect(tester.takeException(), isNull);
      await _tap(tester, 'clean-up-keep');
      expect(backend.cleanUps, [false]);
    });
  }

  // Harm: a person takes everything for gone while something stayed, or reads a check from before.
  testWidgets('after a yes the window says what went and what stays, and reads the check again', (tester) async {
    final backend = await _show(tester);
    final asked = backend.healthAsked;
    await _tap(tester, 'clean-up');
    await _tap(tester, 'clean-up-confirm');
    expect(backend.cleanUps, [false, true]);
    expect(backend.healthAsked, asked + 1);
    expect(find.text('Removed: Project old-shop, Image localhost/porelo/old-shop.'), findsOneWidget);
    expect(find.textContaining('Stays: Task porelo-old-shop-fix,'), findsOneWidget);
    expect(find.textContaining('Left over only since'), findsNothing);
  });

  // Harm: what became a leftover after the question goes without a word.
  testWidgets('what was removed without having been shown is named', (tester) async {
    final backend = await _show(tester);
    backend.cleaningAnswers = const Leftovers(
      applied: true,
      removes: [_gone, _late],
      keeps: [Leftover(kind: 'IMAGE', name: 'localhost/porelo/old-shop', holds: 'it is in use')],
      unchecked: ['the vault is locked'],
    );
    await _tap(tester, 'clean-up');
    await _tap(tester, 'clean-up-confirm');
    expect(
      find.text('Left over only since the question, and removed too: Build folder /builds/just-ended.'),
      findsOneWidget,
    );
    expect(find.text('Stays: Image localhost/porelo/old-shop, it is in use'), findsOneWidget);
    expect(find.text('Not looked at: the vault is locked'), findsOneWidget);
  });

  // Harm: a shown thing that was neither removed nor kept reads as removed.
  testWidgets('what was shown and is no longer named is said', (tester) async {
    final backend = await _show(tester);
    backend.cleaningAnswers = const Leftovers(applied: true, removes: [_gone]);
    await _tap(tester, 'clean-up');
    await _tap(tester, 'clean-up-confirm');
    expect(find.textContaining('the machine no longer names it: Image localhost/porelo/old-shop'), findsOneWidget);
  });

  testWidgets('where nothing is left to remove by now, that is said and nothing is asked', (tester) async {
    final backend = await _show(tester, leftOver: const Leftovers(applied: false, keeps: [_held]));
    await _tap(tester, 'clean-up');
    expect(find.byKey(const Key('clean-up-question')), findsNothing);
    expect(find.text('There is nothing to remove any more.'), findsOneWidget);
    expect(find.textContaining('Stays: Task porelo-old-shop-fix,'), findsOneWidget);
    expect(backend.cleanUps, [false]);
  });

  // Harm: a refusal, an older machine or a lost answer reads as a finished clean-up.
  for (final (why, words) in <(Exception, String)>[
    (const DaemonRefusal('Internal', <String, dynamic>{'message': 'podman said no'}), 'podman said no'),
    (const FeatureNotSupported('Prune'), 'cannot clean up from here yet'),
    (const Disconnected('the socket closed'), 'What was removed is not known'),
  ]) {
    testWidgets('a clean-up that fails says so: $words', (tester) async {
      final backend = await _show(tester);
      await _tap(tester, 'clean-up');
      backend.cleaningFails = why;
      await _tap(tester, 'clean-up-confirm');
      expect(find.textContaining(words), findsOneWidget);
      expect(find.textContaining('Removed:'), findsNothing);
    });
  }

  testWidgets('cleaning up waits while the machine does not answer', (tester) async {
    await _show(tester, stale: true);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('clean-up'))).enabled, isFalse);
  });
}
