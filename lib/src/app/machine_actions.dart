import 'dart:async';
import 'dart:io';

import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show HostFilesRefused;

import 'connections.dart';
import 'credential_instances.dart' show forgeSignInCommand, signedInWords;
import 'fleet_model.dart';
import 'lost_contact.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'new_connection.dart';
import 'operations.dart';
import 'organization_source.dart';
import 'settings.dart';
import 'start_agents.dart';
import 'start_work.dart';
import 'vault_unlock.dart';

/// What a machine's use cases need of the window they were asked from, answered by the window: whether it still
/// shows the machine, the words it says, and the terminal it opens there.
abstract interface class MachineWindow {
  /// Whether the window is still there and still lists [machine], after a wait.
  bool stillThere(Machine machine);

  /// Says, where every page shows it, that nothing was done on [machine], as it is listed and not watched yet.
  void notWatchedYet(Machine machine);

  /// Says [words] in the status line of [machine] while it is watched, else where every page shows it.
  void say(String words, Machine machine);

  /// Runs [command] on [machine] in a terminal, with [title] and [explanation] above it, until it is closed.
  /// [forwardsALoginReply] lets a sign-in's browser reach the machine's own address for its answer. Answers the
  /// program's exit code, or null where none was seen.
  Future<int?> inATerminal(
    Machine machine, {
    required String title,
    required String explanation,
    required List<String> command,
    bool forwardsALoginReply = false,
  });
}

/// What the warning before forgetting a machine that is the person's to look after settled on.
enum ForgetWarning {
  /// Left without an answer: nothing is done.
  cancel,

  /// The machine is to be taken down instead; it stays listed.
  takeDown,

  /// The machine is to be forgotten all the same.
  forget,
}

/// The questions forgetting a machine asks the person, each a dialog of the window.
abstract interface class ForgetAsks {
  /// The warning for a machine that is the person's to look after, which also offers its take-down.
  Future<ForgetWarning> warn(Machine machine);

  /// Runs the machine's take-down, as its command on the host's page would.
  void takeDown(Machine machine);

  /// Whether to forget a machine whose ssh entry was not written here.
  Future<bool> confirm(Machine machine);

  /// Whether to forget a machine whose ssh entry was written here, and whether that entry goes with it: null when
  /// it is not to be forgotten, else whether the entry is removed.
  Future<bool?> confirmWithTheEntry(Machine machine);

  /// Leaves the pages of [machine] for the list of machines, before it is gone.
  void leave(Machine machine);
}

/// The use cases a person runs on one machine from the window: forgetting it, adding a connection and storing its
/// value, storing the credential a start lacks, and starting the agents of a project. Each runs its steps, in their
/// order and under their rules, and asks the window only through what it is given.
class MachineActions {
  /// Constructor taking the list of machines and the operations shown.
  MachineActions({
    required this.machines,
    required this.operations,
    required this.window,
    this.unlockCommand = unlockCommandFor,
  });

  /// The machines watched, which a machine is forgotten from.
  final Machines machines;

  /// The operations shown, where removing an ssh entry runs.
  final Operations operations;

  /// The window asked whether a machine is still shown, and where words are said.
  final MachineWindow window;

  /// Makes the command [unlock] opens a machine's vault with, or null where it has none; stood in for in tests.
  final List<String>? Function(Machine machine) unlockCommand;

  /// What this interface says forgetting a machine does, in every question about it.
  static const forgetting =
      'This interface stops watching it and takes down the tunnel it raised to it. Nothing on the machine '
      'changes: its Porelo, its work and its vault stay as they are, and Add a machine… adds it again.';

  /// Whether forgetting [machine] needs a warning: it is this person's to look after, by the organization in [view]
  /// or by having set it up here. Anyone else's server is simply taken off their own list.
  static bool warnsOnForgetting(Machine machine, OrganizationView? view, Settings settings) {
    if (machine.kind != 'host') return false;
    final card = view?.hosts.where((host) => host.name == machine.hostCard?.name).firstOrNull;
    return card == null || card.admins.contains(view!.me) || settings.hostUp(machine.hostProject) != null;
  }

