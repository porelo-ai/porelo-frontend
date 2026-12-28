import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'quiet_after_dispose.dart';

/// The fingerprint of the key Porelo's package repository is signed with. **Carried here**, so a key
/// that arrives from the repository is checked against what this build was given, not against
/// itself: a key change needs a new version of the interface.
const poreloKeyFingerprint = 'BF27A2FA637F505CAFBE431768D19D175D904415';

/// Where the repository's key and packages are.
const poreloKeyAddress = 'https://fuinorg.jfrog.io/artifactory/api/security/keypair/porelo-packages/public';

/// Porelo's Debian package repository, with `releases` and `snapshots`.
const poreloDebRepository = 'https://fuinorg.jfrog.io/artifactory/porelo-dist-deb';

/// Porelo's RPM package repository, with `releases` and `snapshots`.
const poreloRpmRepository = 'https://fuinorg.jfrog.io/artifactory/porelo-dist-rpm';

/// The agents offered when Porelo is set up, as their packages are named. **None is chosen in
/// advance**: which agent somebody works with is theirs to say.
const poreloAgents = <({String package, String name})>[
  (package: 'porelo-agent-claude', name: 'Claude Code'),
  (package: 'porelo-agent-pi', name: 'Pi'),
  (package: 'porelo-agent-omp', name: 'Oh My Pi'),
  (package: 'porelo-agent-codex', name: 'Codex'),
  (package: 'porelo-agent-agy', name: 'Antigravity'),
];

/// The system a distribution says it is, from its `/etc/os-release`.
class OsRelease {
  /// Constructor taking each field as `/etc/os-release` names it.
  const OsRelease({required this.id, required this.version, required this.name});

  /// Read from `/etc/os-release`'s text: `ID`, `VERSION_ID` and `PRETTY_NAME`.
  factory OsRelease.parse(String text) {
    final values = <String, String>{};
    for (final line in const LineSplitter().convert(text)) {
      final at = line.indexOf('=');
      if (at <= 0) continue;
      var value = line.substring(at + 1).trim();
      if (value.length >= 2 && (value.startsWith('"') || value.startsWith("'"))) {
        value = value.substring(1, value.length - 1);
      }
      values[line.substring(0, at).trim()] = value;
    }
    return OsRelease(
      id: values['ID'] ?? '',
      version: values['VERSION_ID'] ?? '',
      name: values['PRETTY_NAME'] ?? values['NAME'] ?? 'an unknown system',
    );
  }

  /// `ID`: `ubuntu`, `debian`, `fedora`.
  final String id;

  /// `VERSION_ID`: `26.04`, `13`, `43`.
  final String version;

  /// `PRETTY_NAME`, as a person reads it.
  final String name;

  /// Whether Porelo supports it: Ubuntu 26.04 or later, Debian 13, Fedora 43 or 44.
  bool get supported => switch (id) {
    'ubuntu' => _atLeast(version, 26, 4),
    'debian' => version == '13',
    'fedora' => version == '43' || version == '44',
    _ => false,
  };

  /// Whether its packages come through `apt`; `dnf` else.
  bool get usesApt => id == 'ubuntu' || id == 'debian';

  static bool _atLeast(String version, int major, int minor) {
    final parts = version.split('.');
    final a = int.tryParse(parts.first) ?? 0;
    final b = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return a > major || (a == major && b >= minor);
  }
}

/// The lines that set Porelo up in a distribution, each shown before anything runs.
class SetupLine {
  /// Constructor taking what runs, whether as root, and what for.
  const SetupLine(this.command, {required this.asRoot, required this.why});

  /// What runs, as the program and its arguments; shown joined.
  final List<String> command;

  /// Whether it runs as root, after the person said yes to it.
  final bool asRoot;

  /// What it is for, in words.
  final String why;

  /// The line as a person would type it in the distribution: a line for the shell as root is shown
  /// as `sudo sh -c '…'`, since a redirection after a bare `sudo` would be the person's own.
  String get shown {
    final shell = command.length == 3 && command[0] == 'sh' && command[1] == '-c';
    if (!asRoot) return shell ? command[2] : command.map(_quoted).join(' ');
    return shell ? "sudo sh -c '${command[2].replaceAll("'", r"'\''")}'" : 'sudo ${command.map(_quoted).join(' ')}';
  }

  // Shown as it can be typed: a word a shell would take apart stands in quotes.
  static String _quoted(String word) =>
      RegExp(r'^[A-Za-z0-9_@%+=:,./-]+$').hasMatch(word) ? word : quoteForAShell(word);
}

/// What setting Porelo up in a Linux system of this computer shares, a WSL distribution or a Lima VM: the lines, the
/// check of the key and the run, so one setup never drifts from the other.
///
/// **Nothing runs as root but the lines a person said yes to, after they were shown**, and every one of them is
/// recorded with what it answered.
abstract class PoreloSetup extends ChangeNotifier with QuietAfterDispose {
  /// Runs [command] in the system, as its user or as root, and answers its exit code and what it printed. One that
  /// tells [onSaid] each line as it comes says there all it printed.
  @protected
  Future<({int code, String said})> runLine(
    List<String> command, {
    required bool asRoot,
    void Function(String words)? onSaid,
  });

