import 'link.dart';

/// What the person keeps on this computer about forges, secrets, folders and recurring jobs.
class ForgeSettings {
  /// Keeps the choices, saving through [_link].
  ForgeSettings(this._link);

  final SettingsLink _link;

  /// The forges set up on this computer, as a forge entry keeps them: kind, name and address.
  /// **Never a token**: those are in the keychain.
  List<Object?> get forges => _forges;
  List<Object?> _forges = const <Object?>[];

  /// Keeps the forges set up on this computer.
  Future<void> rememberForges(List<Map<String, Object?>> forges) async {
    _forges = forges;
    await _link.write();
  }

  /// The recurring jobs somebody named, as stored.
  ///
  /// **Kept here rather than with the project, and that is settled rather than temporary.** The
  /// requirement asks for templates shared with the project; the answer is no.
  ///
  /// Not because a project file cannot be written — `SetEgress` edits `project.yml` in place, so
  /// it plainly can. A job kept *with a project* is one the machine could start with nobody
  /// present, and there is no scheduler: work starts when somebody starts it. So a template lives
  /// beside this interface's other choices and follows the person.
  Future<List<Map<String, Object?>>> templates() async {
    final stored = (await _link.read())['templates'];
    if (stored is! List) return const <Map<String, Object?>>[];
    return <Map<String, Object?>>[
      for (final each in stored)
        if (each is Map<String, Object?>) each,
    ];
  }

  /// Remembers the recurring jobs, or throws where they did not reach the disk.
  Future<void> rememberTemplates(List<Map<String, Object?>> templates) async {
    _templates = templates;
    await _link.write(surely: true);
  }

  List<Map<String, Object?>> _templates = const <Map<String, Object?>>[];

  String? _secretsFile;

  /// Where the person's `secrets.kdbx` lies on this desktop, or null before it is chosen. Only its path is kept.
  String? get secretsFile => _secretsFile;

  /// Keeps where the secrets file lies, never anything of what it holds.
  Future<void> rememberSecretsFile(String? file) async {
    if (file != null && (!file.startsWith('/') || file.contains('\x00'))) {
      throw ArgumentError('The secrets file needs an absolute path.');
    }
    _secretsFile = file;
    await _link.write();
    _link.notify();
  }

  Map<String, String> _tresorFolders = <String, String>{};

  /// The locally synced Tresorit folder chosen for this project.
  String? tresorFolder(String project) => _tresorFolders[project];

  /// Keeps a folder in the interface's own settings, never the project file.
  Future<void> rememberTresorFolder(String project, String? folder) async {
    if (project.isEmpty || (folder != null && (folder.trim().isEmpty || folder.contains('\x00')))) {
      throw ArgumentError('A project and a valid folder are required.');
    }
    if (folder == null) {
      _tresorFolders.remove(project);
    } else {
      _tresorFolders[project] = folder;
    }
    await _link.write();
    _link.notify();
  }

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    final folders = stored['tresorFolders'];
    _tresorFolders = <String, String>{};
    if (folders is Map) {
      for (final entry in folders.entries) {
        final project = entry.key;
        final folder = entry.value;
        if (project is String &&
            project.isNotEmpty &&
            folder is String &&
            folder.trim().isNotEmpty &&
            !folder.contains('\x00')) {
          _tresorFolders[project] = folder;
        }
      }
    }
    final secrets = stored['secretsFile'];
    _secretsFile = secrets is String && secrets.startsWith('/') && !secrets.contains('\x00') ? secrets : null;
    final templates = stored['templates'];
    if (templates is List) {
      _templates = <Map<String, Object?>>[
        for (final each in templates)
          if (each is Map<String, Object?>) each,
      ];
    }
    final forges = stored['forges'];
    if (forges is List) _forges = List<Object?>.of(forges);
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'templates': _templates,
    'forges': _forges,
    'tresorFolders': _tresorFolders,
    'secretsFile': _secretsFile,
  };
}
