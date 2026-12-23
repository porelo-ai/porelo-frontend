import 'dart:io';

import 'desk.dart';

/// Opens an address in this desktop's browser. Injectable, so a test records what it would open.
typedef OpenLink = Future<void> Function(Uri address);

/// What opens a link here: the desktop's own opener, quiet where there is none.
OpenLink openLink = _withTheDesktop;

/// Quiet where nothing opens it: the address is on screen to be copied by hand.
Future<void> _withTheDesktop(Uri address) => desk.open(address.toString());

/// The page [answer] names under [field], null where it says there is none. A field left out and anything but a web
/// address without user information are refused, so no credential reaches the browser.
Uri? pageNamed(Map<String, dynamic> answer, String field) {
  if (!answer.containsKey(field)) throw FormatException('Core did not answer $field.');
  final value = answer[field];
  if (value == null) return null;
  final uri = value is String ? Uri.tryParse(value) : null;
  if (uri == null || !const ['https', 'http'].contains(uri.scheme) || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
    throw FormatException('Core answered $field as no web address.');
  }
  return uri;
}

/// A web address a terminal's program marked as a link.
class TerminalLink {
  /// Constructor taking the address and whether the machine marked it as its login's page.
  const TerminalLink(this.address, {this.isTheLogin = false});

  /// Where it points.
  final Uri address;

  /// Whether the machine marked it as its login's own page — the one whose reply comes back to the
  /// machine by itself (`id=porelo-login`). Read from the mark, never from the address.
  final bool isTheLogin;

  /// Whether only the task's own container reaches it: the gate's name as the task sees it, a
  /// loopback address, or a name without a dot. A browser here opens such an address somewhere else
  /// or nowhere.
  bool get onlyInsideTheTask {
    var host = address.host.toLowerCase();
    if (host.endsWith('.')) host = host.substring(0, host.length - 1);
    if (InternetAddress.tryParse(host) case final ip?) {
      return ip.isLoopback || ip.address == '0.0.0.0' || ip.address == '::';
    }
    return host == 'host.containers.internal' ||
        host == 'localhost' ||
        host.endsWith('.localhost') ||
        !host.contains('.');
  }

  @override
  bool operator ==(Object other) => other is TerminalLink && other.address == address && other.isTheLogin == isTheLogin;

  @override
  int get hashCode => Object.hash(address, isTheLogin);
}

/// The link an OSC 8 hyperlink carries, or null for the sequence that ends one, or for anything
/// that is not a web address — a terminal's link is never a way to run something here — or that
/// still holds a variable or a template, which leads nowhere.
TerminalLink? hyperlinkOf(String code, List<String> arguments) {
  if (code != '8' || arguments.length < 2) return null;
  final printed = arguments.sublist(1).join(';');
  if (_unexpanded.hasMatch(printed)) return null;
  final address = Uri.tryParse(printed);
  if (address == null || !(address.isScheme('https') || address.isScheme('http'))) return null;
  // OSC 8's parameters are key=value pairs separated by colons.
  final marked = arguments.first.split(':').contains('id=porelo-login');
  return TerminalLink(address, isTheLogin: marked);
}

/// `$`, `{`, `}` or their encoded braces: a script's text with its variables unexpanded.
final _unexpanded = RegExp(r'[${}]|%7[bd]', caseSensitive: false);
