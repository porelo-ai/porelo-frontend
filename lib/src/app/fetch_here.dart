import 'dart:io' show ProcessException;

import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'desk.dart' show desk;
import 'machines.dart';
import 'run_here.dart';
import 'start_work.dart' show sameAddress;

/// Runs [command] on [machine] in a terminal the person sees, titled [title] and explained by [explanation], with
/// [stillWorking] and [cancel] as its words while it runs and when it is stopped; [lastLine] hears its last line, and
/// [finish] says from its exit code whether it closes by itself. Answers whether it started and its exit code.
typedef FetchTerminal = Future<({bool started, int? code})> Function({
  required String title,
  required String explanation,
  required Machine machine,
  required List<String> command,
  required String stillWorking,
  required String cancel,
  required void Function(String line) lastLine,
  required Future<bool> Function(int code) finish,
});

/// Why a waiting push is not fetched here, in words to show.
class FetchRefused implements Exception {
  /// Constructor taking the words.
  const FetchRefused(this.words);

  /// What to say.
  final String words;

  @override
  String toString() => words;
}

/// A waiting push's `git fetch`, taken apart into the only two things it may carry: the address and the refspec.
///
/// **The line is the machine's and is never given to a shell**: what is run here is git with these two argv elements,
/// each of a shape that cannot be read as an option, a second command or another protocol.
class PushFetch {
  const PushFetch._(this.url, this.name);

  /// An `ssh://` address of plain characters.
  final String url;

  /// The push's name, which [waitingRef] gives the ref of.
  final String name;

  /// What is fetched, built here and never taken from the line: the push's ref, forced, since a push sent again under
  /// its name is no fast-forward of the one fetched before, into `refs/remotes/porelo/` alone, so no other remote's
  /// ref is ever moved.
  String get refspec => '+${waitingRef(name)}:$lands';

  /// The ref the push lands under in the clone.
  String get lands => 'refs/remotes/porelo/$name';

  // A user and a host each begin with a letter, a digit or `_`: never a dash, which ssh would read as an option.
  static final _url = RegExp(
    r'^ssh://([A-Za-z0-9_][A-Za-z0-9._-]*@)?([A-Za-z0-9_][A-Za-z0-9._-]*|\[[0-9A-Fa-f:.]+\])(:[0-9]{1,5})?'
    r'/[A-Za-z0-9._~/-]+$',
  );
  static final _refspec = RegExp(
    r'^(refs/porelo/(incoming|rescued)/([A-Za-z0-9_][A-Za-z0-9._/-]*)):refs/remotes/porelo/(.+)$',
  );

  /// [line] taken apart, which must be exactly `git fetch <url> <ref>:refs/remotes/porelo/<name>`, where `<ref>` is
  /// the one [waitingRef] gives for `<name>`; anything else is refused.
  factory PushFetch.parse(String line) {
    final words = line.split(' ');
    if (words.length != 4 || words[0] != 'git' || words[1] != 'fetch') {
      throw const FetchRefused(
        'The fetch the machine names is not of the one shape run here, git fetch with an address and a refspec, '
        'so it is not run here. Copy it and read it before running it yourself.',
      );
    }
    final url = words[2];
    final refspec = words[3];
    if (url.startsWith('-') || !_url.hasMatch(url)) {
      throw FetchRefused('The address "$url" is not a plain ssh:// address, so the fetch is not run here.');
    }
    final named = _refspec.firstMatch(refspec);
    final name = named?.group(4);
    // Both what is fetched and where it lands are held to a ref name git takes: a rescue's task too, not only its name.
    bool plain(String part) =>
        !part.contains('..') && !part.contains('//') && !part.endsWith('/') && !part.endsWith('.lock');
    if (named == null ||
        name == null ||
        named.group(1) != waitingRef(name) ||
        !plain(name) ||
        !plain(named.group(3)!)) {
      throw FetchRefused(
        'The refspec "$refspec" is not one of a waiting push, refs/porelo/incoming/<name> or a rescue\'s '
        'refs/porelo/rescued/<task> into refs/remotes/porelo/<name>, so the fetch is not run here.',
      );
    }
    return PushFetch._(url, name);
  }
}

/// What a waiting push's source level and risk class say: each as the machine names it, `unknown` where it names none
/// or one this window does not know, and whether to warn before it is fetched or copied.
///
/// **Unknown warns**: a level nobody named is never read as a trusted one.
({String source, String risk, bool warn}) pushTrust(PendingPush push) {
  const sources = <String>{'E0', 'E1', 'I1', 'A'};
  const risks = <String>{'C0', 'C1', 'C2', 'C3'};
  final source = sources.contains(push.sourceLevel) ? push.sourceLevel! : 'unknown';
  final risk = risks.contains(push.riskClass) ? push.riskClass! : 'unknown';
  final warn = source == 'E0' || source == 'unknown' || risk == 'C2' || risk == 'C3' || risk == 'unknown';
  return (source: source, risk: risk, warn: warn);
}

