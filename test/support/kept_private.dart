import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';

/// The desk of the system the test runs on, with its cache under [root] and the opener [openAndWait]: on Windows a
/// [WindowsDesk], so the real `icacls` keeps a copy and [expectTheOwnersAlone] reads what it kept.
Desk deskUnder(Directory root, {required OpenAndWait openAndWait}) => Platform.isWindows
    ? WindowsDesk(
        <String, String>{'LOCALAPPDATA': root.path, 'USERNAME': Platform.environment['USERNAME'] ?? ''},
        run: (executable, arguments) async => Process.runSync(executable, arguments),
        openAndWait: openAndWait,
      )
    : LinuxDesk(
        <String, String>{'HOME': root.path, 'XDG_CACHE_HOME': root.path},
        run: (executable, arguments) async => Process.runSync(executable, arguments),
        openAndWait: openAndWait,
      );

/// Expects [entity] to be this account's alone: on Linux by its [mode], on Windows by an ACL cut from inheritance that
/// names nobody but the account, SYSTEM and Administrators. Runs its programs synchronously, so it also works on a
/// widget test's fake clock.
void expectTheOwnersAlone(FileSystemEntity entity, {required int mode}) {
  if (!Platform.isWindows) {
    expect(entity.statSync().mode & 0x1ff, mode, reason: '${entity.path} is this account\'s alone');
    return;
  }
  final who = Process.runSync('whoami', ['/user', '/fo', 'csv', '/nh']);
  final me = RegExp(r'"(S-1-[0-9-]+)"').firstMatch('${who.stdout}')?.group(1);
  expect(me, isNotNull, reason: 'whoami names the current account: ${who.stdout} ${who.stderr}');
  final saved = File('${entity.path}.acl');
  try {
    final save = Process.runSync('icacls', [entity.path, '/save', saved.path]);
    expect(save.exitCode, 0, reason: 'icacls saves the ACL of ${entity.path}: ${save.stdout} ${save.stderr}');
    // icacls saves its name and its SDDL in UTF-16LE.
    final bytes = saved.readAsBytesSync();
    final sddl = String.fromCharCodes([
      for (var at = 0; at + 1 < bytes.length; at += 2) bytes[at] | bytes[at + 1] << 8,
    ]);
    expect(foreignToWindowsPin(sddl, me!), isEmpty, reason: 'the ACL of ${entity.path}, for $me: $sddl');
  } finally {
    if (saved.existsSync()) saved.deleteSync();
  }
}

/// SYSTEM and the Administrators group, who can take any file of the account anyway.
const _windowsAboveTheAccount = {'SY', 'S-1-5-18', 'BA', 'S-1-5-32-544'};

/// What in a Windows ACL, as `icacls /save` writes its SDDL, lets anyone but the account [me] at a file: inheritance not
/// cut, inherited rules, and rules for any other account, such as Users or Everyone. `LA` is the machine's own
/// Administrator account, so it is [me] where [me] is that account.
List<String> foreignToWindowsPin(String sddl, String me) {
  final dacl = RegExp(r'D:([A-Z]*)((?:\([^)]*\))*)').firstMatch(sddl);
  if (dacl == null) return ['no DACL read'];
  final rules = [for (final each in RegExp(r'\(([^)]*)\)').allMatches(dacl.group(2)!)) each.group(1)!.split(';')];
  bool isMe(String sid) => sid == me || (sid == 'LA' && me.endsWith('-500'));
  return [
    if (!dacl.group(1)!.contains('P')) 'inheritance not cut',
    if (!rules.any((rule) => rule.length > 5 && rule[0] == 'A' && isMe(rule[5]))) 'no rule for the current account',
    for (final rule in rules)
      if (rule.length < 6)
        'unreadable rule: ${rule.join(';')}'
      else if (rule[1].contains('ID'))
        'inherited: ${rule[5]}'
      else if (!isMe(rule[5]) && !_windowsAboveTheAccount.contains(rule[5]))
        'another account: ${rule[5]}',
  ];
}
