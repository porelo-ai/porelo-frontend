import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/core_credentials.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/token_hand_on.dart';
import 'package:porelo_frontend/src/app/vault.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../features/support/world.dart' show FakeBackend;

const _host = 'forge.example.org';
const _name = 'git.token.$_host';
const _repository = 'https://$_host/acme/access.git';
const _read = ['open', 'credentials', 'node', 'keyslots'];
const _credential = Credential(name: _name, type: 'token', characters: 18);
const _missing = Connection(
  id: 'FORGE_TOKEN',
  kind: 'TOKEN',
  match: 'https://$_host/',
  purpose: 'git',
  source: 'ENVIRONMENT',
);

void main() {
  late _ForgeFlow flow;
  setUp(() => flow = _ForgeFlow());
  tearDown(() => flow.forges.dispose());

  // Harm: an untrusted origin sends a token to another forge or reaches the vault before validation.
  for (final origin in [
    'http://$_host',
    'HTTPS://$_host',
    _host,
    'https://$_host/acme',
    'https://user@$_host',
    'https://$_host:8443',
    'https://$_host:443',
    'https://$_host:',
    'https://$_host/?a=b',
    'https://$_host/#x',
    'https://$_host.',
    'https://',
  ]) {
    test('a malformed planning origin is refused before any access: $origin', () async {
      await expectLater(flow.run(planning: true, address: origin), throwsA(isA<OrganizationRefused>()));
      expect(flow.calls, isEmpty);
      expect(flow.backend.declared, isEmpty);
    });
  }

  // Harm: a malformed repository touches a credential or reveals an embedded password.
  for (final address in [
    'https://$_host',
    'https://$_host/acme',
    'ssh://git@$_host',
    'https://user:private-word@$_host/acme/access.git',
  ]) {
    test('a malformed repository is refused before access: ${address.contains('@') ? 'login' : address}', () async {
      await expectLater(
        flow.run(address: address),
        throwsA(
          isA<OrganizationRefused>().having((e) => e.words, 'no embedded password', isNot(contains('private-word'))),
        ),
      );
      expect(flow.calls, isEmpty);
    });
  }

  // Harm: a planner rewrites a declaration whose source the person chose.
  test('planning refuses another source without asking or declaring', () async {
    flow.backend.theConnections = [_missing];
    await expectLater(
      flow.run(planning: true),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'source', contains('FORGE_TOKEN'))),
    );
    expect(flow.calls, _read);
    expect(flow.backend.declared, isEmpty);
  });

  // Harm: declining the declaration change still changes it or reads a token.
  test('declining a declaration leaves it and every token untouched', () async {
    flow.backend.theConnections = [_missing];
    flow.confirmed = false;
    await expectLater(
      flow.run(),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'source', contains('FORGE_TOKEN'))),
    );
    expect(flow.calls, [..._read, 'confirm']);
    expect(flow.backend.declared, isEmpty);
  });

  // Harm: a missing source is changed under the wrong name or loses its user and purpose.
  test('confirmation changes only the matching declaration then copies and verifies', () async {
    flow.backend.theConnections = [
      const Connection(
        id: 'file-token',
        kind: 'TOKEN',
        match: 'https://$_host/acme/',
        user: 'git',
        purpose: 'any',
        source: 'FILE',
      ),
    ];
    await flow.run();
    expect(flow.calls, [..._read, 'confirm', 'declare', 'token', 'token', 'put', 'credentials']);
    expect(flow.backend.declared.single, (
      kind: 'TOKEN',
      match: 'https://$_host/acme/',
      id: _name,
      user: 'git',
      purpose: 'any',
      source: 'VAULT',
    ));
    expect(flow.backend.theStoreIs.credentials.single.name, _name);
  });

  // Harm: a backend refusal is ignored and the token is handed over with only half the setup done.
  test('a refused declaration stops before the token is read', () async {
    flow.backend.theConnections = [_missing];
    flow.backend.declarationFailure = const WorkspaceRefused('The declaration was refused.');
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>()
            .having((e) => e.words, 'refusal', 'The declaration was refused.')
            .having((e) => e.answered, 'not confirmed', false),
      ),
    );
    expect(flow.calls, [..._read, 'confirm', 'declare']);
    expect(flow.backend.declared, isEmpty);
  });

  // Harm: a token already present is overwritten, including one lent from a different source.
  test('a present matching declaration needs no token read or change', () async {
    flow.backend.theConnections = [
      const Connection(
        id: 'elsewhere',
        kind: 'TOKEN',
        match: 'https://$_host/',
        purpose: 'git',
        source: 'FILE',
        present: true,
      ),
    ];
    await flow.run();
    expect(flow.calls, _read);
    expect(flow.backend.declared, isEmpty);
  });

  // Harm: a token already held in the vault is overwritten with an older kept token.
  test('a vault token already present is left alone', () async {
    flow.backend.holdToken();
    await flow.run(planning: true);
    expect(flow.calls, _read);
  });

  // Harm: a claim that a token was put in the vault is accepted without observing it.
  test('a missing token is copied through Core and its presence is read back', () async {
    await flow.run(planning: true, address: 'https://Forge.Example.org/');
    expect(flow.calls, [..._read, 'token', 'token', 'put', 'credentials']);
    expect(flow.backend.theStoreIs.credentials.single.name, _name);
  });

  // Harm: an unrelated prefix or a more general entry wins over the actual destination's declaration.
  test('only the longest matching boundary and git purpose decide the source', () async {
    flow.backend.theConnections = [
      const Connection(id: 'unrelated', kind: 'TOKEN', match: 'https://$_host/ac', purpose: 'git', source: 'FILE'),
      const Connection(id: 'other-purpose', kind: 'TOKEN', match: _repository, purpose: 'http', source: 'FILE'),
      _missing,
      const Connection(id: _name, kind: 'TOKEN', match: 'https://$_host/acme/', purpose: 'git', source: 'VAULT'),
    ];
    await flow.run();
    expect(flow.calls, [..._read, 'token', 'token', 'put', 'credentials']);
    expect(flow.backend.declared, isEmpty);
  });

  // Harm: a default-port token is lent to another service on a named port.
  for (final address in ['https://$_host:8443/acme/access.git', 'ssh://git@$_host:2222/acme/access.git']) {
    test('a named port without its own present entry gets no token: $address', () async {
      await expectLater(flow.run(address: address), throwsA(isA<OrganizationRefused>()));
      expect(flow.calls, _read);
    });
  }
  test('a named port uses its present declaration alone', () async {
    // Harm: an explicit port is given the default port's token despite its own entry.
    flow.backend.theConnections = [
      const Connection(
        id: 'port-token',
        kind: 'TOKEN',
        match: 'https://$_host:8443',
        purpose: 'git',
        source: 'FILE',
        present: true,
      ),
    ];
    await flow.run(address: 'https://$_host:8443/acme/access.git');
    expect(flow.calls, _read);
  });
  test('a named port with a missing token refuses without offering to change the entry', () async {
    // Harm: a port-specific declaration is replaced by a host-only vault token.
    flow.backend.theConnections = [
      const Connection(id: 'port-token', kind: 'TOKEN', match: 'https://$_host:8443', purpose: 'git', source: 'FILE'),
    ];
    await expectLater(
      flow.run(address: 'https://$_host:8443/acme/access.git'),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'missing source', contains('port-token'))),
    );
    expect(flow.calls, _read);
  });

  // Harm: the secret store is read before the person opens the vault.
  for (final exists in [true, false]) {
    test('canceling an ${exists ? 'unreadable' : 'absent'} vault touches no token', () async {
      flow.backend.theStoreIs = VaultState(vault: '/vault', exists: exists, readable: false, credentials: []);
      flow.opened = false;
      await expectLater(
        flow.run(),
        throwsA(isA<OrganizationRefused>().having((e) => e.words, 'opening needed', contains('vault must be open'))),
      );
      expect(flow.calls, [..._read, 'unlock']);
    });
  }
  test('opening the vault precedes reading and copying the token', () async {
    // Harm: a shut vault is treated as empty and a secret is sent too soon.
    flow.backend.theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
    await flow.run();
    expect(flow.calls, [..._read, 'unlock', 'token', 'token', 'put', 'credentials']);
  });
  test('an unreadable vault answer is refused without asking for a token', () async {
    // Harm: an unreachable vault is treated as an empty one.
    flow.backend.readFailure = const VarlinkDisconnected('gone');
    await expectLater(
      flow.run(),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'unknown', contains('cannot say'))),
    );
    expect(flow.calls, _read);
  });
  for (final accepted in [false, true]) {
    test(
      'a token question ${accepted ? 'accepted' : 'declined'} ${accepted ? 'continues' : 'stops'} the hand-on',
      () async {
        // Harm: a missing token is handed on without asking, or cancellation is ignored.
        flow.tokens.held = false;
        flow.accepted = accepted;
        final running = flow.run();
        if (accepted) {
          await running;
        } else {
          await expectLater(
            running,
            throwsA(isA<OrganizationRefused>().having((e) => e.words, 'not given', 'No forge token was handed over.')),
          );
        }
        expect(flow.calls, [
          ..._read,
          'token',
          'ask',
          if (accepted) ...['token', 'put', 'credentials'],
        ]);
      },
    );
  }
  test('an unconfirmed put refuses rather than reporting success', () async {
    // Harm: a half-done hand-on is reported as complete.
    flow.confirmPut = false;
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>()
            .having((e) => e.words, 'unconfirmed', contains('did not confirm'))
            .having((e) => e.answered, 'not confirmed', false),
      ),
    );
    expect(flow.calls, [..._read, 'token', 'token', 'put', 'credentials']);
  });
  test('an unconfirmed Core call stops without reading the vault again', () async {
    // Harm: a refused put goes on and is accepted as a completed hand-on.
    flow.putFailure = const WorkspaceRefused('Core refused the token.');
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>().having(
          (e) => e.words,
          'Core words',
          'Porelo could not be asked. Its result is unconfirmed.',
        ),
      ),
    );
    expect(flow.calls, [..._read, 'token', 'token', 'put']);
  });
  test('an exception fails closed before another step runs', () async {
    // Harm: an unavailable machine or token store is reported as a successful hand-on.
    flow.backend.openFailure = Exception('not reached');
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>()
            .having((e) => e.words, 'not confirmed', 'The forge token handoff could not be confirmed.')
            .having((e) => e.answered, 'not answered', false),
      ),
    );
    expect(flow.calls, ['open']);
  });

  // Harm: an exception in a question or a token read falls through to declaration or transfer.
  for (final stage in ['unlock', 'confirm', 'ask', 'token']) {
    test('an exception during $stage prevents every later step', () async {
      flow.failAt = stage;
      if (stage == 'unlock') {
        flow.backend.theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
      }
      if (stage == 'confirm') flow.backend.theConnections = [_missing];
      if (stage == 'ask') flow.tokens.held = false;
      await expectLater(
        flow.run(),
        throwsA(isA<OrganizationRefused>().having((e) => e.answered, 'unconfirmed', false)),
      );
      expect(flow.calls, [..._read, if (stage == 'ask') 'token', stage]);
      expect(flow.backend.declared, isEmpty);
    });
  }
  test('losing the vault after a put leaves the result unconfirmed', () async {
    // Harm: an unavailable verification is accepted as a completed token transfer.
    flow.failVerification = true;
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>()
            .having((e) => e.words, 'unconfirmed', contains('did not confirm'))
            .having((e) => e.answered, 'no answer', false),
      ),
    );
    expect(flow.calls, [..._read, 'token', 'token', 'put', 'credentials']);
  });

  // Harm: a token is declared or handed on after the page or its machine disappeared between awaited steps.
  for (final stage in ['before', 'open', 'vault', 'unlock', 'confirm', 'declare', 'token', 'ask']) {
    test('leaving at $stage prevents the next step', () async {
      flow.leaveAt = stage;
      if (stage == 'before') flow.here = false;
      if (stage == 'confirm' || stage == 'declare') flow.backend.theConnections = [_missing];
      if (stage == 'unlock') {
        flow.backend.theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
      }
      if (stage == 'ask') flow.tokens.held = false;
      await expectLater(flow.run(), throwsA(isA<OrganizationRefused>()));
      final expected = switch (stage) {
        'before' => <String>[],
        'open' => ['open'],
        'vault' => _read,
        'unlock' => [..._read, 'unlock'],
        'confirm' => [..._read, 'confirm'],
        'declare' => [..._read, 'confirm', 'declare'],
        'token' => [..._read, 'token'],
        _ => [..._read, 'token', 'ask'],
      };
      expect(flow.calls, expected);
      expect(flow.backend.declared, stage == 'declare' ? hasLength(1) : isEmpty);
    });
  }

  // Harm: a token handed on is said to be canceled, though it is in the vault.
  for (final stage in ['put', 'verify']) {
    test('leaving at $stage still answers what the vault holds', () async {
      flow.leaveAt = stage;
      await flow.run();
      expect(flow.calls, [..._read, 'token', 'token', 'put', 'credentials']);
    });
  }

  test('leaving while no token is kept says none was handed over', () async {
    flow.leaveAt = 'token';
    flow.tokens.held = false;
    await expectLater(
      flow.run(),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'words', 'No forge token was handed over.')),
    );
    expect(flow.calls, [..._read, 'token']);
  });

  group('the host token page', () {
    late List<String> calls;
    late _HostStep step;
    setUp(() {
      calls = [];
      step = _HostStep(calls);
    });

    // Harm: an automatic hand-on unnecessarily prompts or disposes before it ends.
    for (final why in <String?>[null, 'host refused']) {
      test('the declared token answers ${why == null ? 'taken' : 'refused'} without a dialog', () async {
        step.why = why;
        final result = await TokenHandOns().giveHostToken(
          step,
          atOnce: true,
          stillHere: () => true,
          show: (_) async => calls.add('show'),
        );
        expect(result, why);
        expect(calls, ['connect', 'declarations', 'kept', 'secrets', 'give', if (why == null) 'heard', 'dispose']);
      });
    }
    // Harm: a host with no declared token is reported as having received one when its page closes.
    for (final atOnce in [true, false]) {
      test('closing a page without giving a token preserves its ${atOnce ? 'automatic' : 'manual'} answer', () async {
        step.declared = false;
        final result = await TokenHandOns().giveHostToken(
          step,
          atOnce: atOnce,
          stillHere: () => true,
          show: (_) async {
            calls.add('show');
            await step.asked!;
          },
        );
        expect(result, atOnce ? 'No token was given. Give it when you are ready.' : null);
        expect(calls.where((e) => e != 'show'), ['connect', 'declarations', 'kept', 'secrets', 'dispose']);
        expect(calls.where((e) => e == 'show'), ['show']);
      });
    }
    test('an absent page starts nothing and releases the step', () async {
      // Harm: opening a host step after the person left still connects or prompts.
      expect(
        await TokenHandOns().giveHostToken(step, stillHere: () => false, show: (_) async => calls.add('show')),
        isNull,
      );
      expect(calls, ['dispose']);
    });
    test('leaving while automatic source reads finish opens no page', () async {
      // Harm: a fallback dialog opens after its window disappeared.
      step.declared = false;
      var here = true;
      step.afterAsk = () => here = false;
      expect(
        await TokenHandOns().giveHostToken(
          step,
          atOnce: true,
          stillHere: () => here,
          show: (_) async => calls.add('show'),
        ),
        isNull,
      );
      expect(calls, ['connect', 'declarations', 'kept', 'secrets', 'dispose']);
    });
    // Harm: automatic giving starts after the window or its machine disappeared during a source read.
    for (final stage in ['connect', 'declarations', 'kept', 'secrets']) {
      test('leaving during $stage stops automatic giving before another step', () async {
        var here = true;
        step.afterStage = (done) {
          if (done == stage) here = false;
        };
        expect(
          await TokenHandOns().giveHostToken(
            step,
            atOnce: true,
            stillHere: () => here,
            show: (_) async => calls.add('show'),
          ),
          isNull,
        );
        final stages = ['connect', 'declarations', 'kept', 'secrets'];
        expect(calls, [...stages.take(stages.indexOf(stage) + 1), 'dispose']);
      });
    }
    for (final why in <String?>[null, 'host refused']) {
      test('closing during a hand-over awaits its ${why == null ? 'refresh' : 'refusal'} before disposal', () async {
        // Harm: closing the dialog frees a host for a second hand-on or loses its refusal and refresh.
        final giving = Completer<String?>();
        final hearing = Completer<void>();
        step.givingAnswer = giving.future;
        step.hearingAnswer = hearing.future;
        var ended = false;
        final running = TokenHandOns()
            .giveHostToken(
              step,
              stillHere: () => true,
              show: (_) async {
                calls.add('show');
                await step.asked!;
                // The question closes while the transfer is still running.
                unawaited(step.giveFrom(step.offered!));
              },
            )
            .then((value) {
              ended = true;
              return value;
            });
        await pumpEventQueue();
        expect(calls, ['connect', 'show', 'declarations', 'kept', 'secrets', 'give']);
        expect(ended, false);
        giving.complete(why);
        await pumpEventQueue();
        if (why == null) {
          expect(calls.last, 'heard');
          expect(ended, false);
        }
        hearing.complete();
        expect(await running, why);
        expect(calls.last, 'dispose');
        expect(calls.where((e) => e == 'dispose'), hasLength(1));
      });
    }
    test('a dialog exception still releases the step', () async {
      // Harm: a failed prompt leaves an owned step and its listeners behind.
      step.declared = false;
      await expectLater(
        TokenHandOns().giveHostToken(
          step,
          atOnce: true,
          stillHere: () => true,
          show: (_) async {
            calls.add('show');
            throw Exception('dialog gone');
          },
        ),
        throwsException,
      );
      expect(calls, ['connect', 'declarations', 'kept', 'secrets', 'show', 'dispose']);
    });
  });
}

