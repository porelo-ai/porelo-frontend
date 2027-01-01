import 'package:porelo_contracts_daemon/setup.dart';
import 'package:porelo_frontend/client.dart' show taskNameShown;

import 'installation_commands.dart' show featureTitle;

/// What stands on the dialog that takes Porelo off, in a person's words, from the machine's answer.
///
/// Everything the answer names is said: a kind without words of its own here stands by its name.
final class TakeOffWords {
  /// Takes the [answer].
  const TakeOffWords(this.answer, {this.called});

  /// What a person calls a task of an account, named within a project or, where that is null, by its name alone; null
  /// where this window does not list that account's tasks.
  final String? Function(String task, {String? account, String? project})? called;

  /// What the machine answered.
  final TakeOffAnswer answer;

  /// What stands in the way because it is only on the machine, a line each.
  List<String> get blocks => [for (final each in blockLines) each.words];

  /// [blocks], each with the task it is about as the answer names it, or null where it is about none.
  List<({String words, ({String task, String? account, String? project})? about})> get blockLines => [
    for (final each in answer.blocks)
      if (each.kind != BlockingKind.used)
        (
          words: _plain([_blocked(each)]).single,
          about: switch (each.kind) {
            BlockingKind.task => (task: each.name!, account: each.account, project: each.project),
            BlockingKind.commits => (task: each.task!, account: each.account, project: each.project),
            _ => null,
          },
        ),
  ];

  /// Who else still uses Porelo there, which stands in the way too, a line each.
  List<String> get using => _plain([
    for (final each in answer.blocks)
      if (each.kind == BlockingKind.used) _blocked(each),
  ]);

  /// What to do before Porelo can be taken off, in one sentence; null where nothing blocks it.
  String? get todo {
    if (answer.blocks.isEmpty) return null;
    int of(String kind) => answer.blocks.where((each) => each.kind == kind).length;
    final steps = [
      if (of(BlockingKind.unpushed) > 0) 'push the commits',
      if (of(BlockingKind.commits) > 0) 'release, reject or fetch the commits that wait',
      if (of(BlockingKind.task) > 0) of(BlockingKind.task) == 1 ? 'end the task' : 'end the tasks',
      if (of(BlockingKind.membership) > 0)
        of(BlockingKind.membership) == 1 ? 'end the membership' : 'end the memberships',
      if (of(BlockingKind.project) > 0) 'bring the projects’ work to their central forge',
      if (of(BlockingKind.feature) > 0) 'free what somebody still holds',
      if (of(BlockingKind.login) > 0) 'let the accounts that stay log in with a key',
      if (of(BlockingKind.session) > 0) 'log in there as another account',
      if (of(BlockingKind.used) > 0) 'take Porelo off each of the other accounts',
      if (of(BlockingKind.unanswered) > 0) 'see that every part of the machine answers',
      if (answer.blocks.any((each) => !BlockingKind.values.contains(each.kind))) 'settle what is named above',
    ];
    return '${_sentence(_list(steps))} first.';
  }

  /// The accounts that still use Porelo beside the one this is asked by: it comes off each of them first, one by one.
  List<String> get others => [
    for (final each in answer.blocks)
      if (each.kind == BlockingKind.used) each.account!,
  ];

