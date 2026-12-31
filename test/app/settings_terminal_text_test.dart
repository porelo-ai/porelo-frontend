import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/settings.dart';

void main() {
  Future<Settings> settings([Map<String, Object?> stored = const {}]) async {
    final settings = Settings(MemorySettingsStore({'form': settingsForm, ...stored}));
    await settings.load();
    return settings;
  }

  // Harm: a person who needs larger text in the terminal sets it at every start again.
  test('the size of the terminals\' text is kept for the next start', () async {
    final store = MemorySettingsStore({'form': settingsForm});
    final first = Settings(store);
    await first.load();
    expect(first.terminalText, 13);
    await first.terminalTextLarger();
    await first.terminalTextLarger();

    final next = Settings(store);
    await next.load();
    expect(next.terminalText, 15);
    expect(next.zoomPercent, 100);
  });

  // Harm: the text grows or shrinks past what can be read, with no step back.
  test('it stops at the first and the last step', () async {
    final some = await settings();
    for (var i = 0; i < 20; i++) {
      await some.terminalTextLarger();
    }
    expect(some.terminalText, 32);
    for (var i = 0; i < 20; i++) {
      await some.terminalTextSmaller();
    }
    expect(some.terminalText, 8);
  });

  // Harm: a stored value the window does not offer draws the text at a size no step leads back from.
  test('a stored value that is no step is read as 13', () async {
    for (final stored in <Object>[17, 3000, 'large']) {
      expect((await settings({'terminalText': stored})).terminalText, 13);
    }
  });
}
