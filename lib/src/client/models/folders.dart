import 'package:porelo_contracts_daemon/machine.dart' as contract;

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
  factory FolderEntry.from(contract.FolderEntry said) {
    final name = said.name;
    final path = said.path;
    if (name.isEmpty || !path.startsWith('/')) throw const FormatException('a folder came without its name or path');
    return FolderEntry(name: name, path: path, checkout: said.checkout, readable: said.readable);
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
  factory FolderListing.from(contract.FolderAnswer said, {int from = 0}) {
    if (!said.path.startsWith('/') || !said.home.startsWith('/')) {
      throw const FormatException('the folders could not be read');
    }
    final next = said.next;
    if (next != null && next <= from) throw const FormatException('the list of folders does not go on');
    return FolderListing(
      path: said.path,
      home: said.home,
      checkout: said.checkout,
      entries: List<FolderEntry>.unmodifiable(said.entries.map(FolderEntry.from)),
      next: next,
    );
  }
}

/// What a machine says of one checkout of its own.
class CheckoutReading {
  /// Constructor taking every field.
  const CheckoutReading({required this.path, required this.branch, required this.origin, required this.central});

  /// Its path on the machine.
  final String path;

  /// The branch it is on; null where it is on none.
  final String? branch;

  /// Its origin, without a credential; empty where it has none.
  final String origin;

  /// Where an online task from it would send its work, without a credential; empty where there is no such address.
  final String central;

  /// Reads one from a reply; a [FormatException] where the machine did not say all of it, since a branch or an origin
  /// not said is neither none nor the one thought of.
  factory CheckoutReading.from(contract.CheckoutAnswer said) {
    if (!said.path.startsWith('/')) throw const FormatException('the checkout could not be read');
    return CheckoutReading(
      path: said.path,
      branch: said.branch.isEmpty ? null : said.branch,
      origin: said.origin,
      central: said.central,
    );
  }
}
