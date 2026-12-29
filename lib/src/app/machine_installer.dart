import 'dart:io' show Process;

import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'add_machine.dart';
import 'connection_trial.dart' show Trial;
import 'first_start.dart';
import 'host_session.dart' show poreloHost;
import 'install_run.dart';
import 'lima_setup.dart';
import 'machine_install.dart';
import 'machine_setup.dart' show MachineSetupFailed;
import 'machines.dart' show Machine, openSsh;
import 'parts_there.dart';
import 'product.dart' show windowTakesSnapshots;
import 'root_there.dart';
import 'setup_on_machine.dart';
import 'setup_options.dart';
import 'setup_script.dart';
import 'tunnel.dart' show Tunnels;
import 'wsl.dart' show Wsl;
import 'wsl_there.dart';

/// Makes the installation on a machine that is added, for each way a machine is reached.
class MachineInstaller {
  /// Constructor taking how a machine is tried and its vault's passphrases counted, and the connections of this window.
  /// [start] starts a program over SSH or on this computer, in a test another one.
  MachineInstaller({required this.trying, required this.countKeyslots, required this.tunnels, this.start});

  /// Tries a machine the way watching it would.
  final Future<Trial> Function(Machine machine) trying;

  /// How many ways into a machine's vault there are, or null where that could not be asked.
  final Future<int?> Function(Machine machine) countKeyslots;

  /// The connections of this window.
  final Tunnels tunnels;

  /// Starts a program, or null for the real one.
  final Future<Process> Function(List<String> command)? start;

  Map<String, String> _agents(AddMachine adding) => {
    for (final each in poreloAgents)
      if (adding.wantedAgents.contains(each.package)) each.package: each.name,
  };

  InstallParts _parts(
    AddMachine adding, {
    required String where,
    required String login,
    required RootThere there,
    required RootThere account,
    required Machine Function(int uid) machineFor,
    required PassphraseWay way,
  }) {
    final options = SetupOptions.of(adding, login: login);
    // What cannot be asked for stops here, before anything runs.
    final forWhat = '$where ${options.arguments().join(' ')}';
    final wanted = adding.wantedParts.where((part) => featureOf(part) != null).toList();
    // The pool brings the forge itself, and is named beside it where both were ticked.
    final features = [for (final part in wanted) featureOf(part)!];
    final forParts = '$forWhat ${features.join(' ')}';
    final people = adding.people;
    final titles = wanted.map((part) => part.title).join(', ');
    final done = [
      if (wanted.isNotEmpty) '$titles ${wanted.length == 1 ? 'is' : 'are'} installed',
      if (people != null && people > 1) 'The memory is shared among $people people',
    ];
    return (
      run: InstallRun(
        setup: SetupOnMachine(asRoot: there.asRoot, asTheAccount: there.asTheLogin),
        options: options,
        script: carriedSetupScript,
        run: adding.runLeftFor(forWhat),
        remember: (run) => keepTheRun(adding, run, forWhat: forWhat),
      ),
      start: FirstStart(
        account: options.user,
        asTheAccount: account.asTheLogin,
        asRoot: login == 'root' ? there.asRoot : null,
        agents: _agents(adding),
        machineFor: machineFor,
        trying: trying,
        countKeyslots: countKeyslots,
      ),
      way: way,
      parts: people != null
          ? partsOfAnOwnServer(
              there,
              address: adding.address,
              person: options.user,
              uid: () => account.uid,
              people: people,
              features: features,
              snapshots: windowTakesSnapshots(),
              porelo: poreloHost(),
            )
          : features.isEmpty
          ? null
          : partsByTheEntry(
              there,
              features,
              person: options.user,
              run: adding.partsRunLeftFor(forParts),
              remember: (run) => adding.keepsPartsRun(run, forWhat: forParts),
            ),
      partsDone: done.isEmpty ? null : done.join('. '),
    );
  }

