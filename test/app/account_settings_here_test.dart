import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/account_settings_here.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';

void main() {
  tearDown(() => machineSettings.forget(machineLimits.local ?? Machine.local().name));

  Future<List<String>> read(Ran answer) async {
    final asked = <String>[];
    await readAccountSettingsHere(
      run: (program, arguments, {inDirectory, environment = const {}, input}) async {
        asked.add([program, ...arguments].join(' '));
        return answer;
      },
    );
    return asked;
  }

  String settings({Object certificateDays = 5}) =>
      '{"certificateDays":$certificateDays,"cardDays":30,"renewNoticeDays":7,"askedAboutDays":90,"keptDays":60,'
      '"checkouts":""}';

  // Harm: on a computer without a Porelo no task's certificate is ever signed.
  test("the account's settings are read through porelo-client and kept as this computer's", () async {
    expect(await read((code: 0, out: settings(), err: '')), ['porelo-client settings --json']);
    expect(machineSettings.of(machineLimits.local ?? Machine.local().name)?.certificateDays, 5);
  });

  // Harm: a limit nobody can read is replaced by one of this program's, or by the last one known.
  test('an unreadable limit leaves none, also where one was read before', () async {
    for (final answer in <Ran>[
      (code: 74, out: '{"reason":"settings-unreadable"}', err: ''),
      (code: 0, out: settings(certificateDays: 0), err: ''),
      (code: 0, out: settings(certificateDays: '"5"'), err: ''),
      (code: 0, out: 'not json', err: ''),
    ]) {
      await read((code: 0, out: settings(), err: ''));
      await read(answer);
      expect(machineSettings.of(machineLimits.local ?? Machine.local().name), isNull, reason: '$answer');
    }
  });

  // Harm: a daemon that answers while the program is asked loses what it gave, and every start is refused again.
  test('what a daemon gave meanwhile stands, also where the program then fails', () async {
    const given = AccountSettings(
      certificateDays: 3,
      cardDays: 30,
      renewNoticeDays: 7,
      askedAboutDays: 90,
      keptDays: 60,
    );
    final here = machineLimits.local ?? Machine.local().name;
    for (final answer in <Ran>[(code: 74, out: '', err: ''), (code: 0, out: settings(), err: '')]) {
      machineSettings.forget(here);
      await readAccountSettingsHere(
        run: (program, arguments, {inDirectory, environment = const {}, input}) async {
          machineSettings.keep(here, given);
          return answer;
        },
      );
      expect(machineSettings.of(here), given, reason: '$answer');
    }
  });
}
