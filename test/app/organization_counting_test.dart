import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';

import '../support/organization_fixtures.dart';

class _Counting extends FixtureOrganization implements CountsRepositories {
  _Counting(super.view);

  int asked = 0;
  final answer = Completer<OrganizationView>();

  @override
  Future<OrganizationView> readCounted() {
    asked++;
    return answer.future;
  }
}

OrganizationProject _shop({int? repositories, String? cause}) =>
    OrganizationProject(name: 'shop', admins: const [], repositories: repositories, repositoriesCause: cause);

void main() {
  // Harm: a change is offered to a person the same answer says holds no role any more.
  test('what the read of the numbers says of the person holds too', () async {
    final source = _Counting(organizationFor('olive'));
    final organization = Organization(source);
    addTearDown(organization.dispose);
    await organization.refresh();
    expect(organization.view!.isOwner, isTrue);
    final counting = organization.countRepositories();
    source.answer.complete(organizationFor('olive', owners: const [], stale: true));
    await counting;
    expect(organization.view!.isOwner, isFalse);
    expect(organization.view!.stale, isTrue);
  });

  // Harm: a number the forge has since refused, or another organization's, stands as this one's.
  test('a read asked for while the numbers are read is not undone by them', () async {
    final source = _Counting(organizationFor('olive', moreProjects: [_shop()]));
    final organization = Organization(source);
    addTearDown(organization.dispose);
    await organization.refresh();
    final counting = organization.countRepositories();
    await pumpEventQueue();
    source.view = organizationFor('olive', moreProjects: [_shop(cause: 'not-allowed')]);
    await organization.refresh();
    source.answer.complete(organizationFor('olive', moreProjects: [_shop(repositories: 4)]));
    await counting;
    final shop = organization.view!.projects.firstWhere((project) => project.name == 'shop');
    expect(shop.repositories, isNull);
    expect(shop.repositoriesCause, 'not-allowed');
  });

  // Harm: a window closed goes on asking the forges.
  test('nothing is counted once it is closed', () async {
    final source = _Counting(organizationFor('olive'));
    final organization = Organization(source);
    await organization.refresh();
    organization.dispose();
    await organization.countRepositories();
    expect(source.asked, 0);
  });
}
