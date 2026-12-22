/// The role of a planned task, as a planner serves it to the window's tests.
library;

/// A role as a project's work rules define it: its [name], how its task ends and the parts of a start.
Map<String, dynamic> plannedRole(
  String name,
  String endKind,
  String workspace,
  List<String> rights, {
  bool readLanded = false,
  bool projectServices = true,
}) => <String, dynamic>{
  'name': name,
  'endKind': endKind,
  'workspace': workspace,
  'readLanded': readLanded,
  'projectServices': projectServices,
  'rights': rights,
};

/// A role that builds on its own work and pushes it.
final authorRole = plannedRole('author', 'PUSHES_WORK', 'own', ['push', 'reply']);
