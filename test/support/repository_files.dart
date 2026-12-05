/// The root files of the repository itself that are not the product's code.
const _rootFiles = {
  '.',
  'pom.xml',
  'README.md',
  'CHANGELOG.md',
  'LICENSE',
  'build.md',
  'mkdocs.yml',
  'porelo.yml',
  'pubspec.yaml',
  'analysis_options.yaml',
  'dart_test.yaml',
};

/// The folders of the repository itself that are not the product's code.
const _folders = ['.github', 'doc', 'packaging', 'tool', 'linux/runner', 'windows/runner'];

/// [path] with a leading `./` stripped and `\` read as `/`.
String normalizeRepositoryPath(String path) {
  final slashed = path.replaceAll('\\', '/');
  return slashed.startsWith('./') ? slashed.substring(2) : slashed;
}

/// Whether [path] names one of the repository's own files, or a folder of them or a path under one.
///
/// [exact] is false where only the start of the path is known because the rest is an interpolation, so only a folder
/// followed by a slash can be told.
bool isRepositoryPath(String path, {required bool exact}) {
  final normal = normalizeRepositoryPath(path);
  if (exact && _rootFiles.contains(normal)) return true;
  return _folders.any((folder) => (exact && normal == folder) || normal.startsWith('$folder/'));
}

/// Whether the test at [path], relative to the repository root, must not read the repository's own files: every
/// `.dart` file under `test/` except those in `test/repo/`, whose subject is the repository, and `test/tool/`, whose
/// subject is the build's scripts.
bool isGuardedTest(String path) {
  final normal = normalizeRepositoryPath(path);
  return normal.startsWith('test/') &&
      normal.endsWith('.dart') &&
      !normal.startsWith('test/repo/') &&
      !normal.startsWith('test/tool/');
}
