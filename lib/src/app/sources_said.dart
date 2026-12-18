import 'package:porelo_frontend/client.dart';

import 'shown_address.dart';

/// What each repository of a task on several got, in words. Every word of the machine's in them is cleaned: they reach
/// the window's status line and its log too.
abstract final class SourcesSaid {
  /// Said where the machine's Porelo does not name what each repository got.
  static const needsNewer = 'It does not say what each repository got: its Porelo needs to be newer.';

  /// Said where the list of a task's repositories came in a shape that cannot be read whole.
  static const unread = 'The machine’s list of its repositories could not be read whole, so none of it is shown.';

  /// How the repository in [directory], the [place]th of its task, is headed.
  static String heading(String directory, int place) => switch (directory.trim()) {
    '' || '.' => 'Repository ${place + 1}, no directory named',
    final named => saidShown(named),
  };

  /// What became of one push, as a clause.
  static String said(SourcePush push) {
    final detail = saidShown(push.detail.trim());
    final why = detail.isEmpty ? 'the machine did not say why' : detail;
    return switch (push.state) {
      'pushed' when push.pushed => <String>[
        push.branch.isEmpty ? 'pushed' : 'pushed to ${saidShown(push.branch)}',
        saidShown(push.commit.length > 12 ? push.commit.substring(0, 12) : push.commit),
        if (push.at.isNotEmpty) saidShown(push.at),
      ].join(', '),
      'pushed' => 'the machine says pushed but names no commit, so it is not taken as pushed',
      'unchanged' => 'the task changed nothing there, so it has no branch',
      'refused' => 'refused, nothing went: $why',
      'uncertain' => 'may or may not have arrived${detail.isEmpty ? '' : ': $detail'}',
      '' => 'the machine did not say what became of it',
      final other => 'the machine says: ${saidShown(other)}${detail.isEmpty ? '' : ', $detail'}',
    };
  }

  /// How one repository of [task] stands at the gate: waiting work first, and the push before it only as the last
  /// release.
  static List<String> standing(Task task, TaskSource source) {
    final push = source.push;
    final waits = task.hasWorkWaiting;
    return <String>[
      if (waits) 'Waits for review',
      if (push != null)
        waits ? 'Last release: ${said(push)}' : _sentence(said(push))
      else ...<String>[
        if (!waits) 'Nothing released yet',
        if (source.pushChecked == false) 'Whether it may be pushed to could not be checked at the start',
      ],
    ];
  }

  /// One repository's result on one line.
  static String line(SourcePush push, int place) => '${heading(push.directory, place)}: ${said(push)}';

  /// Every repository's result, on one line.
  static String lines(List<SourcePush> sources) =>
      <String>[for (final (place, push) in sources.indexed) line(push, place)].join('; ');

  /// Whether [sources] says of each of [directories] that it holds the work or had none to get.
  static bool allSettled(List<SourcePush>? sources, Iterable<String> directories) {
    if (sources == null || sources.isEmpty || !sources.every((each) => each.settled)) return false;
    final answered = <String>{for (final each in sources) each.directory};
    return directories.every(answered.contains);
  }

  /// The [directories] of which [sources] says nothing, in words; empty where it names each.
  static String unanswered(List<SourcePush> sources, Iterable<String> directories) {
    final answered = <String>{for (final each in sources) each.directory};
    return <String>[
      for (final (place, each) in directories.indexed)
        if (!answered.contains(each)) '${heading(each, place)}: the machine did not say what became of it',
    ].join('; ');
  }

  /// The changed files no repository gets, as they are named.
  static List<String> files(List<String> outside) => <String>[
    for (final file in outside) file.trim().isEmpty ? 'a file whose name could not be read' : saidShown(file),
  ];

  /// That the files [outside] every repository's directory reached none, after a space; empty where there are none.
  static String outsideSaid(List<String> outside) =>
      outside.isEmpty ? '' : ' No repository got ${files(outside).join(', ')}: outside every repository’s directory.';

  static String _sentence(String words) => words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);
}
