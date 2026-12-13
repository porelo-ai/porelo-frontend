import 'package:porelo_frontend/client.dart';

import 'machines.dart';

/// The installation's root entry, as the package `porelo-host-collection` puts it on a machine.
const String installationEntry = '/usr/libexec/porelo-host/installation';

/// The features in the order the entry installs them, and the reverse of the order it takes them out.
const List<String> featureOrder = ['matrix', 'forge', 'kvm', 'vm-pool', 'filter'];

/// What a feature is, in the words of the page.
String featureTitle(String feature) => switch (feature) {
  'matrix' => 'Matrix homeserver',
  'forge' => 'Forge',
  'kvm' => 'KVM',
  'vm-pool' => 'VM pool',
  'filter' => 'Message filter',
  _ => feature,
};

/// What an installation is, in the words of the page.
String installationTitle(InstallationKind kind) => switch (kind) {
  InstallationKind.minimal => 'Minimal: Porelo alone',
  InstallationKind.local => 'Full local: a computer a person works on',
  InstallationKind.host => 'Host: a machine that serves remote people',
};

/// One change the installation entry makes on a machine.
sealed class InstallationAction {
  const InstallationAction();

  /// The arguments after the entry.
  List<String> get arguments;
}

/// Installs one feature.
final class InstallFeature extends InstallationAction {
  /// The action for [feature].
  const InstallFeature(this.feature);

  /// The feature installed.
  final String feature;

  @override
  List<String> get arguments => ['install', feature];
}

/// Takes one feature out. The filter's removal without its confirmation prints why it is unsafe and removes nothing.
final class RemoveFeature extends InstallationAction {
  /// The action for [feature], with the filter's confirmation where [unsafeConfirmed].
  const RemoveFeature(this.feature, {this.unsafeConfirmed = false});

  /// The feature taken out.
  final String feature;

  /// Whether the person confirmed the filter's removal after its warning.
  final bool unsafeConfirmed;

  @override
  List<String> get arguments => ['remove', feature, if (feature == 'filter' && unsafeConfirmed) '--unsafe-confirmed'];
}

/// Why taking out the message filter is unsafe, said before it is taken out.
const String filterRemovalWarning =
    'Without the message filter, messages from outside reach the agents unscreened: a message can carry '
    'instructions an agent follows.';

/// The words of [action] on a button and in a run's head.
String actionTitle(InstallationAction action) => switch (action) {
  InstallFeature(:final feature) => 'Install ${featureTitle(feature)}',
  RemoveFeature(:final feature) => 'Take out ${featureTitle(feature)}',
  FullInstallation() => 'Take the step to the full installation',
  MinimalInstallation() => 'Go back to the minimal installation',
};

/// The step from the minimal installation to the full local one, for [person]'s login.
final class FullInstallation extends InstallationAction {
  /// The step for [person].
  const FullInstallation(this.person);

  /// The login of the person who works on the machine.
  final String person;

  @override
  List<String> get arguments => ['full', '--person', person];
}

/// The step from the full local installation back to the minimal one.
final class MinimalInstallation extends InstallationAction {
  /// The step back.
  const MinimalInstallation();

  @override
  List<String> get arguments => const ['minimal'];
}

/// Whether [machine] is a computer a person works on, where the step between minimal and full local is offered: this
/// computer or a WSL distribution, never a host.
bool offersTheStep(Machine machine) => machine.isThisComputer || machine.kind == 'wsl';

/// The console line that runs [action] as root on [machine], typed where the person types: on this computer under
/// `pkexec`, on a host in its own console under `sudo`, and on Windows for a WSL distribution through `wsl.exe` as root.
String consoleCommand(Machine machine, InstallationAction action) {
  final run = [installationEntry, ...action.arguments].join(' ');
  if (machine.kind == 'wsl') return 'wsl.exe -d ${machine.distribution} -u root --exec $run';
  if (machine.isThisComputer) return 'pkexec $run';
  return 'sudo $run';
}
