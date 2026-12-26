import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_session.dart' show hostArguments;
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' show BroughtIdentity;

import '../support/host_organization.dart' show hostKey;
import '../support/kept_host.dart';

final _brought = BroughtIdentity(sha256: 'ab' * 32, sshHostKey: hostKey);

void main() {
  test('what is kept of an identity comes back as it was, and names no private key', () {
    final record = signedSetup.withIdentity(
      SetupIdentity(offered: true, file: '/home/a/keys.kdbx', older: true, brought: _brought),
    );
    final read = HostUpRecord.fromStored(record.stored)!.identity;
    expect(read.stored, record.identity.stored);
    expect(read.brought!.arguments, _brought.arguments);
    expect('${record.stored}', isNot(contains('PRIVATE')));
  });

  // Harm: the setup installs an identity nobody checked, or asks this computer's vault for a second one.
  test('up is told of a brought identity by its digest and the key it must answer with', () {
    final arguments = hostArguments(signedSetup.withIdentity(SetupIdentity(brought: _brought)), 'orchard');
    expect(arguments, containsAllInOrder(['--identity-sha256', _brought.sha256, '--identity-key', hostKey]));
    expect(arguments, isNot(contains('--identity-stdin')));
    expect(hostArguments(signedSetup, 'orchard'), isNot(contains('--identity-sha256')));
  });

  // Harm: half of what was kept is taken for all of it, and a setup goes on without the check it was made with.
  test('a digest without its key, or a digest that is none, is not read', () {
    final whole = SetupIdentity(brought: _brought).stored;
    expect(() => SetupIdentity.read({...whole}..remove('hostKey')), throwsFormatException);
    expect(() => SetupIdentity.read({...whole, 'sha256': 'ab'}), throwsFormatException);
    expect(() => SetupIdentity.read('kept'), throwsFormatException);
    expect(() => BroughtIdentity.read('{"identity_sha256":"${'ab' * 32}"}'), throwsFormatException);
    expect(BroughtIdentity.read(_brought.line).arguments, _brought.arguments);
  });
}
