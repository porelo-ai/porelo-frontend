// Readers that never throw on a shape the backend did not promise. New reply fields are expected
// and ignored; a missing one reads as empty rather than as a crash, because a client that dies on
// an unfamiliar reply is a client that dies on a routine backend release.
/// [key]'s object in [map], empty where it is none: a field read as absent, never a throw.
Map<String, dynamic> wireObject(Map<String, dynamic> map, String key) =>
    map[key] is Map ? (map[key] as Map).cast<String, dynamic>() : const <String, dynamic>{};

/// A map of strings from a reply, leaving out any value that is not one.
Map<String, String> wireStringMap(Map<String, dynamic> map, String key) => <String, String>{
  if (map[key] case final Map<String, dynamic> each)
    for (final entry in each.entries)
      if (entry.value is String) entry.key: entry.value as String,
};

/// [key]'s string in [map], empty where it is none.
String wireString(Map<String, dynamic> map, String key) {
  final value = map[key];
  return value is String ? value : '';
}

/// A string that may be absent, where absent and blank mean the same thing: nothing was said.
///
/// **Not `wireString`.** An empty string rendered where a sentence belongs is a blank that looks like
/// an answer — the reader sees a field that failed rather than one that was never given.
String? wireOptional(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is! String) return null;
  final said = value.trim();
  return said.isEmpty ? null : said;
}

/// [key]'s number in [map] as an int, zero where it is none.
int wireInt(Map<String, dynamic> map, String key) {
  final value = map[key];
  return value is num ? value.toInt() : 0;
}

/// [key]'s strings in [map], without any value that is not one.
List<String> wireStrings(Map<String, dynamic> map, String key) {
  final value = map[key];
  return value is List ? value.whereType<String>().toList() : const [];
}

/// [key]'s objects in [map], without any value that is not one.
List<Map<String, dynamic>> wireList(Map<String, dynamic> map, String key) {
  final value = map[key];
  return value is List ? value.whereType<Map<String, dynamic>>().toList() : const [];
}

/// How far behind its upstream something is, in one line — a project, or one of its repositories.
String wireBehindWords(String reason, int behind, String measured, String detail) {
  String asOf() {
    final when = DateTime.tryParse(measured);
    if (when == null) return '';
    final ago = DateTime.now().difference(when);
    if (ago.isNegative || ago.inMinutes < 1) return ', measured just now';
    if (ago.inMinutes < 60) return ', as of ${ago.inMinutes} minutes ago';
    if (ago.inHours < 48) return ', as of ${ago.inHours} hours ago';
    return ', as of ${ago.inDays} days ago';
  }

  return switch (reason) {
    'MEASURED' when behind == 0 => 'Up to date${asOf()}',
    'MEASURED' => '$behind behind${asOf()}',
    // Not zero, and not up to date. The two are the same number and different sentences.
    'NEVER_CHECKED' => 'Never checked against the upstream',
    'NO_UPSTREAM' => 'No upstream to fall behind',
    'OFFLINE' => 'Not checked: this project reaches nothing',
    'FAILED' => detail.isEmpty ? 'The last check did not work' : 'The last check did not work: $detail',
    // Added after this build shipped. Rendered, never thrown on.
    '' => 'Nothing said how far behind it is',
    _ => reason.toLowerCase().replaceAll('_', ' '),
  };
}
