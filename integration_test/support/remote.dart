import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/container_names.dart';

import 'e2e.dart';

/// Runs [script] on the test machine through ssh, and answers what it printed.
///
/// On standard input, never `-n`: `ssh -n` connects it to `/dev/null`, so the script would never
/// arrive and the run would say nothing and exit 0. The agent `tool/e2e.sh` raised holds the key.
///
/// A run on the test machine itself (`localhost`, as the walk in `tool/walk_idea.sh` runs) needs no
/// ssh: the account has no key for itself and knows no host key for `localhost`, so it runs here, on
/// the account's own session bus, as an ssh login would: the window's private bus of `dbus-run-session`
/// has no `systemd1`, and podman cannot place a build's container without it.
///
/// With [cleaning] it still has a minute where the time of the scenarios, [scriptsEndBy], is over.
Future<String> onTheTestMachine(String script, {bool cleaning = false}) async {
  final left = scriptsEndBy?.difference(DateTime.now());
  if (left != null && !cleaning && left <= Duration.zero) throw StateError(_noTime);
  final ssh = E2e.host == 'localhost'
      ? await Process.start('bash', <String>['-s'], environment: _theAccountsOwnBus())
      : await Process.start('ssh', <String>[...E2e.ssh, E2e.host, 'bash -s']);
  var late = false;
  final end = left == null
      ? null
      : Timer(cleaning && left < _aMinute ? _aMinute : left, () {
          late = true;
          ssh.kill(ProcessSignal.sigkill);
        });
  ssh.stdin.write(script);
  await ssh.stdin.close();
  // Both at once: read one after the other, a script that writes a lot to the second would wait on
  // a full pipe that nobody reads.
  final (out, err) = await (
    ssh.stdout.transform(const SystemEncoding().decoder).join(),
    ssh.stderr.transform(const SystemEncoding().decoder).join(),
  ).wait;
  final code = await ssh.exitCode;
  end?.cancel();
  if (late) throw StateError('$_noTime, so the script was ended: $err');
  if (code != 0) throw StateError('on the test machine, exit $code: $err');
  return out.trim();
}

/// When a script on the test machine is ended although it still runs, for scenarios with a limit of their own; null
/// waits for its end.
DateTime? scriptsEndBy;

const _aMinute = Duration(minutes: 1);
const _noTime = 'on the test machine: the time of the scenarios is over';

Map<String, String> _theAccountsOwnBus() {
  final runtime = Platform.environment['XDG_RUNTIME_DIR'];
  if (runtime == null || runtime.isEmpty) throw StateError('on the test machine, XDG_RUNTIME_DIR is not set');
  return <String, String>{'DBUS_SESSION_BUS_ADDRESS': 'unix:path=$runtime/bus'};
}

/// A shell function for a script on the test machine: `unpack_porelo <package> <dir>` unpacks the
/// newest published `<package>` of Porelo's snapshots into `<dir>`, unprivileged, never over what is
/// installed. A machine with `dpkg-deb` takes the `.deb` from `porelo-dist-deb`'s index, checked
/// against the digest the index publishes; a machine with `rpm` takes the `.rpm` through its own
/// Porelo source with `dnf download --refresh`, which checks it against that source's metadata.
const unpackPorelo = r'''
unpack_porelo() {
  _w=$(mktemp -d)
  if command -v dpkg-deb >/dev/null 2>&1; then
    _repo=https://fuinorg.jfrog.io/artifactory/porelo-dist-deb
    # The newest version's file and digest, as the index published them, split into two arguments.
    # shellcheck disable=SC2046
    set -- "$1" "$2" $(curl -fsSL "$_repo/dists/snapshots/main/binary-amd64/Packages" |
      awk -v p="$1" '$0 == "Package: " p {x = 1} x && /^Version:/ {v = $2} x && /^Filename:/ {f = $2}
        x && /^SHA256:/ {h = $2} /^$/ {if (x) print v, f, h; x = 0} END {if (x) print v, f, h}' |
      sort -V | tail -1 | cut -d' ' -f2-)
    [ -n "${3:-}" ] || { echo "$1 is not in the index" >&2; rm -rf "$_w"; return 1; }
    curl -fsSL -o "$_w/p.deb" "$_repo/$3"
    echo "$4  $_w/p.deb" | sha256sum -c --quiet -
    dpkg-deb -x "$_w/p.deb" "$2"
  else
    (cd "$_w" && dnf download --refresh --quiet "$1" >/dev/null)
    set -- "$1" "$2" "$_w/$1"-[0-9]*.rpm
    [ -f "$3" ] || { echo "$1 could not be downloaded from this machine's Porelo source" >&2; rm -rf "$_w"; return 1; }
    mkdir -p "$2"
    (cd "$2" && rpm2cpio "$3" | cpio -idm --quiet)
  fi
  rm -rf "$_w"
}
''';

/// Where the scenario's repository was made on the test machine, once it was.
String? theRepository;

/// Where the key the test machine's account has is, once a step has made sure of one.
String? theKey;

/// The machine's own sentence from the connection wizard's check, read before it was left.
String? theCheckSaid;