class _ForgeFlow {
  final calls = <String>[];
  late final backend = _Backend(this);
  late final tokens = _Tokens(this);
  late final forges = ForgeConnection(tokens);
  bool here = true;
  bool opened = true;
  bool confirmed = true;
  bool accepted = true;
  bool confirmPut = true;
  String? leaveAt;
  String? failAt;
  bool failVerification = false;
  Exception? putFailure;

  void leave(String stage) {
    if (failAt == stage) throw Exception('step refused');
    if (leaveAt == stage) here = false;
  }

  Future<void> run({bool planning = false, String? address}) {
    final service = TokenHandOns(
      localBackend: backend,
      deviceKeys: MemoryDeviceKeyStore(),
      core: CoreCredentials(
        run: (_, arguments, {inDirectory, environment = const {}, input}) async {
          calls.add('put');
          expect(arguments, ['vault', 'put', _name, '--json']);
          expect(input, 'private-test-token');
          if (putFailure case final failure?) throw failure;
          if (confirmPut) backend.holdToken();
          if (failVerification) backend.readFailure = const VarlinkDisconnected('gone');
          leave('put');
          return (code: 0, out: '{"name":"$_name","stored":true}', err: '');
        },
      ),
    );
    Future<bool?> unlock(Vault vault, FleetBackend on, Machine machine) async {
      calls.add('unlock');
      expect(on, same(backend));
      expect(machine.name, 'this machine');
      expect(vault.about, machine.name);
      if (opened) {
        vault.state = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
      }
      leave('unlock');
      return opened;
    }

    Future<bool?> confirm(String words, String name) async {
      calls.add('confirm');
      expect(words, contains('No token was handed over'));
      expect(name, _name);
      leave('confirm');
      return confirmed;
    }

    Future<bool> ask(String address) async {
      calls.add('ask');
      expect(address, _host);
      if (accepted) tokens.held = true;
      leave('ask');
      return accepted;
    }

    return planning
        ? service.prepareForgeForPlanning(
            address ?? 'https://$_host',
            forges,
            stillHere: () => here,
            openVault: unlock,
            confirmDeclaration: confirm,
            askForToken: ask,
          )
        : service.prepareOrganizationForge(
            address ?? _repository,
            forges,
            stillHere: () => here,
            openVault: unlock,
            confirmDeclaration: confirm,
            askForToken: ask,
          );
  }
}

