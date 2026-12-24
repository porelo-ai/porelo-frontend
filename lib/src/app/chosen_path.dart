import 'dart:io';

import 'package:porelo_block/porelo_block.dart' show BlockRefusal;

import 'shown_text.dart' show lineWhole;

/// Refuses [path] for a block to read unless a plain file stands there: a pipe or a device never ends, so a block that
/// read it would hang.
void refuseUnlessAFile(String path) {
  if (FileSystemEntity.typeSync(path) != FileSystemEntityType.file) _notAFile(path);
}

/// Whether a file written to [path] would replace one; refused where something else than a file stands there.
///
/// A link is something that stands there, also one that leads nowhere: a new file in its place loses it.
bool wouldReplaceAFile(String path) {
  if (FileSystemEntity.typeSync(path) != FileSystemEntityType.file && _leadsSomewhere(path)) _notAFile(path);
  return FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.notFound;
}

/// Whether anything stands at [path] or where its link leads. A device has no type in Dart and reads as not found, but
/// its path resolves.
bool _leadsSomewhere(String path) {
  try {
    File(path).resolveSymbolicLinksSync();
    return true;
  } on FileSystemException {
    return false;
  }
}

Never _notAFile(String path) => throw BlockRefusal('NotAFile', '${lineWhole(path)} is not a file.');
