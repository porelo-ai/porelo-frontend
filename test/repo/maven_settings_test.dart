@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

/// Holds settings.xml and the workflows that run Maven to the forge's snapshot repository.
///
/// **A build on a forge reads Porelo's snapshots from the forge's own registry**, which MAVEN_SNAPSHOTS_URL names.
/// Without the profile, or without the variable reaching Maven, that build reads Sonatype's snapshot of porelo-parent
/// instead and says nothing.
void main() {
  final settings = XmlDocument.parse(File('settings.xml').readAsStringSync());
  XmlElement child(XmlElement parent, String name) => parent.childElements.singleWhere((e) => e.localName == name);
  String text(XmlElement parent, String name) => child(parent, name).innerText.trim();

  final profiles = settings.rootElement.findAllElements('profile').toList();
  XmlElement profile(String id) => profiles.singleWhere((p) => text(p, 'id') == id);

  test('the forge profile is active exactly when MAVEN_SNAPSHOTS_URL is set', () {
    final activation = child(profile('forge'), 'activation');
    expect(activation.childElements.map((e) => e.localName), ['property']);
    final property = child(activation, 'property');
    expect(property.childElements.map((e) => e.localName), ['name'], reason: 'no value: any value of it activates');
    expect(text(property, 'name'), 'env.MAVEN_SNAPSHOTS_URL');
    final active = settings.rootElement.findAllElements('activeProfile').map((e) => e.innerText.trim());
    expect(active, isNot(contains('forge')), reason: 'listed as active, it would read an empty address on GitHub');
  });

  for (final (list, entry) in [('repositories', 'repository'), ('pluginRepositories', 'pluginRepository')]) {
    test('the forge profile reads snapshots alone from the address MAVEN_SNAPSHOTS_URL names, in $list', () {
      final repository = child(child(profile('forge'), list), entry);
      expect(text(repository, 'id'), 'porelo-forge-snapshots');
      expect(text(repository, 'url'), r'${env.MAVEN_SNAPSHOTS_URL}');
      expect(text(child(repository, 'releases'), 'enabled'), 'false');
      expect(text(child(repository, 'snapshots'), 'enabled'), 'true');
      expect(text(child(repository, 'snapshots'), 'updatePolicy'), 'always');
    });
  }

  test('the forge is read with the token that can only read', () {
    final server = settings.rootElement
        .findAllElements('server')
        .singleWhere((each) => text(each, 'id') == 'porelo-forge-snapshots');
    expect(text(server, 'username'), 'porelo-publisher');
    expect(text(server, 'password'), r'${env.PORELO_PACKAGES_READ_TOKEN}');
  });

  // Each workflow that runs Maven with this settings.xml, which the pinned-jdk action does in every job that uses it.
  for (final name in ['build.yml', 'shared-rules.yml', 'windows.yml', 'workflows.yml']) {
    test('$name hands MAVEN_SNAPSHOTS_URL to every job', () {
      final lines = File('.github/workflows/$name').readAsLinesSync();
      final env = lines.indexOf('env:');
      expect(env, isNot(-1), reason: 'a top-level env block, which every job inherits');
      expect(lines[env + 1], r'    MAVEN_SNAPSHOTS_URL: ${{ vars.MAVEN_SNAPSHOTS_URL }}');
      expect(env, lessThan(lines.indexOf('jobs:')));
    });

    test('$name hands the read token to every job that runs Maven, and stops a forge that lacks either', () {
      final text = File('.github/workflows/$name').readAsStringSync();
      final jobs = RegExp(r'^    [a-z][a-z-]*:$', multiLine: true).allMatches(text).toList();
      final maven = [
        for (var at = 0; at < jobs.length; at++)
          text.substring(jobs[at].start, at + 1 < jobs.length ? jobs[at + 1].start : text.length),
      ].where((job) => RegExp(r'pinned-jdk|mvnw').hasMatch(job)).toList();
      expect(maven, isNotEmpty);
      for (final job in maven) {
        expect(
          job,
          contains(r'            PORELO_PACKAGES_READ_TOKEN: ${{ secrets.PORELO_PACKAGES_READ_TOKEN }}'),
          reason: job.split('\n').first,
        );
      }
      expect(maven.first, contains(r'[ -n "$PORELO_PACKAGES_READ_TOKEN" ] || {'));
      expect(maven.first, contains(r'[ -n "$MAVEN_SNAPSHOTS_URL" ] || {'));
    });
  }

  test('every workflow that runs Maven is one held above', () {
    final maven = [
      for (final file in Directory('.github/workflows').listSync().whereType<File>())
        if (RegExp(r'pinned-jdk|mvnw').hasMatch(file.readAsStringSync())) file.uri.pathSegments.last,
    ];
    expect(maven..sort(), ['build.yml', 'shared-rules.yml', 'windows.yml', 'workflows.yml']);
  });
}
