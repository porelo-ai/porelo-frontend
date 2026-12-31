import 'package:porelo_contracts_daemon/agents.dart' show AgentsContract;
import 'package:porelo_contracts_daemon/egress.dart' show EgressContract;
import 'package:porelo_contracts_daemon/events.dart' show EventsContract;
import 'package:porelo_contracts_daemon/gate.dart' show GateContract;
import 'package:porelo_contracts_daemon/machine.dart' show MachineContract;
import 'package:porelo_contracts_daemon/messaging.dart' show MessagingContract;
import 'package:porelo_contracts_daemon/projects.dart' show ProjectsContract;
import 'package:porelo_contracts_daemon/task_care.dart' show TaskCareContract;
import 'package:porelo_contracts_daemon/task_certificates.dart' show TaskCertificatesContract;
import 'package:porelo_contracts_daemon/task_control.dart' show TaskControlContract;
import 'package:porelo_contracts_daemon/task_files.dart' show TaskFilesContract;
import 'package:porelo_contracts_daemon/task_history.dart' show TaskHistoryContract;
import 'package:porelo_contracts_daemon/task_reports.dart' show TaskReportsContract;
import 'package:porelo_contracts_daemon/vault.dart' show VaultContract;
import 'package:porelo_contracts_wire/wire.dart';

/// The contracts porelod serves, each with its version, its calls and its errors, as they are generated. Clearance is
/// none of them: another process serves it.
const _served = [
  (
    name: AgentsContract.name,
    major: AgentsContract.major,
    minor: AgentsContract.minor,
    calls: AgentsContract.calls,
    errors: AgentsContract.errors,
  ),
  (
    name: EgressContract.name,
    major: EgressContract.major,
    minor: EgressContract.minor,
    calls: EgressContract.calls,
    errors: EgressContract.errors,
  ),
  (
    name: EventsContract.name,
    major: EventsContract.major,
    minor: EventsContract.minor,
    calls: EventsContract.calls,
    errors: EventsContract.errors,
  ),
  (
    name: GateContract.name,
    major: GateContract.major,
    minor: GateContract.minor,
    calls: GateContract.calls,
    errors: GateContract.errors,
  ),
  (
    name: MachineContract.name,
    major: MachineContract.major,
    minor: MachineContract.minor,
    calls: MachineContract.calls,
    errors: MachineContract.errors,
  ),
  (
    name: MessagingContract.name,
    major: MessagingContract.major,
    minor: MessagingContract.minor,
    calls: MessagingContract.calls,
    errors: MessagingContract.errors,
  ),
  (
    name: ProjectsContract.name,
    major: ProjectsContract.major,
    minor: ProjectsContract.minor,
    calls: ProjectsContract.calls,
    errors: ProjectsContract.errors,
  ),
  (
    name: TaskCareContract.name,
    major: TaskCareContract.major,
    minor: TaskCareContract.minor,
    calls: TaskCareContract.calls,
    errors: TaskCareContract.errors,
  ),
  (
    name: TaskCertificatesContract.name,
    major: TaskCertificatesContract.major,
    minor: TaskCertificatesContract.minor,
    calls: TaskCertificatesContract.calls,
    errors: TaskCertificatesContract.errors,
  ),
  (
    name: TaskControlContract.name,
    major: TaskControlContract.major,
    minor: TaskControlContract.minor,
    calls: TaskControlContract.calls,
    errors: TaskControlContract.errors,
  ),
  (
    name: TaskFilesContract.name,
    major: TaskFilesContract.major,
    minor: TaskFilesContract.minor,
    calls: TaskFilesContract.calls,
    errors: TaskFilesContract.errors,
  ),
  (
    name: TaskHistoryContract.name,
    major: TaskHistoryContract.major,
    minor: TaskHistoryContract.minor,
    calls: TaskHistoryContract.calls,
    errors: TaskHistoryContract.errors,
  ),
  (
    name: TaskReportsContract.name,
    major: TaskReportsContract.major,
    minor: TaskReportsContract.minor,
    calls: TaskReportsContract.calls,
    errors: TaskReportsContract.errors,
  ),
  (
    name: VaultContract.name,
    major: VaultContract.major,
    minor: VaultContract.minor,
    calls: VaultContract.calls,
    errors: VaultContract.errors,
  ),
];

/// The contracts porelod serves, by name, each with its version.
final Map<String, String> contractsServed = {for (final each in _served) each.name: '${each.major}.${each.minor}'};

/// The function that offers both ways of taking a file out of a task, apart from the rest of their contract.
const takeOutFunction = 'TakeOut';

/// Every function porelod offers: its contracts, and those a contract offers apart.
final Set<String> functionsOffered = {...contractsServed.keys, takeOutFunction};

/// The function the call [name] of [contract] belongs to: its contract's own, or the one it is offered apart by.
String functionOf(String contract, String name) =>
    const {'TakeOut', 'FilesOf'}.contains(name) ? takeOutFunction : contract;

final Map<String, ({String contract, bool streamsOnly})> _calls = {
  for (final each in _served)
    for (final call in each.calls) call.name: (contract: each.name, streamsOnly: call.streams == Streams.only),
};

final Map<String, int> _statuses = {
  for (final each in _served)
    for (final error in each.errors) error.name: error.status,
};

/// The contract that has the call [name] and whether it answers as a stream only, or null where none has it.
({String contract, bool streamsOnly})? callNamed(String name) => _calls[name];

/// The status [error] is answered with; 500 for one no contract names, which a test makes up to be an unknown one.
int statusOf(String error) => _statuses[error] ?? 500;
