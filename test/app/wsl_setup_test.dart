import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/wsl.dart';
import 'package:porelo_frontend/src/app/wsl_setup.dart';

/// The checks before a WSL distribution is connected to, in order, stopping at the first that
/// fails; and the offer to set Porelo up, shown line by line and run only after a yes, the key checked
/// against the fingerprint the interface carries.
void main() {
  const windows11 = '"Windows 11 Pro" 10.0 (Build 26100)';
  const ubuntu = 'PRETTY_NAME="Ubuntu 26.04 LTS"\nID=ubuntu\nVERSION_ID="26.04"\n';

  /// A distribution called Ubuntu that runs as WSL2, answering [answers] by command.
  ({Wsl wsl, WslSetup setup, List<String> ran}) distribution({
    String os = ubuntu,
    String systemd = 'running',
    bool porelo = true,
    bool daemon = true,
    String version = windows11,
  }) {
    final ran = <String>[];
    final wsl = Wsl(
      run: (arguments) async => (
        code: 0,
        printed: switch (arguments.join(' ')) {
          '-l -q' || '-l --running -q' => 'Ubuntu\n'.codeUnits,
          '-l -v' => '  NAME   STATE   VERSION\n* Ubuntu Running 2\n'.codeUnits,
          _ => <int>[],
        },
      ),
    );
    final setup = WslSetup(
      distribution: 'Ubuntu',
      operatingSystemVersion: version,
      wsl: wsl,
      answers: (_) async => daemon,
      run: (name, command, {bool asRoot = false}) async {
        final line = '${asRoot ? 'root: ' : ''}${command.join(' ')}';
        ran.add(line);
        return switch (command.join(' ')) {
          'cat /etc/os-release' => (code: 0, said: os),
          'systemctl is-system-running' => (code: systemd == 'offline' ? 1 : 0, said: systemd),
          'porelo --version' => (code: porelo ? 0 : 127, said: porelo ? 'porelo 0.4.2' : 'not found'),
          'id -un' => (code: 0, said: 'somebody\n'),
          _ => (code: 0, said: ''),
        };
      },
    );
    return (wsl: wsl, setup: setup, ran: ran);
  }

  test('a supported running distribution with Porelo answering passes every check', () async {
    final it = distribution().setup;

    await it.check();

    expect(it.ready, isTrue);
    expect(it.machine.kind, 'wsl');
    expect(it.machine.distribution, 'Ubuntu');
  });

  test('a Windows older than build 19041 is told so, and nothing else is asked', () async {
    final it = distribution(version: '"Windows 10 Pro" 10.0 (Build 18363)').setup;

    await it.check();

    expect(it.failed?.check, WslCheck.windows);
    expect(it.failed?.words, contains('build 18363'));
    expect(it.findings, hasLength(1));
  });

  test('a system Porelo does not support is said, and no setup is offered', () async {
    final it = distribution(os: 'PRETTY_NAME="Ubuntu 24.04 LTS"\nID=ubuntu\nVERSION_ID="24.04"\n').setup;

    await it.check();

    expect(it.failed?.check, WslCheck.supported);
    expect(it.failed?.words, contains('Ubuntu 24.04 LTS'));
    expect(it.offersTheSetup, isFalse);
  });

  test('without systemd, the separate question is asked, not the setup', () async {
    final it = distribution(systemd: 'offline').setup;

    await it.check();

    expect(it.asksForSystemd, isTrue);
    expect(it.offersTheSetup, isFalse);
  });

  test('without Porelo, the setup is offered', () async {
    final it = distribution(porelo: false).setup;

    await it.check();

    expect(it.failed?.check, WslCheck.porelo);
    expect(it.offersTheSetup, isTrue);
  });

  test('the supported systems are Ubuntu 26.04 or later, Debian 13 and Fedora 43 and 44', () {
    bool supported(String id, String version) => OsRelease(id: id, version: version, name: '').supported;

    expect(supported('ubuntu', '26.04'), isTrue);
    expect(supported('ubuntu', '26.10'), isTrue);
    expect(supported('ubuntu', '24.04'), isFalse);
    expect(supported('debian', '13'), isTrue);
    expect(supported('debian', '12'), isFalse);
    expect(supported('fedora', '43'), isTrue);
    expect(supported('fedora', '44'), isTrue);
    expect(supported('fedora', '42'), isFalse);
    expect(supported('arch', ''), isFalse);
  });

  test('the Windows build is read from what Dart says the system is', () {
    expect(windowsBuild('"Windows 10 Pro" 10.0 (Build 19045)'), 19045);
    expect(windowsBuild('Linux 7.0.0'), isNull);
  });
}
