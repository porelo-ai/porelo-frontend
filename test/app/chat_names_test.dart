import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/settings.dart';

void main() {
  // Harm: a lost name is asked for again at every chat, and one shared by machines joins as somebody else.
  test('a name in the chats is kept for each machine, and forgetting one keeps the others', () async {
    final store = MemorySettingsStore();
    final settings = Settings(store);
    addTearDown(settings.dispose);
    await settings.rememberChatName('here', 'anna');
    await settings.rememberChatName('there', 'bea');
    await settings.rememberChatName('here', null);
    final reopened = Settings(store);
    addTearDown(reopened.dispose);
    await reopened.load();
    expect(reopened.chatName('here'), isNull);
    expect(reopened.chatName('there'), 'bea');
  });

  // Harm: a hand-edited file sends a name that no account can have.
  test('a kept name that is none is not used', () async {
    final store = MemorySettingsStore();
    await store.write({
      'chatNames': {'a': 'a/b', 'b': 'Anna', 'c': 7, 'd': 'a b', 'e': 'anna'},
    });
    final settings = Settings(store);
    addTearDown(settings.dispose);
    await settings.load();
    expect([for (final machine in 'abcde'.split('')) settings.chatName(machine)], [null, null, null, null, 'anna']);
  });
}
