import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/task_care.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;

import '../support/said.dart';

/// A field of another type refuses the answer it stands in, by its place, and is never read as one that was not said.
void main() {
  test('a repository of default whose source or remote is not a string is not read', () {
    for (final wrong in <Map<String, Object?>>[
      {'source': 1},
      {'remote': true},
    ]) {
      expect(
        () => said(contract.DefaultRepository.fromJson, {'name': 'app', 'upstream': 'u', ...wrong}),
        throwsA(isA<BrokenAnswer>().having((broken) => broken.place, 'place', wrong.keys.single)),
      );
    }
  });

  test('a refresh whose moved branches are not a map is never read as having moved none', () {
    expect(
      () => said(contract.RefreshTaskAnswer.fromJson, <String, dynamic>{'outcome': 'MOVED', 'moved': <Object>[]}),
      throwsA(isA<BrokenAnswer>().having((broken) => broken.place, 'place', 'moved')),
    );
  });
}