  /// What is lost for good, a line each.
  List<String> get lost {
    final made = [
      for (final each in answer.lost)
        if (each.kind == LosingKind.account) each.name!,
    ];
    final accounts = {...made, for (final each in answer.lost) ?each.account};
    String of(String kind, String one, String many) => accounts.length < 2
        ? one
        : '$many: ${_list([for (final each in answer.lost)
            if (each.kind == kind) each.account!])}';
    // An account that goes with all its files takes its copies along.
    final copies = [
      for (final each in answer.lost)
        if (each.kind == LosingKind.projects && !made.contains(each.account)) each.account!,
    ];
    return _plain([
      if (made.length == 1) 'The account ${made.single}, which Porelo made, with all its files',
      if (made.length > 1) 'The accounts Porelo made, with all their files: ${_list(made)}',
      for (final kind in {for (final each in answer.lost) each.kind})
        ...switch (kind) {
          LosingKind.account => const <String>[],
          LosingKind.vault => [of(kind, 'The vault with the tokens in it', 'The vaults with the tokens in them, of')],
          LosingKind.settings => [of(kind, 'Porelo’s settings', 'Porelo’s settings, of')],
          LosingKind.projects => [
            if (copies.isNotEmpty)
              'Porelo’s copies of the projects${accounts.length < 2 ? '' : ', of: ${_list(copies)}'}',
          ],
          LosingKind.tasks => [
            of(kind, 'The tasks with what they said and printed', 'The tasks with what they said and printed, of'),
          ],
          LosingKind.forge => const ['The machine’s own forge with everything in it'],
          LosingKind.homeserver => const ['The Matrix homeserver with its messages'],
          LosingKind.vms => const ['The VMs'],
          LosingKind.telemetry => const ['The telemetry kept there'],
          _ => [
            for (final each in answer.lost)
              if (each.kind == kind) _byItsName(each.toJson()),
          ],
        },
    ]);
  }

  /// What is lost with a server's identity, by whether this computer [kept] it, null where that is not known; null where
  /// nothing is.
  static String? identity({required bool? kept}) => switch (kept) {
    true => null,
    false => 'The server’s identity, which your vault does not keep: this server cannot be brought back',
    null =>
      'The server’s identity, unless your vault keeps it, which is not known now: without it this server cannot be '
          'brought back',
  };

  /// What is taken off the machine, a line each.
  List<String> get goes {
    final packages = [
      for (final each in answer.goes)
        if (each.kind == GoingKind.package) each.name!,
    ];
    final others = packages.where((name) => !_isPorelos(name)).toList();
    return _plain([
      if (packages.any(_isPorelos)) 'Porelo and its agents',
      if (others.length == 1) 'The package installed for Porelo: ${others.single}',
      if (others.length > 1) 'The packages installed for Porelo: ${others.first} and ${others.length - 1} more',
      for (final each in answer.goes)
        if (each.kind != GoingKind.package) _part(each.kind, each.name, each.group, each.account, each.toJson()),
    ]);
  }

  /// What stays though Porelo goes, a line each, but for what stood there before, which one line of the dialog says.
  List<String> get stays => _plain([
    for (final each in answer.stays)
      if (each.why != StayingWhy.before)
        '${_part(each.kind, each.name, each.group, each.account, each.toJson())}, ${switch (each.why) {
          StayingWhy.unrecorded => 'since the machine has no record of who added it',
          StayingWhy.used => 'since something else still uses it',
          final other => 'since the machine says "$other"',
        }}',
  ]);

  /// What the one box undoes; null where there is nothing to undo.
  String? get undo => answer.undo.isEmpty ? null : _plain(['Undo $_undone too']).single;

  /// What stays unless the box is ticked; null where there is nothing to undo.
  String? get undoStays =>
      answer.undo.isEmpty ? null : _plain(['${_sentence(_undone)}, unless you choose otherwise below']).single;

  String get _undone => _list([
    for (final part in answer.undo)
      switch (part) {
        Undoable.firewall => 'the firewall',
        Undoable.ssh => 'the SSH settings',
        _ => part,
      },
  ]);

  String _blocked(Blocking each) {
    final several = {for (final each in answer.blocks) ?each.account}.length > 1;
    final account = several && each.account != null ? ', in the account ${each.account}' : '';
    final commits = switch (each.count) {
      null => 'commits',
      1 => '1 commit',
      final count => '$count commits',
    };
    return switch (each.kind) {
      BlockingKind.task => 'The task ${_task(each.name!, account: each.account)} is running$account',
      BlockingKind.commits =>
        '${each.project}: $commits of the task ${_task(each.task!, account: each.account, project: each.project)} ${each.count == 1 ? 'waits' : 'wait'} for a release'
            '$account',
      BlockingKind.unpushed => '${each.project}: $commits not pushed yet$account',
      BlockingKind.used => 'The account ${each.account} still uses Porelo',
      BlockingKind.membership => 'The account ${each.account} is still a member of the organization here',
      BlockingKind.project => '${each.name}: its work is not at its central forge',
      BlockingKind.feature => '${_feature(each.name!)}: somebody still holds it',
      BlockingKind.login =>
        'The account ${each.name} cannot log in with a key, so nobody could reach the machine afterwards',
      BlockingKind.session => 'This window is logged in there as ${each.account}, and that account goes',
      BlockingKind.unanswered => switch (each.part!.split(':')) {
        ['account', final name] => 'What the account $name still holds could not be asked',
        _ => 'What ${each.part} still holds could not be asked',
      },
      _ => _byItsName(each.toJson()),
    };
  }

  String _task(String task, {String? account, String? project}) =>
      called?.call(task, account: account, project: project) ?? taskNameShown([task]);

  static String _part(String kind, String? name, String? group, String? account, Map<String, Object?> entry) =>
      switch (kind) {
        GoingKind.package => 'The package $name',
        GoingKind.source => 'Porelo’s package source',
        GoingKind.linger => 'The setting that keeps the work of $account running without a login',
        GoingKind.subids => 'The user numbers set aside for the containers of $account',
        // An account of a name Porelo made one of, which is somebody else's, stays.
        'account' when name != null => 'The account $name',
        GoingKind.group => 'The group $name',
        'containers' when account != null => 'Podman’s folder in the account $account',
        GoingKind.member => 'The place of $account in the group $group',
        GoingKind.feature => _feature(name!),
        _ => _byItsName(entry),
      };

  static String _feature(String name) => switch (name) {
    'setup' => 'The machine’s setup',
    'telemetry' => 'Telemetry',
    _ => featureTitle(name),
  };

  static bool _isPorelos(String package) => package == 'porelo' || package.startsWith('porelo-');

  static String _byItsName(Map<String, Object?> entry) {
    final said = [
      for (final MapEntry(:key, :value) in entry.entries)
        if (key != 'kind' && key != 'why') '$key $value',
    ];
    return said.isEmpty ? '${entry['kind']}' : '${entry['kind']}: ${said.join(', ')}';
  }

  static String _list(List<String> names) =>
      names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

  static String _sentence(String words) => words.isEmpty ? words : '${words[0].toUpperCase()}${words.substring(1)}';

  /// [lines] without control and direction characters, by which a name on the machine could make a line say another
  /// thing than it does.
  static List<String> _plain(List<String> lines) => [
    for (final line in lines)
      String.fromCharCodes([
        for (final rune in line.runes)
          if (rune < 0x20 ||
              rune >= 0x7f && rune < 0xa0 ||
              rune >= 0x200b && rune <= 0x200f ||
              rune >= 0x2028 && rune <= 0x202e ||
              rune >= 0x2060 && rune <= 0x2069)
            0xfffd
          else
            rune,
      ]),
  ];
}
