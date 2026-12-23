import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:porelo_block/porelo_block.dart';

import 'window_log.dart';

/// The most rows and panels of one block the window takes: far more than a project has, so only a block gone wrong
/// meets it.
const blockMost = 1000;

/// The most commands of one block the window takes, of which a block may have several for each thing it lists.
const blockCommandsMost = 50000;

/// The building blocks compiled into the window, each call of them guarded.
///
/// A block that throws is logged under its id and answers as if it had nothing to say: the rest of the window goes on.
class WindowBlocks {
  /// Takes the blocks; of two with one id, the first stands and the other is logged and left out.
  WindowBlocks(Iterable<Block> blocks, {void Function(String words)? log})
    : _log = log ?? ((words) => windowLog.error(words, sent: 'A building block failed or was left out.')) {
    for (final block in blocks) {
      final id = ask(block, 'id', '', () => block.id);
      if (id.isEmpty || _all.any((each) => each.id == id)) {
        _log('A building block with the id "$id" is left out: it has none, or another block has it.');
        continue;
      }
      _all.add(block);
    }
  }

  final void Function(String words) _log;
  final _all = <Block>[];

  /// The blocks, in the order given.
  List<Block> get all => List.unmodifiable(_all);

  /// The block named [id], or null where this window has none of that name.
  Block? named(String id) => _all.where((block) => block.id == id).firstOrNull;

  /// What [call] answers, or [otherwise] where it throws, which is logged as [what] of [block].
  T ask<T>(Block block, String what, T otherwise, T Function() call) {
    try {
      return call();
    } on Object catch (error) {
      failed(block, what, error);
      return otherwise;
    }
  }

  /// What [call] ends with, or [otherwise] where it throws or ends in an error.
  Future<T> askLater<T>(Block block, String what, T otherwise, Future<T> Function() call) async {
    try {
      return await call();
    } on Object catch (error) {
      failed(block, what, error);
      return otherwise;
    }
  }

  /// Writes that [what] of [block] failed.
  void failed(Block block, String what, Object error) {
    String id;
    try {
      id = block.id;
    } on Object {
      id = '(a block whose id could not be read)';
    }
    _log('Building block $id: $what failed: $error');
  }

  /// [answer] cut to [most], a cut logged as [what] of [block].
  List<T> atMost<T>(Block block, String what, List<T> answer, int most) {
    if (answer.length <= most) return List.of(answer);
    _log('Building block ${block.id}: $what gave ${answer.length}, of which the first $most are shown.');
    return answer.sublist(0, most);
  }

  /// [text] on one line and cut to [most] characters, a cut logged as [what] of [block].
  String text(Block block, String what, String text, {int most = 200}) {
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final characters = line.runes;
    if (characters.length <= most) return line;
    _log('Building block ${block.id}: $what is ${characters.length} characters long, of which $most are shown.');
    return '${String.fromCharCodes(characters.take(most))}…';
  }

  /// [listenable] of [block] as one whose errors stay with the block: where it cannot be had or listened to, it never
  /// speaks. What it says while a page is built is heard after that, unless [atOnce].
  Listenable listen(Block block, String what, Listenable Function() listenable, {bool atOnce = false}) =>
      _Guarded(this, block, what, ask<Listenable?>(block, what, null, listenable), atOnce: atOnce);

  // By the listenable itself: a listener is taken off through another guard than it was put on with.
  final _heard = Map<Listenable, Map<VoidCallback, List<VoidCallback>>>.identity();

  /// Runs [call] now, or after the page being built: a widget of a block may speak while it is built itself.
  static void afterBuild(VoidCallback call) {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => call());
    } else {
      call();
    }
  }

  /// What a listenable of [block] holds, or [otherwise] where reading it throws.
  T read<T>(Block block, String what, T otherwise, ValueListenable<T> Function() listenable) =>
      ask(block, what, otherwise, () => listenable().value);
}

class _Guarded implements Listenable {
  _Guarded(this._blocks, this._block, this._what, this._of, {required this.atOnce});

  final WindowBlocks _blocks;
  final Block _block;
  final String _what;
  final Listenable? _of;
  final bool atOnce;

  @override
  void addListener(VoidCallback listener) {
    final of = _of;
    if (of == null) return;
    final known = (_blocks._heard[of] ??= {})[listener] ??= [];
    late final VoidCallback heard;
    heard = atOnce
        ? listener
        : () => WindowBlocks.afterBuild(() {
            if (known.contains(heard)) listener();
          });
    known.add(heard);
    _blocks.ask(_block, _what, null, () => of.addListener(heard));
  }

  @override
  void removeListener(VoidCallback listener) {
    final of = _of;
    final known = _blocks._heard[of]?[listener];
    if (of == null || known == null || known.isEmpty) return;
    final heard = known.removeLast();
    if (known.isEmpty) _blocks._heard[of]!.remove(listener);
    if (_blocks._heard[of]!.isEmpty) _blocks._heard.remove(of);
    _blocks.ask(_block, _what, null, () => of.removeListener(heard));
  }

  @override
  bool operator ==(Object other) => other is _Guarded && identical(other._of, _of);

  @override
  int get hashCode => identityHashCode(_of);
}
