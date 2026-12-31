import 'package:porelo_contracts_daemon/agents.dart' show AgentsContract;
import 'package:porelo_contracts_daemon/egress.dart' show EgressContract;
import 'package:porelo_contracts_daemon/gate.dart' show GateContract;
import 'package:porelo_contracts_daemon/machine.dart' show MachineContract;
import 'package:porelo_contracts_daemon/messaging.dart' show MessagingContract;
import 'package:porelo_contracts_daemon/projects.dart' show ProjectsContract;
import 'package:porelo_contracts_daemon/task_care.dart' show TaskCareContract;
import 'package:porelo_contracts_daemon/task_certificates.dart' show TaskCertificatesContract;
import 'package:porelo_contracts_daemon/task_files.dart' show TaskFilesContract;
import 'package:porelo_contracts_daemon/task_history.dart' show TaskHistoryContract;
import 'package:porelo_contracts_daemon/task_reports.dart' show TaskReportsContract;
import 'package:porelo_contracts_daemon/vault.dart' show VaultContract;

import '../client/models.dart' show PoreloFunction;
import 'commands/command.dart';
import 'fleet_model.dart';
import 'shell_model.dart';

// The one place that says which functions of a machine a page, a part of a page and a command need.
//
// The menu, the pages and the builders of commands ask it, so what a machine does not offer is left out everywhere
// alike. A machine that never said what it offers is taken to offer everything: nothing is called missing before it
// is known. A function that has to be said before it is offered is the exception, [_onceSaid].

/// The functions offered only once a machine said that it has them.
const _onceSaid = {PoreloFunction.takeOut};

/// What a page shows or does that needs a function the rest of the page does not.
enum MachinePart {
  /// What the machine's agents can authenticate against, under its list of agents.
  providers,

  /// The machine's vault among the figures of its page.
  vaultFigure,

  /// The devices that open the machine's vault, in the vault's block of its credentials.
  vaultDevices,

  /// When the machine's health was checked, behind its page's information button.
  healthChecked,

  /// The time limits the machine gives, behind its page's information button.
  timeLimits,

  /// What of a task waits at the gate.
  gate,

  /// Signing and pushing the merge of a change that waits at another machine, asked of this computer's Porelo.
  signedMerge,

  /// Whether a project's environment is prepared, and whether it is older than the project's file.
  environment,

  /// The *Default* project where the machine's own list does not name it.
  defaultProject,

  /// What a task holds that was never pushed.
  heldWork,

  /// What a task was handed, and the record of it.
  handedIn,

  /// What a task may reach.
  egress,

  /// What a task used.
  usage,

  /// What a task reported.
  reports,

  /// The drafts a task showed.
  drafts,

  /// What a task's image was built with.
  imageSettings,

  /// The choice among a task's logs.
  logList,

  /// The lines of a log before those its tail sent.
  earlierLines,

  /// What a terminal showed before it was opened here.
  earlierOutput,

  /// Stopping everything that runs on the machine.
  stopEverything,
}

/// The functions [section] needs; none where the core gives it.
Set<String> functionsOfSection(MachineSection section) => switch (section) {
  MachineSection.credentials => const {VaultContract.name},
  MachineSection.health || MachineSection.installation => const {MachineContract.name},
  // The list of agents is the core's; what they authenticate against is a part of the page.
  MachineSection.agents ||
  MachineSection.tasks ||
  MachineSection.projects ||
  // The organization's card gives the admins, and ssh the console.
  MachineSection.managing ||
  MachineSection.console => const {},
};

/// The functions [part] needs.
Set<String> functionsOfPart(MachinePart part) => switch (part) {
  MachinePart.providers => const {AgentsContract.name},
  MachinePart.vaultFigure => const {VaultContract.name},
  MachinePart.vaultDevices => const {VaultContract.name, MachineContract.name},
  MachinePart.healthChecked || MachinePart.timeLimits => const {MachineContract.name},
  MachinePart.gate || MachinePart.signedMerge => const {GateContract.name},
  MachinePart.environment ||
  MachinePart.heldWork ||
  MachinePart.imageSettings ||
  MachinePart.stopEverything => const {TaskCareContract.name},
  MachinePart.defaultProject => const {ProjectsContract.name},
  MachinePart.handedIn => const {TaskFilesContract.name},
  MachinePart.egress => const {EgressContract.name},
  MachinePart.usage ||
  MachinePart.logList ||
  MachinePart.earlierLines ||
  MachinePart.earlierOutput => const {TaskHistoryContract.name},
  MachinePart.reports || MachinePart.drafts => const {TaskReportsContract.name},
};

