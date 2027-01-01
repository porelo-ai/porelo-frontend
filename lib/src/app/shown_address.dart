/// Addresses a machine sent, alone or inside a sentence such as git's, as a person is shown them: never with the user
/// information, query or fragment, which is where a token travels. Only a command keeps the user of an ssh address.
library;

import 'shown_text.dart';

/// The most characters of a machine's word or sentence shown on one line, counted once it is cleaned and written out.
const mostSaidCharacters = 300;

/// Said in place of an address this cannot read, inside a sentence.
const addressNotShown = '(address not shown)';

/// [address] as it is shown, on one line; null where it cannot be read as one, since what is not understood could
/// carry a secret.
String? addressShown(String address) {
  final said = address.trim();
  if (said.isEmpty || said.contains(_blank)) return null;
  final String? cleaned;
  if (said.contains('://')) {
    cleaned = _withScheme(said);
  } else if (said.startsWith('/')) {
    cleaned = said;
  } else {
    cleaned = _scp(said);
  }
  return cleaned == null ? null : lineShownWithin(cleaned, mostSaidCharacters);
}

/// [address] as a line of several facts names it: without the `https://` and the `.git` every one of them has.
String addressInShort(String address) => switch (addressShown(address)) {
  null => addressNotShown,
  final said when said.startsWith('https://') => said.substring('https://'.length).replaceFirst(RegExp(r'\.git$'), ''),
  final said => said,
};

/// Whether [address] carries more than where it leads, or cannot be read, so that it is never written down: a user name
/// over https, a password, a query or a fragment. The user of an ssh address is part of where it leads.
bool carriesASecret(String address) {
  final said = address.trim();
  if (addressShown(said) == null || said.contains(_dropped)) return true;
  final at = said.indexOf('://');
  final where = at < 0 ? said : said.substring(at + 3).split('/').first;
  final sign = where.lastIndexOf('@');
  if (sign < 0) return false;
  return where.substring(0, sign).contains(':') || at >= 0 && !said.substring(0, at).toLowerCase().endsWith('ssh');
}

/// [text] with every address in it cleaned as [addressShown] does, one it cannot read replaced by [addressNotShown].
String withoutAddressSecrets(String text) => text.replaceAllMapped(_word, (match) => _wordShown(match[0]!));

/// [text], which holds a command, cleaned as [withoutAddressSecrets] does, but with the user of every ssh address, as
/// in `git@host:path`: without it the command would be another one. What follows that user's colon is left out, and so
/// is the user of any other address, which may be a token.
String commandWithoutSecrets(String text) =>
    text.replaceAllMapped(_word, (match) => _wordShown(match[0]!, keepsUser: true));

/// A machine's word or sentence as one shown line: its addresses cleaned, then written out and cut.
String saidShown(String text) => lineShownWithin(withoutAddressSecrets(text), mostSaidCharacters);

final _blank = RegExp(r'\s');

/// Split at blanks alone: a quote or a comma can stand inside a password.
final _word = RegExp('[^ \t\r\n]+');

final _opening = RegExp(r'''^['"`(<\[{=]+''');
final _closing = RegExp(r'''['"`)>\]},;:.!]+$''');
final _scheme = RegExp(r'[A-Za-z][A-Za-z0-9+.-]*$');
final _host = RegExp(r'^(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9._-]+)(:[0-9]*)?$');
final _scpHost = RegExp(r'^(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9._-]+):');
final _dropped = RegExp('[?#]');

String _wordShown(String word, {bool keepsUser = false}) {
  final at = word.indexOf('://');
  if (at < 0) {
    if (!word.contains('@')) return word;
    final open = _opening.firstMatch(word)?[0] ?? '';
    final inner = word.substring(open.length);
    final sign = inner.lastIndexOf('@');
    if (sign <= 0) return word;
    final user = inner.substring(0, sign);
    final rest = inner.substring(sign + 1);
    // A name before `host:path`, or anything with a password in it, whatever follows.
    if (!user.contains(':') && !_scpHost.hasMatch(rest)) return word;
    final kept = keepsUser && _scpHost.hasMatch(rest) ? _userOf(user) : '';
    return '$open$kept${rest.split(_dropped).first}';
  }
  // Two addresses in one word cannot be told from one whose password holds the other.
  if (word.indexOf('://', at + 3) >= 0) return addressNotShown;
  final scheme = _scheme.firstMatch(word.substring(0, at))?[0] ?? '';
  final before = word.substring(0, at - scheme.length);
  final close = _closing.firstMatch(word)?[0] ?? '';
  final end = word.length - close.length;
  if (before.contains('@') || end < at + 3) return addressNotShown;
  return '$before${_withScheme(word.substring(at - scheme.length, end), keepsUser: keepsUser) ?? addressNotShown}$close';
}

/// The name in [information], what stands before an address's `@`, with that sign; empty where it holds more than a name
/// and a password.
String _userOf(String information) {
  final user = information.split(':').first;
  return user.isEmpty || information.contains('@') ? '' : '$user@';
}

/// `scheme://user:pass@host/path?query#fragment` as `scheme://host/path`; null where it is not of that form.
String? _withScheme(String address, {bool keepsUser = false}) {
  final at = address.indexOf('://');
  final scheme = address.substring(0, at);
  if (_scheme.matchAsPrefix(scheme) == null || address.indexOf('://', at + 3) >= 0) return null;
  final rest = address.substring(at + 3);
  final cut = rest.indexOf(RegExp(r'[/?#]'));
  final authority = cut < 0 ? rest : rest.substring(0, cut);
  final after = cut < 0 ? '' : rest.substring(cut);
  final path = after.split(_dropped).first;
  // An unescaped `?` or `#` in a password ends the authority early: its rest then stands before a later `@`.
  if (!authority.contains('@') && after.substring(path.length).contains('@')) return null;
  final sign = authority.lastIndexOf('@');
  final host = authority.substring(sign + 1);
  if (host.isEmpty ? scheme.toLowerCase() != 'file' : !_host.hasMatch(host)) return null;
  final user = keepsUser && sign > 0 && scheme.toLowerCase().endsWith('ssh')
      ? _userOf(authority.substring(0, sign))
      : '';
  return '$scheme://$user$host$path';
}

/// `user@host:path` as `host:path`; null where it is not of that form.
String? _scp(String address) {
  final rest = address.substring(address.lastIndexOf('@') + 1);
  return _scpHost.hasMatch(rest) ? rest.split(_dropped).first : null;
}
