/// How porelo-host is run on a host, by root's SSH or through sudo: with none of the session's environment.
///
/// A login carries what pam_systemd and sshd set, `DBUS_SESSION_BUS_ADDRESS`, `XDG_*` and `SSH_*` among it, sudo keeps
/// some of it, and porelo-host refuses those at its entry; it is given only a path and a locale.
const hostCommandEnvironment = 'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8';

/// The remote command that runs porelo-host with [arguments], as [hostCommandEnvironment] says.
String poreloHostCommand(String arguments) => '$hostCommandEnvironment /usr/sbin/porelo-host $arguments';

/// What `env` exits with when the program it should run is not there.
const _notFound = 127;

/// What a run of [poreloHostCommand] on [host] that ended with [exitCode] says of a porelo-host missing there, or null.
///
/// A setup that stops before installing it leaves the host without `/usr/sbin/porelo-host`; `env` then exits 127, and
/// uutils env's last line names an option fault rather than the missing program, so its words are not the reason.
String? missingPoreloHost(String host, int exitCode) => exitCode == _notFound
    ? 'porelo-host is not installed on $host: its setup stopped before installing it. '
          'Set up this machine… goes on with it.'
    : null;

/// What a root step's last line on standard error starts with when sudo refused the login; sudo's own last line follows.
const sudoRefusedMarker = 'porelo: sudo refused:';

/// The remote line that runs [command] as root on a host a verified card names: as the card's login, through sudo that
/// never asks, so a password it wants ends the step with sudo's own words and nothing falls back to root's login.
///
/// sudo's refusal and the command's own failure both exit 1; the marker line tells them apart, and carries sudo's own
/// last line so a terminal's last line says the refusal whole.
String bySudo(String command) =>
    r'said=$(sudo -n true 2>&1) || '
    "{ printf '%s %s\\n' '$sudoRefusedMarker' "
    r'''"$(printf '%s\n' "$said" | tail -n 1)" >&2; exit 1; }; '''
    'exec sudo -n -- $command';

/// The login a card's SSH configuration [text] names, as the card's own configuration writes it, or null where it names none or more.
String? cardConfigLogin(String text) {
  final logins = [
    for (final line in text.split('\n'))
      if (RegExp(r'^\s+User ([a-z][a-z0-9-]{0,31})$').firstMatch(line) case final found?) found[1]!,
  ];
  return logins.length == 1 ? logins.single : null;
}

/// What a run of [bySudo] on [host] as [login] that ended with [exitCode] and said [stderr] says of sudo refusing it,
/// in sudo's own last words, or null where sudo let it run.
String? sudoRefusal(String host, String login, int exitCode, String stderr) {
  if (exitCode != 1) return null;
  final said = [
    for (final line in stderr.split('\n'))
      if (line.trim().startsWith(sudoRefusedMarker)) line.trim().substring(sudoRefusedMarker.length).trim(),
  ];
  if (said.isEmpty) return null;
  return '$host refused root to $login: sudo said: ${said.last.isEmpty ? 'nothing' : said.last}';
}
