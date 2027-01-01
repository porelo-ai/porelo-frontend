import 'package:porelo_contracts_daemon/task_control.dart' as contract;

/// What a machine asks to be said once before the first task under a weaker runtime starts on it.
class RuntimeNotice {
  /// Constructor taking every field.
  const RuntimeNotice({required this.runtime, required this.lacks, required this.id});

  /// Takes the machine's own.
  factory RuntimeNotice.from(contract.RuntimeNotice said) =>
      RuntimeNotice(runtime: said.runtime, lacks: said.lacks, id: said.id);

  /// The runtime the task would run under, by the machine's own word.
  final String runtime;

  /// The protections it does not give there, by the contract's words.
  final List<String> lacks;

  /// What a start names once this was shown, so that the machine does not ask for it again.
  final String id;
}
