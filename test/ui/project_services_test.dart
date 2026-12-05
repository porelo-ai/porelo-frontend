import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/project_details_page.dart';

Map<String, dynamic> _service(String service, String adapter, String address, {String? path}) => <String, dynamic>{
  'service': service,
  'instance': <String, dynamic>{'adapter': adapter, 'address': address, 'path': ?path},
};

Future<void> _page(WidgetTester tester, List<Object?>? services) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final project = Project.from(<String, dynamic>{
    'name': 'checkout',
    'securityClass': 'guarded',
    'file': '/srv/checkout/project.yml',
    'services': ?services,
  });
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ProjectDetailsPage(
          machine: const Machine(name: 'build', socketPath: '/tmp/build.sock'),
          project: ProjectOnScreen(project: project, tasks: const <Task>[]),
          commands: const [],
          onBack: () {},
          onMachine: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _rowWords(WidgetTester tester, Finder row) =>
    tester.widgetList<Text>(find.descendant(of: row, matching: find.byType(Text))).map((each) => each.data).join(' ');

void main() {
  // Harm: a person reads the builds from one forge and the git from another as one, or looks for the wrong instance.
  testWidgets('git, reviews and builds at two instances are three rows, each with its adapter and address', (
    tester,
  ) async {
    await _page(tester, <Object?>[
      _service('build', 'jenkins', 'https://ci.example.org/'),
      _service('git', 'forgejo', 'https://code.example.org/', path: 'acme/'),
      _service('review', 'forgejo', 'https://code.example.org/', path: 'acme/'),
    ]);
    final git = find.byKey(const ValueKey<String>('project-service git https://code.example.org/acme/'));
    final review = find.byKey(const ValueKey<String>('project-service review https://code.example.org/acme/'));
    final build = find.byKey(const ValueKey<String>('project-service build https://ci.example.org/'));
    expect(_rowWords(tester, git), allOf(contains('Git'), contains('forgejo at https://code.example.org/acme/')));
    expect(_rowWords(tester, review), allOf(contains('Reviews'), contains('forgejo')));
    expect(_rowWords(tester, build), allOf(contains('Builds'), contains('jenkins at https://ci.example.org/')));
    expect(tester.getTopLeft(git).dy, lessThan(tester.getTopLeft(review).dy));
    expect(tester.getTopLeft(review).dy, lessThan(tester.getTopLeft(build).dy));
  });

  // Harm: a service this window cannot speak of shown as if it were one of the three.
  testWidgets('a service this build does not know is not shown', (tester) async {
    await _page(tester, <Object?>[
      _service('git', 'git', 'https://code.example.org/'),
      _service('packages', 'maven', 'https://repo.example.org/'),
    ]);
    expect(find.textContaining('maven'), findsNothing);
    expect(find.byKey(const ValueKey<String>('project-service git https://code.example.org/')), findsOneWidget);
  });

  // Harm: a word with a control character draws what the machine did not say.
  testWidgets('an entry with a word that is no plain text is not shown anywhere', (tester) async {
    final escape = String.fromCharCode(0x1b);
    await _page(tester, <Object?>[
      _service('build', 'jenkins$escape[31m', 'https://ci.example.org/'),
      _service('git', 'git', 'https://code.example.org/\necho marker'),
      _service('review', 7.toString(), 'https://code.example.org/'),
      <String, dynamic>{'service': 'git'},
      'git',
    ]);
    expect(find.textContaining('jenkins'), findsNothing);
    expect(find.textContaining('echo marker'), findsNothing);
    expect(find.byKey(const ValueKey<String>('project-service review https://code.example.org/')), findsOneWidget);
  });

  // Harm: a forge invented where the machine named none, or an older machine read as naming none on purpose.
  testWidgets('a project that names none of the three says so', (tester) async {
    for (final services in <List<Object?>?>[
      null,
      <Object?>[],
      <Object?>[_service('packages', 'maven', 'https://r/')],
    ]) {
      await _page(tester, services);
      expect(find.byKey(const Key('project-services-none')), findsOneWidget, reason: '$services');
      expect(find.byKey(const Key('project-services')), findsOneWidget);
    }
  });
}
