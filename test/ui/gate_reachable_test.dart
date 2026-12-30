import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/ui/gate_view.dart';

import '../support/said.dart';

/// What waits at the gate stays reachable however much could not be read.
///
/// The harm: a commit that cannot be approved, or even opened, because the refusals of the other
/// repositories cover it.
void main() {
  const refused = 16;
  final project = Project.from(
    said(contract.Project.fromJson, <String, dynamic>{
      'name': 'sluice',
      'file': '/srv/sluice/project.yml',
      'repositories': <Map<String, dynamic>>[
        <String, dynamic>{'name': 'sluice'},
        for (var i = 0; i < refused; i++) <String, dynamic>{'name': 'library-$i'},
      ],
    }),
  );

  Future<void> show(WidgetTester tester, Widget view) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
    await tester.pump();
  }

  testWidgets('a push waiting beside sixteen long refusals can be opened', (tester) async {
    final gate = Gate();
    await gate.lookAt(_SixteenRefuse(), project);
    expect(gate.problem, contains('library-15 could not be read'));

    await show(tester, GateView(gate: gate, focusNode: FocusNode(), onOpen: (_) {}, onClose: () {}));

    expect(find.text('Round to the nearest penny').hitTestable(), findsOneWidget);
    // Each refusal names its own repository and address; one reason is still one line.
    expect(find.textContaining('$refused repositories could not be read'), findsOneWidget);
  });

  testWidgets('the forward stays reachable under a long problem', (tester) async {
    final backend = _SixteenRefuse();
    final gate = Gate();
    await gate.lookAt(backend, project);
    await gate.look(backend, gate.waiting.single);
    gate.problem = List<String>.filled(refused, _cloneFailed('library')).join(' ');

    await show(tester, ReviewView(gate: gate, onBack: () {}, onClose: () {}, onApprove: () {}, onReject: () {}));

    expect(find.byKey(const Key('review-forward')).hitTestable(), findsOneWidget);
  });
}

String _cloneFailed(String name) =>
    'git clone git@github.com:example/$name.git failed:\n'
    'Cloning into bare repository \'$name.git\'...\n'
    'No ED25519 host key is known for github.com and you have requested strict checking.\n'
    'Host key verification failed.\n'
    'fatal: Could not read from remote repository.\n\n'
    'Please make sure you have the correct access rights\n'
    'and the repository exists.';

/// The project's own repository holds one push; each of the others refuses with git's whole message.
class _SixteenRefuse implements FleetBackend {
  @override
  Future<GateState> gateOf(String projectFile, {String? repository}) async {
    if (repository != 'sluice') {
      throw DaemonRefusal('Failed', <String, dynamic>{'message': _cloneFailed(repository ?? '')});
    }
    return GateState.from(
      said(contract.PendingAnswer.fromJson, const <String, dynamic>{
        'mode': 'gatekeeping',
        'pending': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'round',
            'commit': '9a3c1f2',
            'subject': 'Round to the nearest penny',
            'waiting': '1 minute',
          },
        ],
      }),
    );
  }

  @override
  Future<PushReview> reviewOf(
    String projectFile,
    String name, {
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) async => const PushReview(commit: '9a3c1f2');

  /// Older than the review summary, as this stand-in is: what it tests reads no checks.
  @override
  Future<ReviewSummary> reviewSummaryOf(
    String projectFile,
    String name, {
    required String repository,
    required String commit,
  }) => Future<ReviewSummary>.error(const FeatureNotSupported('ReviewSummary'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
