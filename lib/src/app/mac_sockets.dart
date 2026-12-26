import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

/// The person's sockets on macOS, which has neither `sock_diag`, `/proc` nor `O_PATH`. A socket is told from another's
/// by its place and by its listener: no other account may change a folder on the way to it, so what stands at its name
/// was put there by the person's own programs, and the kernel names the process that listens.
///
/// A socket file's device and inode at the absolute [path], a link not followed; null where no socket is there, or
/// another account may change its folder or one above it.
({int device, int inode})? macSocketAt(String path) {
  final cut = path.lastIndexOf('/');
  if (cut <= 0 || cut == path.length - 1 || macFolderNotOwn(path.substring(0, cut)) != null) return null;
  final facts = _lstat(path);
  return facts == null || facts.mode & 0xf000 != 0xc000 ? null : (device: facts.device, inode: facts.inode); // S_IFSOCK
}

/// The first folder on the way to the absolute [folder], itself included, that keeps it from being the person's alone,
/// or null where it is: [folder] must be theirs with no right for anybody else (`0700`), and each one above it a real
/// folder of theirs or of root that no other account may write to.
String? macFolderNotOwn(String folder) {
  if (!folder.startsWith('/')) return folder;
  final me = macAccountUid();
  final parts = folder.split('/').where((each) => each.isNotEmpty).toList();
  if (parts.isEmpty || parts.contains('.') || parts.contains('..')) return folder;
  var at = '';
  for (final part in ['', ...parts]) {
    at = part.isEmpty ? '/' : '${at == '/' ? '' : at}/$part';
    final facts = _lstat(at);
    if (facts == null || facts.mode & 0xf000 != 0x4000) return at; // S_IFDIR
    if ((facts.owner != me && facts.owner != 0) || facts.mode & 0x12 != 0) return at;
    if (at.length == folder.length && (facts.owner != me || facts.mode & 0x3f != 0)) return at;
  }
  // A path written with a doubled or a closing slash never met its own length above.
  return at == folder ? null : folder;
}

/// The pid of the process that listens on the socket at [path] (`LOCAL_PEERPID`), or null where none does. The listener
/// sees one connection opened and closed.
int? macListenerAt(String path) {
  final bytes = utf8.encode(path);
  if (bytes.length > _pathBytes) return null;
  final client = _socket(1, 1, 0); // AF_UNIX, SOCK_STREAM
  if (client < 0) return null;
  try {
    _fcntl(client, 2, 1); // F_SETFD, FD_CLOEXEC
    return _with(_addressBytes, (address) {
      // struct sockaddr_un begins with its own length and the family, one byte each.
      address.asTypedList(_addressBytes)
        ..[0] = _addressBytes
        ..[1] = 1
        ..setAll(2, bytes);
      if (_connect(client, address, _addressBytes) != 0) return null;
      return _with(8, (answer) {
        final words = answer.cast<Int32>().asTypedList(2)..[1] = 4;
        // SOL_LOCAL, LOCAL_PEERPID.
        if (_getsockopt(client, 0, 2, answer, (answer + 4).cast()) != 0 || words[1] != 4) return null;
        return words[0] > 0 ? words[0] : null;
      });
    });
  } finally {
    _close(client);
  }
}

/// Removes the name at [path], and answers whether it did.
bool macUnlink(String path) => _named(path, _unlink) == 0;

/// The uid this process runs as.
int macAccountUid() => _getuid();

/// Makes the folder at the absolute [path] and each missing one above it for the person alone (`0700`), whatever the
/// umask; one that is there stays as it is.
void makeOwnFolder(String path) {
  var at = '';
  for (final part in path.split('/').where((each) => each.isNotEmpty)) {
    at = '$at/$part';
    if (FileSystemEntity.typeSync(at, followLinks: false) == FileSystemEntityType.notFound) {
      _named(at, (name) => _mkdir(name, 0x1c0));
    }
  }
}

/// `sun_path` holds 104 bytes with the terminating zero.
const _pathBytes = 103;
const _addressBytes = 106;

({int device, int inode, int mode, int owner})? _lstat(String path) => _with(256, (buffer) {
  if (_named(path, (name) => _lstatInto(name, buffer)) != 0) return null;
  // struct stat of 64-bit inodes: st_dev at 0, st_mode at 4, st_ino at 8, st_uid at 16.
  final data = ByteData.sublistView(buffer.asTypedList(256));
  return (
    device: data.getUint32(0, Endian.host),
    inode: data.getUint64(8, Endian.host),
    mode: data.getUint16(4, Endian.host),
    owner: data.getUint32(16, Endian.host),
  );
});

int _named(String path, int Function(Pointer<Uint8> name) call) {
  final bytes = [...utf8.encode(path), 0];
  return _with(bytes.length, (name) {
    name.asTypedList(bytes.length).setAll(0, bytes);
    return call(name);
  });
}

T _with<T>(int bytes, T Function(Pointer<Uint8> buffer) work) {
  final buffer = _calloc(bytes, 1);
  if (buffer.address == 0) throw const FileSystemException('Out of memory');
  try {
    return work(buffer);
  } finally {
    _free(buffer);
  }
}

// Each looked up when it is first called: only macOS' `struct stat` and socket numbers are written above, and a test
// elsewhere may still call what is the same there.
final _libc = DynamicLibrary.process();
final _calloc = _libc.lookupFunction<Pointer<Uint8> Function(Size, Size), Pointer<Uint8> Function(int, int)>('calloc');
final _free = _libc.lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>('free');
final _lstatInto = _libc
    .lookupFunction<Int32 Function(Pointer<Uint8>, Pointer<Uint8>), int Function(Pointer<Uint8>, Pointer<Uint8>)>(
      'lstat',
    );
final _unlink = _libc.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('unlink');
final _mkdir = _libc.lookupFunction<Int32 Function(Pointer<Uint8>, Uint16), int Function(Pointer<Uint8>, int)>('mkdir');
final _getuid = _libc.lookupFunction<Uint32 Function(), int Function()>('getuid');
final _socket = _libc.lookupFunction<Int32 Function(Int32, Int32, Int32), int Function(int, int, int)>('socket');
final _close = _libc.lookupFunction<Int32 Function(Int32), int Function(int)>('close');
// Variadic: on Apple silicon its last argument is read from the stack.
final _fcntl = _libc.lookupFunction<Int32 Function(Int32, Int32, VarArgs<(Int32,)>), int Function(int, int, int)>(
  'fcntl',
);
final _connect = _libc
    .lookupFunction<Int32 Function(Int32, Pointer<Uint8>, Uint32), int Function(int, Pointer<Uint8>, int)>('connect');
final _getsockopt = _libc
    .lookupFunction<
      Int32 Function(Int32, Int32, Int32, Pointer<Uint8>, Pointer<Uint32>),
      int Function(int, int, int, Pointer<Uint8>, Pointer<Uint32>)
    >('getsockopt');
