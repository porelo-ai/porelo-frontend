import 'dart:io';

/// [words] without what names a person or opens a door: a home folder reads `~`, an address its host alone, and what
/// has the shape of a token `***`.
///
/// A second guard behind the fixed sentences the window sends, not the first: no pattern finds a name.
String cleanedWords(String words, {String? home}) {
  var cleaned = words;
  final own = home ?? Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';
  if (own.length > 1) cleaned = cleaned.replaceAll(own, '~');
  return cleaned
      .replaceAll(_homes, '~')
      .replaceAllMapped(_address, (match) => match[1]!)
      .replaceAllMapped(_sshAddress, (match) => match[1]!)
      .replaceAll(_token, '***');
}

final _homes = RegExp(r'(?:/home/|/Users/|[A-Za-z]:\\Users\\)[^/\\\s:]+');

// The host with its port; the name and password before it, the path and the query go.
final _address = RegExp(r'[A-Za-z][A-Za-z0-9+.-]*://(?:[^\s/@]*@)?([^\s/?#@]+)[^\s]*');

final _sshAddress = RegExp(r'[^\s@/:]+@([A-Za-z0-9.-]+)(?::[^\s]*)?');

// Known beginnings, three-part web tokens, and any long run of letters and digits mixed.
final _token = RegExp(
  r'\b(?:gh[a-z]_|github_pat_|glpat-|sk-|xox[a-z]-|syt_)[A-Za-z0-9_.-]+'
  r'|\beyJ[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*'
  r'|(?<![A-Za-z0-9])(?=[A-Za-z_+=-]*[0-9])(?=[0-9_+=-]*[A-Za-z])[A-Za-z0-9_+=-]{32,}',
);
