@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machine_functions.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

/// Holds every command of the window to a place in the one map of what a machine must offer for it.
///
/// A command nobody placed is offered on every machine, and refused by the one that lacks its function: a person finds
/// it, by pressing it.
void main() {
  final found = <String, String>{
    for (final file in Directory('lib/src').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart'))
        for (final id in commandIdsIn(file.readAsStringSync())) id: file.path,
  };

  test('the commands are found at all, those written in every way', () {
    // One plain, one of two choices, one carrying a name, one built by a helper, one of a list.
    expect(
      found.keys,
      containsAll(['gate.open', 'machine.connect', 'machine.disconnect', 'sync', 'work.review', 'vault.enroll']),
    );
    expect(found.length, greaterThan(120));
  });

  test('every command says which functions of a machine it needs', () {
    expect(
      {
        for (final MapEntry(:key, :value) in found.entries)
          if (functionsOfCommand(key) == null) key: value,
      },
      isEmpty,
      reason: 'place each in functionsOfCommands, with no function where the core or no machine serves it',
    );
  });

  test('the map names no command that is gone', () {
    expect(functionsOfCommands.keys.toSet().difference(found.keys.toSet()), isEmpty);
  });

  test('a command nobody placed is found', () {
    expect(commandIdsIn("Command(id: 'machine.newThing', label: 'x', run: () {})"), {'machine.newThing'});
    expect(functionsOfCommands, isNot(contains('machine.newThing')));
    expect(functionsOfCommand('machine.newThing'), isNull);
  });

  test('a command that carries what it is about stands by what comes before', () {
    expect(functionsOfCommand('backups payments-api'), functionsOfCommands['backups']);
    expect(functionsOfCommand('messages.ask/this machine'), functionsOfCommands['messages.ask']);
    expect(functionsOfCommand('remove-credential 3'), functionsOfCommands['remove-credential']);
    expect(functionsOfCommand('signal.open.vault'), functionsOfCommands['signal.']);
  });

  test('every page of a machine and every part of one says what it needs', () {
    for (final section in MachineSection.values) {
      expect(functionsOfSection(section), isNotNull, reason: section.name);
    }
    for (final part in MachinePart.values) {
      expect(functionsOfPart(part), isNotEmpty, reason: '${part.name} needs nothing the page does not');
    }
  });
}

/// The ids of the commands [source] builds, each up to what it carries: `backups` for `'backups $name'`, and
/// `messages.ask` for `'messages.ask/${machine.name}'`.
Set<String> commandIdsIn(String source) {
  final ids = <String>{};
  for (final call in RegExp(r'\b(\w*Command)\(').allMatches(source)) {
    final arguments = _argumentsFrom(source, call.end);
    final id = arguments.where((each) => each.startsWith('id:')).firstOrNull;
    // A line to copy, which only shares the name.
    if (id == null || arguments.any((each) => each.startsWith('line:'))) continue;
    // Organization's own builder puts its name before each.
    if (call[1] == 'organizationCommand') {
      ids.add('organization.');
      continue;
    }
    ids.addAll(_literals(id));
  }
  // Ids given to one builder in a loop over a list of them.
  for (final listed in RegExp(r"\(VaultAct\.\w+, '([^']+)'").allMatches(source)) {
    ids.add(listed[1]!);
  }
  return ids;
}

/// The strings in [expression] a command's id can be, each cut where it begins to carry something.
Iterable<String> _literals(String expression) sync* {
  // What a string carries may hold strings of its own, which are no ids.
  final plain = expression.replaceAll(RegExp(r'\$\{[^}]*\}'), r'$');
  for (final literal in RegExp(r"'([^']*)'").allMatches(plain)) {
    final written = literal[1]!;
    final carries = written.indexOf(RegExp(r'[$/ ]'));
    // The block's command and the log lines carry after a space; the rest right after their name.
    yield carries < 0 ? written : written.substring(0, carries);
  }
}

/// The arguments of a call whose bracket opened right before [start], each trimmed.
List<String> _argumentsFrom(String source, int start) {
  final arguments = <String>[];
  final now = StringBuffer();
  var depth = 0;
  String? quote;
  for (var at = start; at < source.length; at++) {
    final char = source[at];
    if (quote != null) {
      now.write(char);
      if (char == quote && source[at - 1] != r'\') quote = null;
      continue;
    }
    if (char == '/' && source.startsWith('//', at)) {
      at = source.indexOf('\n', at);
      if (at < 0) break;
      continue;
    }
    if (char == "'" || char == '"') quote = char;
    if ('([{'.contains(char)) depth++;
    if (')]}'.contains(char) && --depth < 0) break;
    if (char == ',' && depth == 0) {
      arguments.add(now.toString().trim());
      now.clear();
      continue;
    }
    now.write(char);
  }
  if (now.toString().trim().isNotEmpty) arguments.add(now.toString().trim());
  return arguments;
}
