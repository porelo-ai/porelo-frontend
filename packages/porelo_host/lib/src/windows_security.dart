import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// The folder Windows itself names for programs, asked of the system since a variable can be set by whoever starts this.
String windowsProgramFolder() => _knownFolder(FOLDERID_ProgramFiles);

/// The folder of Windows' own programs, asked of the system likewise.
String windowsSystemFolder() => using((arena) {
  const most = 32768;
  final folder = arena<Uint16>(most).cast<Utf16>();
  final length = GetSystemDirectory(PWSTR(folder), most).value;
  if (length == 0 || length >= most) throw const WindowsSecurityUnread('it gives no path');
  return folder.toDartString(length: length);
});

String _knownFolder(GUID folder) => using((arena) {
  final found = SHGetKnownFolderPath(folder.toNative(allocator: arena), KF_FLAG_DEFAULT, null);
  try {
    return found.toDartString();
  } finally {
    CoTaskMemFree(found);
  }
});

const _fileObject = 1;
const _ownerAndDacl = 0x1 | 0x4;
const _sddlRevision = 1;

/// The owner and the access list of [path] in Windows' own text form (SDDL); throws a [WindowsSecurityUnread] where
/// Windows does not say.
String windowsSecurityOf(String path) => using((arena) {
  final advapi = DynamicLibrary.open('advapi32.dll');
  final read = advapi
      .lookupFunction<
        Uint32 Function(Pointer<Utf16>, Int32, Uint32, Pointer, Pointer, Pointer, Pointer, Pointer<Pointer>),
        int Function(Pointer<Utf16>, int, int, Pointer, Pointer, Pointer, Pointer, Pointer<Pointer>)
      >('GetNamedSecurityInfoW');
  final write = advapi
      .lookupFunction<
        Int32 Function(Pointer, Uint32, Uint32, Pointer<Pointer<Utf16>>, Pointer<Uint32>),
        int Function(Pointer, int, int, Pointer<Pointer<Utf16>>, Pointer<Uint32>)
      >('ConvertSecurityDescriptorToStringSecurityDescriptorW');
  final free = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<Pointer Function(Pointer), Pointer Function(Pointer)>('LocalFree');

  final descriptor = arena<Pointer>();
  final failed = read(
    path.toNativeUtf16(allocator: arena),
    _fileObject,
    _ownerAndDacl,
    nullptr,
    nullptr,
    nullptr,
    nullptr,
    descriptor,
  );
  if (failed != 0) throw WindowsSecurityUnread('error $failed');
  try {
    final text = arena<Pointer<Utf16>>();
    if (write(descriptor.value, _sddlRevision, _ownerAndDacl, text, nullptr) == 0) {
      throw const WindowsSecurityUnread('its access list has no text form');
    }
    try {
      return text.value.toDartString();
    } finally {
      free(text.value);
    }
  } finally {
    free(descriptor.value);
  }
});

/// Windows did not say who may write in a place.
class WindowsSecurityUnread implements Exception {
  /// Keeps why.
  const WindowsSecurityUnread(this.message);

  /// Why, as Windows gave it.
  final String message;

  @override
  String toString() => message;
}

/// The system, the administrators and Windows' installer: who alone may write where programs lie.
const _trusted = {
  'SY',
  'S-1-5-18',
  'BA',
  'S-1-5-32-544',
  'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464',
};

/// The rights by which a holder changes a file or a folder, what lies in it, or who may do so.
const _writing =
    0x2 | // write data, add a file
    0x4 | // append data, add a folder
    0x10 | // write extended attributes
    0x40 | // delete what lies in it
    0x100 | // write attributes
    0x10000 | // delete
    0x40000 | // change the access list
    0x80000 | // take it over
    0x10000000 | // all, unmapped
    0x40000000; // write, unmapped

const _rights = {
  'CC': 0x1,
  'DC': 0x2,
  'LC': 0x4,
  'SW': 0x8,
  'RP': 0x10,
  'WP': 0x20,
  'DT': 0x40,
  'LO': 0x80,
  'CR': 0x100,
  'SD': 0x10000,
  'RC': 0x20000,
  'WD': 0x40000,
  'WO': 0x80000,
  'GA': 0x10000000,
  'GX': 0x20000000,
  'GW': 0x40000000,
  'GR': 0x80000000,
  'FA': 0x1f01ff,
  'FR': 0x120089,
  'FW': 0x120116,
  'FX': 0x1200a0,
  'KA': 0xf003f,
  'KR': 0x20019,
  'KW': 0x20006,
  'KX': 0x20019,
};

/// Who, beside the system, the administrators and Windows' installer, may write by [sddl], or null where nobody may.
///
/// Whatever this does not understand is answered as somebody, never as nobody.
String? foreignWindowsWriter(String sddl) {
  final parts = RegExp(r'^O:(.+?)(?:G:.+?)?D:([A-Z_]*)(\(.*\))?$').firstMatch(sddl);
  if (parts == null) return 'an account Windows does not name';
  final owner = parts.group(1)!;
  if (!_trusted.contains(owner)) return owner;
  // Without a list everybody may do everything.
  if (parts.group(2)!.contains('NO_ACCESS_CONTROL')) return 'everybody';
  for (final entry in _entries(parts.group(3) ?? '')) {
    final fields = entry.split(';');
    if (fields.length < 6) return 'an account Windows does not name';
    final [type, flags, rights, _, _, account, ...] = fields;
    if (const {'D', 'OD', 'XD'}.contains(type)) continue;
    // An entry only for what is made below later says nothing about this place itself.
    if (RegExp('..').allMatches(flags).any((flag) => flag.group(0) == 'IO')) continue;
    if (_trusted.contains(account)) continue;
    final mask = _mask(rights);
    if (mask == null || mask & _writing != 0) return account;
  }
  return null;
}

/// The entries of an access list, each without its parentheses; a condition inside one holds parentheses of its own.
Iterable<String> _entries(String list) sync* {
  var depth = 0;
  var start = 0;
  for (var at = 0; at < list.length; at++) {
    if (list[at] == '(' && depth++ == 0) start = at + 1;
    if (list[at] == ')' && --depth == 0) yield list.substring(start, at);
  }
  if (depth != 0) yield '';
}

int? _mask(String rights) {
  if (rights.startsWith('0x')) return int.tryParse(rights.substring(2), radix: 16);
  if (rights.length.isOdd) return null;
  var mask = 0;
  for (var at = 0; at < rights.length; at += 2) {
    final right = _rights[rights.substring(at, at + 2)];
    if (right == null) return null;
    mask |= right;
  }
  return mask;
}