/// The ssh config a waiting push's fetch line carries for [machine], or null where it carries none: only a machine
/// this window reaches through its card's own config, whose `Host` is the very name the line logs in to, and never on
/// Windows, whose fetch line stays as the machine named it.
String? reviewFetchConfig(Machine machine, {required bool windows}) {
  final card = machine.hostCard;
  if (windows || !machine.needsATunnel || card == null || machine.host != card.name) return null;
  return machine.sshConfig.isEmpty ? null : machine.sshConfig;
}

/// Fetches a waiting push into a clone of the person's own, on this computer, when they ask: checks the folder first,
/// builds the one command, and reads afterwards whether the clone now holds the push. Nothing is checked out or built.
class FetchHere {
  /// Constructor taking how git is run here, whether this is Windows, and this window's environment.
  FetchHere({RunHere? run, bool? windows, Map<String, String>? environment})
    : _run = run ?? runHere,
      _windows = windows ?? desk.isWindows,
      _environment = environment ?? desk.environment;

  final RunHere _run;
  final bool _windows;
  final Map<String, String> _environment;

  /// What git would take over `-C` or `core.sshCommand` with, or read config from, were it left in the environment:
  /// cleared for every git run here.
  static const List<String> overriding = <String>[
    'GIT_SSH_COMMAND',
    'GIT_SSH',
    'GIT_SSH_VARIANT',
    'GIT_DIR',
    'GIT_WORK_TREE',
    'GIT_COMMON_DIR',
    'GIT_INDEX_FILE',
    'GIT_OBJECT_DIRECTORY',
    'GIT_ALTERNATE_OBJECT_DIRECTORIES',
    'GIT_NAMESPACE',
    'GIT_CONFIG',
    'GIT_CONFIG_PARAMETERS',
    'GIT_CONFIG_COUNT',
  ];

  /// The ssh options git takes for [machine]: none where no tunnel is needed or the window itself reaches it through
  /// the person's own ssh alone, the card's own where it has one; refused where its options are anything else, as for
  /// a managed host without a card, whose alias the person's own ssh would resolve to another host.
  static List<String> sshOptionsFor(
    Machine machine, {
    required bool windows,
    required Map<String, String> environment,
  }) {
    if (!machine.needsATunnel) return const <String>[];
    final card = machine.hostCard;
    if (card == null && machine.kind.isEmpty) return const <String>[];
    if (card == null || machine.host != card.name || machine.sshConfig.isEmpty) {
      throw FetchRefused(
        '${machine.name} is reached through ssh settings a fetch here cannot carry, so the push is not fetched here. '
        'Copy the line and run it in your clone.',
      );
    }
    return machine.loginSshOptionsOn(environment: environment, windows: windows);
  }

  /// [arguments] for git, run without any of [overriding]: through `env -u` on POSIX; on Windows, which has no `env`,
  /// refused while one of them is set.
  List<String> _git(List<String> arguments) {
    if (!_windows) {
      return <String>[
        '/usr/bin/env',
        for (final name in overriding) ...<String>['-u', name],
        'git',
        ...arguments,
      ];
    }
    final set = overriding.where(_environment.containsKey).toList();
    if (set.isNotEmpty) {
      throw FetchRefused(
        '${set.join(', ')} ${set.length == 1 ? 'is' : 'are'} set for this window and would take over git here, '
        'so the push is not fetched here.',
      );
    }
    return <String>['git', ...arguments];
  }

  /// The folder each repository was last fetched into, for this window's life.
  final Map<String, String> _folders = <String, String>{};

  /// The folder [repository] was last fetched into here, or null.
  String? folderOf(String repository) => _folders[repository];

  /// Null where [folder] is a git work tree with a remote that names one of [expected]; else why not, naming the
  /// repository it should be a clone of.
  Future<String?> whyNot(String folder, List<String> expected) async {
    final wanted = expected.where((each) => each.isNotEmpty).toList();
    final tree = await _ran(<String>['rev-parse', '--is-inside-work-tree'], folder);
    if (tree.code != 0 || tree.out.trim() != 'true') {
      final said = tree.err.trim();
      return '$folder is not a git clone${said.isEmpty ? '' : ': $said'}';
    }
    final listed = await _ran(<String>['remote', '-v'], folder);
    if (listed.code != 0) {
      final said = listed.err.trim();
      return 'The remotes of $folder could not be read${said.isEmpty ? '.' : ': $said'}';
    }
    final remotes = <String>{
      for (final line in listed.out.split('\n'))
        if (line.trim().split(RegExp(r'\s+')) case [_, final address, ...]) address,
    };
    if (remotes.any((remote) => wanted.any((each) => sameAddress(remote, each)))) return null;
    final which = wanted.isEmpty ? 'the repository of this push' : wanted.first;
    return '$folder is not a clone of $which: its remotes are ${remotes.isEmpty ? 'none' : remotes.join(', ')}.';
  }