/// The functions each command needs, by its id; one that carries what it is about, such as `backups` with a
/// repository or `messages.ask` with a machine, stands by what comes before that.
///
/// Every command stands here, one that needs only the core or no machine at all with none: a command nobody placed is
/// found by a test, never by a person whose machine refuses it.
const functionsOfCommands = <String, Set<String>>{
  // The machine's.
  'vault.show': {VaultContract.name},
  'vault.make': {VaultContract.name},
  'vault.passphrase': {VaultContract.name},
  // A device is enrolled for the machine by its id, which is the machine's to give.
  'vault.enroll': {VaultContract.name, MachineContract.name},
  'vault.open': {VaultContract.name, MachineContract.name},
  'vault.shut': {VaultContract.name},
  'machine.connections': {VaultContract.name},
  'machine.destinations': {VaultContract.name},
  'machine.doctor': {MachineContract.name},
  'machine.providers': {AgentsContract.name},
  'machine.clear': {ProjectsContract.name},
  'machine.panic': {TaskCareContract.name},
  'machine.letRunOn': {TaskCareContract.name},
  'agents.show': {},
  'fleet.reconnect': {},
  'fleet.refresh': {},
  'machine.addUser': {},
  'machine.addDrive': {},
  'machine.connect': {},
  'machine.disconnect': {},
  'machine.forget': {},
  'machine.retry': {},
  'machine.start': {},
  'machine.startVm': {},
  'machine.stop': {},
  'machine.stopVm': {},
  'machine.sshConsole': {},
  'machine.sshConsoleRoot': {},
  'machine.takeDown': {},
  'signal.': {},
  // A project's.
  'project.startAgents': {GateContract.name},
  'gate.open': {GateContract.name},
  'project.bringToCentral': {GateContract.name},
  // What waits at the machine. The gate of this computer's Porelo too is MachinePart.signedMerge, asked in the dialog,
  // which shows the way with git without it.
  'project.forge': {GateContract.name},
  'repository.tools': {GateContract.name},
  'egress.open': {EgressContract.name},
  'reach': {EgressContract.name},
  'project.prepare': {TaskCareContract.name},
  'project.sync': {ProjectsContract.name},
  'project.backups': {ProjectsContract.name},
  'project.default': {ProjectsContract.name},
  'project.clear': {ProjectsContract.name},
  'project.delete': {ProjectsContract.name},
  'project.createRepository': {ProjectsContract.name},
  'sync': {ProjectsContract.name},
  'backups': {ProjectsContract.name},
  'take-out': {ProjectsContract.name},
  'repository.default': {ProjectsContract.name},
  'repository.defaultRemove': {ProjectsContract.name},
  'project.storeCentralToken': {VaultContract.name},
  'limits': {},
  'notifications.mute': {},
  'opens': {},
  'project.itsWork': {},
  // Without a gate a task takes no repository.
  'start-in': {GateContract.name},
  'work.check': {},
  // A task's.
  'work.unlock': {VaultContract.name},
  'work.refresh': {TaskCareContract.name},
  'work.label': {TaskCareContract.name},
  'work.certifyAgain': {TaskCertificatesContract.name},
  'work.handIn': {TaskFilesContract.name},
  'work.takeBack': {TaskFilesContract.name},
  'work.takeOut': {PoreloFunction.takeOut},
  'work.widen': {EgressContract.name},
  'work.narrow': {EgressContract.name},
  'work.enforcement': {EgressContract.name},
  'work.tell': {MessagingContract.name},
  'work.talk': {MessagingContract.name},
  'work.room': {MessagingContract.name},
  'join-it': {MessagingContract.name},
  'work.review': {GateContract.name},
  'work.signIn': {AgentsContract.name},
  'work.signInAnyway': {AgentsContract.name},
  'work.importTheSignIn': {AgentsContract.name, VaultContract.name},
  'question.allow': {EgressContract.name},
  'question.block': {EgressContract.name},
  'detail.close': {},
  'detail.open': {},
  'work.details': {},
  'work.leave': {},
  'work.log': {},
  'work.recreate': {},
  'work.remove': {},
  'work.rename': {},
  'work.restartRun': {},
  'work.resume': {},
  'work.session': {},
  'work.start': {},
  'work.stop': {},
  'work.view': {},
  // What waits for a person.
  'authorization.grant': {VaultContract.name},
  'host.identity.keep': {VaultContract.name},
  'host.identity.older': {},
  'host.identity.replace': {VaultContract.name},
  'machine.giveToken': {VaultContract.name},
  'giveToken': {VaultContract.name},
  'messages.unlock': {VaultContract.name},
  'pullRequests.storeToken': {GateContract.name, VaultContract.name},
  'pullRequests.unlock': {GateContract.name, VaultContract.name},
  'pullRequest.open': {GateContract.name},
  'signIn.needed': {AgentsContract.name},
  'message.read': {MessagingContract.name},
  'messages.ask': {MessagingContract.name},
  'messages.retryForward': {MessagingContract.name},
  'machine.noticeSeen': {},
  'operation.open': {},
  'operation.seen': {},
  'question.putAway': {},
  'questions.seen': {},
  // The machine's credentials page.
  'grant': {VaultContract.name},
  'remove-credential': {VaultContract.name},
  // This window's own, and what reaches a host, a forge or an organization without the machine's Porelo.
  'about.show': {},
  'addresses.hide': {},
  'appearance.dark': {},
  'appearance.light': {},
  'appearance.system': {},
  'attention.retention': {},
  'block': {},
  'connections.ready': {},
  // Names each machine it does not stop, so it is there for every one of them.
  'everywhere.panic': {},
  'finder.open': {},
  'forge.keyAdd': {},
  'forge.keyCheck': {},
  'forge.keyList': {},
  'forge.storeToken': {VaultContract.name},
  'forges.show': {},
  'host.again': {},
  'host.code': {},
  'host.copyProtocol': {},
  'host.giveUp': {},
  'host.goOn': {},
  'host.preparation': {},
  'host.prepare': {},
  'host.protocol': {},
  'host.retry': {},
  'host.takeDown': {},
  'identity.changeKey': {},
  'identity.open': {},
  'identity.renew': {},
  'identity.tryAgain': {},
  'identity.useAnotherKey': {},
  'identity.useBackup': {},
  'list.closeDetails': {},
  'list.disclose': {},
  'list.open': {},
  'log.block': {},
  'log.level.': {},
  'log.level.kept': {},
  'log.window': {},
  'machines.add': {},
  'server-advisor-open': {},
  'operations.file': {},
  'operations.latest': {},
  'operations.show': {},
  'refresh.all': {},
  'refresh.every': {},
  'repository.open': {},
  'repository.project': {},
  'project.getHere': {},
  'project.putOnMachine': {},
  'project.takeOffMachine': {},
  'createOrganization': {},
  'chooseOrganization': {},
  'makeCard': {},
  'organization.': {},
  'projects.putOnThisMachine': {},
  'traces.': {},
};

