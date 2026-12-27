import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'lost_contact.dart';
import 'shown_address.dart';

/// Removing what nothing on a machine owns any more, once a person saw what goes.
class CleanUp extends ChangeNotifier {
  /// Whether the machine is being asked right now.
  bool busy = false;

  /// What the last clean-up did or why there was none, a line each; empty before the first.
  List<String> said = const <String>[];

  /// Whether the machine's Porelo has said that it has no such call.
  bool notOffered = false;

  /// Whether [said] tells of something that did not go as asked.
  bool troubled = false;

  /// Asks what would go, removing nothing; null where there is nothing to agree to, which [said] then explains.
  Future<Leftovers?> look(FleetBackend backend) async {
    final found = await _asking(backend.prune, 'Nothing was removed.');
    if (found == null || found.removes.isNotEmpty) return found;
    _say(['There is nothing to remove any more.', ..._stays(found)], troubled: false);
    return null;
  }

  /// Removes what is left over by now, after a yes to [shown].
  Future<void> remove(FleetBackend backend, Leftovers shown) async {
    final done = await _asking(
      () => backend.prune(apply: true),
      'What was removed is not known; the check says what is left.',
    );
    if (done == null) return;
    if (!done.applied) return _say(['The machine removed nothing, and did not say why.'], troubled: true);
    bool among(List<Leftover> all, Leftover one) => all.any(one.same);
    final unasked = [
      for (final each in done.removes)
        if (!among(shown.removes, each)) each,
    ];
    final unsaid = [
      for (final each in shown.removes)
        if (!among(done.removes, each) && !among(done.keeps, each)) each,
    ];
    _say([
      if (done.removes.isEmpty) 'Nothing was removed.' else 'Removed: ${_names(done.removes)}.',
      if (unasked.isNotEmpty) 'Left over only since the question, and removed too: ${_names(unasked)}.',
      if (unsaid.isNotEmpty) 'Not removed now, and the machine no longer names it: ${_names(unsaid)}.',
      ..._stays(done),
    ], troubled: unasked.isNotEmpty || shown.removes.any((each) => among(done.keeps, each)));
  }

  static String _names(List<Leftover> all) => all.map(leftoverWords).join(', ');

  static List<String> _stays(Leftovers found) => [
    for (final each in found.keeps) 'Stays: ${leftoverWords(each)}, ${saidShown(each.holds)}',
    for (final each in found.unchecked) 'Not looked at: ${saidShown(each)}',
  ];

  void _say(List<String> words, {required bool troubled}) {
    said = words;
    this.troubled = troubled;
    notifyListeners();
  }

  Future<Leftovers?> _asking(Future<Leftovers> Function() ask, String after) async {
    if (busy) return null;
    busy = true;
    said = const <String>[];
    troubled = false;
    notifyListeners();
    String? why;
    try {
      return await ask();
    } on DaemonRefusal catch (refused) {
      final reason = [
        for (final key in const ['message', 'detail', 'reason'])
          if (refused.parameters[key] case final String words when words.isNotEmpty) words,
      ].firstOrNull;
      why = 'The machine refused: ${refused.name}${reason == null ? '' : ', ${saidShown(reason)}'}. $after';
    } on Disconnected catch (lost) {
      why = '${lostContact(lost)}. $after';
    } on FeatureNotSupported {
      notOffered = true;
      why =
          "This machine's Porelo cannot clean up from here yet. `porelo prune` at the machine shows what is left over.";
    } on StateError {
      why = 'The machine has not answered yet. Nothing was removed.';
    } finally {
      busy = false;
      if (why != null) {
        said = [why];
        troubled = true;
      }
      notifyListeners();
    }
    return null;
  }
}

/// A leftover by its kind and its name.
String leftoverWords(Leftover each) => '${each.label} ${saidShown(each.name)}';