class _Backend extends FakeBackend {
  _Backend(this.flow) : super([]) {
    theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
  }
  final _ForgeFlow flow;
  Exception? declarationFailure;
  Exception? openFailure;
  Exception? readFailure;
  int reads = 0;

  void holdToken() {
    theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: [_credential]);
  }

  @override
  Future<ServiceInfo> open() async {
    flow.calls.add('open');
    if (openFailure case final failure?) throw failure;
    final answer = await super.open();
    flow.leave('open');
    return answer;
  }

  @override
  Future<VaultState> credentials() async {
    flow.calls.add('credentials');
    if (readFailure case final failure?) throw failure;
    final answer = await super.credentials();
    flow.leave(reads++ == 0 ? 'vault' : 'verify');
    return answer;
  }

  @override
  Future<String> node() {
    flow.calls.add('node');
    return super.node();
  }

  @override
  Future<List<Keyslot>> keyslots() {
    flow.calls.add('keyslots');
    return super.keyslots();
  }

  @override
  Future<CredentialDeclared> credentialDeclare({
    required String kind,
    required String match,
    String? id,
    String? user,
    String? purpose,
    String? source,
    String? fromFile,
    bool? dryRun,
  }) async {
    flow.calls.add('declare');
    if (declarationFailure case final failure?) throw failure;
    final answer = await super.credentialDeclare(
      kind: kind,
      match: match,
      id: id,
      user: user,
      purpose: purpose,
      source: source,
      fromFile: fromFile,
      dryRun: dryRun,
    );
    flow.leave('declare');
    return answer;
  }
}

