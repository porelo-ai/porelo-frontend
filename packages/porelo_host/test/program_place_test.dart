import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

void main() {
  group('on a Mac', () {
    const program = '/Applications/KeePassXC.app/Contents/MacOS/keepassxc-cli';

    /// Looks at the way to [program] with stat's lines for its six steps, as this account 501.
    Future<void> check(List<String> steps, {String lists = '', Map<String, String> groups = const {}}) => ProgramPlace(
      program,
      system: 'macos',
      run: (executable, arguments) async => ProcessResult(0, 0, switch ((executable, arguments)) {
        ('/usr/bin/stat', ['-f', '%p %u %g', ...]) => '${steps.join('\n')}\n',
        ('/usr/bin/id', ['-u']) => '501\n',
        ('/usr/bin/id', ['-u', final name]) => '${const {'root': 0, 'anna': 501, 'berta': 502, 'guest': 201}[name]}\n',
        ('/usr/bin/id', ['-G', final account]) => '${groups[account] ?? '20'}\n',
        ('/bin/ls', ['-lde', ...]) => lists,
        _ => throw StateError('$executable $arguments'),
      }, ''),
    ).check();

    const usual = ['40755 0 0', '40775 0 80', '40755 501 80', '40755 501 80', '40755 501 80', '100755 501 80'];

    List<String> usualBut(int step, String said) => [...usual]..[step] = said;

    // Harm: KeePassXC as every Mac installs it is refused, so the token can only be typed.
    test('an app put into /Applications by this account or another administrator is taken', () async {
      await check(
        usual,
        lists: 'drwxrwxr-x+ 40 root admin 1280 Dec 1 10:00 /Applications\n 0: group:everyone deny delete\n',
      );
      await check(usualBut(2, '40755 502 80'), groups: {'502': '20 80'});
    });

    // Harm: KeePassXC on a Mac whose access lists name its own owner or administrators is refused.
    test('access lists that let only the owner and the administrators write are taken', () async {
      await check(
        usual,
        lists:
            'drwxrwxr-x+ 40 root admin 1280 Dec 1 10:00 /Applications\n'
            ' 0: group:admin allow add_file,add_subdirectory,delete_child\n'
            'drwxr-xr-x+ 3 anna admin 96 Dec 1 10:00 /Applications/KeePassXC.app\n'
            ' 0: user:anna inherited allow write,append,delete\n 1: user:root allow write\n'
            ' 2: user:berta allow write\n 3: group:everyone allow list,search\n',
        groups: {'502': '20 80'},
      );
    });

    for (final (what, steps, lists) in [
      ('of an account that is no administrator', usualBut(2, '40755 502 20'), ''),
      ('that its group may write', usualBut(2, '40775 501 80'), ''),
      ('that everybody may write', usualBut(1, '40777 0 80'), ''),
      ('in an /Applications of another group', usualBut(1, '40775 0 20'), ''),
      ('that is a link', usualBut(5, '120755 501 80'), ''),
      ('that an access list opens', usual, ' 0: user:guest allow write,append\n'),
      (
        'below /Applications that an access list opens to a group',
        usual,
        'drwxr-xr-x+ 3 anna admin 96 Dec 1 10:00 /Applications/KeePassXC.app\n 0: group:admin allow write\n',
      ),
      (
        'that an access list opens to an entry with no readable name',
        usual,
        'drwxrwxr-x+ 40 root admin 1280 Dec 1 10:00 /Applications\n 0: AAAA-0C allow write\n',
      ),
      ('that stat does not name', usual.sublist(1), ''),
    ]) {
      // Harm: the master password is typed into a program another account of this Mac could have put there.
      test('a step $what is refused', () => expectLater(check(steps, lists: lists), throwsA(isA<ProgramRefused>())));
    }
  });

  group('on Windows', () {
    const installer = 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464';
    const usual =
        'O:${installer}D:PAI(A;;FA;;;$installer)(A;CIIO;GA;;;$installer)(A;;0x1301bf;;;SY)(A;OICIIO;GA;;;SY)'
        '(A;;0x1301bf;;;BA)(A;OICIIO;GA;;;BA)(A;;0x1200a9;;;BU)(A;OICIIO;GXGR;;;BU)(A;OICIIO;GA;;;CO)'
        '(A;;0x1200a9;;;AC)(A;OICIIO;GXGR;;;AC)';

    // Harm: KeePassXC in the program folder as Windows sets it up is refused.
    test('the program folder as Windows sets it up is taken', () {
      expect(foreignWindowsWriter(usual), isNull);
      expect(foreignWindowsWriter('O:BAD:AI(A;ID;FA;;;SY)(A;ID;FA;;;BA)(A;ID;0x1200a9;;;BU)'), isNull);
    });

    for (final (what, sddl) in [
      ('users may add files to', '$usual(A;;0x2;;;BU)'),
      ('users may change by name of the right', '$usual(A;;DCLCRP;;;BU)'),
      ('everybody may do all with', '$usual(A;OICI;GA;;;WD)'),
      ('users may delete from under a condition', '$usual(XA;;DT;;;BU;(@User.Title=="PM" && (Member_of {BA})))'),
      ('a right not known opens', '$usual(A;;ZZ;;;BU)'),
      ('another account owns', 'O:S-1-5-21-1-2-3-1001D:PAI(A;;FA;;;SY)'),
      ('no list guards', 'O:SYD:NO_ACCESS_CONTROL'),
      ('Windows says nothing of', ''),
    ]) {
      // Harm: the master password is typed into a program another account of this computer could have put there.
      test('a place $what is refused', () => expect(foreignWindowsWriter(sddl), isNotNull));
    }
  });
}
