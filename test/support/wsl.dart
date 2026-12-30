import 'dart:convert';

import 'package:porelo_frontend/src/app/lima.dart' show Lima;
import 'package:porelo_frontend/src/app/wsl.dart';

/// A `wsl.exe` with the distributions a test gives it, which says what the real one says and keeps every call.
class FakeWsl {
  /// The distributions by name, the first the default, each with whether it runs.
  Map<String, bool> distributions = {'Ubuntu': true};

  /// The account each distribution runs programs as by itself.
  String ownUser = 'root';

  /// The ordinary accounts of every distribution, with their uids.
  Map<String, int> accounts = {'journey': 1000};

  /// What Porelo's setup question is answered in an account: `none`, `installed`, `set up`, or null for no answer.
  Map<String, String?> porelo = {'root': 'installed', 'journey': 'set up'};

  /// Called once the accounts were read, for a test that changes something right then.
  void Function()? onAccountsRead;

  /// Every call into a distribution, in order: its name, the account asked for, and the program.
  final inside = <({String distribution, String account, List<String> command})>[];

  /// The accounts Porelo's setup was asked about.
  Iterable<String> get lookedInto =>
      inside.where((each) => each.command.last == Lima.whetherSetUp).map((each) => each.account);

  /// The [Wsl] over it.
  Wsl get wsl => Wsl(run: run);

  /// Answers one call of `wsl.exe`.
  Future<({int code, List<int> printed})> run(List<String> arguments) async {
    ({int code, List<int> printed}) said(int code, String text) => (code: code, printed: utf8.encode(text));
    switch (arguments.join(' ')) {
      case '-l -q':
        return said(0, distributions.keys.join('\n'));
      case '-l --running -q':
        return said(
          0,
          [
            for (final each in distributions.entries)
              if (each.value) each.key,
          ].join('\n'),
        );
      case '-l -v':
        final first = distributions.keys.firstOrNull;
        return said(
          0,
          [
            '  NAME  STATE  VERSION',
            for (final each in distributions.keys) '${each == first ? '*' : ' '} $each  X  2',
          ].join('\n'),
        );
    }
    final exec = arguments.indexOf('--exec');
    final asked = arguments.indexOf('-u');
    final account = asked > 0 && asked < exec ? arguments[asked + 1] : ownUser;
    final command = arguments.sublist(exec + 1);
    inside.add((distribution: arguments[1], account: account, command: command));
    // What a call into one that is stopped does.
    distributions[arguments[1]] = true;
    if (account != 'root' && !accounts.containsKey(account)) return said(-1, 'Wsl/WSL_E_USER_NOT_FOUND');
    if (command.last == Lima.whetherSetUp) {
      final has = porelo[account];
      return has == null ? said(1, '') : said(0, '$has\n');
    }
    final uid = account == 'root' ? 0 : accounts[account]!;
    if (command.join(' ') == Lima.accountsQuestion.join(' ')) {
      onAccountsRead?.call();
      return said(
        0,
        [
          '$uid',
          'root:x:0:0:root:/root:/bin/bash',
          'daemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin',
          for (final each in accounts.entries) '${each.key}:x:${each.value}:${each.value}::/home/${each.key}:/bin/bash',
        ].join('\n'),
      );
    }
    if (command.join(' ') == 'id -un') return said(0, '$account\n');
    if (command.join(' ') == 'id -u') return said(0, '$uid\n');
    return said(0, '');
  }
}