  /// The command that fetches [fetch] into [folder], through ssh with [ssh] where it has options of its own.
  List<String> command(String folder, PushFetch fetch, {List<String> ssh = const <String>[]}) => _git(<String>[
    '-C',
    folder,
    if (ssh.isNotEmpty) ...<String>[
      '-c',
      // The same OpenSSH the window reaches the machine with; quoted, as git hands the value to a shell.
      'core.sshCommand=${<String>[_windows ? windowsOpenSsh('ssh', _environment) : 'ssh', ...ssh].map(quoteForAShell).join(' ')}',
    ],
    'fetch',
    fetch.url,
    fetch.refspec,
  ]);

  /// What came of a fetch of [fetch] into [folder] that ended with [code] and [lastLine], said once read from the clone
  /// itself: it holds [commit] under the ref, or why not. A clone that holds it is kept for [repository].
  Future<String> after(
    String folder,
    PushFetch fetch, {
    required String repository,
    required String commit,
    required int? code,
    required String lastLine,
  }) async {
    if (code == null) return 'The fetch into $folder was ended before git said how it went.';
    if (code != 0) {
      return 'The fetch into $folder failed: ${lastLine.trim().isEmpty ? 'git gave no reason' : lastLine.trim()}';
    }
    final held = await _ran(<String>['rev-parse', '--verify', '--quiet', '${fetch.lands}^{commit}'], folder);
    final there = held.out.trim();
    if (held.code != 0 || there.isEmpty) {
      return 'git ended without a fault, and $folder holds nothing under ${fetch.lands}.';
    }
    if (commit.isEmpty) {
      return '$folder holds ${fetch.lands} at $there; the machine names no commit to compare it with.';
    }
    if (there != commit) return '$folder holds ${fetch.lands} at $there, not the commit waiting, $commit.';
    _folders[repository] = folder;
    return '$folder now holds the push under ${fetch.lands}. Read it there; nothing was checked out.';
  }

  /// Fetches [push], waiting at the machine [on] (reached as [login] where through a tunnel), into a clone of this
  /// computer the person chooses by [pickAFolder], run in the terminal [terminal] of the window's own so a host key or a
  /// passphrase can be answered: only once the folder is a clone of the push's repository, and never through a shell.
  /// [project] is the one the gate shows, read before the first wait, since the gate may be of another project by
  /// the time the folder is chosen. What came of it, read from the clone; null where nothing was asked or [open] says
  /// the window went.
  Future<String?> fetchPush(
    PendingPush push, {
    required Machine on,
    String? login,
    required Project? project,
    required Future<String?> Function({String? initialDirectory, String? title}) pickAFolder,
    required FetchTerminal terminal,
    required bool Function() open,
  }) async {
    final PushFetch fetch;
    final List<String> ssh;
    try {
      fetch = PushFetch.parse(push.fetchFrom(login));
      // Apart from the copied line: only the options the window itself reaches the machine with, or none at all.
      ssh = sshOptionsFor(on, windows: _windows, environment: _environment);
    } on FetchRefused catch (refused) {
      return refused.words;
    }
    final repository = '${project?.name ?? ''}:${push.repository}';
    final cloneOf = _cloneOf(project, push);
    final folder = await pickAFolder(initialDirectory: folderOf(repository), title: 'Fetch into this clone');
    if (folder == null || !open()) return null;
    final why = await whyNot(folder, <String>[?cloneOf, fetch.url]);
    if (!open()) return null;
    if (why != null) return why;
    final List<String> command;
    try {
      command = this.command(folder, fetch, ssh: ssh);
    } on FetchRefused catch (refused) {
      return refused.words;
    }
    var last = '';
    final end = await terminal(
      title: 'Fetch into $folder',
      explanation:
          'git fetches the push from ${on.name} into $folder. If ssh asks for a host key or a passphrase, answer it '
          'here. Nothing is checked out or built.',
      machine: on,
      command: command,
      stillWorking: 'git is fetching. It may print nothing for a while.',
      cancel: 'Stop the fetch',
      lastLine: (line) => last = line,
      // Closed by itself only once git did its work; a failure stays open for git's words to be read.
      finish: (code) async => code == 0,
    );
    if (!open() || !end.started) return null;
    return after(folder, fetch, repository: repository, commit: push.commit, code: end.code, lastLine: last);
  }

  /// The address of the repository [push] waits in, as [project] names it, which a clone it is fetched into must name;
  /// null where the machine names none.
  static String? _cloneOf(Project? project, PendingPush push) {
    final states = project?.repositoryStates ?? const <Repository>[];
    final upstream = states
        .where((each) => push.repository.isEmpty ? each.own : each.name == push.repository)
        .firstOrNull
        ?.upstream;
    return upstream == null || upstream.isEmpty ? null : upstream;
  }

  Future<Ran> _ran(List<String> arguments, String folder) async {
    final List<String> command;
    try {
      command = _git(arguments);
    } on FetchRefused catch (refused) {
      return (code: -1, out: '', err: refused.words);
    }
    try {
      return await _run(command.first, command.sublist(1), inDirectory: folder);
    } on WorkspaceRefused catch (refused) {
      return (code: -1, out: '', err: refused.words);
    } on ProcessException catch (failed) {
      return (code: -1, out: '', err: failed.message);
    }
  }
}