  /// Records a line that ran as root or as the user, with what it answered: the operations record.
  void Function(String line, String said)? get record;

  /// What the system says it is, once read.
  OsRelease? system;

  /// The agents chosen for the setup. Empty until the person chooses.
  final Set<String> agents = <String>{};

  /// Whether a check or a setup line runs now.
  bool busy = false;

  /// What a setup line answered, line by line, while it runs and after.
  final List<String> said = <String>[];

  /// The setup line that runs now, or null.
  SetupLine? now;

  /// Why the setup stopped, or null.
  String? stopped;

  /// Whether the lines that set Porelo up run now.
  bool settingUp = false;

  /// Whether Porelo is missing there, or silent, and can be set up.
  bool get offersTheSetup;

  /// Why nothing can be set up there any more, asked right before the first line, or null.
  @protected
  Future<String?> whyNotNow() async => null;

  /// Looks what came of a setup whose lines all ended well.
  @protected
  Future<void> checkAfterSetup();

  /// Runs [lines], shown and said yes to, but for the last one, `porelo setup`: it asks for the vault's passphrase, so
  /// [inATerminal] runs it where a person types, and answers its exit code, or null where it was put away before.
  Future<void> setUp(List<SetupLine> lines, {required Future<int?> Function(SetupLine line) inATerminal}) async {
    if (busy || !offersTheSetup) return;
    settingUp = true;
    busy = true;
    notifyListeners();
    try {
      final why = await whyNotNow();
      if (why != null) {
        stopped = why;
        return;
      }
      await runSetup(lines.sublist(0, lines.length - 1));
      if (stopped != null || isDisposed) return;
      final last = lines.last;
      busy = true;
      now = last;
      said.add('\$ ${last.shown}');
      notifyListeners();
      final int? code;
      try {
        code = await inATerminal(last);
      } on Exception catch (failed) {
        stopped = '$failed';
        return;
      }
      record?.call(last.shown, code == null ? 'put away before it ended' : 'exit $code');
      if (code != 0) {
        stopped = code == null ? '"${last.shown}" was put away before it ended.' : '"${last.shown}" ended with $code.';
      }
    } finally {
      settingUp = false;
      busy = false;
      now = null;
      notifyListeners();
    }
    if (stopped != null || isDisposed) return;
    await checkAfterSetup();
  }

  /// Whether no further line starts, asked before each one.
  @protected
  bool get stopsHere => false;

  /// What is said of a fetched key that is not the carried one: [came] is its fingerprint, or null for none.
  @protected
  String wrongKey(String? came) =>
      'The key that came is not the one this interface carries. Expected '
      '$poreloKeyFingerprint, and it came as ${came ?? 'no key at all'}. Nothing was written.';

  /// Whether [runSetup] also reads the fetched key itself, beside the line that checks it for whoever runs the lines.
  @protected
  bool get readsTheKeyItself => true;

  /// The line that compares the fetched key with the carried one, for whoever runs the lines. It prints each fingerprint
  /// that came and fails on any but the carried one.
  // The key is compared only once gpg ended well, and `fpr` follows its `pub` only once the other records are gone: a
  // key's revokers stand between them. A second key in the file makes two lines, which are not the one carried.
  @protected
  SetupLine get keyCheck => const SetupLine(
    <String>[
      'sh',
      '-c',
      r'keys=$(gpg --show-keys --with-colons /tmp/porelo.asc) && '
          r'came=$(printf %s "$keys" | grep -e ^pub: -e ^fpr: | grep -A1 ^pub: | grep ^fpr: | cut -d: -f10) && '
          'test "\$came" = $poreloKeyFingerprint || '
          r'{ echo "Not the key of Porelo: $came"; exit 1; }',
    ],
    asRoot: true,
    why: "Stops here unless the key fetched is Porelo's own.",
  );

