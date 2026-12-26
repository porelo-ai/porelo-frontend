import 'connections.dart' show inTheLoginShell, quoteForAShell;
import 'machines.dart';
import 'organization_source.dart';

/// Whether [machine] is reached over ssh, so a console on it is a shell on another computer: never this computer, a
/// WSL distribution, or a socket somebody else forwards. A Lima VM is another computer in this, wherever it runs.
bool sshConsoleOffered(Machine machine) =>
    machine.needsATunnel && (machine.kind.isEmpty || machine.kind == 'host' || machine.isLima);

/// Whether the person [view] reads as may switch [machine]'s console to root: root on a host takes exactly the card
/// keys of the persons the organization lists as that machine's admins, so an Organization Admin not listed is not
/// offered it, and a machine no card names has no root here at all.
bool rootConsoleOffered(Machine machine, OrganizationView? view) {
  final card = machine.hostCard;
  if (card == null || view == null || !sshConsoleOffered(machine) || !view.holdsRoles) return false;
  return view.hosts.any((host) => host.name == card.name && host.admins.contains(view.me));
}

/// The console's command line on [machine]: ssh with exactly the options every other command to it takes, so the key
/// is the agent's and the host key the pinned one, a terminal, and the host as the machine names it; [asRoot] logs in
/// as root instead of the card's account.
///
/// No remote command follows the host, so the far end starts the account's own login shell.
List<String> sshConsoleCommand(Machine machine, {bool asRoot = false}) {
  final options = _sshOptionsOf(machine, asRoot: asRoot);
  if (!asRoot) return [openSsh('ssh'), ...options, '-t', machine.host];
  return [openSsh('ssh'), ...ownConnection(options), '-t', 'root@${machine.host}'];
}

/// The command line that runs [program] with [arguments] on [machine] as the card's account: ssh with exactly the
/// options of [sshConsoleCommand], no terminal, and the account's login shell running `env` to name [uid]'s runtime
/// directory, `/run/user/<uid>`, for the program. Every word, the program's too, reaches the far shell as one quoted
/// word, so none is read there as syntax.
List<String> sshRunCommand(Machine machine, int uid, String program, List<String> arguments) {
  final options = _sshOptionsOf(machine, asRoot: false);
  final line = ['env', 'XDG_RUNTIME_DIR=/run/user/$uid', program, ...arguments].map(quoteForAShell).join(' ');
  return [openSsh('ssh'), ...options, '-o', 'BatchMode=yes', machine.host, inTheLoginShell(line)];
}

/// The ssh options every line to [machine] takes, after the checks that refuse a machine ssh does not reach; a
/// [StateError] says why.
List<String> _sshOptionsOf(Machine machine, {required bool asRoot}) {
  if (!sshConsoleOffered(machine)) throw StateError('${machine.name} is not reached over ssh.');
  // What the page says of an entry it cannot reach: an obsolete key file, a card's unverified host or missing config.
  if (machine.whyNotReachableHere case final why?) throw StateError(why);
  // ssh would read such a host as an option, and an option can run a command here.
  if (machine.host.startsWith('-')) throw StateError('A machine’s ssh address must not start with a dash.');
  final card = machine.hostCard;
  if (asRoot && card == null) throw StateError("Only a machine an organization's card names has a root console here.");
  if (card != null && (machine.sshConfig.isEmpty || machine.host != card.name)) {
    throw StateError("${machine.name} needs its card's own SSH configuration.");
  }
  final List<String> options;
  try {
    options = machine.loginSshOptions;
  } on FormatException catch (error) {
    throw StateError("${machine.name}'s SSH configuration could not be found: ${error.message}");
  }
  // The key is the agent's alone: an entry that would hand ssh a key file opens nothing.
  if (options.contains('-i')) throw StateError('${machine.name} names a key file, which the console never uses.');
  return options;
}

/// [options] with a connection of their own instead of the card's master: the master's path does not name the login,
/// so another login through it would ride the person's own connection and open their shell.
List<String> ownConnection(List<String> options) {
  // A line that goes through the master in any other form than the one known here opens nothing, never the person's.
  if (options.contains('ControlMaster=no') && !options.contains('ProxyCommand=false')) {
    throw StateError('The console cannot tell how this machine’s connection is shared, so it opens no root login.');
  }
  return [
    for (final option in options)
      if (option == 'ProxyCommand=false') ...['ControlPath=none', '-o', 'ProxyCommand=none'] else option,
  ];
}

/// Why the console of [machine] cannot be opened, in the words [sshConsoleCommand] refuses with; null where it can.
String? sshConsoleRefusal(Machine machine, {bool asRoot = false}) {
  try {
    sshConsoleCommand(machine, asRoot: asRoot);
    return null;
  } on StateError catch (refused) {
    return refused.message;
  }
}
