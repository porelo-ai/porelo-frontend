// Linux: /usr/bin/ssh-keygen is what the server's import reads each key with.
@Tags(['linux'])
library;

import 'dart:io';

import 'package:porelo_host/src/ed25519_key.dart';
import 'package:test/test.dart';

void main() {
  late Directory folder;
  setUp(() async => folder = await Directory.systemTemp.createTemp('ed25519-key-'));
  tearDown(() => folder.delete(recursive: true));

  Future<ProcessResult> keygen(List<String> arguments) => Process.run('/usr/bin/ssh-keygen', arguments);

  // Harm: the server's import refuses a key made here, so the paper brings no server back.
  test("ssh-keygen reads a key written here as the import does, and finds the same public half", () async {
    for (final key in [
      await Ed25519Key.fromSeed(List.generate(32, (index) => 255 - index)),
      await Ed25519Key.generate(),
    ]) {
      final file = File('${folder.path}/key');
      await file.writeAsString(key.privateText);
      expect((await Process.run('/bin/chmod', ['600', file.path])).exitCode, 0);
      final derived = await keygen(['-y', '-P', '', '-f', file.path]);
      expect(derived.exitCode, 0);
      expect('${derived.stdout}'.trim(), key.publicLine);
      expect((await Ed25519Key.read(key.privateText)).seed, key.seed);
    }
  });

  // Harm: the key of a real server is not read, so it has no code; or one that names another public half is taken.
  test('a key ssh-keygen made is read; an encrypted, cut or altered one is refused and not repeated', () async {
    final file = '${folder.path}/made';
    expect((await keygen(['-q', '-t', 'ed25519', '-N', '', '-C', 'root@alpha', '-f', file])).exitCode, 0);
    final text = await File(file).readAsString();
    final public = (await File('$file.pub').readAsString()).split(' ').take(2).join(' ');
    expect((await Ed25519Key.read(text)).publicLine, public);

    expect((await keygen(['-q', '-t', 'ed25519', '-N', 'fixture', '-f', '${file}2'])).exitCode, 0);
    final lines = text.split('\n');
    // A letter of the private half, which the public one after it no longer belongs to.
    final altered = lines[4].replaceRange(20, 21, lines[4][20] == 'A' ? 'B' : 'A');
    for (final odd in [
      await File('${file}2').readAsString(),
      text.replaceFirst(lines[2], ''),
      text.replaceFirst(lines[4], altered),
      'no key',
      '',
    ]) {
      await expectLater(
        Ed25519Key.read(odd),
        throwsA(
          isA<FormatException>().having((error) => (error.source, '$error'.contains(lines[1])), 'text', (null, false)),
        ),
      );
    }
  });
}
