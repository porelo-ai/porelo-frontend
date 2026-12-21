import 'package:flutter/foundation.dart';

import 'login_forward.dart';
import 'machines.dart';
import 'settings.dart';

/// The saved local homeserver addresses and their moved-address notices, shared by chats and card tunnels.
class HomeserverPorts extends ChangeNotifier {
  /// Uses the window's existing homeserver records.
  HomeserverPorts(this._settings);

  final Settings _settings;
  final Map<String, String> _moved = {};

  /// Homeservers whose saved local address was replaced, until Seen or the machine goes.
  List<({String machine, String words})> get moved => [
    for (final each in _settings.homeservers)
      if (_moved[each.machine] case final words?) (machine: each.machine, words: words),
  ];

  /// Clears only this machine's moved-address notice.
  void seen(String machine) {
    if (_moved.remove(machine) != null) notifyListeners();
  }

  /// Saves an endpoint actually held, preserving the existing store and notice behavior for both transports.
  Future<void> keep(Machine machine, int port, int here) async {
    final saved = _settings.homeservers.where((each) => each.machine == machine.name).firstOrNull;
    // Already saved as it is: every look at a card's tunnel comes here, and writing the file each time changes nothing.
    if (saved != null && saved.port == port && saved.here == here) return;
    // Read before anything is written: an address Element could not be handed is refused while the saved one stands.
    final address = homeserverAddress(machine, here);
    try {
      await _settings.rememberHomeserver(machine.name, port, here: here);
    } on Object catch (failed) {
      // Said as this forward's own refusal: any other failure of the connection it is part of keeps its own kind, so
      // its callers still see it as before.
      final why = failed is StateError ? failed.message : '$failed';
      throw ForwardRefused('The homeserver local address could not be saved, so it is not used: $why');
    }
    if (saved?.here case final before? when before != here) {
      _moved[machine.name] =
          '${machine.name}’s homeserver is now reached at another local port here: '
          '$address. A Matrix client already signed in must use this new address to reach it.';
      notifyListeners();
    }
  }

  /// Binds the saved local port first, or the remote port on first use, then at most eight free candidates.
  /// A candidate belongs to its caller only once it was saved and is still wanted; all other holds are released.
  Future<(T, int)> hold<T>(
    Machine machine,
    int port,
    Future<T> Function(int here) bind, {
    required Future<void> Function(T held) release,
    required bool Function() wanted,
    Future<int> Function()? freePort,
  }) async {
    var here = _settings.homeservers.where((each) => each.machine == machine.name).firstOrNull?.here ?? port;
    for (var attempt = 0; attempt <= 8; attempt++) {
      if (!wanted()) throw const ForwardRefused('The machine is no longer watched.');
      if (attempt > 0) here = await (freePort ?? freeLoopbackPort)();
      if (!wanted()) throw const ForwardRefused('The machine is no longer watched.');
      final T held;
      try {
        held = await bind(here);
      } on PortInUse {
        // A probe reserves nothing: another process, including on IPv6, may win the bind. Try another candidate.
        continue;
      }
      try {
        if (!wanted()) throw const ForwardRefused('The machine is no longer watched.');
        await keep(machine, port, here);
        if (!wanted()) throw const ForwardRefused('The machine is no longer watched.');
      } on Object {
        await release(held);
        rethrow;
      }
      return (held, here);
    }
    throw const ForwardRefused('No free local port could be held for the homeserver. Try again.');
  }
}

/// The existing homeserver URL with its held local port. A card supplies the scheme and host, never a guess.
String homeserverAddress(Machine machine, int here) {
  final card = machine.hostCard;
  if (card == null) return 'http://127.0.0.1:$here';
  final address = Uri.tryParse(card.matrixUrl ?? '');
  if (address == null ||
      !address.hasAuthority ||
      address.host.isEmpty ||
      (address.scheme != 'http' && address.scheme != 'https')) {
    throw const ForwardRefused('The machine card gives no readable homeserver address.');
  }
  return address.replace(port: here).toString();
}
