import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:porelo_contracts_daemon/setup.dart';

/// Why a machine's answer before taking Porelo off cannot be used: nothing is taken off by it.
final class TakeOffUnreadable implements Exception {
  /// Takes the words for a person.
  const TakeOffUnreadable(this.words);

  /// Why, for a person.
  final String words;

  @override
  String toString() => words;
}

/// The most a machine's answer before taking Porelo off may be, in bytes.
const mostOfATakeOffAnswer = 1024 * 1024;

/// A machine's answer before taking Porelo off, with the digest of the line it came as.
final class TakeOffShown {
  const TakeOffShown._(this.answer, this.digest);

  /// Reads what the script [printed] on standard output, byte for byte; throws [TakeOffUnreadable] for anything that is
  /// not exactly one answer of the form this window knows.
  factory TakeOffShown.read(List<int> printed) {
    if (printed.length > mostOfATakeOffAnswer) {
      throw const TakeOffUnreadable('The machine answered more than an answer can be.');
    }
    final line = printed.isNotEmpty && printed.last == 0x0a ? printed.sublist(0, printed.length - 1) : printed;
    if (line.isEmpty) throw const TakeOffUnreadable('The machine gave no answer.');
    if (line.contains(0x0a)) {
      throw const TakeOffUnreadable('The machine printed something beside its answer, so it is not trusted.');
    }
    const unreadable = TakeOffUnreadable('The machine answered with something that cannot be read.');
    final TakeOffAnswer answer;
    try {
      final document = jsonDecode(utf8.decode(line));
      if (document case {'v': final Object? version} when version != SetupContract.major) {
        throw const TakeOffUnreadable(
          'The machine answered in a form this window does not know. Bring the older of the two up to date.',
        );
      }
      answer = TakeOffAnswer.fromJson(document);
    } on FormatException {
      throw unreadable;
    } on BrokenAnswer {
      throw unreadable;
    }
    final whole =
        answer.blocks.every((each) => _whole(each.toJson(), _ofBlocking[each.kind])) &&
        answer.lost.every((each) => _whole(each.toJson(), _ofLosing[each.kind])) &&
        answer.goes.every((each) => _whole(each.toJson(), _ofGoing[each.kind])) &&
        answer.stays.every((each) => _whole(each.toJson(), _ofGoing[each.kind]));
    if (!whole) throw const TakeOffUnreadable('The machine left something out of its answer, so it is not trusted.');
    return TakeOffShown._(answer, '${sha256.convert(line)}');
  }

  /// What the machine answered.
  final TakeOffAnswer answer;

  /// The SHA-256 of the answer's line as it came, without its line feed: what the taking off is asked with.
  final String digest;

  /// Whether an entry has every member its kind needs; [needed] is null for a kind this window does not know.
  static bool _whole(Map<String, Object?> entry, List<String>? needed) =>
      entry['kind'] != '' && (needed ?? const []).every((name) => entry[name] != null && entry[name] != '');

  // `count` is left out where the machine does not know the number.
  static const _ofBlocking = {
    BlockingKind.task: ['account', 'name'],
    BlockingKind.commits: ['account', 'project', 'task'],
    BlockingKind.unpushed: ['account', 'project'],
    BlockingKind.used: ['account'],
    BlockingKind.membership: ['account'],
    BlockingKind.project: ['name'],
    BlockingKind.feature: ['name'],
    BlockingKind.login: ['name'],
    BlockingKind.session: ['account'],
    BlockingKind.unanswered: ['part'],
  };

  static const _ofLosing = {
    LosingKind.vault: ['account'],
    LosingKind.settings: ['account'],
    LosingKind.projects: ['account'],
    LosingKind.tasks: ['account'],
    LosingKind.account: ['name'],
  };

  static const _ofGoing = {
    GoingKind.package: ['name'],
    GoingKind.linger: ['account'],
    GoingKind.subids: ['account'],
    GoingKind.group: ['name'],
    GoingKind.member: ['group', 'account'],
    GoingKind.feature: ['name'],
  };
}
