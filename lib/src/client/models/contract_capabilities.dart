import 'package:porelo_contracts_daemon/agents.dart' as contract;
import 'package:porelo_contracts_daemon/egress.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/machine.dart' as contract;
import 'package:porelo_contracts_daemon/messaging.dart' as contract;
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/task_care.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_daemon/task_files.dart' as contract;
import 'package:porelo_contracts_daemon/task_history.dart' as contract;
import 'package:porelo_contracts_daemon/task_reports.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;

/// The names of the functions a Porelo may offer beside its core, for [ContractCapabilities.offers].
abstract final class PoreloFunction {
  /// Sign-ins and models.
  static const agents = contract.AgentsContract.name;

  /// What a task may reach.
  static const egress = contract.EgressContract.name;

  /// The git gate, its reviews and pull requests.
  static const gate = contract.GateContract.name;

  /// A folder of the machine given to a task, which is offered apart from the start it belongs to.
  static const hostDirectory = 'HostDirectory';

  /// The machine's own state: its limits, settings and checks.
  static const machine = contract.MachineContract.name;

  /// Messages between tasks and people.
  static const messaging = contract.MessagingContract.name;

  /// More of a project than its list: its repositories, backups and Default.
  static const projects = contract.ProjectsContract.name;

  /// What a task holds, its caption and its environment.
  static const taskCare = contract.TaskCareContract.name;

  /// Files handed to a task.
  static const taskFiles = contract.TaskFilesContract.name;

  /// A task's folders and taking a file out of it, offered apart from [taskFiles], whose contract has both calls.
  static const takeOut = 'TakeOut';

  /// A task's earlier log lines and what it used.
  static const taskHistory = contract.TaskHistoryContract.name;

  /// What a task reports and shows.
  static const taskReports = contract.TaskReportsContract.name;

  /// Credentials, their unlocking and grants.
  static const vault = contract.VaultContract.name;
}

/// What a machine's Porelo offers and what it protects a task with, as its `Describe` says; read at each
/// connection and asked anew where it may have changed.
class ContractCapabilities {
  /// Constructor taking the names as the machine gave them.
  const ContractCapabilities({required this.functions, required this.protections});

  /// How many seconds a daemon may answer `Describe` again from one reading of its protections, as the contract's words
  /// say; its generated part carries no value for it.
  static const int keptSeconds = 30;

  /// Reads one from a reply.
  factory ContractCapabilities.from(contract.DescribeAnswer said) =>
      ContractCapabilities(functions: {...said.functions}, protections: {...said.protections});

  /// The functions it offers, each by its contract's name or, offered apart from one, by its own.
  final Set<String> functions;

  /// The protections it keeps for a task that runs there now, a word this window does not know among them.
  final Set<String> protections;

  /// Whether the function of the contract named [contract] is offered, so that its calls are there. The core always is:
  /// this window connects to nothing that does not serve it.
  bool offers(String contract) => contract == _core || functions.contains(contract);

  /// Whether [call] of the contract named [contract] is there: by the function it is offered apart by, or by its
  /// contract's.
  bool offersCall(String contract, String call) =>
      offers(contract == PoreloFunction.taskFiles && _ofTakeOut.contains(call) ? PoreloFunction.takeOut : contract);

  static const _ofTakeOut = {'TakeOut', 'FilesOf'};
  static const _core = contract.TaskControlContract.name;
}
