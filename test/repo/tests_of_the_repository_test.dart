@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/repository_files.dart';

/// The classes whose first argument names a path.
const _pathClasses = {'File', 'Directory', 'Link'};

/// The lines in [source] where a `File(`, `Directory(` or `Link(` takes a path of the repository's own files.
///
/// Only a path that starts with the literal counts: one that starts with an interpolation, as a temporary folder does,
/// is the test's own file.
List<int> repositoryReadLines(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final finder = _ReadFinder();
  unit.accept(finder);
  return [for (final node in finder.found) unit.lineInfo.getLocation(node.offset).lineNumber];
}

class _ReadFinder extends RecursiveAstVisitor<void> {
  final found = <StringLiteral>[];

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final name = node.constructorName;
    if (name.name == null) _check(name.type.name.lexeme, node.argumentList);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    // Without resolution `File('x')` is a call, and `io.File('x')` a call on a prefix.
    if (node.target == null || node.target is SimpleIdentifier) _check(node.methodName.name, node.argumentList);
    super.visitMethodInvocation(node);
  }

  void _check(String called, ArgumentList arguments) {
    if (!_pathClasses.contains(called) || arguments.arguments.isEmpty) return;
    final first = arguments.arguments.first;
    if (first is StringLiteral && _namesRepositoryFile(first)) found.add(first);
  }
}

bool _namesRepositoryFile(StringLiteral literal) => switch (literal) {
  SimpleStringLiteral(:final value) => isRepositoryPath(value, exact: true),
  StringInterpolation(elements: [InterpolationString(:final value), ...]) => isRepositoryPath(value, exact: false),
  AdjacentStrings(strings: [final first, ...]) => _namesRepositoryFile(first),
  _ => false,
};

/// Tests whose subject is the repository's own files run apart, under the `repo` tag, on the build's own machine; one
/// outside `test/repo/` would run, and fail, where the repository is not there. A rule the analyzer could carry is held
/// here because the server resolves a plugin's packages by itself and not by the app's lock.
void main() {
  group('the repository files', () {
    test('are normalized before they are told', () {
      expect(['./pom.xml', r'.\doc\x.md', 'doc/x.md', './', '.'].map(normalizeRepositoryPath).toList(), [
        'pom.xml',
        'doc/x.md',
        'doc/x.md',
        '',
        '.',
      ]);
    });

    test('are the root files, the folders and what is under them', () {
      const own = [
        '.',
        './pom.xml',
        'README.md',
        'CHANGELOG.md',
        'LICENSE',
        'build.md',
        'mkdocs.yml',
        'porelo.yml',
        'pubspec.yaml',
        'analysis_options.yaml',
        'dart_test.yaml',
        '.github',
        '.github/workflows/build.yml',
        r'doc\design.md',
        'doc',
        'packaging/nfpm.yaml.in',
        'tool/package.sh',
        'linux/runner',
        'linux/runner/main.cc',
        'windows/runner/main.cpp',
      ];
      expect(own.where((path) => isRepositoryPath(path, exact: true)).toList(), own);
    });

    test('are not the product, the fixtures, the support files, a build output or a lookalike', () {
      const other = [
        'lib/x.dart',
        'test/fixtures/a',
        'test/support/a.dart',
        'build/machines-schema/x',
        'linux',
        'linux/flutter/x',
        'docs/x.md',
        'tool_x/a',
        'pom.xml.bak',
        'sub/pom.xml',
        '',
      ];
      expect(other.where((path) => isRepositoryPath(path, exact: true)).toList(), isEmpty);
    });

    test('are told by their folder alone where the rest is an interpolation', () {
      const prefixes = ['doc/', './tool/', 'linux/runner/'];
      expect(prefixes.where((path) => isRepositoryPath(path, exact: false)).toList(), prefixes);
      const unknown = ['pom.xml', 'doc', 'lib/', 'test/fixtures/'];
      expect(unknown.where((path) => isRepositoryPath(path, exact: false)).toList(), isEmpty);
    });

    test('are guarded in every test but those of the repository and of the tools', () {
      const paths = [
        'test/app/a_test.dart',
        'test/support/x.dart',
        'test/repo/a_test.dart',
        'test/tool/a_test.dart',
        'lib/a.dart',
        'test/data.json',
      ];
      expect(paths.where(isGuardedTest).toList(), ['test/app/a_test.dart', 'test/support/x.dart']);
    });
  });

  group('the scan', () {
    List<int> scan(String call) => repositoryReadLines('void f() {\n  $call;\n}\n');

    test('flags a root file', () => expect(scan("File('pom.xml')"), [2]));
    test('flags a folder', () => expect(scan("Directory('doc')"), [2]));
    test('flags a path with ./ in front', () => expect(scan("File('./.github/workflows/build.yml')"), [2]));
    test('flags the license', () => expect(scan("File('LICENSE')"), [2]));
    test('flags a script', () => expect(scan("File('tool/package.sh')"), [2]));
    test('flags a link', () => expect(scan("Link('doc')"), [2]));
    test('flags a created file', () => expect(scan("const File('pom.xml')"), [2]));
    test('flags a prefixed file', () => expect(scan("io.File('pom.xml')"), [2]));
    test('flags an adjacent string', () => expect(scan("File('doc/' 'x.md')"), [2]));
    test('flags an interpolation after a folder', () => expect(scan("File('doc/\$name')"), [2]));
    test('flags a path with the backslash', () => expect(scan(r"File('doc\\x.md')"), [2]));

    test('names every line', () {
      expect(repositoryReadLines("void f() {\n  File('pom.xml');\n  File('lib/a');\n  File('LICENSE');\n}\n"), [2, 4]);
    });

    test('allows the product', () => expect(scan("File('lib/x.dart')"), isEmpty));
    test('allows a temporary folder', () => expect(scan("File('\$tmp/pom.xml')"), isEmpty));
    test('allows the fixtures', () => expect(scan("File('test/fixtures/a')"), isEmpty));
    test('allows a build output', () => expect(scan("File('build/machines-schema/x')"), isEmpty));
    test('allows a path that is not a literal', () => expect(scan('File(name)'), isEmpty));
    test('allows a second argument', () => expect(scan("Process.run('pom.xml', [])"), isEmpty));
    test('allows a method of another name', () => expect(scan("Fil('pom.xml')"), isEmpty));
  });

  test('no test outside test/repo/ reads a file of the repository itself', () {
    final tests = Directory('test')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => isGuardedTest(file.path.replaceAll('\\', '/')))
        .toList();
    // Without this the check passes by examining nothing.
    expect(tests.map((file) => file.path), contains('test/support/repository_files.dart'));
    final reads = <String>[
      for (final file in tests)
        for (final line in repositoryReadLines(file.readAsStringSync())) '${file.path}:$line',
    ];
    expect(reads, isEmpty, reason: 'These tests read the repository itself; move them into test/repo/.');
  });
}
