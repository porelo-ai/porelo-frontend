import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'account_setup.dart';
import 'connections.dart';
import 'machine_setup.dart';
import 'machines.dart';
import 'setup_work.dart';
import 'tresorit_installer.dart';

/// The person's own Tresorit drive in the account that runs their work on a machine: installed there, signed in to in
/// a terminal, and one tresor synced into that account's home.
class DriveSetup extends SetupWork {
  /// Constructor taking the [machine], reached as [workUser] through the `Host` entry [alias].
  DriveSetup({
    required this.machine,
    required this.alias,
    required this.workUser,
    required this.setup,
    this.download,
    this.installerPin = TresoritInstaller.caSha256,
  });

  /// The machine the drive is for.
  final Machine machine;

  /// The `Host` entry it is reached through.
  final String alias;

  /// The account that runs work there.
  final String workUser;

  /// Runs the commands there.
  final MachineSetup setup;

  /// Tresorit's client of the work user, by its path in that user's home.
  static const _client = r'"$HOME/.local/share/tresorit/tresorit-cli"';

  /// Fetches Tresorit's installer; injected in tests, otherwise over https from [TresoritInstaller.url].
  final Future<Uint8List> Function(Uri url)? download;

  /// The fingerprint of the CA Tresorit's installer must be signed under; another only in tests.
  final String installerPin;

  /// Whether Tresorit's client was installed for the work user, checked before it ran.
  bool installed = false;

  /// Who the work user's client is signed in as, once it said; null before it was asked or while it is not.
  String? signedInAs;

  /// The tresor synced into the work user's home, once it is.
  String? synced;

  /// The tresor the person names, and where in the work user's home it syncs.
  String tresor = '';

  /// The folder [tresor] syncs into, below the work user's home.
  String get folder => 'Tresorit/${tresor.trim()}';

  /// A tresor's name as it may reach the machine's shell: letters, digits, spaces and `._-` only.
  static bool isTresorName(String name) => RegExp(r'^[A-Za-z0-9][A-Za-z0-9 ._-]{0,63}$').hasMatch(name.trim());

  /// Whether the machine was asked if the client is there: until then nothing offers to install it.
  bool looked = false;

  /// Asks the machine whether the work user has Tresorit's client already, and then who it is signed in as.
  Future<void> look() async {
    await during('Asking whether Tresorit is there already…', () async {
      final there = await setup.asUser(alias, 'if test -x $_client; then echo there; else echo missing; fi');
      installed = switch ((there.exitCode, '${there.stdout}'.trim())) {
        (0, 'there') => true,
        (0, 'missing') => false,
        _ => throw MachineSetupFailed('The machine did not say whether Tresorit is there: ${both(there)}'),
      };
      looked = true;
      return null;
    });
    if (looked && installed) await checkLogin();
  }

  /// Installs Tresorit's client for the work user, and only once its installer passed its check there.
  ///
  /// This desktop fetches the installer and finds the pinned CA in its chain; the machine's `openssl`, as the work
  /// user, checks the rest ([TresoritInstaller.checkScript]) before any byte of it runs. The daemon then runs as that
  /// user's own unit, which its linger keeps up without a login.
  Future<void> install() => during('Installing Tresorit for $workUser…', () async {
    showProgress("Fetching Tresorit's installer", done: 0);
    final fetch = download ?? _fetchOverHttps;
    final TresoritInstaller installer;
    try {
      installer = TresoritInstaller.read(await fetch(Uri.parse(TresoritInstaller.url)), pinned: installerPin);
    } on FormatException catch (refused) {
      throw MachineSetupFailed("Tresorit's installer was not taken: ${refused.message} Nothing was sent.");
    }
    final sending = 'Sending it to $workUser on the machine';
    showProgress(sending, done: 0, total: installer.bytes.length);
    final made = await setup.asUser(
      alias,
      r'umask 077 && /usr/bin/mkdir -p "$HOME/.cache" && /usr/bin/mktemp -d "$HOME/.cache/porelo-tresorit.XXXXXX"',
    );
    final sentTo = '${made.stdout}'.trim();
    if (made.exitCode != 0 || !RegExp(r'^/[A-Za-z0-9._/-]+$').hasMatch(sentTo)) {
      throw MachineSetupFailed('No folder for the installer could be made as $workUser: ${both(made)}');
    }
    for (final (name, bytes) in <(String, List<int>)>[
      ('installer.run', installer.bytes),
      ('signature.bin', installer.signature),
      ('signing.pem', utf8.encode(installer.signing)),
      ('ca.pem', utf8.encode(installer.ca)),
    ]) {
      final sent = await setup.sendToUser(
        alias,
        '$sentTo/$name',
        bytes,
        onProgress: name == 'installer.run'
            ? (done) => showProgress(sending, done: done, total: installer.bytes.length)
            : null,
      );
      if (sent.exitCode != 0) {
        await setup.asUser(alias, '/usr/bin/rm -rf -- ${quoteForAShell(sentTo)}');
        throw MachineSetupFailed('The installer could not be sent to $workUser: ${both(sent)}');
      }
    }
    showProgress('Checking its signature on the machine');
    var installing = false;
    final checked = await setup.asUserLive(
      alias,
      '/bin/bash -c ${quoteForAShell(TresoritInstaller.checkScript(sentTo))}',
      (line) {
        if (line == TresoritInstaller.installingLine) {
          installing = true;
          showProgress('Installing and starting it');
        }
      },
    );
    if (checked.exitCode != 0) {
      // The script removes the folder on every ending of its own; this one is for an ssh that never ran it.
      await setup.asUser(alias, '/usr/bin/rm -rf -- ${quoteForAShell(sentTo)}');
      final detail = both(checked).split('\n').where((line) => line != TresoritInstaller.installingLine).join('\n');
      throw MachineSetupFailed(
        installing
            ? "Tresorit's installer failed on the machine: $detail"
            : "Tresorit's installer did not pass its check on the machine, so nothing of it ran: $detail",
      );
    }
    showProgress('Installing and starting it');
    final units = await setup.asUser(alias, r'/usr/bin/mkdir -p "$HOME/.config/systemd/user"');
    if (units.exitCode != 0) throw MachineSetupFailed('No folder for its user unit: ${both(units)}');
    final unit = await setup.sendToUser(alias, r'.config/systemd/user/tresorit-daemon.service', utf8.encode(_unit));
    final started = unit.exitCode != 0
        ? unit
        : await setup.asUser(
            alias,
            '/usr/bin/systemctl --user daemon-reload && /usr/bin/systemctl --user enable --now tresorit-daemon.service',
          );
    if (started.exitCode != 0) {
      throw MachineSetupFailed("Tresorit's daemon did not start as $workUser: ${both(started)}");
    }
    installed = true;
    return "Tresorit's client is installed for $workUser, from an installer its signature vouched for, and runs.";
  }, namePhase: true);