/// The vault entry a scenario copied a key into, once the machine listed it.
String? theVaultEntry;

/// The file name of the message a scenario had held for a person on the test machine.
String? theHeldMessage;

/// What the interface showed as that message's text.
String? theMessageRead;

/// Removes what a step made on the test machine **when the scenario ends, passed or failed**:
/// [remove] runs then, whatever came before it, and [leftOver] after it must print none of [names],
/// or the scenario fails naming what it left. With [read], what [leftOver] printed is read into names first and
/// [names] are matched whole, never as part of a longer one. A scenario's own last step removes the same and checks
/// it; this is for one that went red before it got there.
void removeAfterwards({
  required String remove,
  required String leftOver,
  required List<String> names,
  List<String> Function(String printed)? read,
}) => addTearDown(() async {
  await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"\n$remove', cleaning: true);
  final left = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"\n$leftOver', cleaning: true);
  final listed = read?.call(left);
  final still = <String>[
    for (final name in names)
      if (listed == null ? left.contains(name) : listed.contains(name)) name,
  ];
  if (still.isNotEmpty) throw StateError('left on the test machine: ${still.join(', ')}');
});

/// Every credential record and vault entry the machine lists, as porelo's JSON, the two listings parted by a line
/// `---`: a record is listed under its own name with its secret in its place, and a secret whose record is gone under
/// its vault name, `credential/<id>`.
const listingTheCredentials = 'porelo credentials list --json; echo; echo ---; porelo vault list --json';

/// The names porelo's JSON listings in [printed] give, the listings parted by a line `---`. Anything but an array of
/// objects that each carry a string `name` fails the step, naming what was printed: a listing that cannot be read
/// never reads as one that lists nothing.
List<String> namesListedAsJson(String printed) => <String>[
  for (final part in _parts(printed))
    for (final entry in listedAsJson(part, const <String>['name'])) textOf(entry, 'name'),
];

/// The entries of one porelo JSON listing, [printed]: a top-level array, or with [under] the array the printed object
/// holds under that name. Each entry is an object carrying every one of [fields]. Anything else (text, an object where
/// an array was asked for, an entry lacking a field) fails the step, naming what was printed: a listing whose format
/// changed never reads as one that lists nothing.
List<Map<String, Object?>> listedAsJson(String printed, List<String> fields, {String? under}) {
  final read = _decoded(printed);
  final Object? listing;
  if (under == null) {
    listing = read;
  } else {
    if (read is! Map || !read.containsKey(under)) {
      throw StateError('porelo printed no JSON object with "$under": $printed');
    }
    listing = read[under];
  }
  if (listing is! List) {
    throw StateError('porelo printed no JSON array${under == null ? '' : ' under "$under"'}: $printed');
  }
  return <Map<String, Object?>>[for (final entry in listing) _carrying(entry, fields, 'listed an entry')];
}

/// The one JSON object porelo answered in [printed], carrying every one of [fields]; anything else fails the step,
/// naming what was printed, as [listedAsJson] does.
Map<String, Object?> answeredAsJson(String printed, List<String> fields) =>
    _carrying(_decoded(printed), fields, 'answered');

Object? _decoded(String printed) {
  try {
    return jsonDecode(printed);
  } on FormatException catch (error) {
    throw StateError('porelo printed no JSON (${error.message}): $printed');
  }
}

Map<String, Object?> _carrying(Object? read, List<String> fields, String what) {
  if (read is! Map<String, Object?>) throw StateError('porelo $what that is no JSON object: $read');
  for (final field in fields) {
    if (!read.containsKey(field)) throw StateError('porelo $what without its "$field": $read');
  }
  return read;
}

/// The names of the repositories of the project 'default' that `porelo project default list --json` printed in
/// [printed], in the order it holds them.
List<String> defaultListed(String printed) => <String>[
  for (final entry in listedAsJson(printed, const <String>['name', 'upstream', 'usable'])) textOf(entry, 'name'),
];

/// The text [entry] of a porelo JSON listing gives under [field]; anything but text there fails the step.
String textOf(Map<String, Object?> entry, String field) => switch (entry[field]) {
  final String text => text,
  final other => throw StateError('porelo listed "$field" as $other, not as text: $entry'),
};

/// The parts of [printed], parted by a line `---`.
List<String> _parts(String printed) => printed.split(RegExp(r'^---$', multiLine: true));

/// A shell function for a script on the test machine: `porelo_listed UNDER FIELD [WHERE VALUE]` reads a porelo JSON
/// listing on standard input, the top-level array where UNDER is `-`, otherwise the array the object holds under
/// UNDER, and prints each entry's FIELD on a line of its own, only of the entries whose WHERE is VALUE where those are
/// given. Anything else (text, another shape, an entry lacking a field) exits non-zero naming what was printed, as
/// [listedAsJson] fails a step.
const readingPoreloJson = r'''
porelo_listed() {
  python3 -I -c '
import json, sys
under, field, where = sys.argv[1], sys.argv[2], sys.argv[3:5]
printed = sys.stdin.read()
try:
    listing = json.loads(printed)
except ValueError:
    sys.exit("porelo printed no JSON listing: " + printed)
if under != "-":
    if not isinstance(listing, dict) or under not in listing:
        sys.exit("porelo printed no JSON object with \"" + under + "\": " + printed)
    listing = listing[under]
if not isinstance(listing, list):
    sys.exit("porelo printed no JSON array: " + printed)
for entry in listing:
    for each in [field] + where[:1]:
        if not isinstance(entry, dict) or not isinstance(entry.get(each), str):
            sys.exit("porelo listed an entry without its \"" + each + "\": " + json.dumps(entry))
    if not where or entry[where[0]] == where[1]:
        print(entry[field])
' "$@"
}
''';

