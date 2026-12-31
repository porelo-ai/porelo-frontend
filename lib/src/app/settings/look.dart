import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import '../../telemetry/telemetry.dart' show TraceChoice;
import '../window_log.dart' show LogLevel;
import 'link.dart';

/// How the interface looks: light or dark, as the desktop says or as chosen.
enum Appearance {
  /// Whatever the desktop says.
  system,

  /// Light.
  light,

  /// Dark.
  dark,
}

/// What the person chose about how the window looks, and where they were and what they have read.
class LookSettings {
  /// Keeps the choices, saving through [_link].
  LookSettings(this._link);

  final SettingsLink _link;

  Map<String, Object?> _shellNavigation = {};

  /// The checked page and folds of the navigation tree.
  Map<String, Object?> get shellNavigation => Map.unmodifiable(_shellNavigation);

  /// Keeps navigation separately from the selected task and project.
  Future<void> rememberShellNavigation(Map<String, Object?> value) async {
    if (sameStored(_shellNavigation, value)) return;
    _shellNavigation = Map.of(value);
    await _link.write();
  }

  Appearance _appearance = Appearance.system;

  /// Light, dark, or whatever the desktop says.
  Appearance get appearance => _appearance;

  /// Chooses an appearance and remembers it for the next run.
  Future<void> setAppearance(Appearance appearance) async {
    if (appearance == _appearance) return;
    _appearance = appearance;
    _link.notify();
    await _link.write();
  }

  /// Whether the window covers the addresses of servers, SSH keys and fingerprints, as for a recording.
  bool get hideAddresses => _hideAddresses;
  bool _hideAddresses = false;

  /// Chooses whether they are covered and remembers it for the next run.
  Future<void> setHideAddresses({required bool hide}) async {
    if (hide == _hideAddresses) return;
    _hideAddresses = hide;
    _link.notify();
    await _link.write();
  }

  final _logLevel = ValueNotifier<LogLevel>(LogLevel.info);

  /// How much the window's log and its blocks' hold, INFO where none was chosen; a change counts from the next
  /// entry, without a restart.
  ValueListenable<LogLevel> get logLevel => _logLevel;

  /// Chooses how much the logs hold and remembers it for the next run.
  Future<void> setLogLevel(LogLevel level) async {
    if (level == _logLevel.value) return;
    _logLevel.value = level;
    _link.notify();
    await _link.write();
  }

  final _traces = ValueNotifier<TraceChoice>(TraceChoice.automatic);

  /// Whether traces are sent, automatic where nothing was chosen; a change counts at once, without a restart.
  ValueListenable<TraceChoice> get traces => _traces;

  /// Chooses whether traces are sent and remembers it for the next run.
  Future<void> setTraces(TraceChoice choice) async {
    if (choice == _traces.value) return;
    _traces.value = choice;
    _link.notify();
    await _link.write();
  }

  /// The zoom steps a person moves through, in percent, as a browser offers them.
  static const zoomSteps = [50, 67, 75, 80, 90, 100, 110, 125, 150, 175, 200];

  /// How large the window draws everything, text and icons alike, in percent of its usual size.
  int get zoomPercent => _zoomPercent;
  int _zoomPercent = 100;

  /// Draws everything one step larger, up to the last step.
  Future<void> zoomIn() => _zoomTo(zoomSteps.firstWhere((step) => step > _zoomPercent, orElse: () => zoomSteps.last));

  /// Draws everything one step smaller, down to the first step.
  Future<void> zoomOut() => _zoomTo(zoomSteps.lastWhere((step) => step < _zoomPercent, orElse: () => zoomSteps.first));

  /// Draws everything at its usual size again.
  Future<void> zoomReset() => _zoomTo(100);

  Future<void> _zoomTo(int percent) async {
    if (percent == _zoomPercent) return;
    _zoomPercent = percent;
    _link.notify();
    await _link.write();
  }

  /// The sizes a person moves through for the text of the terminals they work in.
  static const terminalTextSizes = [8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 22, 24, 28, 32];

  /// How large the terminals a person works in draw their text, 13 where nothing was chosen; the zoom multiplies it.
  int get terminalText => _terminalText;
  int _terminalText = 13;

  /// Draws the terminals' text one step larger, up to the last step.
  Future<void> terminalTextLarger() => _terminalTextTo(
    terminalTextSizes.firstWhere((size) => size > _terminalText, orElse: () => terminalTextSizes.last),
  );

