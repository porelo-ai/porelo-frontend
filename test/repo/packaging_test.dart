// Linux only: it runs the Linux packaging in Bash.
@Tags(<String>['linux', 'repo'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/product.dart';

/// What the packaging promises, held to without building a package.
///
/// Building one takes a release build and two external tools, so it belongs in `tool/package.sh`
/// and on a build machine. What belongs here is everything that can go wrong quietly: a desktop
/// entry pointing at a binary by a name the package does not install, a dependency list that
/// somebody started writing down, an architecture claimed that nothing builds.
void main() {
  final commented = File('packaging/nfpm.yaml.in').readAsStringSync();

  // Comments stripped before anything is asserted. Every rule below is also *explained* in that
  // file, so a plain `contains` matches the sentence describing a directive as readily as the
  // directive — which is how the first version of this passed with the bundle flattened.
  final template = commented.split('\n').where((line) => !line.trimLeft().startsWith('#')).join('\n');
  final desktop = File('packaging/porelo-frontend.desktop').readAsStringSync();

  String desktopField(String key) => desktop
      .split('\n')
      .firstWhere((line) => line.startsWith('$key='), orElse: () => '$key=')
      .substring(key.length + 1)
      .trim();

  test('the desktop entry starts the binary the package actually installs', () {
    // The entry in /usr/bin is a symlink named porelo-frontend; the bundle's own launcher is
    // porelo_frontend, with an underscore. Pointing Exec at the wrong one gives a menu entry that
    // does nothing, and nothing about installing the package would say so.
    expect(desktopField('Exec'), 'porelo-frontend');
    expect(template, contains('dst: /usr/bin/porelo-frontend'));
    expect(template, contains('type: symlink'));
  });

  test('the desktop entry names an icon the package installs', () {
    final icon = desktopField('Icon');

    expect(icon, isNotEmpty);
    expect(template, contains('$icon.svg'));
    expect(File('packaging/$icon.svg').existsSync(), isTrue);
  });

  test('the desktop entry has what a menu needs to draw it', () {
    for (final key in <String>['Type', 'Name', 'Comment', 'Categories']) {
      expect(desktopField(key), isNotEmpty, reason: '$key is what a menu draws');
    }
    expect(desktopField('Type'), 'Application');
  });

  test('every place that names the interface on screen calls it by the product name', () {
    // The window's title is set by each platform's runner, not by the app, so a name changed in
    // Dart alone leaves the title bar saying the binary's name.
    expect(desktopField('Name'), productName);
    final runners = <String, String>{
      'linux/runner/my_application.cc': '"$productName"',
      'macos/Runner/Info.plist': '<string>$productName</string>',
      'windows/runner/main.cpp': 'L"$productName"',
      'windows/runner/Runner.rc': 'VALUE "ProductName", "$productName"',
      'packaging/windows/AppxManifest.xml.in': '<DisplayName>$productName</DisplayName>',
    };
    for (final MapEntry(key: path, value: named) in runners.entries) {
      expect(File(path).readAsStringSync(), contains(named), reason: '$path does not say $productName');
    }
    expect(
      File('linux/runner/my_application.cc').readAsStringSync(),
      isNot(contains('"porelo_frontend"')),
      reason: 'the Linux window still takes its title from the binary',
    );
    expect(
      File('windows/runner/main.cpp').readAsStringSync(),
      isNot(contains('L"porelo_frontend"')),
      reason: 'the Windows window still takes its title from the binary',
    );
  });

  // Harm: on one system the window opens so narrow that its title bar hides the buttons behind a menu.
  test('the window opens as large on every system', () {
    for (final MapEntry(key: path, value: size) in const <String, String>{
      'linux/runner/my_application.cc': 'gtk_window_set_default_size(window, 1280, 720)',
      'macos/Runner/Base.lproj/MainMenu.xib': '<rect key="contentRect" x="335" y="390" width="1280" height="720"/>',
      'windows/runner/main.cpp': 'Win32Window::Size size(1280, 720)',
    }.entries) {
      expect(File(path).readAsStringSync(), contains(size), reason: path);
    }
  });

  test('dependencies are not written down anywhere', () {
    // The criterion is that they are derived from the binary. A hand-written list goes stale the
    // first time Flutter changes what it links, and the failure is a package that installs and
    // then opens no window — so the template must carry none at all.
    expect(
      template.contains('\ndepends:'),
      isFalse,
      reason: 'dependencies belong to dpkg-shlibdeps and the ELF, not to this file',
    );
    expect(template.contains('\nrequires:'), isFalse);
  });

  test('the backend is recommended, never required', () {
    // An interface pointed at a remote daemon over a forwarded socket is useful with no local
    // backend at all, so a hard dependency would put one on a laptop that never needed it.
    expect(template, contains('recommends:'));
    expect(template, contains('- porelo'));
  });

  test('the bundle is installed as a tree, not flattened into one directory', () {
    // A plain src/dst pair puts libapp.so and icudtl.dat beside the launcher instead of under
    // lib/ and data/. The package installs; the application then finds nothing and opens no
    // window. This shipped once in this repository before it was caught.
    expect(template, contains('type: tree'));
  });

  test('nothing claims an architecture nothing builds', () {
    // Flutter has no cross-compile for Linux desktop, so an arm64 package needs an arm64 builder
    // and there is not one. Claiming the architecture would produce a package that installs on a
    // Pi and cannot run.
    expect(template, contains('arch: amd64'));
    expect(template.contains('arm64'), isFalse);
  });

  test('the version comes from pubspec rather than being kept in two places', () {
    expect(template, contains('@VERSION@'));
    final script = File('tool/package.sh').readAsStringSync();
    expect(script, contains('pubspec.yaml'));
    // `0.4.0-SNAPSHOT` in pubspec is `0.4.0~snapshot.<run>` in the package, never both suffixes.
    expect(script, contains(r'base="${base%-SNAPSHOT}"'));
  });

  test('the packaging script refuses to ship either format with no dependencies', () {
    // The derivation failing silently is the dangerous outcome: an empty list is a package that
    // installs anywhere and runs nowhere. Both formats derive separately, so both are named
    // separately — one message covering both would let either guard be removed unnoticed.
    final script = File('tool/package.sh').readAsStringSync();
    expect(script, contains('refusing to ship a deb with no dependencies'));
    expect(script, contains('refusing to ship an rpm with no dependencies'));
  });

  // Harm: the installed collection is root's alone, the window's porelo-host cannot read it, and the setup runs
  // without its check while saying the collection holds none. A download lands in a mktemp file, mode 0600, and a
  // plain cp keeps that mode up to the package.
  test('the carried collection is fetched and bundled readable by every account', () async {
    final scratch = await Directory.systemTemp.createTemp('collection-mode-');
    addTearDown(() => scratch.delete(recursive: true));
    final source = await Directory('${scratch.path}/source').create();
    final asset = File('${source.path}/porelo-host-0.6.0.tar.gz');
    await asset.writeAsBytes(const [1, 2, 3]);
    await Process.run('chmod', ['600', asset.path]);
    const digest = '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81';
    await File('${source.path}/SHA256SUMS').writeAsString('$digest  porelo-host-0.6.0.tar.gz\n');
    final out = '${scratch.path}/out';
    final ran = await Process.run(
      'bash',
      ['tool/fetch_collection.sh', '0.6.0', digest, out],
      environment: {'PORELO_COLLECTION_SOURCE': source.path},
    );
    expect(ran.exitCode, 0, reason: '${ran.stderr}');
    expect(File('$out/porelo-host-0.6.0.tar.gz').statSync().mode & 0x1ff, 0x1a4, reason: 'mode 0644');
    final script = File('tool/package.sh').readAsStringSync();
    expect(script, contains(r'install -m 0644 -- "build/collection/$collection_file" "$bundle/$collection_file"'));
  });

  group('the snapshot collection', () {
    const version = '0.5.13-snapshot.412';
    const file = 'porelo-host-$version.tar.gz';
    // The SHA-256 of the bytes 1, 2, 3.
    const digest = '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81';
    final commit = List.filled(40, 'a').join();
    late Directory scratch;
    late Directory source;

    setUp(() async {
      scratch = await Directory.systemTemp.createTemp('snapshot-collection-');
      addTearDown(() => scratch.delete(recursive: true));
      source = await Directory('${scratch.path}/source').create();
      await File('${source.path}/$file').writeAsBytes(const [1, 2, 3]);
      await File('${source.path}/SHA256SUMS').writeAsString('$digest  $file\n');
    });

    Future<ProcessResult> fetch(String sha256, {Map<String, String> environment = const {}}) => Process.run(
      'bash',
      ['tool/fetch_collection.sh', version, sha256, '${scratch.path}/out', file],
      environment: {'PORELO_COLLECTION_SOURCE': source.path, ...environment},
    );

    Future<ProcessResult> choose(String channel, {String? pointer}) async {
      if (pointer != null) await File('${source.path}/latest.json').writeAsString(pointer);
      return Process.run(
        'bash',
        ['tool/host_collection.sh', channel],
        environment: {'PORELO_COLLECTION_SOURCE': source.path},
      );
    }

    String pointer({Object v = version, Object f = file, Object s = digest, Object? c}) =>
        jsonEncode({'version': v, 'file': f, 'sha256': s, 'commit': c ?? commit});

    // Harm: a snapshot window carries a collection nobody checked, or the build cannot fetch the snapshot at all and
    // falls back to what the release lacks.
    test('a snapshot collection is taken by its digest alone, from the snapshot release', () async {
      final wrong = await fetch(List.filled(64, 'b').join());
      expect(wrong.exitCode, isNot(0), reason: 'another digest must be refused');
      expect(File('${scratch.path}/out/$file').existsSync(), isFalse, reason: 'nothing refused may be handed on');

      final right = await fetch(digest);
      expect(right.exitCode, 0, reason: '${right.stderr}');
      expect(File('${scratch.path}/out/$file').readAsBytesSync(), const [1, 2, 3]);

      // Without a local source it asks GitHub; a stand-in curl names what it was asked and answers 404.
      final bin = await Directory('${scratch.path}/bin').create();
      final asked = File('${scratch.path}/asked');
      final curl = File('${bin.path}/curl')
        ..writeAsStringSync('#!/bin/sh\nprintf "%s\\n" "\$@" >> "${asked.path}"\nprintf 404\n');
      await Process.run('chmod', ['755', curl.path]);
      final online = await Process.run(
        'bash',
        ['tool/fetch_collection.sh', version, digest, '${scratch.path}/online', file],
        environment: {
          'PATH': '${bin.path}:${Platform.environment['PATH']}',
          'PORELO_COLLECTION_SOURCE': '',
          'PORELO_COLLECTION_CACHE': '${scratch.path}/cache',
          'GITHUB_SERVER_URL': '',
        },
      );
      expect(online.exitCode, isNot(0), reason: 'a 404 must fail the fetch');
      expect(
        asked.readAsStringSync(),
        contains('https://github.com/porelo-ai/porelo-host/releases/download/snapshot/$file'),
      );
    });

    // Harm: a malformed or tampered pointer names a collection the build then compiles in and carries.
    test('a snapshot pointer is refused unless every field has its form', () async {
      final malformed = <String, String>{
        'not JSON': 'version=$version',
        'a list': '[]',
        'no commit': jsonEncode({'version': version, 'file': file, 'sha256': digest}),
        'a release version': pointer(v: '0.5.13', f: 'porelo-host-0.5.13.tar.gz'),
        'a version as a number': pointer(v: 5),
        'a file of another version': pointer(f: 'porelo-host-0.5.13-snapshot.411.tar.gz'),
        'a file in another directory': pointer(f: '../$file'),
        'a short digest': pointer(s: digest.substring(1)),
        'an upper-case digest': pointer(s: digest.toUpperCase()),
        'a short commit': pointer(c: commit.substring(1)),
        'a commit with a second line': pointer(c: '$commit\nx'),
        'a commit with a trailing newline': pointer(c: '$commit\n'),
      };
      for (final MapEntry(key: what, value: text) in malformed.entries) {
        final said = await choose('snapshots', pointer: text);
        expect(said.exitCode, isNot(0), reason: '$what must be refused; got ${said.stdout}');
        expect('${said.stdout}', isEmpty, reason: '$what must name no collection');
      }
      expect((await choose('nightly', pointer: pointer())).exitCode, isNot(0), reason: 'an unknown channel');
    });

    // Harm: the build carries a collection other than the one the pointer names.
    test('a good snapshot pointer gives version, digest, file and commit on one line', () async {
      final said = await choose('snapshots', pointer: pointer());
      expect(said.exitCode, 0, reason: '${said.stderr}');
      expect('${said.stdout}', '$version $digest $file $commit\n');
    });

    // Harm: a release window carries a snapshot collection, or whichever the newest pointer names instead of the
    // release it was tested with.
    test('a release keeps the pinned release collection, whatever the snapshot pointer says', () async {
      final pinned = await Process.run('dart', ['packages/porelo_host/bin/porelo_host.dart', '--collection-info']);
      expect(pinned.exitCode, 0, reason: '${pinned.stderr}');
      final [pinnedVersion, _, _] = '${pinned.stdout}'.trim().split(' ');
      expect(pinnedVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')), reason: 'the pin must be a release');

      final said = await choose('releases', pointer: pointer());
      expect(said.exitCode, 0, reason: '${said.stderr}');
      expect('${said.stdout}', '${'${pinned.stdout}'.trim()} v$pinnedVersion\n');
    }, timeout: const Timeout(Duration(minutes: 3)));

    // Harm: the window or porelo-host is compiled without the collection a build carries, and a server is not set up.
    test('every build that carries the collection compiles the one it chose into the window and porelo-host', () {
      final package = File('tool/package.sh').readAsStringSync();
      final prepare = File('tool/windows-prepare.ps1').readAsStringSync();
      final mac = File('tool/macos-package.sh').readAsStringSync();
      for (final define in ['version', 'file', 'sha256']) {
        expect(prepare, contains('-Dporelo_host.collection.$define='), reason: 'windows-prepare.ps1, the $define');
      }
      for (final (name, text) in [('package.sh', package), ('macos-package.sh', mac)]) {
        expect(text, contains(RegExp(r'collection_defines\.sh"? -D\)')), reason: '$name builds porelo-host with it');
        expect(text, contains('window_collection.sh'), reason: '$name checks the window');
      }
      expect(prepare, contains('/data/app.so'), reason: 'windows-prepare.ps1 checks the window');
      final builds = [
        for (final path in ['tool/package.sh', '.github/workflows/build.yml', '.github/workflows/windows.yml'])
          for (final line in File(path).readAsLinesSync())
            if (line.trim().startsWith('flutter build ')) (path, line),
      ];
      expect(builds, hasLength(3));
      for (final (path, line) in builds) {
        expect(line, matches(RegExp(r'\$(window_)?defines$')), reason: '$path builds the window with it');
        expect(File(path).readAsStringSync(), contains('collection_defines.sh --dart-define='), reason: path);
      }
    });

    test('the collection is named to a compiler whole or not at all', () async {
      Future<ProcessResult> defines(String way, [Map<String, String> given = const {}]) => Process.run(
        'bash',
        ['tool/collection_defines.sh', way],
        environment: {
          for (final each in ['VERSION', 'SHA256', 'FILE']) 'PORELO_HOST_COLLECTION_$each': given[each] ?? '',
        },
      );
      const whole = {'VERSION': '1.2.3', 'SHA256': 'ab12', 'FILE': 'c.tar.gz'};
      expect((await defines('-D')).stdout, isEmpty);
      expect('${(await defines('--dart-define=', whole)).stdout}'.trim().split(' '), [
        '--dart-define=porelo_host.collection.version=1.2.3',
        '--dart-define=porelo_host.collection.sha256=ab12',
        '--dart-define=porelo_host.collection.file=c.tar.gz',
      ]);
      expect((await defines('-D', {...whole, 'FILE': ''})).exitCode, 65);
      expect((await defines('-D', {...whole, 'FILE': 'c d.tar.gz'})).exitCode, 65);
    });

    // Harm: a package whose window sets no server up, since it looks for a collection that is not there.
    test('a window built with another collection than the one beside it is not packed', () async {
      final code = File('${(await Directory.systemTemp.createTemp('window-')).path}/libapp.so');
      addTearDown(() => code.parent.delete(recursive: true));
      await code.writeAsBytes([0, 1, 255, ...'ab12'.codeUnits, 0, ...'c-2.tar.gz'.codeUnits, 0]);
      Future<int> checked(String sha256, String file) async =>
          (await Process.run('bash', ['tool/window_collection.sh', code.path, sha256, file])).exitCode;
      expect(await checked('ab12', 'c-2.tar.gz'), 0);
      expect(await checked('ab12', 'c-1.tar.gz'), 65);
      expect(await checked('cd34', 'c-2.tar.gz'), 65);
    });
  });

  group('the command and the adapters the app carries', () {
    const version = '0.5.2-snapshot.7';
    const file = 'porelo-client-$version-windows-x64.zip';
    const place = 'porelo-client/$version';
    // The SHA-256 of the bytes 1, 2, 3.
    const digest = '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81';
    final commit = List.filled(40, 'a').join();
    late Directory scratch;

    setUp(() async {
      scratch = await Directory.systemTemp.createTemp('client-parts-');
      addTearDown(() => scratch.delete(recursive: true));
      await File('${scratch.path}/$file').writeAsBytes(const [1, 2, 3]);
    });

    Future<ProcessResult> take(
      Map<String, Object?> pointer, {
      String channel = 'snapshots',
      String product = 'porelo-client',
    }) async {
      await File('${scratch.path}/$product-latest.json').writeAsString(jsonEncode(pointer));
      return Process.run(
        'bash',
        ['tool/client_parts.sh', product, 'windows-x64', channel, '${scratch.path}/out'],
        environment: {'PORELO_PARTS_SOURCE': scratch.path},
      );
    }

    final good = <String, Object?>{'version': version, 'file': '$place/$file', 'sha256': digest, 'commit': commit};

    // Harm: the app carries a command or adapters nobody checked, and a person's organization is answered by them.
    test('are taken only as the pointer names them, byte for byte', () async {
      final refused = <String, Map<String, Object?>>{
        'another digest': {...good, 'sha256': List.filled(64, 'b').join()},
        'no commit': {...good}..remove('commit'),
        'a file of another system': {...good, 'file': '$place/porelo-client-$version-macos-arm64.tar.gz'},
        'a file in no folder': {...good, 'file': file},
        'a file of another version': {...good, 'file': 'porelo-client/0.5.2-snapshot.6/$file'},
        'a file of another product': {...good, 'file': 'porelo-adapters/$version/$file'},
        'a file in another directory': {...good, 'file': '../$place/$file'},
        'a version with a second line': {...good, 'version': '$version\nx'},
      };
      for (final MapEntry(key: what, value: pointer) in refused.entries) {
        final said = await take(pointer);
        expect(said.exitCode, isNot(0), reason: '$what must be refused');
        expect('${said.stdout}', isEmpty, reason: '$what must name nothing');
        expect(File('${scratch.path}/out/$file').existsSync(), isFalse, reason: '$what must hand nothing on');
      }
      final said = await take(good);
      expect(said.exitCode, 0, reason: '${said.stderr}');
      expect('${said.stdout}', '$version $digest $file $commit\n');
      expect(File('${scratch.path}/out/$file').readAsBytesSync(), const [1, 2, 3]);
    });

    // Harm: the adapters' pointer, which names the file alone, is refused, and no app is built.
    test('the adapters are taken by the name their own pointer holds', () async {
      const version = '0.5.2~snapshot.7';
      const file = 'porelo-adapters-$version-windows-x64.zip';
      await File('${scratch.path}/$file').writeAsBytes(const [1, 2, 3]);
      final pointer = {...good, 'version': version, 'file': file};
      final said = await take(pointer, product: 'porelo-adapters');
      expect(said.exitCode, 0, reason: '${said.stderr}');
      expect('${said.stdout}', '$version $digest $file $commit\n');
      final placed = await take({...pointer, 'file': 'porelo-adapters/$version/$file'}, product: 'porelo-adapters');
      expect(placed.exitCode, isNot(0));
    });

    // Harm: a released app carries a command that is still changing.
    test('a release takes no snapshot', () async {
      expect((await take(good, channel: 'releases')).exitCode, isNot(0));
    });

    // Harm: the Windows app is packed with another version of the command than it names, or with adapters that do not run.
    test('are put beside the window only where each of them answers', () async {
      const released = '0.5.2';
      Future<String?> pack({
        String version = released,
        String says = released,
        Map<String, String> adapters = const {'forgejo': 'echo described'},
        String? sha256,
        bool release = true,
        List<String> clientLicenses = const ['licenses/LICENSE', 'licenses/THIRD-PARTY-NOTICES'],
        List<String> adapterLicenses = const ['licenses/porelo-adapters/LICENSE'],
      }) async {
        final place = await scratch.createTemp('pack-');
        final parts = Directory('${place.path}/parts')..createSync();
        final environment = <String, String>{};
        Future<void> archive(String name, String variable, Map<String, String> programs, List<String> licenses) async {
          final from = Directory('${place.path}/$name')..createSync();
          File('${from.path}/$name.txt').writeAsStringSync('');
          for (final path in licenses) {
            path.endsWith('/')
                ? Directory('${from.path}/$path').createSync(recursive: true)
                : (File('${from.path}/$path')..createSync(recursive: true)).writeAsStringSync(name);
          }
          for (final MapEntry(key: path, value: script) in programs.entries) {
            final file = File('${from.path}/$path')..createSync(recursive: true);
            file.writeAsStringSync('#!/bin/sh\n$script\n');
            Process.runSync('chmod', ['755', file.path]);
          }
          final zip = '${parts.path}/$name.zip';
          final made = Process.runSync('zip', ['-qr', zip, '.'], workingDirectory: from.path);
          expect(made.exitCode, 0, reason: '${made.stderr}');
          environment['${variable}_VERSION'] = version;
          environment['${variable}_FILE'] = '$name.zip';
          environment['${variable}_SHA256'] =
              sha256 ?? '${Process.runSync('sha256sum', [zip]).stdout}'.split(' ').first;
        }

        await archive('client', 'PORELO_CLIENT', {'porelo-client.exe': "echo 'porelo-client $says'"}, clientLicenses);
        await archive('adapters', 'PORELO_ADAPTERS', {
          for (final MapEntry(key: name, value: script) in adapters.entries) 'adapters/$name/adapter.exe': script,
        }, adapterLicenses);
        final said = await Process.run('pwsh', [
          '-NoProfile',
          '-File',
          'tool/windows-parts.ps1',
          '-Release',
          (Directory('${place.path}/release')..createSync()).path,
          '-Parts',
          parts.path,
          if (release) '-Released',
        ], environment: environment);
        if (said.exitCode != 0) return '${said.stderr}${said.stdout}';
        final beside = Directory('${place.path}/release');
        expect(
          [
            for (final file in beside.listSync(recursive: true).whereType<File>())
              if (!file.path.endsWith('.txt')) file.path.substring(beside.path.length + 1),
          ]..sort(),
          [
            for (final name in adapters.keys) 'adapters/$name/adapter.exe',
            'licenses/porelo-adapters/LICENSE',
            'licenses/porelo-client/LICENSE',
            'licenses/porelo-client/THIRD-PARTY-NOTICES',
            'porelo-client.exe',
          ],
        );
        return null;
      }

      expect(await pack(), isNull);
      // The archive's name writes a snapshot with a hyphen, the program with a tilde.
      expect(await pack(version: version, says: '$released~snapshot.7', release: false), isNull);
      expect(
        await pack(version: version, says: '$released~snapshot.71', release: false),
        contains('porelo-client says'),
      );
      expect(await pack(version: version, says: released, release: false), contains('porelo-client says'));
      expect(await pack(says: '$released~snapshot.7'), contains('porelo-client says'));
      for (final none in const [
        <String>[],
        ['licenses/'],
      ]) {
        expect(await pack(clientLicenses: none), contains('porelo-client comes without its licenses'));
      }
      expect(
        await pack(adapterLicenses: const ['licenses/porelo-adapters/']),
        contains('porelo-adapters comes without its licenses'),
      );
      expect(await pack(version: version, says: version), contains('released'));
      expect(await pack(sha256: digest), contains('SHA-256'));
      expect(await pack(adapters: const {}), contains('no forge adapter'));
      expect(await pack(adapters: const {'forgejo': 'exit 3'}), contains('does not describe itself'));
      expect(await pack(adapters: const {'forgejo': 'exit 0'}), contains('does not describe itself'));
    }, skip: Process.runSync('sh', const ['-c', 'command -v pwsh']).exitCode == 0 ? null : 'needs PowerShell 7');

    // Harm: the package installs without the command it asks, or one of the two formats does.
    test('the Linux packages require the command, in both formats', () {
      final script = File('tool/package.sh').readAsStringSync();
      expect(script, contains(r'porelo-client (>= $client_from)'));
      expect(script, contains(r"'%s\nporelo-client >= %s'"));
    });
  });

  // Harm: a packaged window, built in release mode, does not know it is a snapshot and sets machines up from
  // releases; or its version differs from its packages' and the About dialog names neither truly.
  test('every build of the window stamps it with its packages\' version', () {
    final package = File('tool/package.sh').readAsStringSync();
    expect(package, contains('flutter build linux --release --dart-define=PORELO_VERSION="\$version"'));
    final prepare = File('tool/windows-prepare.ps1').readAsStringSync();
    expect(prepare, contains(r'$env:PORELO_WINDOW_VERSION -ne $version'), reason: 'windows-prepare.ps1 checks it');
  });

  test('a release package carries the version itself, a snapshot its run', () {
    final script = File('tool/package.sh').readAsStringSync();
    expect(script, contains(r'version="$base~snapshot.$run"'));
    expect(script, contains(r'if [ "${RELEASE:-0}" = 1 ]; then version="$base"; fi'));
  });

  group('the version supersedes the last one', () {
    final script = File('tool/package.sh').readAsStringSync();

    test('every build carries a run number, so a repository of snapshots updates', () {
      // A flat version means `apt upgrade` has nothing to do and nobody moves off the build they
      // first installed — in a repository literally called `snapshots`.
      expect(script, contains(r'version="$base~snapshot.$run"'));
      expect(script, contains(r'run="${SNAPSHOT_RUN:-0}"'));
    });

    test('the ordering is asked of dpkg rather than reasoned about', () {
      // The trap is lexical comparison: if 10 did not beat 9 the scheme would work for nine
      // builds and then quietly stop. The script asks, on the version it actually built.
      expect(script, contains('dpkg --compare-versions'));
      expect(script, contains(r'"$base~snapshot.9" lt "$base~snapshot.10"'));
      expect(script, contains('a flat snapshot never supersedes the last one'));
    });

    test('it matches the shape the backend publishes, so both sort together', () {
      // Separate counters, same shape. Two sets of packages in one repository that sorted by
      // different rules would be a problem nobody could see from either side.
      //
      // `~SNAPSHOT` does appear in the script — in the guard that refuses it — so what is
      // asserted is that the version is never built that way.
      expect(script, contains('~snapshot.'));
      expect(script.contains(r'version="$base~SNAPSHOT"'), isFalse);
    });
  });
}
