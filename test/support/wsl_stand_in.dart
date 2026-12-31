import 'dart:async';
import 'dart:convert';

import 'package:porelo_frontend/src/app/lima.dart' show Lima;
import 'package:porelo_frontend/src/app/wsl.dart';
import 'package:porelo_frontend/src/app/wsl_answers.dart';
import 'package:porelo_frontend/src/app/wsl_setup.dart';

/// One distribution of [WslStandIn].
class DistributionStandIn {
  /// Constructor taking what is in it.
  DistributionStandIn({
    this.running = true,
    this.version = 2,
    this.systemd = true,
    this.porelo = false,
    this.daemon = false,
    this.user = 'rowan',
    this.accounts,
    this.setUp = 'installed',
    this.system = ('ubuntu', '26.04', 'Ubuntu 26.04 LTS'),
  }) : _boots = systemd;

  bool running;
  final int version;

  /// Whether systemd runs in it now.
  bool systemd;
  final bool porelo;
  final bool daemon;
  final String user;

  /// The ordinary accounts in it, or null where it does not name its accounts.
  List<String>? accounts;

  /// Holds the answer that names [accounts] until [answersAccounts] completes; [askedForAccounts] completes once it is
  /// asked for.
  void holdAccounts() {
    askedForAccounts = Completer<void>();
    answersAccounts = Completer<void>();
  }

  /// See [holdAccounts]; null where nothing is held.
  Completer<void>? askedForAccounts;

  /// See [holdAccounts]; null where nothing is held.
  Completer<void>? answersAccounts;

  /// What Porelo's setup question is answered for [user] where [porelo] is there, or null for no answer.
  final String? setUp;
  final (String, String, String) system;

  /// Whether its next start brings systemd up.
  bool _boots;
}

/// A `wsl.exe` with the distributions a test gives it. A call into a stopped one starts it, as the real one does.
class WslStandIn {
  /// Constructor taking the distributions by name.
  WslStandIn(this.distributions);

  final Map<String, DistributionStandIn> distributions;

  /// Every call that was no question about the list.
  final ran = <String>[];

  /// The calls that change something, or start or stop a distribution.
  List<String> get changing => [
    for (final line in ran)
      if (line.startsWith('--terminate') || line.contains('wsl.conf') || line.startsWith('started ')) line,
  ];

  /// What the wizard is given.
  WslWay way(InstallInWsl install, {Set<String> watched = const {}, Set<String> told = const {}}) => (
    wsl: wsl,
    setupFor: (name) => WslSetup(
      distribution: name,
      operatingSystemVersion: '"Windows 11 Pro" 10.0 (Build 26100)',
      wsl: wsl,
      run: (name, command, {bool asRoot = false}) async => _inside(name, command, asRoot: asRoot),
      answers: (machine) async => distributions[machine.distribution]!.daemon,
    ),
    install: install,
    watched: watched,
    told: told,
  );

  /// How the list is read and a distribution called.
  late final wsl = Wsl(
    run: (arguments) async {
      final (:code, :said) = switch (arguments) {
        ['-l', '-q'] => (code: 0, said: distributions.keys.join('\n')),
        ['-l', '--running', '-q'] => (
          code: 0,
          said: [
            for (final MapEntry(:key, :value) in distributions.entries)
              if (value.running) key,
          ].join('\n'),
        ),
        ['-l', '-v'] => (
          code: 0,
          said: [
            '  NAME STATE VERSION',
            for (final MapEntry(:key, :value) in distributions.entries) '  $key Any ${value.version}',
          ].join('\n'),
        ),
        ['--terminate', final name] => _terminate(name),
        ['-d', final name, '--exec', ...final command] => _inside(name, command, asRoot: false),
        _ => (code: 1, said: 'not known: $arguments'),
      };
      if (arguments case ['-d', final name, '--exec', ...final command]
          when command.join(' ') == Lima.accountsQuestion.join(' ')) {
        final it = distributions[name]!;
        it.askedForAccounts?.complete();
        await it.answersAccounts?.future;
      }
      return (code: code, printed: utf8.encode(said));
    },
  );

  ({int code, String said}) _terminate(String name) {
    ran.add('--terminate $name');
    distributions[name]!
      ..running = false
      ..systemd = false;
    return (code: 0, said: '');
  }

  ({int code, String said}) _inside(String name, List<String> command, {required bool asRoot}) {
    final it = distributions[name]!;
    if (!it.running) {
      ran.add('started $name');
      it
        ..running = true
        ..systemd = it._boots;
    }
    final line = command.join(' ');
    ran.add('${asRoot ? 'root' : it.user}@$name $line');
    if (asRoot && line.contains('systemd=true') && line.contains('/etc/wsl.conf')) it._boots = true;
    final (id, version, pretty) = it.system;
    return switch (line) {
      'cat /etc/os-release' => (code: 0, said: 'ID=$id\nVERSION_ID="$version"\nPRETTY_NAME="$pretty"\n'),
      'systemctl is-system-running' => (code: it.systemd ? 0 : 1, said: it.systemd ? 'running\n' : 'offline\n'),
      'porelo --version' => it.porelo ? (code: 0, said: 'porelo 0.6.0\n') : (code: 127, said: 'not found\n'),
      // wsl.exe prints its own warnings behind what the program said.
      'id -un' => (code: 0, said: '${it.user}\nwsl: a warning of its own\n'),
      'uname -m' => (code: 0, said: 'x86_64\n'),
      _ when line == Lima.accountsQuestion.join(' ') => switch (it.accounts) {
        final named? => (
          code: 0,
          said: [
            it.user == 'root' ? '0' : '1000',
            'root:x:0:0:root:/root:/bin/bash',
            for (final (at, name) in named.indexed) '$name:x:${1001 + at}:${1001 + at}::/home/$name:/bin/bash',
          ].join('\n'),
        ),
        null => (code: 1, said: ''),
      },
      _ when command.last == Lima.whetherSetUp => switch (it.porelo ? it.setUp : 'none') {
        final said? => (code: 0, said: '$said\n'),
        null => (code: 1, said: ''),
      },
      _ => (code: 0, said: ''),
    };
  }
}
