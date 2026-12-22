import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/project_details_page.dart';

ProjectService _service(String service, String adapter, String address, {String path = ''}) => ProjectService(
  service: service,
  instance: CredentialInstance(adapter: adapter, address: address, path: path),
);

Future<void> _page(WidgetTester tester, List<ProjectService> services) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final project = Project(
    name: 'checkout',
    securityClass: 'guarded',
    file: '/srv/checkout/project.yml',
    mirror: '',
    pending: 0,
    tasks: 0,
    running: 0,
    services: services,
  );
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
    await _page(tester, [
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
    await _page(tester, [
      _service('git', 'git', 'https://code.example.org/'),
      _service('packages', 'maven', 'https://repo.example.org/'),
    ]);
    expect(find.textContaining('maven'), findsNothing);
    expect(find.byKey(const ValueKey<String>('project-service git https://code.example.org/')), findsOneWidget);
  });

  // Harm: a forge invented where the machine named none.
  testWidgets('a project that names none of the three says so', (tester) async {
    for (final services in <List<ProjectService>>[
      [],
      [_service('packages', 'maven', 'https://r/')],
    ]) {
      await _page(tester, services);
      expect(find.byKey(const Key('project-services-none')), findsOneWidget, reason: '$services');
      expect(find.byKey(const Key('project-services')), findsOneWidget);
    }
  });
}
