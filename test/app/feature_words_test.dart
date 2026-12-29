import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/feature_words.dart';
import 'package:porelo_frontend/src/app/installation_commands.dart';
import 'package:porelo_frontend/src/ui/host_preparation_settings.dart';
import 'package:porelo_host/porelo_host.dart' show hostFeatures;

/// The words a person reads for each feature of a machine.
void main() {
  // Harm: a feature a host can be set up with is missing on the machine's page, or stands there under a bare word.
  test('every feature a host can be set up with is on the machine\'s page, with a title and a name of its own', () {
    expect(featureOrder, hostFeatures);
    expect(hostFeatureNames.keys, hostFeatures);
    for (final feature in featureOrder) {
      expect(featureTitle(feature), isNot(feature));
    }
  });

  // Harm: a person takes gVisor for something of the class offline, and never learns that a project has to choose it.
  test('gVisor is said to protect a task, with its limit named as one', () {
    final words = featureWords['gvisor']!;
    expect(words.line, 'Gives each task a kernel of its own, for stronger protection.');
    expect(
      words.needed,
      'When you want stronger protection between an agent and this machine. You choose it in the project; installing '
      'it alone changes nothing. Current limit: Porelo accepts it only in projects of the class offline.',
    );
  });

  // Harm: a change of gVisor on a machine stands in the list of runs without saying what it is.
  test('a call that installs or takes out gVisor has a title', () {
    expect(callTitle(const ['install', 'gvisor']), 'Install gVisor');
    expect(callTitle(const ['remove', 'gvisor']), 'Take out gVisor');
  });
}