  // Forking: tresorit-cli starts the daemon in a session of its own and stops it again.
  static const _unit = '''[Unit]
Description=Tresorit's daemon, syncing this user's own tresor

[Service]
Type=forking
ExecStart=%h/.local/share/tresorit/tresorit-cli start
ExecStop=%h/.local/share/tresorit/tresorit-cli stop
Restart=on-failure
RestartSec=10

[Install]
WantedBy=default.target
''';

  Future<Uint8List> _fetchOverHttps(Uri url) async {
    final client = HttpClient();
    try {
      final response = await (await client.getUrl(url)).close();
      if (response.statusCode != 200) {
        throw MachineSetupFailed('Tresorit answered ${response.statusCode} for its installer.');
      }
      final bytes = BytesBuilder(copy: false);
      final total = response.contentLength < 0 ? null : response.contentLength;
      showProgress("Fetching Tresorit's installer", done: 0, total: total);
      await response.forEach((chunk) {
        bytes.add(chunk);
        showProgress("Fetching Tresorit's installer", done: bytes.length, total: total);
      });
      return bytes.takeBytes();
    } on SocketException catch (lost) {
      throw MachineSetupFailed("Tresorit's installer could not be fetched: ${lost.message}");
    } finally {
      client.close();
    }
  }

  /// The command the person signs the work user's client in with, in a terminal: Tresorit's own login, which asks the
  /// password without echo and then the one-time code; nothing of it passes through this program.
  ///
  /// The e-mail is refused unless it is a plain address, as the host's stop refuses one: it reaches a shell there.
  static bool isEmail(String email) =>
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$').hasMatch(email.trim());

  /// [loginCommand]'s command, for [email] as [isEmail] takes it.
  List<String> loginCommand(String email) => !isEmail(email)
      ? throw const FormatException('Enter a plain Tresorit e-mail address with no spaces, quotes or shell characters.')
      : <String>[
          openSsh('ssh'),
          ...withoutFarewell,
          '-t',
          alias,
          inTheLoginShell('$_client login --email ${quoteForAShell(email.trim())} --password-on-stdin'),
        ];

  /// Asks the work user's client who it is signed in as. **Never read out of the terminal.**
  Future<void> checkLogin() => during('Asking Tresorit who is signed in…', () async {
    final status = await setup.asUser(alias, '$_client -p status');
    final line = '${status.stdout}'.split('\n').where((each) => each.startsWith('Logged in as:\t')).firstOrNull;
    final who = line?.substring('Logged in as:\t'.length).trim();
    signedInAs = status.exitCode == 0 && who != null && who.isNotEmpty && who != '-' ? who : null;
    return signedInAs == null
        ? 'Tresorit is not signed in yet. Open the terminal again.'
        : 'Tresorit is signed in as $signedInAs.';
  });

  /// Syncs [tresor] into [folder] of the work user's home.
  Future<void> sync() => during('Syncing ${tresor.trim()}…', () async {
    if (!isTresorName(tresor)) {
      throw const MachineSetupFailed('A tresor\'s name holds letters, digits, spaces and "._-" only here.');
    }
    final begun = await setup.asUser(
      alias,
      '$_client sync --start ${quoteForAShell(tresor.trim())} --path "\$HOME"/${quoteForAShell(folder)}',
    );
    if (begun.exitCode != 0) throw MachineSetupFailed('Tresorit did not sync ${tresor.trim()}: ${both(begun)}');
    synced = tresor.trim();
    return '${tresor.trim()} syncs into ~/$folder for $workUser alone.';
  });
}
