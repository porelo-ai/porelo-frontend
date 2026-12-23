@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machine_functions.dart';
import 'package:porelo_frontend/src/telemetry/press_words.dart';

import 'machine_functions_test.dart' show commandIdsIn;

/// Holds every key of the window to a first word of its own, in the one list a press is named from.
///
/// A key carries what it is about, such as a repository's or a person's name. The name of a press is sent to a
/// collector, so only a word that stands in the sources ever goes into it.
void main() {
  final sources = <String, String>{
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart')) file.path: file.readAsStringSync(),
  };

  test('the keys are found at all, in every form they are written in', () {
    final words = {for (final source in sources.values) ...keysIn(source).words};
    expect(words, containsAll(['wizard-next', 'repository', 'list-filter', 'organization.connect']));
    expect(words.length, greaterThan(500));
    final wrong = keysIn(
      "Key(name) ValueKey<String>(id) Key('\$id-filter') ValueKey('repository-\$name') Key(on ? 'a' : 'b') "
      "Key('fine') Key('fine \$name') ValueKey('fine/\$name') Key(command.id) ValueKey<int>(at) ValueKey((a, b)) "
      'GlobalKey() ObjectKey(it)',
    );
    expect(wrong.words, {'fine'});
    expect(wrong.wrong, hasLength(5));
  });

  // Harm: a key that begins with a name puts that name where the first word is looked for, and one beside a word of the
  // list sends it out.
  test('every key begins with a word of its own, apart from what it carries', () {
    expect(
      {
        for (final MapEntry(:key, :value) in sources.entries)
          if (keysIn(value).wrong case final wrong when wrong.isNotEmpty) key: wrong,
      },
      isEmpty,
      reason: "write Key('word'), Key('word \$value'), or Key(command.id) for a command's",
    );
  });

  test('the list holds the first word of every key', () {
    expect(
      {
        for (final MapEntry(:key, :value) in sources.entries)
          for (final word in keysIn(value).words)
            if (!PressWords.known.contains(word)) word: key,
      },
      isEmpty,
      reason: 'add each to PressWords.known',
    );
  });

  test('the list holds every command, one that carries a word of a closed list with each of them', () {
    for (final id in functionsOfCommands.keys) {
      expect(
        PressWords.known.any((word) => id.endsWith('.') ? word.startsWith(id) : word == id),
        isTrue,
        reason: 'add $id to PressWords.known',
      );
    }
    expect(
      {
        for (final source in sources.values)
          for (final id in [
            ...commandIdsIn(source).where((id) => !id.endsWith('.')),
            ...organizationCommandsIn(source),
          ])
            if (!PressWords.known.contains(id)) id,
      },
      isEmpty,
      reason: 'add each to PressWords.known',
    );
  });

  test('a word is taken up to what it carries, and one not listed is none', () {
    expect(PressWords.of('repository payments-api'), 'repository');
    expect(PressWords.of('organization.connect/host-a'), 'organization.connect');
    expect(PressWords.of('payments-api'), isNull);
    expect(PressWords.of('payments-api repository'), isNull);
  });
}

/// The first words of the keys [source] makes, and the arguments of those that begin with none.
({Set<String> words, List<String> wrong}) keysIn(String source) {
  final words = <String>{};
  final wrong = <String>[];
  for (final made in RegExp(r'\b(?:Key|ValueKey|ValueKey<String>)\(').allMatches(source)) {
    final argument = source.substring(made.end).trimLeft();
    // A record is no text, so no word is read from it.
    if (argument.startsWith('(')) continue;
    // A command's id is held to the list by a test of its own.
    if (RegExp(r'(?:command|join|primary|signal\.action|danger\.command)\.id\b').matchAsPrefix(argument) != null) {
      continue;
    }
    final word = RegExp(r"'([A-Za-z0-9][A-Za-z0-9._-]*)['/ ]").matchAsPrefix(argument);
    if (word == null) {
      wrong.add(argument.split('\n').first);
    } else {
      words.add(word[1]!);
    }
  }
  return (words: words, wrong: wrong);
}

/// The ids of the organization's commands [source] builds, whose builder puts its name before each.
Iterable<String> organizationCommandsIn(String source) sync* {
  for (final made in RegExp(r"organizationCommand\(\s*id: ([^,]*),").allMatches(source)) {
    for (final id in RegExp(r"'([A-Za-z0-9.-]+)").allMatches(made[1]!)) {
      yield 'organization.${id[1]}';
    }
  }
  // The organization page's own short form of it.
  for (final made in RegExp(r"\b_command\(\s*'([A-Za-z0-9]+)['/ ]").allMatches(source)) {
    yield 'organization.${made[1]}';
  }
}
