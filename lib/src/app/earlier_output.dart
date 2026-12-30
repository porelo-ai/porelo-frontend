import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:xterm/xterm.dart' show BufferLine;

import '../wire/daemon_exception.dart';
import 'fleet_backend.dart';
import 'quiet_after_dispose.dart';

/// Why there is no more earlier output to show, or what stopped it. Never the session's start unless it is [start].
enum EarlierEnd {
  /// More is to be asked for.
  more,

  /// The daemon said nothing older is kept (the recording's start, or output older than it is kept).
  start,

  /// The daemon keeps no recording of this session, so its earlier output is not kept.
  notKept,

  /// The program draws its whole screen anew and never ends a line, as Claude Code does: the recording is given back by
  /// its lines, so nothing of it comes, and only the program itself can scroll back.
  byTheProgram,

  /// The daemon refused, or could not be asked; [EarlierOutput.problem] says what it answered.
  failed,

  /// [EarlierOutput.mostLines] are held and more would grow without bound.
  full,
}

/// A terminal session's output as the task's own terminal keeps it, and before that, once more is asked for, as the
/// daemon recorded it, in pages.
///
/// **Read only and apart from the window's terminal**, whose buffer is never written to. The task's terminal gives its
/// lines as they were drawn; the recording gives what the programs wrote, so it is read only for what lies before the
/// terminal's lines. **Bounded**: pages are at most [pageLines] lines and at most [mostLines] are held; at that point it
/// says so ([EarlierEnd.full]), never that the session starts there.
class EarlierOutput extends ChangeNotifier with QuietAfterDispose {
  /// Reads [task]'s earlier output from the machine behind [backend].
  EarlierOutput({required this.backend, required this.task, required this.heldLines});

  /// The machine's daemon: the leaf's own, never the window's current one.
  final FleetBackend backend;

  /// The task whose terminal session this is.
  final String task;

  /// How many lines the task's terminal keeps at most, which `Screen` is asked for. Its answer never tells whether older
  /// ones were dropped: the terminal counts rows, and a wrapped line comes joined.
  final int heldLines;

  /// The most lines asked for in one page, which is the most the contract allows.
  static const int pageLines = 1000;

  /// The most lines held at once.
  static const int mostLines = 50000;

  List<String> _lines = const <String>[];
  int? _before;
  String? _of;
  List<String> _screen = const <String>[];
  bool _restarted = false;
  bool _replaced = false;
  bool _matching = false;
  bool _mayOverlap = false;
  bool _live = true;
  int _matched = 0;
  bool _asked = false;
  bool _busy = false;
  bool _disposed = false;
  EarlierEnd _end = EarlierEnd.more;
  String? _problem;

  /// What is held, oldest first.
  List<String> get lines => _lines;

  /// Whether a request is out.
  bool get loading => _busy;

  /// Why nothing more comes, or [EarlierEnd.more].
  EarlierEnd get end => _end;

  /// What the daemon answered where [end] is [EarlierEnd.failed].
  String? get problem => _problem;

  /// How many of the newest [lines] are the terminal's own; those before them are the recording's.
  int get ofTheTerminal => _screen.length;

  /// Whether the newest page could not be matched with the terminal's lines, so its newest lines may repeat them:
  /// nothing was dropped on a guess, and the pane says so between the two.
  bool get mayOverlap => _mayOverlap;

  /// How many of the terminal's newest lines matched the end of the newest page, and were dropped from it.
  int get matched => _matched;

  /// Whether the session still ran when its terminal was read, so that its program can scroll.
  bool get live => _live;

  /// The recording the lines belong to, null before the first answer.
  String? get of => _of;

  /// Whether the recording was replaced while it was read, so that [lines] are a newer session's than the first ones.
  bool get replaced => _replaced;

  /// Whether anything was asked for yet.
  bool get asked => _asked;