  /// The installation on the machine [adding] names, as [login] and by [toRoot]: over ssh, or on this computer where
  /// that is the place. [password] is what `sudo` is told where it asks.
  MachineInstall onMachine(
    AddMachine adding, {
    required String login,
    required ToRoot toRoot,
    required String Function() password,
  }) => MachineInstall(
    parts: () async {
      final here = adding.place == MachinePlace.thisLinux;
      if (here && login == 'root') {
        throw const MachineSetupFailed(
          'This window runs as root, and no task may. Log in as yourself and start it again.',
        );
      }
      final account = login == 'root' ? accountForRoot : login;
      final address = adding.address;
      final host = here ? null : '$account@$address';
      return _parts(
        adding,
        where: here ? 'this computer' : '$login@$address',
        login: login,
        there: RootThere(
          toRoot: toRoot,
          destination: here ? null : '$login@$address',
          password: password,
          start: start,
        ),
        account: RootThere(toRoot: ToRoot.sudo, destination: host, start: start),
        machineFor: (uid) => Machine(
          name: adding.name,
          socketPath: here ? '/run/user/$uid/porelo/porelod.sock' : Machine.endpointFor(adding.name),
          host: host ?? '',
          remoteSocket: here ? '' : '/run/user/$uid/porelo/porelod.sock',
          rootLogin: here ? '' : '$login@$address',
        ),
        way: (run) => run(host == null ? FirstStart.command : passphraseOverSsh(host)),
      );
    },
  );

  /// The installation in a VM of this Mac: a new one with [memoryGb] GB, or for null the one chosen in [setup].
  MachineInstall inTheVm(AddMachine adding, LimaSetup setup, {int? memoryGb}) => MachineInstall(
    makeTheVm: memoryGb == null ? null : () => _make(setup, memoryGb),
    parts: () async {
      if (await setup.whyNotNow() case final why?) throw MachineSetupFailed(why);
      final (vm, lima) = (setup.chosen!, setup.lima);
      final hostKey = await lima.hostKey(await lima.running(vm));
      final there = RootThere(
        toRoot: ToRoot.sudo,
        through: (command, run) => throughLima(tunnels, lima, vm, command, run, terminal: false),
      );
      return _parts(
        adding,
        where: 'the VM $vm',
        login: setup.user,
        there: there,
        account: there,
        machineFor: (uid) => Machine.lima(name: adding.name, vm: vm, hostKey: hostKey),
        way: (run) => setup.wayIn(vm, FirstStart.command, run),
      );
    },
  );

  /// The installation in a WSL [distribution] of this computer, whose own user is [login].
  MachineInstall inWsl(AddMachine adding, {required String distribution, required String login}) => MachineInstall(
    parts: () async {
      if (login == 'root') throw MachineSetupFailed(rootIsTheUserOf(distribution));
      final there = rootInWsl(distribution);
      return _parts(
        adding,
        where: 'the WSL distribution $distribution',
        login: login,
        there: there,
        account: there,
        machineFor: (_) => wslMachine(adding.name, distribution),
        way: (run) => run(Wsl.runIn(distribution, FirstStart.command)),
      );
    },
  );

  /// Makes the VM, or finds the one made here before; answers why there is none.
  static Future<String?> _make(LimaSetup setup, int memoryGb) async {
    await setup.look();
    // The name was free when it was shown, so one that has it now was made here: looked at again, never made twice.
    if (setup.vms?.any((each) => each.name == setup.vmName) ?? false) {
      if (!setup.makingFailed && setup.chosen == null) {
        setup.choose(setup.vmName);
        await setup.check();
      }
    } else {
      await setup.make(setup.definition(memoryGb));
    }
    if (setup.makingFailed) return setup.stopped ?? 'The VM was not made.';
    if (setup.offersTheSetup) return null;
    return setup.checks.findings.where((each) => !each.passed).lastOrNull?.words ?? 'The VM does not answer.';
  }
}

/// The command of the terminal in which the person chooses the vault's passphrase as [host], an account and its machine.
/// What ssh refuses, it says there.
List<String> passphraseOverSsh(String host) => [
  openSsh('ssh'),
  '-t',
  for (final option in const ['StrictHostKeyChecking=yes', 'ForwardAgent=no', 'ForwardX11=no']) ...['-o', option],
  '--',
  host,
  FirstStart.command.map(quoteForAShell).join(' '),
];

/// Keeps with the answers of [adding] that the setup called [run] is started [forWhat]. Where that fails, the answers
/// name the run they named before, and it throws.
Future<void> keepTheRun(AddMachine adding, String run, {required String forWhat}) async {
  final before = adding.setupRun;
  try {
    await adding.startsRun(run, forWhat: forWhat);
  } on Exception {
    adding.setupRun = before;
    rethrow;
  }
}
