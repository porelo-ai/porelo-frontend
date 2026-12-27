import 'package:xterm/xterm.dart';

/// Where a task's tmux stands in its history, read from the position it writes at the right end of the screen's first
/// line while it shows older lines, `[21/178]`; null while it shows none.
///
/// **Read from the screen, since tmux says it nowhere else**: past its oldest line it answers a turn of the wheel with
/// nothing at all.
class TmuxHistory {
  const TmuxHistory._(this.back, this.held);

  /// How many lines the screen stands back from the latest.
  final int back;

  /// How many lines tmux holds above the latest screen.
  final int held;

  /// Whether nothing older is held.
  bool get atOldest => back == held;

  static final _position = RegExp(r'\[(\d{1,9})/(\d{1,9})\]\s*$');

  /// What [terminal] shows of it.
  static TmuxHistory? of(Terminal terminal) {
    final lines = terminal.buffer.lines;
    final first = lines.length - terminal.viewHeight;
    if (first < 0 || lines.length == 0) return null;
    final match = _position.firstMatch(lines[first].getText());
    if (match == null) return null;
    final back = int.parse(match.group(1)!);
    final held = int.parse(match.group(2)!);
    return back <= held ? TmuxHistory._(back, held) : null;
  }
}