  /// The lines that set Porelo up here, for [user], with the agents chosen. Porelo's own
  /// `getting-started.md` says the same for each package manager.
  List<SetupLine> setupLines(String user, {bool snapshots = false}) {
    final release = system;
    final apt = release?.usesApt ?? true;
    final chosen = <String>[
      for (final agent in poreloAgents)
        if (agents.contains(agent.package)) agent.package,
    ];
    return <SetupLine>[
      SetupLine(
        <String>['sh', '-c', 'curl -fsSL $poreloKeyAddress -o /tmp/porelo.asc'],
        asRoot: true,
        why: "Fetches the key Porelo's packages are signed with.",
      ),
      keyCheck,
      if (apt) ...<SetupLine>[
        const SetupLine(
          <String>['gpg', '--dearmor', '--yes', '-o', '/usr/share/keyrings/porelo.gpg', '/tmp/porelo.asc'],
          asRoot: true,
          why: 'Keeps the key where apt reads it, once its fingerprint is checked.',
        ),
        SetupLine(
          <String>[
            'sh',
            '-c',
            'echo "deb [signed-by=/usr/share/keyrings/porelo.gpg] $poreloDebRepository ${snapshots ? 'snapshots' : 'releases'} main" '
                '> /etc/apt/sources.list.d/porelo.list',
          ],
          asRoot: true,
          why: "Adds Porelo's package repository.",
        ),
        SetupLine(
          <String>['sh', '-c', 'apt-get update && apt-get install -y porelo ${chosen.join(' ')}'.trim()],
          asRoot: true,
          why: 'Installs Porelo and the agents chosen.',
        ),
      ] else ...<SetupLine>[
        const SetupLine(
          <String>['install', '-D', '-m', '0644', '/tmp/porelo.asc', '/etc/pki/rpm-gpg/porelo.asc'],
          asRoot: true,
          why: 'Keeps the key where dnf reads it, once its fingerprint is checked.',
        ),
        SetupLine(
          <String>[
            'sh',
            '-c',
            "printf '[porelo]\\nname=Porelo\\nbaseurl=$poreloRpmRepository/${snapshots ? 'snapshots' : 'releases'}\\n"
                "enabled=1\\ngpgcheck=0\\nrepo_gpgcheck=1\\ngpgkey=file:///etc/pki/rpm-gpg/porelo.asc\\n' "
                '> /etc/yum.repos.d/porelo.repo',
          ],
          asRoot: true,
          why: "Adds Porelo's package repository, its index checked against the key.",
        ),
        SetupLine(
          <String>['sh', '-c', 'dnf install -y porelo ${chosen.join(' ')}'.trim()],
          asRoot: true,
          why: 'Installs Porelo and the agents chosen.',
        ),
      ],
      SetupLine(
        <String>['loginctl', 'enable-linger', user],
        asRoot: true,
        why: "Keeps $user's services running when no session is open, Porelo's daemon among them.",
      ),
      const SetupLine(
        <String>['porelo', 'setup'],
        asRoot: false,
        why: 'Sets Porelo up for this user and starts its daemon.',
      ),
    ];
  }

  /// The fingerprint of the key fetched to `/tmp/porelo.asc`, or null where none could be read; a file
  /// holding more than one key is answered as how many, with each fingerprint, which no carried one equals.
  Future<String?> fetchedFingerprint() async {
    final shown = await runLine(const <String>['gpg', '--show-keys', '--with-colons', '/tmp/porelo.asc'], asRoot: true);
    // One primary key's fingerprint per `pub` record: the `fpr` after a `sub` is its own subkey's.
    // A file with a second primary key is not Porelo's key, however the first one reads.
    final primaries = <String>[];
    var afterPrimary = false;
    for (final line in const LineSplitter().convert(shown.said)) {
      if (line.startsWith('pub:')) {
        afterPrimary = true;
      } else if (line.startsWith('sub:')) {
        afterPrimary = false;
      } else if (line.startsWith('fpr:') && afterPrimary) {
        final fields = line.split(':');
        if (fields.length > 9 && fields[9].isNotEmpty) primaries.add(fields[9]);
        afterPrimary = false;
      }
    }
    return _asOne(primaries);
  }

  static String? _asOne(List<String> fingerprints) => switch (fingerprints) {
    [] => null,
    [final only] => only,
    _ => '${fingerprints.length} keys, ${fingerprints.join(', ')}',
  };

  /// Runs the setup [lines] in order, after a yes to exactly them. The key is checked against
  /// [poreloKeyFingerprint] right after it is fetched; a key that does not match stops the setup
  /// before anything else is written. Stops at the first line that fails, saying why.
  Future<void> runSetup(List<SetupLine> lines) async {
    busy = true;
    stopped = null;
    said.clear();
    notifyListeners();
    try {
      for (final line in lines) {
        if (stopsHere) return;
        said.add('\$ ${line.shown}');
        now = line;
        notifyListeners();
        var asItCame = false;
        final answer = await runLine(
          line.command,
          asRoot: line.asRoot,
          onSaid: (words) {
            asItCame = true;
            said.add(words);
            notifyListeners();
          },
        );
        if (!asItCame && answer.said.trim().isNotEmpty) said.add(answer.said.trimRight());
        record?.call(line.shown, answer.said);
        notifyListeners();
        final checks = line.shown == keyCheck.shown;
        if (answer.code != 0) {
          final came = <String>[
            if (checks)
              for (final each in RegExp(r'\b[0-9A-F]{40}\b').allMatches(answer.said)) each[0]!,
          ];
          if (came.isNotEmpty) {
            stopped = wrongKey(_asOne(came));
            return;
          }
          stopped = '"${line.shown}" ended with ${answer.code}. Nothing after it ran.';
          return;
        }
        if (checks && !readsTheKeyItself) said.add('The key is $poreloKeyFingerprint, as expected.');
        if (readsTheKeyItself && line.command.join(' ').contains('-o /tmp/porelo.asc')) {
          final came = await fetchedFingerprint();
          if (came != poreloKeyFingerprint) {
            stopped = wrongKey(came);
            record?.call('check the key', stopped!);
            return;
          }
          said.add('The key is $poreloKeyFingerprint, as expected.');
        }
      }
    } finally {
      busy = false;
      now = null;
      notifyListeners();
    }
  }
}