/// The functions the command [id] needs; null for one [functionsOfCommands] does not place.
Set<String>? functionsOfCommand(String id) {
  if (functionsOfCommands[id] case final placed?) return placed;
  final carries = id.indexOf(RegExp('[ /]'));
  if (carries > 0) {
    if (functionsOfCommands[id.substring(0, carries)] case final placed?) return placed;
  }
  for (final MapEntry(:key, :value) in functionsOfCommands.entries) {
    if (key.endsWith('.') && id.startsWith(key)) return value;
  }
  return null;
}

bool _offersAll(FleetModel? fleet, Set<String> functions) => functions.every(
  (each) => _onceSaid.contains(each) ? fleet?.capabilities?.offers(each) ?? false : fleet?.offers(each) ?? true,
);

/// Whether the machine [fleet] watches has the page [section]; true while it is not watched or never said.
bool hasSection(FleetModel? fleet, MachineSection section) => _offersAll(fleet, functionsOfSection(section));

/// Whether the machine [fleet] watches has [part] of a page; true while it is not watched or never said.
bool hasPart(FleetModel? fleet, MachinePart part) => _offersAll(fleet, functionsOfPart(part));

/// Whether the machine [fleet] watches can serve the command [id]; true while it is not watched or never said, but for
/// one of a function that has to be said.
bool servesCommand(FleetModel? fleet, String id) => _offersAll(fleet, functionsOfCommand(id) ?? const {});

/// Leaves out the commands a machine cannot serve.
extension CommandsOfAMachine on Iterable<Command> {
  /// These, but for those the machine [fleet] watches offers no function for. One it can serve and not just now stays,
  /// with its reason.
  List<Command> servedBy(FleetModel? fleet) => [
    for (final command in this)
      if (servesCommand(fleet, command.id)) command,
  ];
}
