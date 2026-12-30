import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/host_keys.dart';
import 'package:porelo_frontend/src/ui/host_key_dialog.dart';

/// The question whether to trust a machine reached for the first time names what the person compares.
void main() {
  // Harm: a person looks up a key on the machine's console that is not the one shown, or that is not there at all.
  for (final (kind, key) in [('ed25519', 'ssh-ed25519'), ('ecdsa', 'ecdsa-sha2-nistp256'), ('rsa', 'ssh-rsa')]) {
    for (final changed in [false, true]) {
      testWidgets('one $kind key ${changed ? 'in place of another' : 'seen for the first time'}', (tester) async {
        await _ask(tester, ['|1|a=|b= $key AAAA'], changed: changed);
        expect(find.textContaining('`ssh-keygen -lf /etc/ssh/ssh_host_${kind}_key.pub`'), findsOneWidget);
        if (changed) return expect(find.text('Replace the old key'), findsOneWidget);
        expect(find.textContaining('Compare its key with what the machine itself says'), findsOneWidget);
        expect(find.text('Trust this key'), findsOneWidget);
      });
    }
  }

  testWidgets('several keys are spoken of as several', (tester) async {
    await _ask(tester, ['|1|a=|b= ssh-rsa AAAA', '|1|a=|b= ssh-ed25519 AAAA']);
    expect(find.textContaining('Compare its keys with what the machine itself says'), findsOneWidget);
    expect(find.textContaining('ssh_host_ed25519_key.pub'), findsOneWidget);
    expect(find.text('Trust these keys'), findsOneWidget);
  });
}

Future<void> _ask(WidgetTester tester, List<String> scanned, {bool changed = false}) async {
  await tester.pumpWidget(const MaterialApp(home: Scaffold()));
  unawaited(
    confirmHostKey(
      tester.element(find.byType(Scaffold)),
      HostKeyCheck(
        destination: 'build',
        host: 'build.example.test',
        known: false,
        changed: changed,
        scanned: scanned,
        fingerprints: [for (final (index, _) in scanned.indexed) '256 SHA256:fingerprint$index'],
      ),
    ),
  );
  await tester.pumpAndSettle();
}
