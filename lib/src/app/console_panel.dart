import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show FocusNode;
import 'package:porelo_block/porelo_block.dart' show BlockTask;

import 'machines.dart';

/// The window's side panel with one task's console, shown beside whatever page is on screen: which task, whose agent,
/// how wide, and where the keyboard goes back to once it closes. The shell's, so it stays while the place changes.
class ConsolePanel extends ChangeNotifier {
  /// Takes the narrowest and widest the panel stands.
  ConsolePanel({required this.narrowest, required this.widest}) : _width = narrowest;

  /// The narrowest the panel stands.
  final double narrowest;

  /// The widest the panel is dragged.
  final double widest;

  Machine? _machine;
  BlockTask? _task;
  String _agent = '';
  double _width;
  FocusNode? _returnTo;

  /// Where the keyboard was before the panel opened, while it is open.
  FocusNode? get returnTo => _returnTo;

  /// Whether the panel is open.
  bool get isOpen => _task != null;

  /// The task whose console it shows, or null while closed.
  BlockTask? get task => _task;

  /// The machine of [task], or null while closed.
  Machine? get machine => _machine;

  /// The agent whose terminal it shows, as the block named it.
  String get agent => _agent;

  /// How wide it stands, between [narrowest] and [widest].
  double get width => _width;

  /// Whether it shows [task] now.
  bool shows(BlockTask task) => _task == task;

  /// Opens it at [task] of [machine], its [agent]'s terminal; where it was closed, [returnTo] is where the keyboard
  /// goes once it closes again.
  void open(Machine machine, BlockTask task, String agent, {FocusNode? returnTo}) {
    if (_task == null) _returnTo = returnTo;
    _machine = machine;
    _task = task;
    _agent = agent;
    notifyListeners();
  }

  /// Closes it; answers where the keyboard goes back to, or null where nothing was kept.
  FocusNode? close() {
    if (_task == null) return null;
    final back = _returnTo;
    _machine = null;
    _task = null;
    _agent = '';
    _returnTo = null;
    notifyListeners();
    return back;
  }

  /// Moves its edge to [width], held between [narrowest] and [widest].
  void widen(double width) {
    final held = width.clamp(narrowest, widest);
    if (held == _width) return;
    _width = held;
    notifyListeners();
  }
}
