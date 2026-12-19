import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/project_checkout.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart';

void main() {
  late FakeBackend machine;
  late StartWork starting;

  /// The origin git names for each folder here, and the branch each is on.
  late Map<String, (String, String)> clones;
  String? picks;

  final project = Project.from(const <String, dynamic>{
    'name': 'shop',
    'file': '/home/me/shop/project.yml',
    'repositories': <Map<String, dynamic>>[
      <String, dynamic>{'name': 'shop', 'own': true, 'upstream': 'git@example.org:acme/shop.git'},
      <String, dynamic>{'name': 'api', 'own': false, 'upstream': 'git@example.org:acme/api.git'},
      <String, dynamic>{'name': 'web', 'own': false, 'upstream': 'git@example.org:acme/web.git'},
    ],
  });

  ProjectCheckout checkouts() {
    final made = ProjectCheckout(
      starting,
      pickAFolder: () async => picks,
      runGit: (program, arguments, {inDirectory, environment = const <String, String>{}, input}) async {
        final here = clones[inDirectory];
        if (here == null) return (code: 128, out: '', err: 'not a git repository');
        return (code: 0, out: arguments.first == 'remote' ? here.$1 : here.$2, err: '');
      },
    );
    addTearDown(made.dispose);
    return made;
  }

  setUp(() async {
    machine = FakeBackend(const <Task>[])..theProjectsItHas = <Project>[project];
    starting = StartWork();
    addTearDown(starting.dispose);
    clones = <String, (String, String)>{
      '/home/me/api': ('https://example.org/acme/api.git', 'topic'),
      '/home/me/other': ('https://example.org/acme/other.git', 'main'),
    };
    picks = null;
    await starting.open(machine, project);
  });

  // Harm: the work starts in another repository, or from another state, than the checkout the person chose.
  test('a checkout names its repository and its branch', () async {
    final here = checkouts()..show();
    expect(here.whyNot, isNotNull, reason: 'nothing is chosen yet');
    picks = '/home/me/api';
    await here.pick();
    expect(here.whyNot, isNull);
    expect(starting.repository, 'api');
    expect(starting.checkoutBranch, 'topic');
  });

  // Harm: work starts in the repository chosen before, though the checkout on screen is another one's.
  test('a checkout of none of the project\'s repositories starts nothing', () async {
    final here = checkouts()..show();
    picks = '/home/me/api';
    await here.pick();
    picks = '/home/me/other';
    await here.pick();
    expect(here.whyNot, isNotNull);
    expect(starting.repository, isNull);
    expect(machine.addedToDefault, isEmpty, reason: 'and nothing is written anywhere');
  });

  // Harm: the branch of a checkout no longer on screen is worked on in the repository chosen from the list.
  test('the project\'s list starts without the checkout chosen before', () async {
    final here = checkouts()..show();
    picks = '/home/me/api';
    await here.pick();
    here.hide();
    expect(starting.repository, isNull);
    starting.chooseOfTheProject('api', wanted: true);
    expect(starting.repository, 'api');
    expect(starting.checkoutBranch, isNull);
    here.show();
    expect(starting.checkoutBranch, 'topic', reason: 'it is still there to go back to');
  });

  // Harm: a repository whose check mark was taken away is worked on all the same, or the one left is not.
  test('one repository starts alone and several in a new checkout, as their check marks say', () async {
    starting.chooseOfTheProject('api', wanted: true);
    expect((starting.repository, starting.newCheckout), ('api', null));
    starting.chooseOfTheProject('web', wanted: true);
    await pumpEventQueue();
    expect(starting.repository, isNull);
    expect([for (final each in starting.sources) each.address], <String>['api', 'web']);
    expect(starting.newCheckout?.name, 'api-web');
    starting.chooseOfTheProject('api', wanted: false);
    await pumpEventQueue();
    expect((starting.repository, starting.newCheckout), ('web', null));
    expect(starting.sources, isEmpty);
    starting.chooseOfTheProject('web', wanted: false);
    expect(starting.repository, isNull);
    expect(starting.repositoryProblem, isNotNull);
  });
}
