import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart';

void main() {
  // Harm: a test is red on a computer with porelo-client and green on one without, or reads that person's settings.
  test('a test that names no porelo-client starts none, even where one is installed', () async {
    final installed = await Directory.systemTemp.createTemp('installed');
    addTearDown(() => installed.delete(recursive: true));
    final started = File('${installed.path}/started');
    final program = File('${installed.path}/$poreloClient');
    await program.writeAsString('#!/bin/sh\n: > "${started.path}"\n');
    expect((await Process.run('/bin/chmod', ['755', program.path])).exitCode, 0);

    // Its folder is the only one searched, so what else this computer has installed says nothing here.
    final found = await Process.run(poreloClient, const [], environment: {'PATH': installed.path});
    expect((found.exitCode, started.existsSync()), (0, true), reason: 'the stand-in is found by its name alone');
    await started.delete();

    await expectLater(
      runPoreloClient(poreloClient, const ['--version'], environment: {'PATH': installed.path}),
      throwsA(isA<PoreloNotStarted>().having((refused) => refused.words, 'words', poreloClientMissing())),
    );
    expect(started.existsSync(), isFalse, reason: 'the installed one was not started');
  }, skip: Platform.isLinux ? false : 'only on Linux is it found by its name; elsewhere it lies beside the app');
}