  /// Asks for the terminal's own lines the first time, and then for the recording's next page. Does nothing while a
  /// request is out or once nothing more comes; a failure is asked again only by [retry].
  Future<void> more() async {
    if (_busy || _disposed || _end != EarlierEnd.more) return;
    _asked = true;
    _busy = true;
    notifyListeners();
    try {
      await _fetch();
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Asks again after a failure.
  Future<void> retry() {
    if (_end == EarlierEnd.failed) {
      _end = EarlierEnd.more;
      _problem = null;
    }
    return more();
  }

  Future<void> _fetch() async {
    try {
      if (_before == null) {
        final screen = await backend.screen(task, last: heldLines);
        if (_disposed) return;
        _replaced = _replaced || _of != null && _of != screen.of;
        _of = screen.of;
        _live = screen.live;
        _matched = 0;
        _mayOverlap = false;
        _screen = _lines = <String>[...screen.lines.map(cutLine)];
        // The terminal's lines end where the recording ends: they are matched against its newest lines, backward.
        _matching = true;
        _before = screen.end;
        if (_before == null) {
          _end = EarlierEnd.notKept;
        } else if (_before == 0 && _screen.where((line) => line.trim().isNotEmpty).length > 1) {
          // Several lines stand there and none was ever ended. A new shell's prompt is one line.
          _end = EarlierEnd.byTheProgram;
        }
        return;
      }
      // Pages wholly equal to the screen's lines are dropped, so go on until one shows something or none is left.
      var kept = 0;
      while (kept == 0 && _end == EarlierEnd.more) {
        if (_lines.length >= mostLines) {
          _end = EarlierEnd.full;
          break;
        }
        final page = await backend.screenBefore(task, of: _of!, before: _before!, lines: pageLines, escapes: true);
        if (_disposed) return;
        _before = page.offset;
        _restarted = false;
        var lines = [for (final line in page.lines) recordedLine(line)];
        if (_matching) lines = _afterTheMatch(lines);
        kept = lines.length;
        if (kept > 0) _lines = <String>[...lines, ..._lines];
        if (page.atStart) {
          _end = EarlierEnd.start;
        } else if (_lines.length >= mostLines) {
          _end = EarlierEnd.full;
        } else if (page.lines.isEmpty) {
          // A page with nothing that is not the start would repeat for ever.
          _end = EarlierEnd.failed;
          _problem = 'The machine sent an empty page of earlier output that is not the start.';
        }
      }
    } on DaemonRefusal catch (refusal) {
      if (_disposed) return;
      if (refusal.name == 'NoSuchLog') {
        _before = null;
        // Once only until a page is read: a recording replaced over and over is said, not followed for ever.
        if (!_restarted) {
          _restarted = true;
          return _fetch();
        }
      }
      _end = EarlierEnd.failed;
      _problem = 'The machine refused: ${refusal.name}${refusal.parameters.isEmpty ? '' : ' ${refusal.parameters}'}.';
    } on Object catch (error) {
      if (_disposed) return;
      _end = EarlierEnd.failed;
      _problem = 'The machine could not be asked: $error';
    }
  }

  /// What of [page], the next older one, lies before the lines that match the terminal's, matching from the newest
  /// line backward, trailing blanks ignored. Every line equal to its counterpart is dropped; the first that differs,
  /// or the terminal's oldest line passed, ends the match, and the lines older than it are kept whole.
  List<String> _afterTheMatch(List<String> page) {
    var at = page.length;
    // The terminal leaves out the blank lines after its last one, and the recording holds them.
    while (_matched == 0 && at > 0 && page[at - 1].trimRight().isEmpty) {
      at--;
    }
    while (at > 0 && _matched < _screen.length) {
      final theirs = _screen[_screen.length - 1 - _matched].trimRight();
      if (page[at - 1].trimRight() != theirs) break;
      _matched++;
      at--;
    }
    if (at > 0 || _matched == _screen.length) {
      _matching = false;
      // Fewer matched than the terminal shows: what was dropped is dropped all the same, and it says it is not sure.
      _mayOverlap = _matched < _screen.length;
    }
    return page.sublist(0, at);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The most characters of one recorded line kept; the rest is said to be left out.
const mostLineCharacters = 4000;

/// [line] cut where it is longer than [mostLineCharacters], so a line held costs a bounded amount of memory. [more] is
/// how many characters after it were left out already.
String cutLine(String line, {int more = 0}) {
  final kept = min(line.length, mostLineCharacters);
  final cut = line.length - kept + more;
  return cut == 0 ? line : '${line.substring(0, kept)} … ($cut more characters not shown)';
}

/// The first two groups are of a sequence with plain numbers alone; one with a mark of its own means something else.
final _escape = RegExp(
  '\x1b(?:\\[([0-9;]*)([@-~])|\\[[0-?]*[ -/]*[@-~]|[\\]P_^][^\x07\x1b]*(?:\x07|\x1b\\\\)?|[ -/]+[0-~]?|.)?',
);

/// [line] of a recording as it was drawn: programs move the cursor over a gap instead of writing blanks, start the line
/// over or erase it, and none of that is text. A move to another row leaves a blank, so words of two rows stay apart.
/// Cut as [cutLine] does.
String recordedLine(String line) {
  final drawn = _DrawnLine();
  var from = 0;
  for (final escape in _escape.allMatches(line)) {
    drawn.write(line, from, escape.start);
    from = escape.end;
    final first = int.tryParse((escape.group(1) ?? '').split(';').first) ?? 0;
    drawn.control(escape.group(2), first);
  }
  drawn.write(line, from, line.length);
  return drawn.text;
}

/// One line in a terminal's cells. Only its first [_mostCells] are stored; what lies after them is counted.
class _DrawnLine {
  /// Twice the characters kept, since one may be two cells wide.
  static const _mostCells = 2 * mostLineCharacters;

  /// The most characters of one cell, so that marks without end on one character stay bounded.
  static const _mostOfOneCell = 32;

  /// Tells how many cells a character takes, as the window's terminal draws it.
  static final _measure = BufferLine(1);

  /// The cells stored; the second one of a wide character is empty.
  final _cells = <String>[];

  /// Where the cursor stands, and how many cells the line has, those not stored included.
  int _at = 0;
  int _width = 0;

  /// How many characters were not stored.
  int _more = 0;

  String get text => cutLine(_cells.join(), more: _more);

  /// Draws [line] from [start] to [end], which holds no escape sequence. By index, never on a copy: it may be huge.
  void write(String line, int start, int end) {
    for (var i = start; i < end; i++) {
      var rune = line.codeUnitAt(i);
      if (rune & 0xfc00 == 0xd800 && i + 1 < end && line.codeUnitAt(i + 1) & 0xfc00 == 0xdc00) {
        rune = 0x10000 + ((rune & 0x3ff) << 10) + (line.codeUnitAt(++i) & 0x3ff);
      }
      switch (rune) {
        case 0x0d:
          _at = 0;
        case 0x08:
          _move(_at - 1);
        case 0x09:
          _move((_at ~/ 8 + 1) * 8);
        case < 0x20 || >= 0x7f && < 0xa0:
          break;
        default:
          _put(rune);
      }
    }
  }

  /// Does the control sequence that ends with [name], [first] its first number or 0. One not known is ignored.
  void control(String? name, int first) {
    final by = max(first, 1);
    switch (name) {
      case 'C' || 'a':
        _move(_at + by);
      case 'D':
        _move(_at - by);
      case 'G' || '`':
        _move(by - 1);
      case 'K' when first == 0:
        _cut(_at);
      case 'K' when first == 1:
        _blank(0, _at + 1);
      case 'K' when first == 2:
        _cut(0);
      case 'X':
        _blank(_at, _at + by);
      case 'P':
        _delete(by);
      case '@':
        _insert(by);
      case 'A' || 'B' || 'E' || 'F' || 'H' || 'f' || 'd' when _cells.isNotEmpty && _cells.last != ' ':
        _at = _width;
        _put(0x20);
    }
  }

  /// To the cell [to], at most to the end of the line or of what is shown, as a terminal's cursor stops at its edge.
  void _move(int to) => _at = to.clamp(0, max(_width, mostLineCharacters - 1));

  void _put(int rune) {
    final character = String.fromCharCode(rune);
    _measure.setCodePoint(0, rune);
    final cells = _measure.getWidth(0);
    if (cells == 0) return _combine(character);
    if (_at + cells <= _mostCells) {
      while (_cells.length < _at) {
        _cells.add(' ');
      }
      _part(_at);
      _part(_at + cells);
      _cells.replaceRange(_at, min(_at + cells, _cells.length), [character, if (cells == 2) '']);
    } else if (_at >= _width) {
      _more += character.length;
    }
    _at += cells;
    _width = max(_width, _at);
  }

  /// A mark drawn onto the character before the cursor; before the first one a terminal drops it.
  void _combine(String mark) {
    if (_at == 0) return;
    final to = _at > 1 && _at <= _cells.length && _cells[_at - 1].isEmpty ? _at - 2 : _at - 1;
    if (to < _cells.length && _cells[to].length < _mostOfOneCell) {
      _cells[to] += mark;
    } else {
      _more += mark.length;
    }
  }

  /// Blanks both halves of a wide character that a change at the cell [at] would part.
  void _part(int at) {
    if (at > 0 && at < _cells.length && _cells[at].isEmpty) _cells[at - 1] = _cells[at] = ' ';
  }

  void _blank(int from, int to) {
    final end = min(to, _cells.length);
    if (from >= end) return;
    _part(from);
    _part(end);
    _cells.fillRange(from, end, ' ');
  }

  /// Drops the cell [at] and all after it.
  void _cut(int at) {
    if (at >= _width) return;
    if (at < _cells.length) {
      _part(at);
      _cells.length = at;
    }
    _more = at <= _cells.length ? 0 : max(0, _more - (_width - at));
    _width = at;
  }

  void _delete(int count) {
    final gone = min(count, _width - _at);
    if (gone <= 0) return;
    final end = min(_at + gone, _cells.length);
    final stored = max(0, end - _at);
    if (stored > 0) {
      _part(_at);
      _part(end);
      _cells.removeRange(_at, end);
    }
    _more = max(0, _more - (gone - stored));
    _width -= gone;
  }

  void _insert(int count) {
    if (_at >= _cells.length) return;
    final blanks = min(count, _mostCells - _at);
    _part(_at);
    _cells.insertAll(_at, List<String>.filled(blanks, ' '));
    _width += blanks;
    if (_cells.length <= _mostCells) return;
    _part(_mostCells);
    for (var i = _mostCells; i < _cells.length; i++) {
      _more += _cells[i].length;
    }
    _cells.length = _mostCells;
  }
}
