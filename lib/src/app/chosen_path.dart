import 'dart:io';

import 'package:porelo_block/porelo_block.dart' show BlockRefusal;

import 'shown_text.dart' show lineWhole;

/// Refuses [path] for a block to read unless a plain file stands there: a pipe or a device never ends, so a block that
/// read it would hang.
void refuseUnlessAFile(String path, {bool? windows}) {
  if (_namesADevice(path, windows) || FileSystemEntity.typeSync(path) != FileSystemEntityType.file) _notAFile(path);
}

/// Whether a file written to [path] would replace one; refused where something else than a file stands there.
///
/// A link is something that stands there, also one that leads nowhere: a new file in its place loses it.
bool wouldReplaceAFile(String path, {bool? windows}) {
  if (_namesADevice(path, windows)) _notAFile(path);
  if (FileSystemEntity.typeSync(path) != FileSystemEntityType.file && _leadsSomewhere(path)) _notAFile(path);
  return FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.notFound;
}

/// Whether Windows may open a device for [path]: it does so by the name alone, in any folder, and older ones before any
/// ending too, whatever stands there.
bool _namesADevice(String path, bool? windows) {
  if (!(windows ?? Platform.isWindows)) return false;
  final plain = path.replaceAll('/', r'\');
  if (plain.startsWith(r'\\.\')) return true;
  // A share holds no devices, and a file of WSL may well be called aux.c.
  if (plain.startsWith(r'\\') && !plain.startsWith(r'\\?\')) return false;
  return _device.hasMatch(plain.split(r'\').last.replaceFirst(RegExp('^[a-zA-Z]:'), ''));
}

/// The names Windows keeps, the superscript digits it reads as digits among them.
final _device = RegExp(
  r'^(con|prn|aux|nul|conin\$|conout\$|(com|lpt)[0-9\u00b9\u00b2\u00b3]) *([.:].*)?$',
  caseSensitive: false,
);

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
