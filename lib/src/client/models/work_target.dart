import 'package:porelo_contracts_daemon/common.dart' as contract;

/// Where a task's work goes, as the machine settled it: at once for an online task, once approved for a guarded one.
class WorkTarget {
  /// Constructor taking every field.
  const WorkTarget({required this.kind, required this.address, this.branch = ''});

  /// Reads one from a reply.
  factory WorkTarget.from(contract.WorkTarget said) =>
      WorkTarget(kind: said.kind, address: said.address, branch: said.branch);

  /// Into the checkout the work was started in, which the person then pushes.
  static const checkout = contract.WorkTargetKind.checkout;

  /// To the central forge.
  static const forge = contract.WorkTargetKind.forge;

  /// To each repository's own address.
  static const sources = contract.WorkTargetKind.sources;

  /// One of the words above, or one this window does not know. It alone decides what is said, never the address's form.
  final String kind;

  /// The checkout's top folder on the machine, or the forge's address; empty for [sources].
  final String address;

  /// The branch taken where none is named; empty where there is none.
  final String branch;

  /// Whether the work goes into a checkout on the machine.
  bool get intoACheckout => kind == checkout;

  @override
  bool operator ==(Object other) =>
      other is WorkTarget && other.kind == kind && other.address == address && other.branch == branch;

  @override
  int get hashCode => Object.hash(kind, address, branch);
}
