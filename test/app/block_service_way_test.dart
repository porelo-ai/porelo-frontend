import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_socket.dart';

// What runs on every computer, Windows among them, where the way has no runtime directory and no POSIX calls.
void main() {
  // Harm: on a computer without POSIX calls, as Windows, every window that hosts a block fails to start, and the block is
  // never told in words why it cannot reach the service.
  test('a way without a runtime directory never asks for the account, and says why it cannot reach', () async {
    final way = LocalServiceWay(null, readUid: () => throw UnsupportedError('no getuid on this computer'));
    await expectLater(
      way.prove(const BlockService(socket: 'porelo-planner/planner.sock')),
      throwsA(isA<BlockConnectRefused>().having((e) => e.toString(), 'words', contains('no runtime directory'))),
    );
  });
}
