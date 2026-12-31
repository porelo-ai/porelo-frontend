import 'dart:convert';
import 'dart:typed_data';

import 'package:porelo_contracts_daemon/machine.dart' as contract;
import 'package:porelo_contracts_daemon/task_files.dart' as contract show FilesOfAnswer, TakeOutAnswer;

/// What an entry of a folder is.
enum FolderEntryKind {
  /// A folder, or a link to one.
  folder,

  /// A plain file, or a link to one.
  file,

  /// Neither: a pipe, a device or a link that leads nowhere.
  other,
}

/// One entry of a folder, as the machine that has it sees it: of a machine always a folder.
class FolderEntry {
  /// Constructor taking every field.
  const FolderEntry({
    required this.name,
    required this.path,
    this.kind = FolderEntryKind.folder,
    this.checkout = false,
    this.readable = true,
    this.bytes,
    this.number = 0,
  });

  /// What it is.
  final FolderEntryKind kind;

  /// The size of a file; null for anything else.
  final int? bytes;

  /// Its place among the entries read, which tells those without a [path] apart.
  final int number;

  /// What its row is known by: its path, or its place where it has none.
  String get row => path ?? 'no path $number';

  /// Whether it can be opened or chosen: what has no path cannot be asked for.
  bool get usable => readable && path != null && kind != FolderEntryKind.other;

  /// This entry at the place [number].
  FolderEntry at(int number) => FolderEntry(
    name: name,
    path: path,
    kind: kind,
    checkout: checkout,
    readable: readable,
    bytes: bytes,
    number: number,
  );

  /// Its name in the folder it lies in.
  final String name;

  /// Its whole path where it lies; null where its name is no valid text, which only a task's entry has.
  final String? path;

  /// Whether it holds a git checkout; false where [readable] is, since nobody can look.
  final bool checkout;

  /// Whether it can be read: a folder listed and entered, a file fetched.
  final bool readable;

  /// Reads one from a reply; a [FormatException] where it names no folder.
  factory FolderEntry.from(contract.FolderEntry said) {
    final name = said.name;
    final path = said.path;
    if (name.isEmpty || !path.startsWith('/')) throw const FormatException('a folder came without its name or path');
    return FolderEntry(name: name, path: path, checkout: said.checkout, readable: said.readable);
  }
}

/// The entries of one folder, or a page of them.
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

  /// The home of the machine's account, or a task's working folder.
  final String home;

  /// Whether the folder listed holds a git checkout itself.
  final bool checkout;

  /// What is in it, by name.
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

  /// Reads the page of a task's folder that began at [from]; a [FormatException] where it is no list or leads nowhere
  /// on.
  factory FolderListing.ofATask(contract.FilesOfAnswer said, {int from = 0}) {
    if (!said.path.startsWith('/') || !said.home.startsWith('/')) {
      throw const FormatException('the files could not be read');
    }
    final next = said.next;
    if (next != null && (next <= from || said.entries.isEmpty)) {
      throw const FormatException('the list of files does not go on');
    }
    final entries = <FolderEntry>[];
    for (final each in said.entries) {
      final path = each.path;
      final bytes = each.bytes;
      if (each.name.isEmpty || (path != null && !path.startsWith('/')) || (bytes != null && bytes < 0)) {
        throw const FormatException('a file came without its name, its path or its size');
      }
      entries.add(
        FolderEntry(
          name: each.name,
          path: path,
          kind: each.folder
              ? FolderEntryKind.folder
              : bytes == null
              ? FolderEntryKind.other
              : FolderEntryKind.file,
          readable: each.readable,
          bytes: each.folder ? null : bytes,
        ),
      );
    }
    return FolderListing(
      path: said.path,
      home: said.home,
      entries: List<FolderEntry>.unmodifiable(entries),
      next: next,
    );
  }
}

/// One part of a file taken out of a task, as its machine answered it.
class FilePart {
  /// Constructor taking every field.
  const FilePart({
    required this.copy,
    required this.name,
    required this.bytes,
    required this.sha256,
    required this.offset,
    required this.part,
  });

  /// Names the machine's own copy, from which every part comes.
  final String copy;

  /// The last part of the path, as the task named it; never trusted.
  final String name;

  /// The whole file's size.
  final int bytes;

  /// The whole file's SHA-256.
  final String sha256;

  /// Where this part starts.
  final int offset;

  /// This part's bytes.
  final Uint8List part;

  /// Reads one from a reply; a [FormatException] where its part is not base64.
  factory FilePart.from(contract.TakeOutAnswer said) {
    final Uint8List part;
    try {
      part = base64.decode(said.part);
    } on FormatException {
      throw const FormatException('the part of the file is not base64');
    }
    return FilePart(
      copy: said.copy,
      name: said.name,
      bytes: said.bytes,
      sha256: said.sha256,
      offset: said.offset,
      part: part,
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
