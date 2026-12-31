import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/lima.dart' show Lima;
import 'package:porelo_frontend/src/app/wsl_answers.dart';

import '../support/wsl_stand_in.dart';

/// What *Add a machine* says of a WSL distribution that starts with root.
void main() {
  Future<({WslAnswers wsl, WslStandIn windows})> answersFor(Map<String, DistributionStandIn> distributions) async {
    final windows = WslStandIn(distributions);
    final wsl = WslAnswers(windows.way((_, {required distribution, required login}) => throw StateError('no install')));
    addTearDown(wsl.dispose);
    await wsl.look();
    return (wsl: wsl, windows: windows);
  }

  DistributionStandIn root({List<String>? accounts, bool porelo = true, String? setUp = 'installed'}) =>
      DistributionStandIn(porelo: porelo, user: 'root', setUp: setUp, accounts: accounts);

  // Harm: a person who can use an account that is there is told to make one, and changes WSL's default for nothing.
  test('with another account there, only that one is offered', () async {
    final (:wsl, :windows) = await answersFor({
      'Ubuntu': root(accounts: ['journey']),
    });
    expect(await wsl.goOn(), isFalse);
    expect(wsl.elsewhere, (vm: 'Ubuntu', account: 'root'));
    expect(wsl.whyNoUser, isNull);
    expect(wsl.refused, isTrue, reason: 'nothing is set up for root');
    final looks = windows.ran.where((each) => each.endsWith(Lima.whetherSetUp));
    expect(looks, [startsWith('root@Ubuntu')], reason: 'no other account is looked into');
    expect(windows.changing, isEmpty);
  });

  // Harm: a person without a second account, or whose accounts did not read, is not told how to get on.
  test('the advice stays where no other account is known to be there', () async {
    for (final (why, distribution, elsewhere) in [
      ('none there', root(accounts: []), true),
      ('not read', root(), true),
      ('no Porelo in it', root(accounts: ['journey'], porelo: false), false),
      ('did not say', root(accounts: ['journey'], setUp: null), false),
      ('set up for root', root(accounts: ['journey'], setUp: 'set up'), false),
    ]) {
      final (:wsl, windows: _) = await answersFor({'Ubuntu': distribution});
      expect(await wsl.goOn(), isFalse, reason: why);
      expect(wsl.whyNoUser, contains('/etc/wsl.conf'), reason: why);
      expect(wsl.elsewhere != null, elsewhere, reason: why);
    }
  });

  // Harm: what was read of one distribution hides the advice for the next, or for the same one after a change.
  test('what one distribution named counts for it alone, and until it is looked at again', () async {
    final first = root(accounts: ['journey']);
    final (:wsl, windows: _) = await answersFor({'Ubuntu': first, 'Debian': root(accounts: [])});
    wsl.choose('Ubuntu');
    await wsl.lookAtIt();
    expect(wsl.whyNoUser, isNull);
    first.holdAccounts();
    final left = wsl.lookAtIt();
    await first.askedForAccounts!.future;
    wsl.choose('Debian');
    await wsl.lookAtIt();
    first.answersAccounts!.complete();
    await left;
    expect(wsl.whyNoUser, contains('restart Debian'));
    wsl.choose('Ubuntu');
    first
      ..askedForAccounts = null
      ..answersAccounts = null
      ..accounts = [];
    await wsl.lookAtIt();
    expect(wsl.whyNoUser, contains('restart Ubuntu'));
  });
}
