import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/notifications.dart';

/// A notification on macOS, raised through the runner's channel, with a stand-in for the runner.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('porelo/notifications');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const note = Announcement(id: 'clearance/1', title: 'Waiting', body: 'work asks', urgency: Urgency.waiting);

  setUp(() {
    final linux = desk;
    desk = Desk.of('macos', const {'HOME': '/Users/somebody'});
    addTearDown(() {
      desk = linux;
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  Future<void> click(String id) =>
      messenger.handlePlatformMessage(channel.name, channel.codec.encodeMethodCall(MethodCall('opened', id)), (_) {});

  // Harm: a click on a waiting decision opens nothing, or another decision than the one clicked.
  test('a click opens what the notification is about, and only that', () async {
    final raised = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      raised.add(call.arguments);
      return null;
    });
    final opened = <String>[];
    final notifier = DesktopNotifier();

    await notifier.raise(note, onOpened: () => opened.add('first'));
    await notifier.raise(
      const Announcement(id: 'operation/2', title: 'Done', body: '', urgency: Urgency.finishedWell),
      onOpened: () => opened.add('second'),
    );
    await click('operation/2');
    await click('of an earlier run');

    expect(raised, hasLength(2));
    expect(raised.first, containsPair('id', 'clearance/1'));
    expect(opened, ['second']);
    expect(notifier.problem, isNull);
  });

  // Harm: a person whose Mac refuses notifications believes they are told, and waits for nothing.
  test('a refused permission is said, with what macOS said, and goes once one is raised', () async {
    var refused = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (refused) throw PlatformException(code: 'refused', message: 'not allowed for this application');
      return null;
    });
    final notifier = DesktopNotifier();

    await notifier.raise(note, onOpened: () {});
    expect(notifier.problem, contains('not allowed for this application'));

    refused = false;
    await notifier.raise(note, onOpened: () {});
    expect(notifier.problem, isNull);
  });
}
