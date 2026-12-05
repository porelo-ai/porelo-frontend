import 'forge_connection.dart';
import 'settings.dart';

/// The forges set up on this computer, kept in its settings beside everything else it remembers.
class ForgesInSettings implements ForgeEntries {
  /// Constructor taking the settings the forges are kept in.
  ForgesInSettings(this._settings);

  final Settings _settings;

  @override
  Future<List<Object?>> read() async => _settings.forges;

  @override
  Future<void> write(List<Map<String, Object?>> entries) => _settings.rememberForges(entries);
}
