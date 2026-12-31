import 'package:porelo_frontend/client.dart';

import 'machine_page.dart';

/// What a clearing would take, in words for the person who decides on it.
class ClearingWords {
  /// Constructor taking the dry run's answer, what it is of, and the machine's tasks as the window lists them.
  ClearingWords(this._preview, {required this.machineName, required List<Task> tasks, this.project})
    : _tasks = {for (final task in tasks) task.name: task};

  final Cleared _preview;
  final Map<String, Task> _tasks;

  /// The machine, as the person calls it.
  final String machineName;

  /// The project cleared, or null for the whole machine.
  final String? project;

  static const _copies = {'mirror', 'placed clone'};
  static const _settings = {
    'build', 'registry', 'upstream record', 'file', 'task records', 'claim', 'follow', //
  };

  static String _bare(String kind) => kind.toLowerCase().replaceAll('_', ' ');

  Iterable<ClearedItem> get _going => _preview.items.where((item) => item.status == 'WOULD_REMOVE');

  List<String> _of(String kind) => [
    for (final item in _going)
      if (_bare(item.kind) == kind) item.what,
  ];

  /// What a person calls the task whose container is [name].
  String called(String name) => _tasks[name]?.shown ?? taskNameShown([name]);

  /// What a person calls what [item] is of: a task's workspace and records are named by its container too.
  String whatOf(ClearedItem item) =>
      const {'task', 'workspace', 'task records'}.contains(_bare(item.kind)) ? called(item.what) : item.what;

  /// Whether the machine would remove anything at all.
  bool get takesAnything => _going.isNotEmpty;

  /// What goes, a line each, with the names: a person agrees to these and not to a number.
  List<({String id, String words})> get goes {
    final tasks = _of('task');
    final running = tasks.where((name) => _tasks[name]?.running ?? false).length;
    final images = _of('image');
    final talks = _of('conversation').length;
    final projects = {
      for (final path in [..._of('registry'), ..._of('follow')]) path.split('/').last,
      for (final image in images) image.split('/').last,
    };
    final kinds = {for (final item in _going) _bare(item.kind)};
    final copies = kinds.any({..._copies, 'registry', 'follow'}.contains);
    return [
      if (tasks.isNotEmpty)
        (
          id: 'task',
          words:
              '${tasks.length} ${tasks.length == 1 ? 'task with its workspace' : 'tasks with their workspaces'}'
              '${running == 0
                  ? ''
                  : tasks.length == 1
                  ? ', running'
                  : ', $running of them running'}: ${tasks.map(called).join(', ')}',
        ),
      if (copies)
        (
          id: 'copies',
          words: projects.isEmpty
              ? "the projects' copies"
              : 'the ${projects.length == 1 ? 'copy of 1 project' : 'copies of ${projects.length} projects'}: '
                    '${projects.join(', ')}',
        ),
      if (images.isNotEmpty)
        (id: 'image', words: '${images.length} ${images.length == 1 ? 'image' : 'images'}: ${images.join(', ')}'),
      if (talks > 0)
        (id: 'conversation', words: talks == 1 ? "a project's conversation" : 'the conversations of $talks projects'),
      if (kinds.any({..._settings, 'transport'}.contains))
        (
          id: 'settings',
          words:
              "Porelo's settings for this ${project == null ? 'machine' : 'project'}"
              "${kinds.contains('transport') ? ", and what it keeps of your account's messages" : ''}",
        ),
      // A kind this window does not know is named as the machine names it.
      for (final item in _going)
        if (!{..._copies, ..._settings, 'task', 'image', 'conversation', 'transport'}.contains(_bare(item.kind)))
          (id: '${item.kind} ${item.what}', words: '${_bare(item.kind)} ${item.what}'),
    ];
  }

  /// What is lost for good, or what the machine says against it; empty where it refuses nothing.
  List<String> get warnings {
    final holders = <String>[];
    final said = <String>[];
    for (final item in _preview.items) {
      if (item.status != 'NOT_REMOVED') continue;
      final held = _bare(item.kind) != 'project'
          ? const <String>[]
          : [
              for (final task in _tasks.values)
                if (task.project == item.what && task.waiting > 0) task.shown,
            ];
      holders.addAll(held);
      if (held.isNotEmpty) continue;
      // That its tasks run stands in the list already; any other reason is never left out.
      final runs = _tasks.values.any((task) => task.project == item.what && task.running);
      if (runs && item.why.contains('still up')) continue;
      said.add(
        item.why.contains('nobody reviewed')
            ? 'The project ${item.what} holds commits nobody has reviewed, of a task no longer there. Clearing throws '
                  'them away.'
            : '${item.what}: ${item.why.split('; nothing was removed').first}',
      );
    }
    return [
      if (holders.isNotEmpty)
        '${sentence(countInWords(holders.length))} ${holders.length == 1 ? 'task holds' : 'tasks hold'} commits nobody '
            'has reviewed: ${holders.join(', ')}. Clearing throws them away.',
      ...said,
    ];
  }

  /// What stays.
  String get stays => project == null
      ? 'The vault, its keys and what is installed stay. So does the project $defaultProject, without its tasks.'
      : 'The vault, its keys and what is installed stay.';
}
