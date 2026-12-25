import 'package:porelo_frontend/client.dart';

import 'shown_address.dart' show saidShown;

/// Repositories of a start the machine found the same of: told once, with every one named.
class SourceProblem {
  /// Constructor taking what was found and of which of the start's sources.
  const SourceProblem(this.check, this.of, this.missing);

  /// What the machine found, of the first of them.
  final SourceCheck check;

  /// The sources it holds for, in their order.
  final List<ChosenSource> of;

  /// The credentials the machine named as missing for them.
  final List<MissingCredential> missing;

  /// How they are asked where that is over the web, `HTTPS` or `HTTP`, where a key can stand in for what takes no push;
  /// null over SSH.
  String? get overTheWeb => _overTheWeb(of.first.address, check);

  /// Whether what is held for them takes no push over the web: the forge refuses it, or nothing is held that could.
  bool get takesNoPushOverTheWeb =>
      overTheWeb != null &&
      (check.outcome == SourceOutcome.pushRefused || check.outcome == SourceOutcome.credentialMissing);

  /// What it is, in words that name each of [of].
  String get words {
    final one = of.length == 1;
    final who = namesTogether(<String>[for (final each in of) each.takes]);
    final detail = saidShown(check.detail);
    String told(String words) => detail.isEmpty ? words : '$words $detail';
    if (check.ready) {
      return 'Nobody could check whether $who ${one ? 'takes' : 'take'} the branch of this work. It starts all the '
          'same; the push may be refused when the work is handed back.';
    }
    return switch (check.outcome) {
      SourceOutcome.pushRefused =>
        '$who can be read, but ${one ? 'takes' : 'take'} no push over ${overTheWeb ?? 'SSH'} with the '
            '${overTheWeb == null ? 'key' : 'access'} this machine holds, so the task’s work could not reach '
            '${one ? 'it' : 'them'}.',
      SourceOutcome.credentialMissing =>
        'This machine holds no credential for $who that takes a push over ${overTheWeb ?? 'SSH'}.',
      SourceOutcome.branchTaken =>
        '$who already ${one ? 'has' : 'have'} the branch this work would get. Give the work another name.',
      SourceOutcome.directoryTaken =>
        'More than one repository would take the directory ${saidShown(check.directory)}. Give each its own.',
      SourceOutcome.submodule => '$who ${one ? 'holds' : 'hold'} a submodule, which cannot take part.',
      SourceOutcome.unknownHostKey =>
        'This machine never met ${check.host.isEmpty ? 'the host of $who' : saidShown(check.host)}, so it does not '
            'trust it for $who yet.',
      SourceOutcome.unknownBranch => told('$who cannot start from the branch chosen.'),
      SourceOutcome.unreadable => told('$who could not be read.'),
      SourceOutcome.notAllowed => told('Porelo does not take $who as chosen.'),
      _ => told('$who cannot take part.'),
    };
  }
}

String? _overTheWeb(String address, SourceCheck check) => switch (Uri.tryParse((check.address ?? address).trim())) {
  Uri(scheme: 'https') => 'HTTPS',
  Uri(scheme: 'http') => 'HTTP',
  _ => null,
};

/// What the machine found of [sources], one entry for each kind of problem, by [checkOf] a source's place; one that
/// takes part without a warning is in none.
///
/// Kinds that stand for several causes, which only the machine's sentence tells apart, are put together where that is
/// the same too: two causes are never told as one.
List<SourceProblem> sourceProblems(List<ChosenSource> sources, SourceCheck? Function(int at) checkOf) {
  final found = <Object, SourceProblem>{};
  for (final (at, source) in sources.indexed) {
    final check = checkOf(at);
    if (check == null || check.ready && !check.pushUnchecked) continue;
    final kind = switch (check.outcome) {
      SourceOutcome.ready || SourceOutcome.branchTaken || SourceOutcome.submodule => (check.outcome.name, ''),
      SourceOutcome.credentialMissing ||
      SourceOutcome.pushRefused => (check.outcome.name, _overTheWeb(source.address, check) ?? ''),
      SourceOutcome.directoryTaken => (check.outcome.name, check.directory),
      SourceOutcome.unknownHostKey => (check.outcome.name, check.host),
      _ => (check.outcome.name, check.detail),
    };
    final problem = found[kind] ??= SourceProblem(check, <ChosenSource>[], <MissingCredential>[]);
    problem.of.add(source);
    if (!check.ready && check.missing != null) problem.missing.add(check.missing!);
  }
  return found.values.toList();
}

/// [names] as a sentence says them: `a`, `a and b`, `a, b and c`; one that comes twice is said once.
String namesTogether(List<String> names) => switch (<String>{for (final each in names) saidShown(each)}.toList()) {
  [] => '',
  [final one] => one,
  [...final others, final last] => '${others.join(', ')} and $last',
};

/// Whether [record] is an SSH key of the person's that git may read and push with at [ssh], a repository's address.
///
/// The machine alone decides that when it is asked over SSH: this only says whether asking is worth offering. As there,
/// a key that names no port serves any, and one named for a repository alone may leave its `.git` out.
bool servesOverSsh(CredentialRecord record, String ssh) {
  final asked = _hostAndPath(ssh);
  final held = _hostAndPath(record.instance.address);
  if (asked == null || held == null || record.kind != 'ssh-key' || record.holder.kind != 'PERSON') return false;
  final functions = record.exception?.functions ?? const <String>[];
  final path = record.instance.path.replaceFirst(RegExp(r'/+$'), '');
  return record.serves('git') &&
      (functions.isEmpty || functions.contains('fetch') && functions.contains('push')) &&
      held.host == asked.host &&
      (held.port == null || held.port == asked.port) &&
      (path.isEmpty || asked.path == path || asked.path == '$path.git' || asked.path.startsWith('$path/'));
}

/// Where a key for [ssh] would have to serve: the host with the repository's owner.
String keyPlaceOf(String ssh) => switch (_hostAndPath(ssh)) {
  (:final host, :final port, :final path) =>
    '$host${port == null ? '' : ':$port'}'
        '${path.contains('/') ? '/${path.substring(0, path.lastIndexOf('/'))}' : ''}',
  null => ssh,
};

/// The host, the port where one is named, and the path of an address, as a URL or as `user@host:path`.
({String host, int? port, String path})? _hostAndPath(String address) {
  final said = address.trim();
  if (!said.contains('://')) {
    final short = RegExp(r'^(?:[^@/:]+@)?([^/:]+):(.+)$').firstMatch(said);
    return short == null
        ? null
        : (host: short[1]!.toLowerCase(), port: null, path: short[2]!.replaceFirst(RegExp('^/+'), ''));
  }
  final url = Uri.tryParse(said);
  if (url == null || url.host.isEmpty) return null;
  return (
    host: url.host.toLowerCase(),
    port: url.hasPort ? url.port : null,
    path: url.path.replaceFirst(RegExp('^/+'), ''),
  );
}
