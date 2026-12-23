@Tags(['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The argument text of the call that opens at [from], its brackets balanced; quoted text is passed over whole.
String _arguments(String source, int from) {
  var depth = 0;
  for (var i = from; i < source.length; i++) {
    final at = source[i];
    if (at == "'") {
      for (i++; source[i] != "'"; i++) {
        if (source[i] == r'\') i++;
      }
    } else if (at == '(') {
      depth++;
    } else if (at == ')' && --depth == 0) {
      return source.substring(from, i);
    }
  }
  return source.substring(from);
}

// A literal, or several beside each other, with nothing put into it.
const _literal = r"'[^'$\\]*'(?:\s*'[^'$\\]*')*";

/// What is wrong with the entries [source] writes into the window's log, none where each names a fixed sentence.
List<String> wrongEntries(String source) => [
  for (final call in RegExp(r'\bwindowLog\s*\.\s*(?:debug|info|warn|error|write)\s*\(').allMatches(source))
    if (_arguments(source, call.end - 1) case final given
        when !RegExp('\\bsent:\\s*$_literal\\s*(?:,|\$)').hasMatch(given) &&
            // The status line's own entry: its pairs are held below.
            !given.contains('sent: sent, error: error'))
      given,
  for (final pair in RegExp(r'\(\s*LogLevel\.\w+\s*,').allMatches(source))
    if (_arguments(source, pair.start) case final given
        when !RegExp('^\\(\\s*LogLevel\\.\\w+\\s*,\\s*$_literal\\s*,?\\s*\$').hasMatch(given) &&
            !source.substring(0, pair.start).endsWith('write'))
      given,
];

void main() {
  // Harm: a task's, a repository's or a person's name, or a refusal's words, put into the sentence that leaves this
  // computer for every collector.
  test('each entry of the window\'s log sends a sentence with nothing put into it', () {
    final wrong = <String, List<String>>{};
    var entries = 0;
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.endsWith('window_log.dart')) continue;
      final source = file.readAsStringSync();
      entries += RegExp(r'\bwindowLog\s*\.\s*\w+\(').allMatches(source).length;
      final found = wrongEntries(source);
      if (found.isNotEmpty) wrong[file.path] = found;
    }
    expect(entries, greaterThan(20), reason: 'the entries are found');
    expect(wrong, isEmpty);
  });

  test('an entry with a value in its sentence, or with none, is found', () {
    expect(wrongEntries(r"windowLog.warn('Lost $name.', sent: 'Lost $name.');"), hasLength(1));
    expect(wrongEntries(r"windowLog.warn('Lost $name.', sent: words);"), hasLength(1));
    expect(wrongEntries(r"windowLog.warn('Lost (it).');"), hasLength(1));
    expect(wrongEntries(r"_say('x', log: (LogLevel.warn, 'Lost $name.'));"), hasLength(1));
    expect(
      wrongEntries(r"_say('x', log: (LogLevel.warn, 'Lost one.')); windowLog.info('$a', sent: 'One.', error: e);"),
      isEmpty,
    );
  });
}
