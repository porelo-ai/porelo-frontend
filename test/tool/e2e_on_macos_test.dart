// Linux only: it runs tool/e2e_on_macos.sh in Bash, with stand-ins for the Mac and for tool/e2e.sh.
@Tags(<String>['linux', 'tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Holds the Mac's leg to saying what its parts found.
void main() {
  late Directory scratch;

  setUp(() {
    scratch = Directory.systemTemp.createTempSync('e2e-mac-');
    addTearDown(() => scratch.deleteSync(recursive: true));
    Directory('${scratch.path}/bin').createSync();
    Directory('${scratch.path}/tool').createSync();
    File('${scratch.path}/tool/e2e_on_macos.sh').writeAsBytesSync(File('tool/e2e_on_macos.sh').readAsBytesSync());
    File('${scratch.path}/bin/uname').writeAsStringSync('#!/bin/sh\necho Darwin\n');
    // Each part ends as FIRST or SECOND says.
    File('${scratch.path}/tool/e2e.sh').writeAsStringSync(
      '#!/bin/sh\necho "\$2" >> "${scratch.path}/ran"\n'
      'case "\$2" in *reaching*) exit "\$FIRST" ;; *) exit "\$SECOND" ;; esac\n',
    );
    Process.runSync('chmod', <String>['755', '${scratch.path}/bin/uname', '${scratch.path}/tool/e2e.sh']);
  });

  (int, List<String>) run({int first = 0, int second = 0}) {
    final ran = Process.runSync(
      'bash',
      <String>['${scratch.path}/tool/e2e_on_macos.sh'],
      environment: <String, String>{
        'PATH': '${scratch.path}/bin:${Platform.environment['PATH']}',
        'FIRST': '$first',
        'SECOND': '$second',
      },
    );
    return (ran.exitCode, File('${scratch.path}/ran').readAsLinesSync());
  }

  // Harm: a part that failed on the Mac is hidden by a green one after it, or keeps that one from being run.
  test('each part is run, and one that is red makes the leg red', () {
    final (code, ran) = run(first: 1);
    expect(code, 1);
    expect(ran, hasLength(2));
    File('${scratch.path}/ran').deleteSync();
    expect(run().$1, 0);
  });

  // Harm: a cancelled build goes on driving a rented machine with the next part.
  test('nothing more is started once a part was stopped from outside', () {
    final (code, ran) = run(first: 130);
    expect(code, 130);
    expect(ran, hasLength(1));
  });
}
