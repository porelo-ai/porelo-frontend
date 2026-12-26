import '../loopback_carrier.dart' show CarrierBudget;
import 'link.dart';

/// How often and how long things happen on their own.
class LimitSettings {
  /// Keeps the limits, saving through [_link].
  LimitSettings(this._link);

  final SettingsLink _link;

  /// How often every machine is asked again on its own, in seconds. Zero asks only when told.
  ///
  /// A push covers the tasks; nothing pushes the project list, so a project removed at the
  /// machine would otherwise stay on screen until something here changed it.
  int get refreshSeconds => _refreshSeconds;
  int _refreshSeconds = 60;

  /// Sets how often every machine is asked again, and keeps it for the next run.
  Future<void> setRefreshSeconds(int seconds) async {
    _refreshSeconds = seconds;
    _link.notify();
    await _link.write();
  }

  /// How long resolved attention rows remain readable, in minutes; zero removes them immediately.
  int get keepResolvedMinutes => _keepResolvedMinutes;
  int _keepResolvedMinutes = 60;

  /// Keeps the retention choice without persisting the rows themselves.
  Future<void> setKeepResolvedMinutes(int minutes) async {
    if (minutes < 0) return;
    _keepResolvedMinutes = minutes;
    _link.notify();
    await _link.write();
  }

  /// How many connections wait ready for each service, on Windows alone, where each is a program of its own.
  int get readyRelays => _readyRelays;
  int _readyRelays = CarrierBudget.readyByDefault;

  /// Sets how many connections wait ready, from 0 to [CarrierBudget.mostReady], at once and for the next run; any other
  /// number is refused.
  Future<void> setReadyRelays(int count) async {
    if (!_mayBeReady(count)) throw RangeError.range(count, 0, CarrierBudget.mostReady, 'count');
    CarrierBudget.window.ready.value = _readyRelays = count;
    _link.notify();
    await _link.write();
  }

  static bool _mayBeReady(int count) => count >= 0 && count <= CarrierBudget.mostReady;

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    final every = stored['refreshSeconds'];
    if (every is int && every >= 0) _refreshSeconds = every;
    final retention = stored['keepResolvedMinutes'];
    if (retention is int && retention >= 0) _keepResolvedMinutes = retention;
    final ready = stored['readyRelays'];
    _readyRelays = ready is int && _mayBeReady(ready) ? ready : CarrierBudget.readyByDefault;
    CarrierBudget.window.ready.value = _readyRelays;
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'refreshSeconds': _refreshSeconds,
    'keepResolvedMinutes': _keepResolvedMinutes,
    'readyRelays': _readyRelays,
  };
}
