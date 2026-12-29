import 'add_machine.dart';
import 'machine_setup.dart' show MachineSetup, MachineSetupFailed;
import 'parts_there.dart' show featureOf;
import 'product.dart' show windowTakesSnapshots;
import 'settings.dart';
import 'wanted_parts.dart';

/// The account the setup script makes for work where the person logs in as root, whom no task may run as.
const accountForRoot = 'agents';

/// What Porelo's setup script is called with for a machine that is added.
class SetupOptions {
  /// Constructor taking the account tasks run as, the agents' packages, and what is chosen besides.
  const SetupOptions({
    required this.user,
    required this.agents,
    this.filter = true,
    this.gvisor = false,
    this.closesServer = false,
    this.entry = false,
  });

  /// What [adding] says, for the person's [login] there.
  factory SetupOptions.of(AddMachine adding, {required String login}) => SetupOptions(
    user: login == 'root' ? accountForRoot : login,
    agents: adding.wantedAgents,
    filter: adding.wantedParts.contains(WantedPart.filter),
    gvisor: adding.wantedParts.contains(WantedPart.gvisor),
    closesServer: adding.closesTheServer,
    entry: adding.people == null && adding.wantedParts.any((part) => featureOf(part) != null),
  );

  /// The account tasks run as.
  final String user;

  /// The packages of the agents.
  final List<String> agents;

  /// Whether messages from outside are screened.
  final bool filter;

  /// Whether the gVisor runtime is installed.
  final bool gvisor;

  /// Whether the firewall is closed but for SSH and only keys log in.
  final bool closesServer;

  /// Whether the machine gets porelo-host's installation entry, which installs the parts that run beside Porelo. A
  /// server for a number of people is set up by the collection this window carries instead.
  final bool entry;

  /// The options, each a word of its own. What a field or a kept setup held is checked once more here, since this
  /// reaches a command line of root's.
  List<String> arguments({bool? snapshots}) {
    if (!Settings.isUserName(user) || user == 'root') {
      throw MachineSetupFailed('"$user" cannot be an account for work.');
    }
    return [
      ...['--user', user],
      ...besideTheUser(snapshots: snapshots),
    ];
  }

  /// [arguments] without the account, for a line that names it where it runs.
  List<String> besideTheUser({bool? snapshots}) {
    if (agents.isEmpty) throw const MachineSetupFailed('Choose at least one agent.');
    for (final each in agents) {
      if (!MachineSetup.isPackageName(each)) throw MachineSetupFailed('"$each" cannot be a package name.');
    }
    return [
      for (final each in agents) ...['--with', each],
      if (entry) ...['--with', 'porelo-host-collection'],
      if (gvisor) '--with-gvisor',
      // The person left it out in this window, so the script asks for no second yes at a terminal.
      if (!filter) ...['--without', 'filter', '--unsafe-confirmed'],
      if (closesServer) '--close-server',
      if (snapshots ?? windowTakesSnapshots()) ...['--distribution', 'snapshots'],
    ];
  }
}
