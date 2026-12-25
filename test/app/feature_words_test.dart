import 'package:flutter_test/flutter_test.dart';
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

  // Harm: a change of gVisor on a machine stands in the list of runs without saying what it is.
  test('a call that installs or takes out gVisor has a title', () {
    expect(callTitle(const ['install', 'gvisor']), 'Install gVisor');
    expect(callTitle(const ['remove', 'gvisor']), 'Take out gVisor');
  });
}
