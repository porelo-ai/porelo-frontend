import 'package:porelo_host/porelo_host.dart';

/// Each host feature's name in a sentence, in [hostFeatures]' order.
const hostFeatureNames = {
  'matrix': 'the Matrix homeserver',
  'forge': 'the forge',
  'kvm': 'KVM',
  'vm-pool': 'the VM pool',
  'filter': 'the message filter',
  'gvisor': 'gVisor',
};

/// What [value] sets a host up with, in one sentence.
String hostFeaturesInWords(HostPreparationSettings value) {
  if (value.features.isEmpty) return 'It is set up with none of the features.';
  final named = [
    for (final feature in value.features)
      if (feature == 'vm-pool' && value.vmPool != null)
        'the VM pool (${value.vmPool!.systems.join(', ')}, '
            '${value.vmPool!.accounts} ${value.vmPool!.accounts == 1 ? 'account' : 'accounts'})'
      else
        hostFeatureNames[feature] ?? feature,
  ];
  return 'It is set up with ${named.join(', ')}.';
}

/// The label and the help of the field for the number of people, wherever it stands.
const hostPeopleField = (
  label: 'People this host is for',
  help: 'Leave empty and the host works it out: 4 GiB of memory for each person.',
);
