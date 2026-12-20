import 'dart:io';

import 'package:porelo_frontend/src/app/element_desktop.dart';

/// An Element that records where it was opened.
class RecordedElement implements ElementDesktop {
  /// Whether it is installed.
  bool there = true;

  /// Whether starting it fails.
  bool fails = false;

  /// Every start, in order.
  final opened = <({String homeserver, String machine, String room})>[];

  @override
  Future<bool> installed() async => there;

  @override
  Future<void> open({required String homeserver, required String machine, required String room}) async {
    if (fails) throw const ProcessException('element-desktop', [], 'it did not start', 1);
    opened.add((homeserver: homeserver, machine: machine, room: room));
  }
}
