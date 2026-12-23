import 'package:porelo_frontend/client.dart' show PendingPush, waitingRef;
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'desk.dart' show desk;
import 'fetch_here.dart';
import 'machines.dart' show Machine;
import 'push_trial.dart' show isFullCommit;
import 'shown_text.dart' show writtenOut;

/// How git on this computer reaches [Machine]: the login of its ssh address and the ssh config that knows it, null
/// where the person's own does; or why a git line here cannot reach it.
typedef GitReach = ({String? login, String? sshConfig, String? whyNot});

/// How a git line on this computer reaches [machine].
GitReach gitReachOf(Machine machine, {bool? windows}) {
  if (!machine.needsATunnel) {
    return (
      login: null,
      sshConfig: null,
      whyNot: '${machine.name} is not reached over ssh from here, so git cannot fetch the change from it.',
    );
  }
  final config = reviewFetchConfig(machine, windows: windows ?? desk.isWindows);
  // Such a host's name is known only to the window's own ssh settings, so the person's ssh would look for another.
  if (config == null && (machine.hostCard != null || machine.kind.isNotEmpty)) {
    return (
      login: null,
      sshConfig: null,
      whyNot:
          '${machine.name} is reached through ssh settings a git line cannot carry, so git cannot fetch from it here.',
    );
  }
  return (login: machine.host, sshConfig: config, whyNot: null);
}

/// Whether [branch] is a name git takes for a branch, with nothing in it that a line would hide.
bool isBranchName(String branch) =>
    branch.isNotEmpty &&
    branch != '@' &&
    !branch.startsWith('-') &&
    !branch.endsWith('/') &&
    !branch.endsWith('.') &&
    !branch.contains(RegExp(r'[\s~^:?*\[\\]|\.\.|@\{|//')) &&
    branch.split('/').every((part) => part.isNotEmpty && !part.startsWith('.') && !part.endsWith('.lock')) &&
    writtenOut(branch) == branch;

/// The lines for a POSIX shell that take [change] onto [branch] by hand, signed, in a clone of the project; or why
/// there are none.
///
/// Nothing in them is the machine's own line: the address and the name are taken out of it by [PushFetch], each value
/// is quoted, and what is read and merged is the change's full commit, which a moved ref cannot exchange.
({List<String> lines, String? whyNot}) mergeByGit(
  PendingPush change, {
  required String branch,
  required GitReach reach,
}) {
  ({List<String> lines, String? whyNot}) none(String why) => (lines: const <String>[], whyNot: why);
  if (reach.whyNot case final why?) return none(why);
  if (!isFullCommit(change.commit)) {
    return none('The machine names no full commit for the change, so none can be merged by it.');
  }
  if (!isBranchName(branch)) return none('That is no name of a branch.');
  final PushFetch fetch;
  try {
    fetch = PushFetch.parse(change.fetchFrom(reach.login));
  } on FetchRefused {
    return none('The machine names no address git could fetch the change from.');
  }
  if (fetch.name != change.name) return none('The machine names another change to fetch than this one.');
  final ssh = switch (reach.sshConfig) {
    final config? => 'GIT_SSH_COMMAND=${quoteForAShell('ssh -F ${quoteForAShell(config)}')} ',
    null => '',
  };
  final commit = change.commit;
  return (
    lines: <String>[
      'git switch ${quoteForAShell(branch)}',
      'git pull --ff-only origin ${quoteForAShell(branch)}',
      '${ssh}git fetch ${quoteForAShell(fetch.url)} ${quoteForAShell(waitingRef(fetch.name))}',
      'git diff ${quoteForAShell('HEAD...$commit')}',
      'git merge --no-ff -S ${quoteForAShell(commit)}',
      'git push origin ${quoteForAShell('HEAD:refs/heads/$branch')}',
    ],
    whyNot: null,
  );
}
