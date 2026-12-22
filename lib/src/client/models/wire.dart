import 'package:porelo_contracts_wire/wire.dart';

/// What [read] makes of [value], a part of a refusal's parameters; null where it is not in its contract's shape.
T? readOfRefusal<T>(Object? value, T Function(Object? document) read) {
  try {
    return read(value);
  } on BrokenAnswer {
    return null;
  }
}

/// What [read] makes of [said]; null where it was not said.
T? readOrNull<S extends Object, T>(S? said, T? Function(S said) read) => said == null ? null : read(said);

/// [value] without the blanks around it, null where it is absent or blank: both mean that nothing was said.
///
/// An empty string rendered where a sentence belongs is a blank that looks like an answer — the reader sees a field
/// that failed rather than one that was never given.
String? wireOptional(String? value) {
  final said = value?.trim() ?? '';
  return said.isEmpty ? null : said;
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
