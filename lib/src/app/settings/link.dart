/// What a part of the settings needs from the whole: writing everything once, telling listeners, and reading the file.
final class SettingsLink {
  /// Keeps the calls of the settings that own the part.
  const SettingsLink({
    required this.write,
    required this.writeSurely,
    required this.notify,
    required this.read,
    required this.loaded,
  });

  /// Writes every part of the settings in one save, queued behind the saves asked for before.
  final Future<void> Function() write;

  /// Writes them as [write] does, and throws where they did not reach the disk.
  final Future<void> Function() writeSurely;

  /// Tells whoever listens to the settings.
  final void Function() notify;

  /// Reads what the file holds now.
  final Future<Map<String, Object?>> Function() read;

  /// Whether the file's earlier content was read, before which a save would replace it.
  final bool Function() loaded;
}

/// Whether two values read from JSON hold the same maps, lists and scalars.
bool sameStored(Object? left, Object? right) {
  if (left is Map && right is Map) {
    return left.length == right.length &&
        left.keys.every((key) => right.containsKey(key) && sameStored(left[key], right[key]));
  }
  if (left is List && right is List) {
    return left.length == right.length &&
        Iterable<int>.generate(left.length).every((index) => sameStored(left[index], right[index]));
  }
  return left == right;
}
