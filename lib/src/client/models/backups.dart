import 'wire.dart';

/// One backup that was taken of a project's mirror.
///
/// **A record is not the bundle.** The file can be moved, deleted or replaced afterwards and
/// nothing on the machine would know — so [taken] and [refs] are what was true then, read from a
/// record, and [present] and [bytes] are read from disk now.
class Backup {
  /// When it was written.
  final String taken;

  /// Absolute path on the daemon's machine.
  final String bundle;

  /// How many pushes were waiting for review when it was taken.
  ///
  /// What a restore would bring back, and what somebody gives up by deleting it.
  final int refs;

  /// Whether that file is still there.
  ///
  /// **An absent one is shown rather than quietly dropped**: dropping it would say the backup was
  /// never taken, which is a different and worse statement. It *was* taken, somebody moved it,
  /// and that is exactly the thing they need to see.
  final bool present;

  /// Its size now, or zero when it is gone. **Never what it was when taken.**
  final int bytes;

  /// Constructor taking every field.
  const Backup({
    required this.taken,
    required this.bundle,
    required this.refs,
    required this.present,
    required this.bytes,
  });

  /// Reads one from a reply.
  factory Backup.from(Map<String, dynamic> map) => Backup(
    taken: wireString(map, 'taken'),
    bundle: wireString(map, 'bundle'),
    refs: wireInt(map, 'refs'),
    present: map['present'] == true,
    bytes: wireInt(map, 'bytes'),
  );

  /// When it was taken, or null when the record could not say.
  DateTime? get takenAt => taken.isEmpty ? null : DateTime.tryParse(taken);

  /// Its size in words, or empty when the file is gone.
  String get size {
    if (!present) return '';
    if (bytes < 1024) return '$bytes bytes';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} kB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// What asking the upstream how far behind a project is answered.
///
/// **Its own call rather than a flag on a listing**, and that is the point: a listing that reached
/// the network would make the queue cost what a listing must not. It goes through the same
/// measurement the daemon's timer uses and writes the same record, so a triggered fetch and a
/// timed one cannot disagree.
class Synced {
  /// `MEASURED`, `NO_SUCH_PROJECT`, `NO_MIRROR`, `UNREADABLE` or `FAILED`.
  ///
  /// **`NO_MIRROR` is ordinary**: a project that has never used the gate has nothing to measure
  /// against.
  final String outcome;

  /// How many commits the upstream has that this mirror does not.
  ///
  /// **Meaningless unless [measured]** — zero is the answer for a project that is up to date *and*
  /// for one nothing could be measured about.
  final int behind;

  /// Whether the number means anything.
  final bool measured;

  /// What the measurement itself reported: `MEASURED`, `NEVER_CHECKED`, `NO_UPSTREAM`, `OFFLINE`
  /// or `FAILED`.
  final String reason;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const Synced({
    required this.outcome,
    required this.behind,
    required this.measured,
    required this.reason,
    required this.detail,
  });

  /// Reads one from a reply.
  factory Synced.from(Map<String, dynamic> map) => Synced(
    outcome: wireString(map, 'outcome'),
    behind: wireInt(map, 'behind'),
    measured: map['measured'] == true,
    reason: wireString(map, 'reason'),
    detail: wireString(map, 'detail'),
  );
}

/// What restoring a mirror from a backup did, or would do.
///
/// **It refuses rather than decides.** Unreviewed pushes exist only in the mirror — not on the
/// upstream, not in a workspace, not in the bundle — so overwriting one destroys the only copy
/// there has ever been. `force` proceeds and still reports what it destroyed, because somebody who
/// forced needs that afterwards and not only in the warning they clicked past.
class Restored {
  /// `RESTORED`, `PREVIEWED`, `HOLDS_WORK`, `NO_SUCH_PROJECT`, `NO_SUCH_BACKUP` or `FAILED`.
  final String outcome;

  /// The mirror that would be written, or was.
  final String mirror;

  /// Refs nobody reviewed. Non-empty with `HOLDS_WORK`, **and under `force`**.
  final List<String> unreviewed;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const Restored({required this.outcome, required this.mirror, required this.unreviewed, required this.detail});

  /// Reads one from a reply.
  factory Restored.from(Map<String, dynamic> map) => Restored(
    outcome: wireString(map, 'outcome'),
    mirror: wireString(map, 'mirror'),
    unreviewed: wireStrings(map, 'unreviewed'),
    detail: wireString(map, 'detail'),
  );

  /// Whether the mirror was written.
  bool get done => outcome == 'RESTORED';

  /// Whether it refused because work would be destroyed, and can be asked again meaning it.
  bool get holdsWork => outcome == 'HOLDS_WORK';
}

/// What deleting a backup did.
class BackupDeleted {
  /// `DELETED`, `PREVIEWED`, `NO_SUCH_BACKUP` or `FAILED`.
  final String outcome;

  /// Whether the file itself was there to remove.
  ///
  /// **False with `DELETED` means the record was cleared for a bundle somebody had already
  /// moved** — a tidy-up rather than a loss, and worth saying differently.
  final bool fileRemoved;

  /// How many pushes it held, from the record. What somebody is giving up.
  final int refs;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const BackupDeleted({required this.outcome, required this.fileRemoved, required this.refs, required this.detail});

  /// Reads one from a reply.
  factory BackupDeleted.from(Map<String, dynamic> map) => BackupDeleted(
    outcome: wireString(map, 'outcome'),
    fileRemoved: map['fileRemoved'] == true,
    refs: wireInt(map, 'refs'),
    detail: wireString(map, 'detail'),
  );

  /// Whether it is gone.
  bool get gone => outcome == 'DELETED';
}