/// The container Porelo makes for a new task [task] of [project]: `porelo_<task>` in project `porelo`, otherwise
/// `porelo-<project>_<task>`. The test projects set no short spelling.
String containerOf(String project, String task) => newContainerName(project, task);

/// The names the container of task [task] of [project] may have: the one Porelo gives a new task, and the one a task
/// made by an older Porelo keeps, `porelo-<task>` in project `porelo` and `porelo-<project>-<task>` otherwise.
List<String> containersOf(String project, String task) => <String>[
  containerOf(project, task),
  project == 'porelo' ? 'porelo-$task' : 'porelo-$project-$task',
];

/// What stops and removes a task under every name in [containers], tolerating each name no task has; whoever needs
/// them gone checks the list afterwards.
String stoppingAndRemoving(List<String> containers, {bool force = true}) => <String>[
  for (final container in containers)
    'porelo task stop "$container" >/dev/null 2>&1 || true\n'
        'porelo task remove${force ? ' --force' : ''} "$container" >/dev/null 2>&1 || true\n',
].join();

/// What removes a task and its project, whichever is still there: tolerant, since the scenario's own
/// step may have removed them already.
String removingTheWork(String task, String project) =>
    '''
porelo task stop "$task" >/dev/null 2>&1 || true
porelo task remove --force "$task" >/dev/null 2>&1 || true
porelo project remove "$project" >/dev/null 2>&1 || true
${removingTheProjectFiles(project)}
''';

/// What registers the project [name] on this account alone: [file], in the place Porelo reads such a project from.
/// The heredoc is unquoted, so a shell variable in [file] is expanded.
String writingTheProjectFile(String name, String file) =>
    '''
mkdir -p "\${XDG_CONFIG_HOME:-\$HOME/.config}/porelo/projects/$name"
cat > "\${XDG_CONFIG_HOME:-\$HOME/.config}/porelo/projects/$name/project.yml" <<YAML
$file
YAML
''';

/// What removes what a scenario wrote for the project [name], once `porelo project remove` has taken it away.
String removingTheProjectFiles(String name) =>
    'rm -rf "\${XDG_CONFIG_HOME:-\$HOME/.config}/porelo/projects/$name" "\$HOME/$name-backend.git"';

/// Every task and every project the machine lists, as porelo's JSON, the two listings parted by a line `---`.
const listingTheTasksAndProjects = 'porelo task list --json; echo; echo ---; porelo project list --json';

/// The names [listingTheTasksAndProjects] printed in [printed]: each task's container and project, each container porelo
/// finds but lists as no task (`unrecognized`), and each project.
List<String> tasksAndProjectsListed(String printed) {
  final parts = _parts(printed);
  if (parts.length != 2) throw StateError('porelo listed no tasks and projects: $printed');
  return _tasksAndProjects(parts[0], parts[1]);
}

List<String> _tasksAndProjects(String tasks, String projects) => <String>[
  for (final task in listedAsJson(tasks, const <String>['name', 'project'], under: 'tasks')) ...<String>[
    textOf(task, 'name'),
    textOf(task, 'project'),
  ],
  ...switch (answeredAsJson(tasks, const <String>['unrecognized'])['unrecognized']) {
    final List<Object?> names when names.every((each) => each is String) => names.cast<String>(),
    final other => throw StateError('porelo listed "unrecognized" as $other, not as names: $tasks'),
  },
  for (final project in listedAsJson(projects, const <String>['project'], under: 'projects'))
    textOf(project, 'project'),
];

/// What [removeAfterwards] reads to say what is left of work: every task and every project, then the home folder.
/// A caller may print lines of its own after it.
const listingTheWork = '$listingTheTasksAndProjects; echo; echo ---; ls -1 "\$HOME"';

/// The names [listingTheWork] printed in [printed]: those of [tasksAndProjectsListed], then each line after, a
/// project's bare repository `<project>-backend.git` in the home folder read as that project too.
List<String> workListed(String printed) {
  final parts = _parts(printed);
  if (parts.length != 3) throw StateError('the work was not listed in three parts: $printed');
  return <String>[
    ..._tasksAndProjects(parts[0], parts[1]),
    for (final line in parts[2].split('\n').map((each) => each.trim()).where((each) => each.isNotEmpty)) ...<String>[
      line,
      if (line.endsWith('-backend.git')) line.substring(0, line.length - '-backend.git'.length),
    ],
  ];
}
