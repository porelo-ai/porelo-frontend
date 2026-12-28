import 'package:flutter/services.dart' show TextRange;

/// What the window hides while *Hide addresses* is on: the addresses of servers it knows, and every SSH key and
/// fingerprint by how it is written.
///
/// Asked anew for each frame, right before it is painted, so an address is known here as soon as a page can show it.
class HiddenValues {
  /// From how many characters on an address is looked for in other texts: a shorter one would hide half a page.
  static const least = 4;

  static final _keys = RegExp(
    '(?<=SHA256:)[A-Za-z0-9+/]{4,}=?'
    // An address as known_hosts keeps it: hashed, but one of so few that trying them all gives it away.
    r'|\|1\|[A-Za-z0-9+/=]+\|[A-Za-z0-9+/=]+'
    // The file of the person's own key is named after its fingerprint.
    '|(?<=porelo-person-)[A-Za-z0-9]{4,}'
    '|(?<=MD5:)(?:[0-9a-f]{2}:){3,}[0-9a-f]{2}'
    r'|(?<![A-Za-z0-9+/])AAAA[A-Za-z0-9+/]{8,}={0,3}',
  );

  final _sources = <Iterable<String?> Function()>[];

  /// What was in use at any time since the window started: a page may still show the address of a machine forgotten
  /// since.
  final _kept = <String>{};

  var _now = <String>{};
  RegExp? _addresses;

  /// Asks [source] for the addresses there are at each [gather], until the function answered is called.
  void Function() follow(Iterable<String?> Function() source) {
    _sources.add(source);
    return () => _sources.remove(source);
  }

  /// Hides [addresses] from now on, whether or not anything still holds them.
  void keep(Iterable<String?> addresses) => _kept.addAll(addresses.expand(_hostOf));

  /// Reads every source again.
  void gather() {
    final now = {..._kept, for (final source in _sources) ...source().expand(_hostOf)};
    if (now.length == _now.length && now.containsAll(_now)) return;
    _now = now;
    // The longest first, so that one holding another is hidden whole.
    final words = now.toList()..sort((a, b) => b.length - a.length);
    _addresses = words.isEmpty
        ? null
        : RegExp('(?<![a-z0-9])(?:${words.map(RegExp.escape).join('|')})(?![a-z0-9])', caseSensitive: false);
  }

  /// Where [text] holds something hidden. An address cut short by "…" counts too.
  List<TextRange> rangesIn(String text) {
    final addresses = _addresses;
    return [
      for (final match in _keys.allMatches(text)) TextRange(start: match.start, end: match.end),
      if (addresses != null)
        for (final match in addresses.allMatches(text)) TextRange(start: match.start, end: match.end),
      if (_now.isNotEmpty)
        for (final cut in '…'.allMatches(text)) ?_beginningBefore(text, cut.start),
    ];
  }

  /// [text] with a word in the place of what is hidden, for what is drawn outside the window.
  String without(String text) {
    final ranges = rangesIn(text)..sort((a, b) => a.start - b.start);
    final left = StringBuffer();
    var shown = 0;
    for (final range in ranges) {
      // One that begins inside another only makes that longer.
      if (range.start >= shown) left.write('${text.substring(shown, range.start)}(hidden)');
      if (range.end > shown) shown = range.end;
    }
    return (left..write(text.substring(shown))).toString();
  }

  TextRange? _beginningBefore(String text, int end) {
    final lower = text.substring(0, end).toLowerCase();
    for (final address in _now) {
      for (var length = address.length - 1; length >= least; length--) {
        if (lower.endsWith(address.substring(0, length))) return TextRange(start: end - length, end: end);
      }
    }
    return null;
  }

  /// The host in [address] as a person gives it: `user@host`, `host:port` and `[host]:port` too.
  static Iterable<String> _hostOf(String? address) {
    var host = (address ?? '').trim().toLowerCase();
    host = host.substring(host.lastIndexOf('@') + 1);
    if (RegExp(r'^\[(.+)\](?::\d+)?$').firstMatch(host) case final match?) {
      host = match.group(1)!;
    } else if (RegExp(r'^([^:]+):\d+$').firstMatch(host) case final match?) {
      host = match.group(1)!;
    }
    return host.length < least ? const [] : [host];
  }
}

/// The window's one, as every page, dialog and notification hides the same.
final hiddenValues = HiddenValues();
