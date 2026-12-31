import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart' show Backend;
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/person_only_relay.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart' show poreloClientInTests;
import 'package:porelo_frontend/src/telemetry/press_binding.dart';
import 'package:porelo_frontend/src/ui/button_names.dart';
import 'package:porelo_frontend/src/ui/hidden_text.dart';

import 'support/sent_semantics.dart';

/// Every test runs as on Linux, wherever the suite runs: on GitHub's Windows runner a test must
/// never start `wsl.exe`, `icacls` or a pseudoconsole because the interface believed it was on
/// Windows. The Windows way is tested with a [Desk] of its own. On Windows `HOME` is missing or a Windows path, and so
/// may `XDG_CONFIG_HOME` be: the Linux desk is given a home of its own there, as every Linux account has.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  bool posix(String? folder) => folder != null && folder.startsWith('/');
  final environment = Map<String, String>.of(Platform.environment);
  if (!posix(environment['HOME'])) environment['HOME'] = '/home/porelo-test';
  if (!posix(environment['XDG_CONFIG_HOME'])) environment.remove('XDG_CONFIG_HOME');
  desk = Desk.of('linux', environment);
  // This computer's daemon has a place on every system the suite runs on, and no real one is ever at it.
  Backend.runtimeDirectory = '/run/porelo-test';
  // Nor is a porelo-client: one installed on the computer the suite runs on would answer a test that names none.
  poreloClientInTests = '${Backend.runtimeDirectory}/porelo-client';
  // A forward's fixed ports are held by the window itself; tests running side by side would meet on them, so each holds
  // a port of the system's choosing unless it asks for the fixed one.
  PersonOnlyRelay.bindPort = (address, port) => PersonOnlyRelay.bindExclusive(address, 0);
  _TestBinding.make();
  await testMain();
}

/// The tests' binding with the window's own way of telling a press and of naming its buttons, so that both are in a test
/// as in the window.
class _TestBinding extends AutomatedTestWidgetsFlutterBinding
    with PressBinding, SentSemantics, ButtonNames, HiddenText {
  static void make() {
    final binding = _TestBinding();
    // The binding answers every HTTP request with 400. Made here it would do so in a plain test too, which has a real
    // server and no widget.
    HttpOverrides.global = _RealOutsideWidgetTests(HttpOverrides.current!, binding);
  }
}

class _RealOutsideWidgetTests extends HttpOverrides {
  _RealOutsideWidgetTests(this._refusing, this._binding);

  final HttpOverrides _refusing;
  final TestWidgetsFlutterBinding _binding;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _binding.inTest ? _refusing.createHttpClient(context) : super.createHttpClient(context);
}
