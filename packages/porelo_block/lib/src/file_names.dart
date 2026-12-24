import 'dart:convert';

/// Control characters, lone surrogates, and the characters that turn the order of text around or are drawn as nothing:
/// each would hide from the person what the file is called.
final _hidden = RegExp(
  r'[\u0000-\u001f\u007f-\u009f\u00ad\u061c\u200b-\u200f\u2028\u2029\u202a-\u202e\u2060-\u206f\ufeff]'
  r'|[\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u3164\uffa0\ufff0-\ufffb]'
  r'|[\u{1bca0}-\u{1bca3}\u{1d173}-\u{1d17a}\u{e0000}-\u{e0fff}]|[\ud800-\udfff]',
  unicode: true,
);

/// The most bytes of UTF-8 a file name may have, as Linux file systems hold it.
const mostFileNameBytes = 255;

/// Why [name] may not be suggested as the name of a new file, in words for the person; null where it may. The window
/// asks this before any dialog, so a block that takes a name from outside asks it too.
String? whyNotFileName(String name) {
  if (name.isEmpty) return 'The file name is empty.';
  // Windows takes a backslash and a colon in a suggested name as a path.
  if (name.contains(RegExp(r'[/\\:]'))) return 'The file name holds a slash, a backslash or a colon.';
  if (name.startsWith('.')) return 'The file name starts with a dot.';
  if (_hidden.hasMatch(name)) return 'The file name holds a character that is not shown.';
  if (utf8.encode(name).length > mostFileNameBytes) return 'The file name is longer than $mostFileNameBytes bytes.';
  return null;
}
