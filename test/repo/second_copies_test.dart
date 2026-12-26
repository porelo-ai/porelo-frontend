@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_host/porelo_host.dart';
import 'package:yaml/yaml.dart';

/// The Build copies the pins `downloads.yml` names to Porelo's own server, and no other. Harm: a pin it does not name
/// has no second source, so an outage of its first one stops a build, or a release.
void main() {
  final hosts = (loadYaml(File('downloads.yml').readAsStringSync()) as YamlMap)['hosts'] as YamlList;
  final pins = [for (final host in hosts.cast<YamlMap>()) ...?(host['pins'] as YamlList?)?.cast<YamlMap>()];

  test('every pin file is named for its second copy', () {
    final files = [for (final file in Directory('tool/pins').listSync().whereType<File>()) file.path]..sort();
    expect(files, contains('tool/pins/nfpm'), reason: 'the folder that holds the pins');
    expect([for (final pin in pins) pin['file']], containsAll(files));
  });

  test('the collection a release carries is named for its second copy', () {
    final (:version, :fileName, :sha256) = hostCollection;
    final url = 'https://github.com/porelo-ai/porelo-host/releases/download/v$version/$fileName';
    expect([for (final pin in pins) (pin['url'], pin['sha256'])], contains((url, sha256)));
  });
}
