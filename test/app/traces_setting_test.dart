import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/telemetry/telemetry.dart';

void main() {
  // Harm: a person turned traces off, and the next start sends them again.
  test('traces turned off stay off at the next start', () async {
    final store = MemorySettingsStore();
    final first = Settings(store);
    await first.load();
    await first.setTraces(TraceChoice.off);

    final next = Settings(store);
    await next.load();
    expect(next.traces.value, TraceChoice.off);
  });

  // Harm: a word this version does not know keeps the window from starting, or has it say what nobody asked for.
  test('nothing stored and an unknown word are automatic', () async {
    for (final stored in <Object?>[null, 'sometimes', 7]) {
      final store = MemorySettingsStore();
      await store.write({'traces': ?stored});
      final settings = Settings(store);
      await settings.load();
      expect(settings.traces.value, TraceChoice.automatic, reason: '$stored');
    }
  });
}
