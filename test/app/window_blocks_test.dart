import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/window_blocks.dart';

void main() {
  final logged = <String>[];
  setUp(logged.clear);

  test('a throwing call is answered otherwise and logged under the block', () async {
    final block = FakeBlock(id: 'one');
    final blocks = WindowBlocks([block], log: logged.add);
    expect(blocks.ask(block, 'title', 'none', () => throw StateError('a')), 'none');
    expect(await blocks.askLater(block, 'refresh', 1, () async => throw StateError('b')), 1);
    expect(blocks.read<List<BlockEntry>>(block, 'entries', const [], () => throw StateError('c')), isEmpty);
    expect(logged, hasLength(3));
    expect(logged, everyElement(startsWith('Building block one: ')));
  });

  test('of two blocks with one id the first stands, and one without an id is left out', () {
    final first = FakeBlock(id: 'one');
    final blocks = WindowBlocks([first, FakeBlock(id: 'one'), FakeBlock(id: '')], log: logged.add);
    expect(blocks.all, [same(first)]);
    expect(blocks.named('one'), same(first));
    expect(blocks.named('two'), isNull);
    expect(logged, hasLength(2));
  });

  test('an answer out of bounds is cut and said', () {
    final block = FakeBlock(id: 'one');
    final blocks = WindowBlocks([block], log: logged.add);
    expect(blocks.atMost(block, 'panels', [1, 2, 3], 2), [1, 2]);
    expect(blocks.text(block, 'title', 'a\nb'), 'a b');
    expect(blocks.text(block, 'title', 'x' * 9, most: 3), 'xxx…');
    expect(logged, hasLength(2));
  });
}
