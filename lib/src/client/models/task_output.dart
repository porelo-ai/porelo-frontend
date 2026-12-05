import 'wire.dart';

/// One file handed to a running task, as the machine's record holds it.
class HandedFile {
  /// The value [by] has for what Porelo hands in itself, such as a build's verdict and its log.
  static const porelo = 'porelo';

  /// As it appears in the task, under `/porelo/files`.
  final String name;

  /// Its size.
  final int bytes;

  /// Of its content, lower-case hex.
  final String sha256;

  /// When it was complete in the task, as the machine wrote it.
  final String at;

  /// The account that handed it in, or [porelo].
  final String by;

  /// The task's run it went to.
  final String run;

  /// Constructor taking every field.
  const HandedFile({
    required this.name,
    required this.bytes,
    required this.sha256,
    this.at = '',
    this.by = '',
    this.run = '',
  });

  /// Reads one from a reply.
  factory HandedFile.from(Map<String, dynamic> map) => HandedFile(
    name: wireString(map, 'name'),
    bytes: wireInt(map, 'bytes'),
    sha256: wireString(map, 'sha256'),
    at: wireString(map, 'at'),
    by: wireString(map, 'by'),
    run: wireString(map, 'run'),
  );

  /// Whether Porelo handed it in rather than a person; compared, never guessed from the name.
  bool get byPorelo => by == porelo;

  /// Who handed it in, in words.
  String get from => byPorelo ? 'Porelo' : (by.isEmpty ? 'someone the machine does not name' : by);
}

/// One line of a task's hand-in record.
class HandInEvent {
  /// `given`, `replaced` or `taken back`; a string, so a value added later renders rather than throws.
  final String event;

  /// The file it was about.
  final HandedFile file;

  /// Constructor taking both.
  const HandInEvent({required this.event, required this.file});

  /// Reads one from a reply.
  factory HandInEvent.from(Map<String, dynamic> map) => HandInEvent(
    event: wireString(map, 'event'),
    file: HandedFile.from(map['file'] is Map<String, dynamic> ? map['file'] as Map<String, dynamic> : const {}),
  );
}

/// What one part of a hand-in did: how far the machine is, and the file once it is complete.
class HandInPart {
  /// Bytes the machine holds for this file.
  final int received;

  /// Set once the last part made it complete and it is in the task.
  final HandedFile? file;

  /// Constructor taking both.
  const HandInPart({required this.received, this.file});

  /// Reads one from a reply.
  factory HandInPart.from(Map<String, dynamic> map) => HandInPart(
    received: wireInt(map, 'received'),
    file: map['file'] is Map<String, dynamic> ? HandedFile.from(map['file'] as Map<String, dynamic>) : null,
  );
}

/// What a task's terminal session shows: its last lines, and whether there is a session at all.
class Screen {
  /// Constructor taking the lines and whether the session is live; [end] where a recording is kept.
  const Screen({required this.of, required this.lines, required this.live, this.end, this.endMalformed = false});

  /// Reads one from a reply.
  factory Screen.from(Map<String, dynamic> map) {
    final end = map['end'];
    final of = map['of'];
    if (of is! String) throw const FormatException('Screen answered without its recording name');
    // An end that is there but no whole number is kept apart from an absent one, and does not hide `live`.
    return Screen(
      of: of,
      lines: wireStrings(map, 'lines'),
      live: map['live'] == true,
      end: end is int ? end : null,
      endMalformed: end != null && end is! int,
    );
  }

  /// The opaque name of the recording [end] belongs to; empty where none is kept.
  final String of;

  /// The last lines, oldest first.
  final List<String> lines;

  /// False where the task has no terminal session: unattended work, or a session that ended.
  final bool live;

  /// The byte position of the end of the daemon's recording of the session's output, which is the first position
  /// [ScreenPage] is asked before; null where the daemon keeps no recording of this session, and then no earlier
  /// output exists to ask for.
  final int? end;

  /// Whether the reply had an `end` that is no whole number: a reply this window cannot read, which is not a
  /// recording that is not kept.
  final bool endMalformed;
}

/// A page of a terminal session's earlier output, from the daemon's recording of it.
class ScreenPage {
  /// Constructor taking every field.
  const ScreenPage({required this.lines, required this.offset, required this.atStart});

  /// Reads one from a reply; a reply without its position or its end is refused rather than taken as the start.
  factory ScreenPage.from(Map<String, dynamic> map) {
    final offset = map['offset'];
    final atStart = map['atStart'];
    if (offset is! int || atStart is! bool || map['lines'] is! List) {
      throw const FormatException('a page of earlier output without its lines, position or end');
    }
    return ScreenPage(lines: wireStrings(map, 'lines'), offset: offset, atStart: atStart);
  }

  /// The page's lines, oldest first.
  final List<String> lines;

  /// Where the first line starts: the next page is asked before this.
  final int offset;

  /// True when nothing older is kept.
  final bool atStart;
}

/// One reply of a followed log: its lines, and where the first of them starts.
class LogChunk {
  /// Constructor taking the lines, their byte position and the opaque name of that log.
  const LogChunk(this.lines, {required this.offset, required this.of});

  /// The lines of this reply.
  final List<String> lines;

  /// Byte position in the log where the first of [lines] starts, the `before` of the call for what lies earlier.
  final int offset;

  /// The opaque name of the log [offset] belongs to.
  final String of;
}

/// One page of a log's earlier lines, as `LogBefore` answers.
class LogPage {
  /// Constructor taking the three parts of the answer.
  const LogPage({required this.lines, required this.offset, required this.atStart});

  /// The lines, oldest first, ending just before the position asked for.
  final List<String> lines;

  /// Byte position where the first of [lines] starts: the next call's `before`.
  final int offset;

  /// Whether nothing lies before [offset].
  final bool atStart;
}

/// One of a task's log files.
class Log {
  /// File name. **Pass it to `Tail` unchanged** — it is a name, never a path.
  final String name;

  /// What the file holds, in one line, or null where the name speaks for itself.
  ///
  /// **It comes from the daemon and is never composed here.** Only that end knows which files a
  /// task has and what each one is for, and it grows when the file list grows because both come
  /// from the same place. A table at this end would say nothing about a file added tomorrow while
  /// looking exactly as authoritative about it.
  final String? what;

  /// How large it is right now. A tail that is running will pass it, so it is a size to show or
  /// to decide by, never a total to count down from.
  final int bytes;

  /// When it was last written, ISO-8601.
  final String at;

  /// Constructor taking every field.
  const Log({required this.name, required this.bytes, required this.at, this.what});

  /// Reads one from a reply.
  factory Log.from(Map<String, dynamic> map) => Log(
    name: wireString(map, 'name'),
    bytes: wireInt(map, 'bytes'),
    at: wireString(map, 'at'),
    // Absent, empty and whitespace all mean the same thing: nothing to say. A blank line under
    // a name would read as a description that failed rather than as one that was never given.
    what: wireOptional(map, 'what'),
  );
}