class _Tokens extends MemoryForgeTokens {
  _Tokens(this.flow);
  final _ForgeFlow flow;
  bool held = true;
  @override
  Future<String?> read(String forge) async {
    flow.calls.add('token');
    expect(forge, _host);
    flow.leave('token');
    return held ? 'private-test-token' : null;
  }
}

class _HostStep extends HostTokenStep {
  factory _HostStep(List<String> calls) {
    late _HostStep step;
    final sources = HostTokenSources(
      forge: 'forge',
      repository: _repository,
      address: _host,
      declarations: () async {
        calls.add('declarations');
        step.afterStage?.call('declarations');
        return step.declared
            ? [
                const Connection(
                  id: _name,
                  kind: 'TOKEN',
                  match: 'https://$_host/',
                  purpose: 'git',
                  source: 'VAULT',
                  present: true,
                ),
              ]
            : [];
      },
      hasKept: (_) async {
        calls.add('kept');
        step.afterStage?.call('kept');
        return false;
      },
      secrets: () {
        calls.add('secrets');
        step.afterStage?.call('secrets');
        step.afterAsk?.call();
        step.askEnded.complete();
        return null;
      },
    );
    step = _HostStep._(
      calls,
      sources,
      connect: () async {
        calls.add('connect');
        step.afterStage?.call('connect');
      },
      give: (_) async {
        calls.add('give');
        return step.givingAnswer == null ? step.why : await step.givingAnswer!;
      },
      heard: () async {
        calls.add('heard');
        await step.hearingAnswer;
      },
    );
    return step;
  }
  _HostStep._(this.calls, HostTokenSources sources, {required super.connect, required super.give, required super.heard})
    : super(host: 'orchard', sources: sources);
  final List<String> calls;
  bool declared = true;
  String? why;
  Future<String?>? givingAnswer;
  Future<void>? hearingAnswer;
  void Function()? afterAsk;
  void Function(String stage)? afterStage;
  final askEnded = Completer<void>();
  Future<void>? asked;

  @override
  Future<void> ask({bool Function()? stillHere}) => asked = super.ask(stillHere: stillHere);

  @override
  void dispose() {
    calls.add('dispose');
    super.dispose();
  }
}
