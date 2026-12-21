import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:porelo_frontend/src/app/element_desktop.dart';

void main() {
  InstalledElement element(
    String system,
    Map<String, String> environment,
    Set<String> files, {
    List<List<String>>? started,
    Map<String, String>? written,
  }) => InstalledElement(
    operatingSystem: system,
    environment: environment,
    configFolder: system == 'windows' ? r'C:\porelo\element' : '/data/porelo/element',
    exists: files.contains,
    write: (path, text) async => written?[path] = text,
    startDetached: (program, arguments) async => started?.add([program, ...arguments]),
  );

  // Harm: offering to open an Element that is not here leaves the person with a button that does nothing.
  test('Element is found where it is installed, and missed where it is not', () async {
    const path = {'PATH': '/usr/local/bin:/usr/bin', 'HOME': '/home/anna'};
    expect(await element('linux', path, {}).installed(), isFalse);
    expect(await element('linux', path, {'/usr/bin/element-desktop'}).installed(), isTrue);
    expect(await element('linux', path, {'/var/lib/flatpak/exports/bin/im.riot.Riot'}).installed(), isTrue);
    expect(
      await element('linux', path, {'/home/anna/.local/share/flatpak/exports/bin/im.riot.Riot'}).installed(),
      isTrue,
    );
    expect(await element('linux', path, {'/snap/bin/element-desktop'}).installed(), isTrue);
    expect(
      await element(
        'windows',
        {'LOCALAPPDATA': r'C:\Users\anna\AppData\Local'},
        {r'C:\Users\anna\AppData\Local\element-desktop\Element.exe'},
      ).installed(),
      isTrue,
    );
    expect(
      await element('macos', {'HOME': '/Users/anna'}, {'/Applications/Element.app/Contents/MacOS/Element'}).installed(),
      isTrue,
    );
  });

  // Harm: an Element started without the machine's homeserver signs the person in to another server, or to none.
  test(
    'Element starts at the room, with the machine as its homeserver, SSO first, in a profile of the machine',
    () async {
      final started = <List<String>>[];
      final written = <String, String>{};
      await element(
        'linux',
        const {'PATH': '/usr/bin'},
        {'/usr/bin/element-desktop'},
        started: started,
        written: written,
      ).open(homeserver: 'http://127.0.0.1:18082', machine: 'alpha', room: '#porelo-demo:localhost');
      final profile = elementProfile('alpha');
      final file = '/data/porelo/element/$profile.json';
      expect(started.single, [
        '/usr/bin/element-desktop',
        '--profile',
        profile,
        '--config',
        file,
        'element://vector/webapp/#/room/%23porelo-demo%3Alocalhost',
      ]);
      final config = jsonDecode(written[file]!) as Map<String, Object?>;
      expect(config['default_server_config'], {
        'm.homeserver': {'base_url': 'http://127.0.0.1:18082'},
      });
      expect(config['sso_redirect_options'], {'immediate': true});
      // Harm: Element asks about analytics, or holds a person who signed in before on its page that asks them to
      // confirm their identity, with no way past it to the plan's room.
      expect(config.containsKey('posthog'), isTrue, reason: 'Element asks about analytics where none is set');
      expect(config['posthog'], isNull);
      expect(config['force_verification'], isFalse);
    },
  );

  // Harm: a machine's name leads Element's files out of their folder, or two machines share one signed-in profile.
  test('a machine names a profile that stays in its folder and is no other machine\'s', () {
    const names = [
      'alpha',
      'Alpha',
      'alpha-',
      'al pha',
      'al/pha',
      r'al\pha',
      '..',
      '../..',
      '/etc/passwd',
      r'..\..\x',
      r'C:\x',
      '',
      '-',
      'ä',
      'ö',
    ];
    final profiles = [for (final name in names) elementProfile(name)];
    for (final profile in profiles) {
      expect(profile, matches(RegExp(r'^porelo-[a-z0-9-]+$')));
      expect(profile.length, lessThan(80));
    }
    expect(profiles.toSet(), hasLength(names.length));
  });

  // Harm: a config path written with the other system's separator is a file Element never finds.
  test('on Windows the config is named with its own separator', () async {
    final written = <String, String>{};
    await element(
      'windows',
      const {'LOCALAPPDATA': r'C:\Users\anna\AppData\Local'},
      {r'C:\Users\anna\AppData\Local\element-desktop\Element.exe'},
      written: written,
    ).open(homeserver: 'http://127.0.0.1:18082', machine: 'alpha', room: '#a:b');
    expect(written.keys, ['C:\\porelo\\element\\${elementProfile('alpha')}.json']);
  });

  // Harm: a config cut off half written is read by Element as no config, or as a broken one.
  test('the config is written whole or not at all', () async {
    final folder = Directory.systemTemp.createTempSync('element-config');
    addTearDown(() => folder.deleteSync(recursive: true));
    // Joined by the platform's separator, as the folder's listing spells it on Windows too.
    final config = path.join(folder.path, 'alpha.json');
    File(config).writeAsStringSync('old');
    await writeWhole(config, 'new');
    expect(File(config).readAsStringSync(), 'new');
    expect(folder.listSync().map((each) => each.path), [config], reason: 'no temporary file is left beside it');
  });
}
