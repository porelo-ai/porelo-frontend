import 'dart:convert';

import 'package:porelo_contracts_daemon/setup.dart';

/// Whether and how the person can go on with a machine that was looked at.
enum FoundStanding {
  /// Porelo runs there for the person's account: the machine is only added.
  runs,

  /// Nothing stands in the way of installing Porelo for the person's account.
  installable,

  /// Porelo is installed, and for whom it runs could not be read, so nothing is installed over it.
  notKnown,

  /// Porelo cannot be set up on this system.
  unsupported,

  /// systemd does not run there, which Porelo's daemon needs.
  noSystemd,
}

/// What Porelo's setup script found on a machine, in the words the window shows.
class FoundMachine {
  const FoundMachine._(this.answer, this.login, {required this.answersTheLogin});

  /// Reads what `porelo-setup.sh --inspect` printed, for the person's account [login]. [answersTheLogin] says that a
  /// daemon of that very account listens there. Throws a [FormatException] whose
  /// message a person can read where that is not exactly one answer this window knows.
  factory FoundMachine.read(String printed, {required String login, bool answersTheLogin = false}) {
    try {
      final answer = InspectAnswer.fromJson(jsonDecode(printed));
      if (answer.v == 1) return FoundMachine._(answer, login, answersTheLogin: answersTheLogin);
    } on FormatException {
      // Said below.
    } on BrokenAnswer {
      // Said below.
    }
    throw const FormatException('The machine answered in a form this window does not know, so nothing was installed.');
  }

  /// The answer as it came.
  final InspectAnswer answer;

  /// The person's account there.
  final String login;

  /// Whether a daemon of [login] listens there, which counts whatever the script lists: it names no account at all
  /// where the login may not read the others', and leaves out one without settings and a vault, such as a new one.
  final bool answersTheLogin;

  /// How the person can go on.
  FoundStanding get standing {
    if (answer.porelo != null) {
      if (answersTheLogin) return FoundStanding.runs;
      final accounts = answer.accounts;
      if (accounts == null) return FoundStanding.notKnown;
      if (accounts.any((each) => each.name == login)) return FoundStanding.runs;
    }
    if (!answer.supported) return FoundStanding.unsupported;
    return answer.systemd ? FoundStanding.installable : FoundStanding.noSystemd;
  }

  /// The system and what the machine has. What could not be read is left out, never shown as none.
  String get machineWords => <String>[
    answer.system.name,
    if (answer.processors case final count?) count == 1 ? '1 processor' : '$count processors',
    if (answer.memory case final bytes?) '${_rounded(bytes / _gibibyte)} GB of memory',
    if (answer.freeDisk case final bytes?) '${_rounded(bytes / _gigabyte)} GB free',
  ].join(', ');

  /// What is there of Porelo, a line for each thing: whether it fits what comes next, is to come, or, for null, is not known.
  List<({bool? fits, String words})> get poreloLines {
    if (answer.porelo == null) return const [(fits: false, words: 'No Porelo was found there yet')];
    final accounts = answer.accounts;
    if (accounts == null) {
      if (answersTheLogin) {
        return [
          (fits: true, words: 'Porelo is installed and runs for the account $login'),
          (fits: null, words: 'For which other accounts it runs could not be read'),
        ];
      }
      return const [(fits: null, words: 'Porelo is installed. For which accounts it runs could not be read.')];
    }
    final own = accounts.where((each) => each.name == login).firstOrNull;
    if (own == null && !answersTheLogin) {
      final others = accounts.map((each) => each.name).join(', ');
      return [
        (
          fits: false,
          words: others.isEmpty
              ? 'Porelo is installed, and runs for no account yet'
              : 'Porelo is installed and runs for $others, not for $login yet',
        ),
      ];
    }
    return [
      (fits: true, words: 'Porelo is installed and runs for the account $login'),
      switch (own?.vault) {
        true => (fits: true, words: 'Its vault is set up'),
        false => (fits: false, words: 'Its vault is not set up yet'),
        null => (fits: null, words: 'Whether its vault is set up could not be read'),
      },
    ];
  }

  // Memory is told in powers of two, a disk in powers of ten, as both are sold.
  static const _gibibyte = 1024 * 1024 * 1024;
  static const _gigabyte = 1000 * 1000 * 1000;

  static String _rounded(double size) => size < 10 ? size.toStringAsFixed(1).replaceFirst('.0', '') : '${size.round()}';
}
