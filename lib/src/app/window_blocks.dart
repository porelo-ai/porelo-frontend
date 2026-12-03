import 'package:flutter/foundation.dart';
import 'package:porelo_block/porelo_block.dart';

import 'window_log.dart';

/// The building blocks compiled into the window, each call of them guarded.
///
/// A block that throws is logged under its id and answers as if it had nothing to say: the rest of the window goes on.
class WindowBlocks {
  /// Takes the blocks; of two with one id, the first stands and the other is logged and left out.
  WindowBlocks(Iterable<Block> blocks, {void Function(String words)? log})
    : _log = log ?? ((words) => windowLog.error(words)) {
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
  /// speaks.
  Listenable listen(Block block, String what, Listenable Function() listenable) =>
      _Guarded(this, block, what, ask<Listenable?>(block, what, null, listenable));

  /// What a listenable of [block] holds, or [otherwise] where reading it throws.
  T read<T>(Block block, String what, T otherwise, ValueListenable<T> Function() listenable) =>
      ask(block, what, otherwise, () => listenable().value);
}

class _Guarded implements Listenable {
  _Guarded(this._blocks, this._block, this._what, this._of);

  final WindowBlocks _blocks;
  final Block _block;
  final String _what;
  final Listenable? _of;

  @override
  void addListener(VoidCallback listener) => _blocks.ask(_block, _what, null, () => _of?.addListener(listener));

  @override
  void removeListener(VoidCallback listener) => _blocks.ask(_block, _what, null, () => _of?.removeListener(listener));

  @override
  bool operator ==(Object other) => other is _Guarded && identical(other._of, _of);

  @override
  int get hashCode => identityHashCode(_of);
}
