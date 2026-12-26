import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/organization_source.dart' show ForgeTokenRun;
import 'package:porelo_frontend/src/ui/organization_access_dialogs.dart';

void main() {
  // Harm: a trust decision raised by a timer, with the key already chosen, is one a person clicks through unasked.
  test('a read nobody asked for does not ask about a host key', () async {
    var shown = 0;
    final asking = ForgeTrustAsking((_) async {
      shown++;
      return true;
    });
    await asking.quietly(() async => expect(await asking.ask('forge.example.org'), isFalse));
    expect(shown, 0);
    expect(await asking.ask('forge.example.org'), isTrue);
    expect(shown, 1);
  });

  // Harm: reads side by side stack one dialog on another for the same host.
  test('reads side by side share one question', () async {
    final answer = Completer<bool>();
    var shown = 0;
    final asking = ForgeTrustAsking((_) {
      shown++;
      return answer.future;
    });
    final both = [asking.ask('forge.example.org'), asking.ask('forge.example.org')];
    answer.complete(true);
    expect(await Future.wait(both), [true, true]);
    expect(shown, 1);
  });

  // Harm: a set-up is taken as done by the answer of a read that asked for the token beside it.
  test('each command that needs the token answers for itself, one terminal at a time', () async {
    final asking = ForgeTrustAsking((_) async => false);
    final open = <String>[];
    final ends = {'read': Completer<ForgeTokenRun?>(), 'set-up': Completer<ForgeTokenRun?>()};
    const done = (code: 0, answer: null);
    Future<ForgeTokenRun?> ask(String what) => asking.token([what], () {
      open.add(what);
      return ends[what]!.future;
    });
    final read = ask('read');
    final again = ask('read');
    final setUp = ask('set-up');
    await pumpEventQueue();
    expect(open, ['read']);
    ends['read']!.complete(done);
    expect(await Future.wait([read, again]), [done, done]);
    await pumpEventQueue();
    expect(open, ['read', 'set-up']);
    ends['set-up']!.complete(null);
    expect(await setUp, isNull);
  });
}