  /// Forgets [machine] after the questions it needs: a warning where [warns], which may take it down instead, and a
  /// confirmation that offers to remove the ssh entry written for it here. Never the last machine, nor one always
  /// listed; nothing more once the window is gone.
  Future<void> forget(Machine machine, {required bool warns, required ForgetAsks asks}) async {
    if (!window.stillThere(machine)) return;
    if (machines.all.length < 2 || machine.isAlwaysListed) return;
    if (warns) {
      final decision = await asks.warn(machine);
      if (!window.stillThere(machine)) return;
      if (decision == ForgetWarning.takeDown) asks.takeDown(machine);
      if (decision != ForgetWarning.forget) return;
    }
    final setup = machines.setup;
    // Only what the wizard wrote is offered, and only ever offered: an entry somebody wrote or
    // changed by hand is theirs, and a key another entry uses would break that one.
    final written = machine.needsATunnel ? setup.entryWrittenFor(machine.host) : null;
    if (written == null && machine.kind != 'host') {
      final yes = await asks.confirm(machine);
      if (!yes || !window.stillThere(machine)) return;
    }
    var removeEntry = false;
    if (written != null) {
      final yes = await asks.confirmWithTheEntry(machine);
      if (yes == null || !window.stillThere(machine)) return;
      removeEntry = yes;
    }
    // Back to the list of machines, where it was removed from (walk 9): never to a
    // page of the machine that is gone.
    asks.leave(machine);
    await machines.forget(machine);
    if (written == null || !removeEntry) return;
    operations.run(
      title: 'Forget ${machine.name}',
      machine: machine.name,
      output: () async* {
        yield await setup.removeHostEntry(machine.host);
      }(),
    );
  }

  /// Asks what to declare on [machine], declares it, and brings its value to the machine the way the wizard settled
  /// on. [ask] is the wizard, given a dry run of the declaration as its check, answering null when it was left.
  /// Nothing more once [stillWatching] says the machine's tools were left.
  Future<void> addAConnection(
    Machine machine, {
    required FleetModel fleet,
    required MachineTools tools,
    required bool Function() stillWatching,
    required Future<NewCredential?> Function(Future<CredentialDeclared> Function(NewCredential asked) check) ask,
  }) async {
    final connections = tools.connections;
    final backend = fleet.backend;
    if (fleet.offers(PoreloFunction.gate)) await tools.run(() => connections.lookAtAdapters(backend));
    if (!stillWatching()) return;
    final asked = await ask((asked) => asked.declareOn(backend, dryRun: true));
    if (asked == null || !stillWatching()) return;
    if (asked.storing == Storing.signIn) {
      final command = onTheMachine(machine, forgeSignInCommand(asked.instance, id: asked.id), terminal: true);
      if (command == null) return fleet.say('No terminal can be opened on ${machine.name} from here.');
      final code = await window.inATerminal(
        machine,
        title: 'Sign in at ${asked.instance.address} on ${machine.name}',
        explanation:
            'Follow the address the terminal shows and confirm there, in your browser. ${machine.name} stores what '
            'the forge grants as ${asked.id}; no token is typed, and none passes through this program.',
        command: command,
        forwardsALoginReply: true,
      );
      if (!stillWatching()) return;
      await tools.run(() => connections.lookAt(backend, machine.name));
      if (!stillWatching()) return;
      if (code != 0) {
        return fleet.say('The sign-in on ${machine.name} ended without a credential, so nothing was stored.');
      }
      if (connections.problem case final problem?) {
        return fleet.say('${machine.name} could not say what the sign-in stored: $problem');
      }
      // The id the wizard gave names the record; an earlier one of that id was replaced by the sign-in's exit 0.
      fleet.say(
        signedInWords(connections.all, asked.instance, before: const <String>{}, id: asked.id) ??
            '${machine.name} holds no credential ${asked.id} after that sign-in.',
      );
      return;
    }
    await tools.run(() => connections.declare(backend, asked));
    final declared = connections.declared;
    if (!stillWatching() || declared == null) return;
    // A value still to be stored is MISSING_VALUE by design; any other refusal stores nothing and says why.
    if (declared.outcome != 'READY' && declared.outcome != 'MISSING_VALUE') {
      return fleet.say(
        declared.detail.isNotEmpty
            ? declared.detail
            : '${machine.name} refused ${asked.id}: ${declared.outcome.isEmpty ? 'it gave no outcome' : declared.outcome}.',
      );
    }
    switch (asked.storing) {
      case Storing.nothing:
        break;
      case Storing.sendTheKey:
        final refused = await sendAKey(
          machine,
          fleet: fleet,
          tools: tools,
          stillWatching: stillWatching,
          pasted: asked.key,
        );
        if (refused != null) fleet.say(refused);
      case Storing.onTheMachine:
        await storeOnTheMachine(machine, fleet: fleet, tools: tools, stillWatching: stillWatching);
      case Storing.inATerminal:
        await storeInATerminal(machine, fleet: fleet, tools: tools, stillWatching: stillWatching);
      case Storing.signIn:
        break;
    }
  }

