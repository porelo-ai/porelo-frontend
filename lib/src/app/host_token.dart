import 'package:porelo_frontend/client.dart' show CredentialRecord;

/// What is said where no token is to be had for [forge], and what to do about it.
String noTokenWords(String host, String forge) =>
    "$host was given no $forge token. Its setup needs the organization owner's admin token (Administration: write): "
    "type it on the machine's token page, or declare it in this computer's Porelo-Vault.";

/// [address] as the https address a declaration matches against: `git@host:path`, `host:path` and
/// `ssh://user@host/path` are read as `https://host/path`, as Porelo normalizes them; null for anything else.
String? httpsAddressOf(String address) {
  final trimmed = address.trim();
  if (trimmed.startsWith('https://') || trimmed.startsWith('http://')) return trimmed;
  final ssh = Uri.tryParse(trimmed);
  if (ssh != null && ssh.scheme == 'ssh' && ssh.host.isNotEmpty) return 'https://${ssh.host}${ssh.path}';
  // The user is optional, as Porelo may answer the scp form without it; one letter before the colon is a drive.
  final scp = RegExp(r'^(?:[^@/\\\s]+@)?([^:/\\\s@]{2,}):(.+)$').firstMatch(trimmed);
  return scp == null ? null : 'https://${scp.group(1)}/${scp.group(2)}';
}

/// What the declared token is for, and that this window never reads it, for the person's confirming word.
String declaredTokenWords(String host, String forge, String where, CredentialRecord declared) =>
    '$host has no account at $where. For setup it uses your $forge token once to add read-only keys to the '
    "Porelo organization's repository and any waiting projects' central repositories, and to copy those projects to its "
    'own forge. From then on it reads with those keys. It does not keep the token. The token must be allowed to '
    'administer those repositories (Administration: write) and read their contents.\n\n'
    'It gives your token ${declared.id} this machine holds for ${declared.instance.where}. Porelo hands it '
    "to $host's command over the machine's pinned ssh, on its standard input; this window never reads it.";

/// What is said once Porelo handed the declared token on, or did not.
String? handedOverWords(String host, CredentialRecord declared, {required bool handedOver}) =>
    handedOver ? null : '$host was given no token: Porelo did not hand on ${declared.id}.';

/// Porelo's exit code where the host refuses a token because no project of it waits for one: nothing to do.
const noTokenWaitedExit = 65;

/// What a hand-over says where [host] waits for no token.
String noTokenWaitedWords(String host) => '$host waits for no token now, so nothing was handed on.';
