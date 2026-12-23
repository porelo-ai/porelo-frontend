import 'dart:async';
import 'dart:io';

import '../wire/limit_factors.dart';

/// Where this computer's own collector is, and the one place a connection to it is opened.
class LocalCollector {
  LocalCollector._(this.endpoint, this.shown);

  /// Reads `OTEL_EXPORTER_OTLP_ENDPOINT` of [environment], else takes OTLP's usual port on the loopback address. An
  /// entry that names no http or https address is asked nowhere, and shown by the variable's name alone.
  factory LocalCollector.of(Map<String, String> environment) {
    final named = environment[variable]?.trim() ?? '';
    final given = Uri.tryParse(named.isEmpty ? usual : named);
    if (given == null || !given.isScheme('http') && !given.isScheme('https') || given.host.isEmpty) {
      return LocalCollector._(null, variable);
    }
    // Built anew: user information would be sent as credentials, and a query may hold a token.
    final endpoint = Uri(
      scheme: given.scheme,
      host: given.host,
      port: given.hasPort ? given.port : null,
      path: given.path.replaceFirst(RegExp(r'/+$'), ''),
    );
    return LocalCollector._(endpoint, '$endpoint');
  }

  /// The variable every OpenTelemetry program reads its collector's address from.
  static const variable = 'OTEL_EXPORTER_OTLP_ENDPOINT';

  /// The address where the variable names none.
  static const usual = 'http://127.0.0.1:4318';

  /// The address without user information, query and fragment; null where the variable names none that can be asked.
  final Uri? endpoint;

  /// The address as a person is told it.
  final String shown;

  /// How many connections wait for an encryption that was given up.
  int _hanging = 0;

  /// Opens a connection to it, nothing written yet.
  Future<Socket> open() async {
    final to = endpoint ?? (throw const FormatException('$variable names no http or https address'));
    // Dart closes no connection whose encryption is under way, so none is added while one hangs.
    if (_hanging > 0) throw const SocketException('An earlier connection still waits for its encryption');
    final within = serviceWait(const Duration(seconds: 5));
    final socket = await Socket.connect(to.host, to.port, timeout: within);
    if (!to.isScheme('https')) return socket;
    final encrypting = SecureSocket.secure(socket, host: to.host);
    return encrypting.timeout(
      within,
      onTimeout: () {
        _hanging++;
        encrypting.then((late) => late.destroy()).whenComplete(() => _hanging--).ignore();
        throw TimeoutException('The encryption was not answered', within);
      },
    );
  }
}
