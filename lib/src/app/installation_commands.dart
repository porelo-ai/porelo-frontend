import 'machines.dart';

/// The installation's root entry, as the package `porelo-host-collection` puts it on a machine.
const String installationEntry = '/usr/libexec/porelo-host/installation';

/// The features in the order the entry installs them, and the reverse of the order it takes them out.
const List<String> featureOrder = ['matrix', 'forge', 'kvm', 'vm-pool', 'filter', 'gvisor'];

/// [login] where it can name the person a machine is set up for: a plain login name of no system account, never root.
String? plainLogin(String? login) =>
    login != null && login != 'root' && RegExp(r'^[A-Za-z_][A-Za-z0-9_.-]{0,31}$').hasMatch(login) ? login : null;

/// What a feature is, in the words of the page.
String featureTitle(String feature) => switch (feature) {
  'matrix' => 'Matrix homeserver',
  'forge' => 'Forge',
  'kvm' => 'KVM',
  'vm-pool' => 'VM pool',
  'filter' => 'Message filter',
  'gvisor' => 'gVisor',
  _ => feature,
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
  const InstallFeature(this.feature, {this.person});

  /// The feature installed.
  final String feature;

  /// The login the machine is set up for, its own person's; null on a host, which refuses one.
  final String? person;

  @override
  List<String> get arguments => [
    'install',
    feature,
    if (person case final login?) ...['--person', login],
  ];
}

/// Takes one feature out. The filter's removal without its confirmation prints why it is unsafe and removes nothing.
final class RemoveFeature extends InstallationAction {
  /// The action for [feature], with the filter's confirmation where [unsafeConfirmed], and the set-up
  /// where [withSetup].
  const RemoveFeature(this.feature, {this.unsafeConfirmed = false, this.withSetup = false});

  /// The feature taken out.
  final String feature;

  /// Whether the person confirmed the filter's removal after its warning.
  final bool unsafeConfirmed;

  /// Whether what no feature needs afterwards goes too, as the person said.
  final bool withSetup;

  @override
  List<String> get arguments => [
    'remove',
    feature,
    if (feature == 'filter' && unsafeConfirmed) '--unsafe-confirmed',
    if (withSetup) '--with-setup',
  ];
}

/// Why taking out the message filter is unsafe, said before it is taken out.
const String filterRemovalWarning =
    'Without the message filter, messages from outside reach the agents unscreened: a message can carry '
    'instructions an agent follows.';

/// What the call [arguments] of the entry changes, in words, with the features its plan's [parts] install beside those
/// named; null for a call this window does not know.
String? callTitle(List<String> arguments, {Iterable<String?> parts = const []}) {
  final named = arguments.skip(1).takeWhile((each) => !each.startsWith('--')).toList();
  if (named.any((each) => !featureOrder.contains(each))) return null;
  final titles = _listed(named.map(featureTitle).toList());
  switch (arguments.firstOrNull) {
    case 'install' when named.isNotEmpty:
      final beside = [
        for (final each in featureOrder)
          if (!named.contains(each) && parts.contains(each)) featureTitle(each),
      ];
      return 'Install $titles${beside.isEmpty ? '' : ', with ${_listed(beside)}'}';
    case 'remove':
      final setup = arguments.contains('--with-setup');
      if (named.isEmpty) return setup ? 'Take out the set-up' : null;
      return 'Take out $titles${setup ? ', with the set-up' : ''}';
  }
  return null;
}

String _listed(List<String> words) =>
    words.length < 2 ? words.join() : '${words.take(words.length - 1).join(', ')} and ${words.last}';

/// The console line that runs [action] as root on [machine], typed where the person types: on this computer under
/// `pkexec`, on a host in its own console under `sudo`, and on Windows for a WSL distribution through `wsl.exe` as root.
String consoleCommand(Machine machine, InstallationAction action) => _asRoot(machine, action.arguments);

/// The console line that takes out a set-up no feature needs, kept at an earlier removal; the window only shows it.
String setupRemovalCommand(Machine machine) => _asRoot(machine, const ['remove', '--with-setup']);

String _asRoot(Machine machine, List<String> arguments) {
  final run = [installationEntry, ...arguments].join(' ');
  if (machine.kind == 'wsl') return 'wsl.exe -d ${machine.distribution} -u root --exec $run';
  if (machine.isThisComputer) return 'pkexec $run';
  return 'sudo $run';
}
