import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

void main() {
  Map<String, dynamic> reply([Object? flow]) => <String, dynamic>{
    'name': 'an-agent',
    'label': 'An Agent',
    'binary': 'an-agent',
    'version': '1',
    'from': '/usr/bin/an-agent',
    'allowedDomains': <String>[],
    'canLogIn': true,
    'loginCommand': <String>['porelo', 'vault', 'login', 'an-agent'],
    'loginFlow': ?flow,
  };

  // Harm: a flow guessed from a missing or unknown value promises a way the host does not offer.
  test('the flow a definition names is read, and a missing or unknown one is none', () {
    expect(Agent.from(said(contract.Agent.fromJson, reply('paste-code'))).loginFlow, LoginFlow.pasteCode);
    expect(Agent.from(said(contract.Agent.fromJson, reply('device-code'))).loginFlow, LoginFlow.deviceCode);
    expect(Agent.from(said(contract.Agent.fromJson, reply('loopback'))).loginFlow, LoginFlow.loopback);
    expect(Agent.from(said(contract.Agent.fromJson, reply())).loginFlow, isNull);
    expect(Agent.from(said(contract.Agent.fromJson, reply('qr-code'))).loginFlow, isNull);
    expect(() => said(contract.Agent.fromJson, reply(7)), throwsA(isA<BrokenAnswer>()));
  });

  // Harm: reading the flow changes what is run on the machine.
  test('the login command stays as the machine named it whatever the flow', () {
    for (final flow in <Object?>['paste-code', 'device-code', 'loopback', null, 'qr-code']) {
      expect(Agent.from(said(contract.Agent.fromJson, reply(flow))).loginCommand, <String>[
        'porelo',
        'vault',
        'login',
        'an-agent',
      ]);
    }
  });
}