  /// Runs the declared store command on [machine], which reads the value from its own disk.
  Future<void> storeOnTheMachine(
    Machine machine, {
    required FleetModel fleet,
    required MachineTools tools,
    required bool Function() stillWatching,
  }) async {
    final connections = tools.connections;
    final declared = connections.declared;
    final command = declared == null ? null : onTheMachine(machine, declared.storeCommand, terminal: false);
    if (command == null) return;
    final failed = await machines.setup.storeOnTheMachine(command, '');
    if (!stillWatching()) return;
    fleet.say(
      failed == null
          ? 'The key ${declared!.record.id} is in the vault on ${machine.name}.'
          : 'Copying the key into the vault did not work: $failed',
    );
    if (failed == null) await tools.run(() => connections.lookAt(fleet.backend, machine.name));
  }

  /// Stores the declared value on [machine] by typing it into a terminal there, then reads again.
  Future<void> storeInATerminal(
    Machine machine, {
    required FleetModel fleet,
    required MachineTools tools,
    required bool Function() stillWatching,
  }) async {
    final connections = tools.connections;
    final declared = connections.declared;
    final command = declared == null ? null : onTheMachine(machine, declared.storeCommand, terminal: true);
    if (command == null) return;
    await window.inATerminal(
      machine,
      title: 'Store ${declared!.record.id} on ${machine.name}',
      explanation:
          'Type or paste the value into the terminal. It goes straight to the machine '
          'and never through this program, and nothing here keeps it.',
      command: command,
    );
    if (!stillWatching()) return;
    await tools.run(() => connections.lookAt(fleet.backend, machine.name));
  }

  /// Sends a key to the declared store command on its standard input: a [file] of this computer's, read at the
  /// moment it is sent, or what was [pasted]. Held for that moment and nowhere after. Answers why nothing was stored,
  /// or null once it was.
  Future<String?> sendAKey(
    Machine machine, {
    required FleetModel fleet,
    required MachineTools tools,
    required bool Function() stillWatching,
    String? file,
    String? pasted,
  }) async {
    final connections = tools.connections;
    final declared = connections.declared;
    final command = declared == null ? null : onTheMachine(machine, declared.storeCommand, terminal: false);
    if (command == null) return 'This machine is not one keys are sent to from here.';
    String value;
    try {
      // Read at once and whole: a key is a few hundred bytes, and nothing else waits on it.
      value = file != null ? File(file).readAsStringSync() : pasted ?? '';
    } on FileSystemException catch (ex) {
      return 'That key could not be read: ${ex.osError?.message ?? ex.message}';
    }
    if (declared!.record.kind == 'ssh-key') {
      final wrong = notAPrivateKey(value);
      if (wrong != null) return wrong;
    } else if (value.trim().isEmpty) {
      return 'There is nothing in it to send.';
    }
    final failed = await machines.setup.storeOnTheMachine(command, value.endsWith('\n') ? value : '$value\n');
    if (!stillWatching()) return null;
    if (failed != null) {
      fleet.say('Storing the key did not work: $failed');
      return 'Storing the key did not work: $failed';
    }
    fleet.say('The key ${declared.record.id} is stored on ${machine.name}.');
    await tools.run(() => connections.lookAt(fleet.backend, machine.name));
    return null;
  }

  /// Stores the credential [starting] said is missing, by the line [machine] names for its provider, in a terminal
  /// there, then asks the machine again whether work can start. Nothing more once [formStillOn] says the start form
  /// was closed or opened on another machine.
  Future<void> storeTheCredentialToStart(
    Machine machine, {
    required StartWork starting,
    required bool Function() formStillOn,
  }) async {
    final readiness = starting.readiness;
    if (readiness == null || !machines.all.contains(machine)) return;
    const explanation =
        'Type or paste it into the terminal. It goes straight to the machine and never '
        'through this program, and nothing here keeps it.';
    // The machine's own command, as arguments, where it gives one.
    final named = onTheMachine(machine, readiness.storeCommand, terminal: true);
    if (named != null) {
      await window.inATerminal(
        machine,
        title: 'Store ${readiness.credential.isEmpty ? 'the credential' : readiness.credential}',
        explanation: explanation,
        command: named,
      );
      if (!formStillOn()) return;
      await starting.askAgain();
      return;
    }
    // A Porelo older than the field: the provider's line, run as the machine wrote it.
    final Providers providers;
    final fleet = machines.watching(machine);
    if (fleet == null) return window.notWatchedYet(machine);
    try {
      providers = await fleet.backend.providers();
    } on Exception catch (ex) {
      // Pressed from a dialog nobody awaits: said here, or it reaches nobody.
      if (!window.stillThere(machine)) return;
      window.say('The machine could not say how to store a credential for ${readiness.provider}: $ex', machine);
      return;
    }
    final provider = providers.providers.where((each) => each.name == readiness.provider).firstOrNull;
    final command = provider == null ? null : onTheMachineAsWritten(machine, provider.storeCommand);
    // No terminal for a form closed, or opened on another machine, while the machine answered.
    if (!window.stillThere(machine) || !formStillOn()) return;
    if (command == null) {
      fleet.say('${machine.name} names no way to store a credential for ${readiness.provider}.');
      return;
    }
    await window.inATerminal(
      machine,
      title: 'Store the credential for ${provider!.label.isEmpty ? provider.name : provider.label}',
      explanation: explanation,
      command: command,
    );
    if (!formStillOn()) return;
    await starting.askAgain();
  }

