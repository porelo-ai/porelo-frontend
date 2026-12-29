import 'porelo_setup.dart' show poreloAgents;

/// How far the setup script is, read from the headings it prints. A heading this window does not know is shown as the
/// script says it.
class SetupProgressRead {
  /// Constructor taking the packages of the agents that are installed.
  SetupProgressRead(this.agents);

  /// The packages of the agents.
  final List<String> agents;

  static final _heading = RegExp(r'^== (.+) ==$');

  /// Every line so far.
  final lines = <String>[];

  /// What is done, in its order.
  final done = <String>[];

  ({String now, String? done})? _at;

  /// What happens now, or null before the first heading and after the end.
  String? get now => _at?.now;

  /// Takes the next line.
  void take(String line) {
    lines.add(line);
    final heading = _heading.firstMatch(line)?.group(1);
    if (heading == null) return;
    _finish();
    _at = _wordsOf(heading);
  }

  /// Takes what happens once the script is through: what happens [now], and a [line] of the output.
  void say({String? now, String? line}) {
    if (line != null) lines.add(line);
    if (now != null) _at = (now: now, done: null);
  }

  /// Says that [words] is done, and that nothing happens now.
  void didAlso(String words) {
    _at = null;
    if (!done.contains(words)) done.add(words);
  }

  /// The script ended: with [well] what it was at is done.
  void end({required bool well}) {
    if (well) _finish();
    _at = null;
  }

  void _finish() {
    if (_at?.done case final words? when !done.contains(words)) done.add(words);
  }

  ({String now, String? done})? _wordsOf(String heading) {
    final names = [
      for (final each in poreloAgents)
        if (agents.contains(each.package)) each.name,
    ].join(', ');
    return switch (heading) {
      'the packages Porelo shells out to' => (
        now: 'Installing the packages Porelo needs',
        done: 'The packages Porelo needs are installed',
      ),
      'the repository Porelo is published to' => (now: 'Adding the source of Porelo’s packages', done: null),
      'Porelo' => (now: 'Installing Porelo', done: 'Porelo is installed'),
      'the message filter' => (now: 'Installing the message filter', done: 'The message filter is installed'),
      'what you asked for' => (now: 'Installing $names', done: '$names ${agents.length == 1 ? 'is' : 'are'} installed'),
      'gVisor' => (now: 'Installing gVisor', done: 'gVisor is installed'),
      'the account tasks run as' => (now: 'Setting up the account tasks run as', done: null),
      // Its last words, for whoever runs it in a terminal.
      'prepared' => null,
      _ => (now: heading, done: null),
    };
  }
}
