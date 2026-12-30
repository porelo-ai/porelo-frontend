import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/app/homeserver_forwards.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/ui/attention_view.dart';

import '../features/support/world.dart';
import '../support/expand_list_rows.dart';

class _Forward implements HeldForward {
  @override
  bool live = true;

  @override
  Future<void> close() async {
    live = false;
  }
}

void main() {
  // Harm: a signed-in client loses its address, and the notice cannot be read or cleared on a narrow window.
  testWidgets('a moved homeserver has its own Needs you row and Seen resolves it', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const machine = Machine(
      name: 'the-machine-with-a-long-homeserver-name',
      socketPath: '/tmp/vm.sock',
      host: 'alice@vm',
      remoteSocket: '/r.sock',
    );
    final settings = Settings(MemorySettingsStore());
    await settings.rememberHomeserver(machine.name, 8010, here: 18123);
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: FakeTunnels());
    await machines.add(machine);
    for (final each in machines.all) {
      await machines.of(each).untilAsked();
    }
    final forwards = HomeserverForwards(
      settings,
      raiseFrom: (machine, port, here) async {
        if (here == 18123) throw PortInUse(machine, here);
        return _Forward();
      },
      freePort: () async => 19123,
      answers: (_) async => true,
    );
    final attention = Attention(machines, settings)..homeservers = forwards;
    // Let go inside the test body: the fake clock checks for pending timers before any tear-down runs, and the forwards'
    // look and the resolved row's expiry are timers until disposed.
    Future<void> letGo() async {
      await tester.pumpWidget(const SizedBox.shrink());
      attention.dispose();
      forwards.dispose();
      machines.dispose();
      settings.dispose();
    }

    await forwards.restore(machines);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 390,
              child: AttentionView(
                attention: attention,
                onDecide: (_, _, {required allow}) {},
                onReview: (_) {},
                actionsFor: (_) => [],
              ),
            ),
          ),
        ),
      ),
    );
    await World.settle(tester);
    expect(attention.openRows.where((row) => row.kind == AttentionKind.forwardMoved), hasLength(1));
    expect(attention.openRows.where((row) => row.kind == AttentionKind.forward), isEmpty);
    await expandListRows(tester);
    expect(find.textContaining('http://127.0.0.1:19123'), findsWidgets);
    expect(find.textContaining('already signed in'), findsWidgets);
    final title = find.text('The homeserver of ${machine.name}');
    expect(title, findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
    final details = find.byKey(ValueKey('homeserver-moved ${machine.name}'));
    final name = find.descendant(of: details, matching: find.text('on ${machine.name}'));
    expect(name, findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
    final seen = find.byKey(ValueKey('homeserver-moved-seen ${machine.name}'));
    await tester.ensureVisible(seen);
    await tester.tap(seen);
    await World.settle(tester);
    expect(forwards.moved, isEmpty);
    expect(attention.openRows.where((row) => row.kind == AttentionKind.forwardMoved), isEmpty);
    expect(find.byKey(const Key('recently-resolved')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await letGo();
  });
}
