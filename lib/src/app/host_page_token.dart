import 'host_progress.dart';
import 'organization_source.dart';

/// Which word of the machine followed a token press.
enum HostTokenRead {
  /// No follow-up read was needed or possible.
  none,

  /// The token's step already read the machine, including a possible refusal.
  tokenTaken,

  /// A new word heard elsewhere was taken without another login.
  heard,

  /// The page asked the machine itself.
  asked,
}

/// The read and connection that followed a token press, with the answer to show.
final class HostPageTokenAnswer {
  /// Keeps the read distinct from a connection raised after the first token.
  const HostPageTokenAnswer({required this.read, required this.connectionAttempted, this.words});

  /// Where the machine's answer came from.
  final HostTokenRead read;

  /// Whether the end of the first-token wait called for a connection.
  final bool connectionAttempted;

  /// The giving refusal, the connection refusal, or the read refusal, in that order.
  final String? words;
}

/// Follows a token press with exactly the read or connection its machine still needs.
final class HostPageToken {
  /// Has no state beyond one press.
  const HostPageToken();

  /// Gives [host] its token by [give], then follows with what the machine still needs; answers which read followed,
  /// whether a connection was raised, and why the token was not given or the reading or the connection failed.
  ///
  /// What the connection heard before [give] tells a word heard since from an old one: a press that gave no token
  /// takes a word heard since, or asks once, as [read] of a Machine Admin. A given token has the machine read where it
  /// was given: that read and its refusal are taken, for the same [machine] and a Machine Admin only, and a machine
  /// moved meanwhile is read anew. A host that waited for its first token and no longer does is connected by [act].
  /// [read] and [act] keep their own checks of the page; nothing more is done once [stillThere] says no.
  Future<HostPageTokenAnswer> giveToken({
    required String host,
    required HostConnections? Function() connections,
    required Future<String?> Function() give,
    required bool Function() stillThere,
    required bool Function() waitsForToken,
    required Object? Function() machine,
    required bool Function() isAdmin,
    required bool Function() askedProgress,
    required void Function() markAsked,
    required Future<String?> Function(Future<HostProgress> Function() ask) read,
    required Future<String?> Function(Future<void> Function() action) act,
  }) async {
    var followed = HostTokenRead.none;
    var connected = false;
    HostPageTokenAnswer answer(String? words) =>
        HostPageTokenAnswer(read: followed, connectionAttempted: connected, words: words);
    final first = waitsForToken();
    final before = connections()?.heardAsSaid(host);
    final takenBefore = connections()?.tokenTakenRead(host).count;
    final machineBefore = machine();
    final words = await give();
    if (!stillThere()) return answer(words);
    final current = connections();
    if (current == null) return answer(words);
    String? refusal;
    final heard = current.heard(host);
    final said = current.heardAsSaid(host);
    final heardSince = heard != null && said != null && !identical(said, before);
    if (words != null) {
      if (isAdmin() && current.connected(host)) {
        if (heardSince) {
          followed = HostTokenRead.heard;
          await read(() async => heard);
        } else if (!askedProgress()) {
          markAsked();
          followed = HostTokenRead.asked;
          await read(() => current.ask(host));
        }
      }
    } else if (current.connected(host)) {
      markAsked();
      final taken = current.tokenTakenRead(host);
      if (taken.count != takenBefore && machineBefore == machine()) {
        followed = HostTokenRead.tokenTaken;
        refusal = isAdmin() ? taken.refused : null;
        if (refusal == null && heardSince) await read(() async => heard);
      } else if (heardSince) {
        followed = HostTokenRead.heard;
        refusal = await read(() async => heard);
      } else {
        followed = HostTokenRead.asked;
        refusal = await read(() => current.ask(host));
      }
    }
    if (!stillThere()) return answer(words ?? refusal);
    if (first && !waitsForToken() && words == null) {
      connected = true;
      final refused = await act(() => current.connect(host));
      return answer(refused ?? refusal);
    }
    return answer(words ?? refusal);
  }
}