  /// Opens the wizard that starts the agent each repository of the project [name] names, on [machine] as watched
  /// by [fleet]: read again, the project taken if the machine carries it, and refused in words where it lacks what
  /// the wizard needs. [signInOn] puts the sign-in of [starting] on the machine, and [openWizard] answers once the
  /// wizard is closed, however it was left; what it left is said then.
  Future<void> startTheAgents(
    Machine machine,
    String name, {
    required FleetModel fleet,
    required StartAgents starting,
    required void Function(StartAgents starting) signInOn,
    required Future<void> Function(StartAgents starting) openWizard,
  }) async {
    await fleet.refresh(quietly: true);
    if (!window.stillThere(machine)) return;
    final why = await takeIfCarried(fleet, name);
    if (!window.stillThere(machine)) return;
    if (why != null) return fleet.say(why);
    final project = listed(fleet, name);
    if (project == null) return;
    // A row's agent comes with its file, so this is the first it can be said for a project just taken.
    if (StartAgents.whyNot(project) case final lacking?) return fleet.say(lacking);
    signInOn(starting);
    unawaited(starting.open(fleet.backend, project));
    await openWizard(starting);
    // Closed however it was left: nothing more starts, and a sign-in that runs goes on on the machine, which is said.
    starting.signing.attachHere = null;
    final left = starting.left;
    starting.left = null;
    if (left != null && machines.all.contains(machine)) window.say(left, machine);
  }

  /// Makes [machine]'s vault by a passphrase chosen in a terminal there, then asks the machine whether it is there:
  /// the terminal's exit code is not the verdict. Nothing more once [stillWatching] says the machine's tools were
  /// left.
  Future<void> makeTheVault(
    Machine machine, {
    required FleetModel fleet,
    required MachineTools tools,
    required bool Function() stillWatching,
  }) async {
    final command = makeCommandFor(machine);
    if (command == null) return;
    await window.inATerminal(
      machine,
      title: 'Make the vault on ${machine.name}',
      explanation:
          'Choose a passphrase and type it twice. It goes straight to the machine and '
          'never through this program, and nothing here keeps it. The vault is open afterwards, '
          'so this device can be enrolled next.',
      command: command,
    );
    if (!stillWatching()) return;
    await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
  }

  /// Opens [machine]'s vault by its passphrase, in the terminal [unlockInATerminal] opens there, then asks the
  /// machine whether it is open, the terminal's exit code being no verdict, and reads the machine again. A command
  /// that cannot be made is said; nothing more once [stillWatching] says the machine's tools were left.
  Future<void> unlock(
    Machine machine, {
    required FleetModel fleet,
    required MachineTools tools,
    required bool Function() stillWatching,
    required Future<void> Function(List<String> command) unlockInATerminal,
  }) async {
    final List<String>? command;
    try {
      command = unlockCommand(machine);
    } on FormatException catch (error) {
      fleet.say(error.message);
      return;
    } on HostFilesRefused catch (error) {
      fleet.say(error.message);
      return;
    }
    if (command == null) return;
    await unlockInATerminal(command);
    if (!stillWatching()) return;
    await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
    if (!stillWatching()) return;
    await fleet.refresh(quietly: true);
  }

  /// The project [name] as [fleet] lists it, or null where it lists none of that name.
  static Project? listed(FleetModel fleet, String name) =>
      fleet.projects.where((each) => each.project.name == name).firstOrNull?.project;

  /// Takes [name] if [fleet]'s machine carries it and this person has not taken it yet, at a person's act: a list
  /// never does, as a take fetches and may ask a token. Answers why it could not be, in words, or null.
  static Future<String?> takeIfCarried(FleetModel fleet, String name) async {
    if (listed(fleet, name)?.carried != true) return null;
    final String words;
    try {
      final taken = await fleet.backend.takeProject(name);
      if (taken.taken) {
        await fleet.refresh(quietly: true);
        return null;
      }
      words = taken.words.isEmpty ? 'The machine did not say why.' : taken.words;
    } on FeatureNotSupported {
      return 'This machine carries $name, and starting there from here needs a newer Porelo on it.';
    } on DaemonRefusal catch (refused) {
      return '$name could not be taken on this machine: ${refused.name}';
    } on UnreadableAnswer catch (unread) {
      return '${lostContact(unread)}. Whether $name was taken is not known.';
    } on Disconnected {
      return '$name could not be taken: the connection to this machine was lost.';
    }
    return '$name could not be taken on this machine: $words';
  }
}
