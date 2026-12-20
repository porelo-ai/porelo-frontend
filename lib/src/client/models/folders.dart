import 'wire.dart';

/// One folder in another, as the machine that has it sees it.
class FolderEntry {
  /// Constructor taking every field.
  const FolderEntry({required this.name, required this.path, this.checkout = false, this.readable = true});

  /// Its name in the folder it lies in.
  final String name;

  /// Its whole path on the machine.
  final String path;

  /// Whether it holds a git checkout; false where [readable] is, since nobody can look.
  final bool checkout;

  /// Whether the machine's account can list and enter it.
  final bool readable;

  /// Reads one from a reply; a [FormatException] where it names no folder.
  factory FolderEntry.from(Map<String, dynamic> map) {
    final name = wireString(map, 'name');
    final path = wireString(map, 'path');
    if (name.isEmpty || !path.startsWith('/')) throw const FormatException('a folder came without its name or path');
    return FolderEntry(name: name, path: path, checkout: map['checkout'] == true, readable: map['readable'] == true);
  }
}

/// The folders in one folder of a machine, or a page of them.
class FolderListing {
  /// Constructor taking every field.
  const FolderListing({
    required this.path,
    required this.home,
    required this.entries,
    this.checkout = false,
    this.next,
  });

  /// The folder listed, its links kept.
  final String path;

  /// The home of the machine's account.
  final String home;

  /// Whether the folder listed holds a git checkout itself.
  final bool checkout;

  /// The folders in it, by name.
  final List<FolderEntry> entries;

  /// Where the next page begins; null on the last one.
  final int? next;

  /// Reads the page that began at [from]; a [FormatException] where it is no list of folders or leads nowhere on.
  factory FolderListing.from(Map<String, dynamic> map, {int from = 0}) {
    final path = wireString(map, 'path');
    final home = wireString(map, 'home');
    final entries = map['entries'];
    final next = map['next'];
    if (!path.startsWith('/') || !home.startsWith('/') || entries is! List) {
      throw const FormatException('the folders could not be read');
    }
    if (next != null && (next is! int || next <= from)) {
      throw const FormatException('the list of folders does not go on');
    }
    return FolderListing(
      path: path,
      home: home,
      checkout: map['checkout'] == true,
      entries: List<FolderEntry>.unmodifiable(<FolderEntry>[
        for (final each in entries)
          each is Map<String, dynamic>
              ? FolderEntry.from(each)
              : throw const FormatException('a folder came without its name or path'),
      ]),
      next: next as int?,
    );
  }
}

/// What a machine says of one checkout of its own.
class CheckoutReading {
  /// Constructor taking every field.
  const CheckoutReading({required this.path, required this.branch, required this.origin});

  /// Its path on the machine.
  final String path;

  /// The branch it is on; null where it is on none.
  final String? branch;

  /// Its origin, without a credential; empty where it has none.
  final String origin;

  /// Reads one from a reply; a [FormatException] where the machine did not say all of it, since a branch or an origin
  /// not said is neither none nor the one thought of.
  factory CheckoutReading.from(Map<String, dynamic> map) {
    final path = map['path'];
    final branch = map['branch'];
    final origin = map['origin'];
    if (path is! String || !path.startsWith('/') || branch is! String || origin is! String) {
      throw const FormatException('the checkout could not be read');
    }
    return CheckoutReading(path: path, branch: branch.isEmpty ? null : branch, origin: origin);
  }
}