  /// Draws the terminals' text one step smaller, down to the first step.
  Future<void> terminalTextSmaller() => _terminalTextTo(
    terminalTextSizes.lastWhere((size) => size < _terminalText, orElse: () => terminalTextSizes.first),
  );

  Future<void> _terminalTextTo(int size) async {
    if (size == _terminalText) return;
    _terminalText = size;
    _link.notify();
    await _link.write();
  }

  /// The pages whose explanation has stood open its one time.
  Set<String> get explanationsSeen => Set<String>.unmodifiable(_explanationsSeen);
  List<String> _explanationsSeen = const <String>[];

  /// The explanations open now, which no restart keeps.
  final Set<String> _explanationsOpen = <String>{};

  /// Whether the explanation of the page [id] stands open now.
  bool explanationOpen(String id) => _explanationsOpen.contains(id);

  /// Opens or closes the explanation of the page [id].
  void setExplanationOpen(String id, {required bool open}) {
    if (open ? !_explanationsOpen.add(id) : !_explanationsOpen.remove(id)) return;
    _link.notify();
  }

  /// Forgets that the explanation of the page [id] is open, as its page goes: nothing listening is told.
  void forgetExplanationOpen(String id) => _explanationsOpen.remove(id);

  /// Opens the explanation of the page [id] if it never stood open, as the page first draws: nothing
  /// listening is told, as what draws it has not drawn yet.
  void showExplanationTheFirstTime(String id) {
    if (_explanationsSeen.contains(id)) return;
    _explanationsOpen.add(id);
    unawaited(markExplanationSeen(id));
  }

  /// Keeps that the explanation of the page [id] has stood open its one time.
  Future<void> markExplanationSeen(String id) async {
    _explanationsSeen = (<String>{..._explanationsSeen, id}.toList()..sort());
    await _link.write();
  }

  Map<String, String> _place = const <String, String>{};

  /// Where somebody was when the interface last closed.
  ///
  /// A restart, asked for or not, comes back to the same place. Losing it is small every time and
  /// tiring every time, which is the kind of thing nobody reports.
  Future<Map<String, String>> whereYouWere() async {
    final stored = (await _link.read())['place'];
    if (stored is! Map) return const <String, String>{};
    return <String, String>{
      for (final entry in stored.entries)
        if (entry.value is String) '${entry.key}': entry.value as String,
    };
  }

  /// Remembers where somebody is, for the next run.
  Future<void> rememberWhereYouWere(Map<String, String> place) async {
    if (_place.toString() == place.toString()) return;
    _place = place;
    await _link.write();
  }

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    if (stored['shellNavigation'] case final Map<dynamic, dynamic> navigation) {
      _shellNavigation = {
        for (final entry in navigation.entries)
          if (entry.key is String && entry.value is String) entry.key as String: entry.value,
        if (navigation['folded'] case final List<dynamic> folded) 'folded': folded.whereType<String>().toList(),
      };
    }
    _appearance = Appearance.values.firstWhere(
      (mode) => mode.name == stored['appearance'],
      orElse: () => Appearance.system,
    );
    _hideAddresses = stored['hideAddresses'] == true;
    // Only a step this window offers; any other stored value leaves the usual size.
    if (stored['zoomPercent'] case final int zoom when zoomSteps.contains(zoom)) _zoomPercent = zoom;
    if (stored['terminalText'] case final int size when terminalTextSizes.contains(size)) _terminalText = size;
    _logLevel.value = LogLevel.values.where((each) => each.word == stored['logLevel']).firstOrNull ?? LogLevel.info;
    _traces.value =
        TraceChoice.values.where((each) => each.word == stored['traces']).firstOrNull ?? TraceChoice.automatic;
    final place = stored['place'];
    if (place is Map) {
      _place = <String, String>{
        for (final entry in place.entries)
          if (entry.value is String) '${entry.key}': entry.value as String,
      };
    }
    final explained = stored['explanationsSeen'];
    if (explained is List) _explanationsSeen = explained.whereType<String>().toList();
    // What the version before kept: one folded there has been seen.
    final folded = stored['explanationsFolded'];
    if (folded is List) {
      _explanationsSeen = (<String>{..._explanationsSeen, ...folded.whereType<String>()}.toList()..sort());
    }
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'shellNavigation': _shellNavigation,
    'appearance': _appearance.name,
    'hideAddresses': _hideAddresses,
    'zoomPercent': _zoomPercent,
    'terminalText': _terminalText,
    'logLevel': _logLevel.value.word,
    'traces': _traces.value.word,
    'explanationsSeen': _explanationsSeen,
    'place': _place,
  };
}
