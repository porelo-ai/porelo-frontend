# Design

How this interface is built. The requirements say what must be true for a person using it; this
says what it is made of. One section per decision, each with the reason it was taken — a decision
without one gets re-argued every time somebody new reads it.

## Flutter

- **Language:** Dart 3.14, Flutter 3.50 stable, pinned in `pubspec.yaml`.
- **Widgets:** Material, from the package `material_ui`, never Flutter's own copy, which is deprecated: each has classes
  and a theme of its own, so the window, the planning screen, the guided walk and `packages/xterm` take the same version
  and raise it together.
- **UI:** Flutter, one codebase for desktop and tablet. **Linux and Windows desktop are the targets
  that work today**, and macOS is built and tested (below) — the backend is a unix socket, so a client
  has to be able to open one or relay to it (Windows reaches it through WSL and ssh, below), and a
  phone cannot without a tunnel it has no way to raise. Phone is not designed out; it is simply not
  reachable until there is a way for a device without a shell to get a socket, and the layouts do not
  assume it never will.
- **Contract:** the daemon's OpenAPI documents in `porelo-contracts`, spoken as HTTP/1.1 over one
  unix socket. **No open port, and no code of the backend**: only the contracts cross the
  boundary. See [Backend API](Backend-API.md) before writing a call.
- **Client:** generated from the contracts, in `porelo_contracts_daemon`. Written here are the
  connection the clients send through, a socket or a relay's byte stream, and the types the
  window shows.
- **Auth:** **none, and that is the design.** The socket is owner-only, so the filesystem decides
  who may connect and there is nothing to log in to. A remote backend is an SSH forward, so its
  authentication is SSH's. A design that needs a token, a session or a login screen means
  something has gone wrong upstream of it.
- **Build:** **Maven drives Flutter here.** A `pom.xml` in this repository calls `flutter` through
  `exec-maven-plugin` — `pub get` in `generate-sources`, analyze and the tests in theirs,
  `flutter build` in `package`. Flutter is needed to build; the `e2e` and `leased` profiles add the
  runs against a real machine.

  **What it costs is a JDK.** The interface builds, tests and releases on its own, and needs a JDK
  to do it, for one reason: an end-to-end test that drives this interface against a real machine
  has to lease one, and leasing is `org.fuin.porelo.machines`, which is Java. With Maven here it is
  a library call; without it, a downloaded jar and a command.

  **This repository is still not in the backend's reactor.** It resolves `porelo-machines` as a
  published artifact like any other dependency. The split that matters — that the interface
  releases on its own schedule, against a published contract rather than a checkout of the
  backend — is unchanged. What changed is the tool that runs the build, not who owns it.
- **Test:** `flutter test`, and **`dart analyze` at "No issues found!"**, failing the build on any
  finding. It is `dart analyze`, not `flutter analyze`, which rewrites `analysis_options.yaml` with
  an exclude block that silences findings instead of fixing them.

## The terminal, and its dependency

A session inside running work needs two things this codebase did not have: something that
understands escape sequences, and a pseudoterminal. They were decided separately and the answers
are different.

- **`xterm` from pub.dev draws it, and it was the first runtime dependency here.** What is
  small enough to be written here is. A VT emulator is not: cursor motion, an
  alternate screen, scroll regions, color, wide characters and reflow are not a small protocol,
  and getting one subtly wrong is the failure the requirement was about — colors work, and then
  `Ctrl-C` ends the wrong thing. It is pure Dart, so it changes nothing about the package.
- **The pty is ours, written with `dart:ffi`.** The usual companion, `flutter_pty`, is a native
  plugin, and a native plugin is another `.so` in the bundle. Every `.so` in the bundle goes
  through `dpkg-shlibdeps` and the rpm scanner and comes out as a package dependency, which is
  the chain the packaging requirement was about — met and retired — and the most delicate part of shipping this.
  `dart:ffi` is in the SDK and costs the packaging nothing.
- **Nothing forks.** The obvious shape is `forkpty` and then `exec` in the child — and the child
  returns into the Dart runtime, in a process whose other threads no longer exist. `posix_spawn`
  with `POSIX_SPAWN_SETSID` does both inside libc, and the child takes the terminal by opening it
  as a session leader, so no Dart code ever runs in a forked process.
- **A blocking `read` needs somewhere to block.** `dart:io` cannot wrap a descriptor it did not
  create, so an isolate sits in `read(2)` and posts what it gets. It reaps the child too, so a
  session that ends leaves no zombie.
- **The terminal holds the frame's keyboard for what is open**, rather than the frame holding it.
  Every other thing that opens over the frame is read rather than typed into, so the frame keeping
  the keyboard costs them nothing; a terminal is the opposite. With the frame holding it `Escape`
  closed the pane and never reached the far end, which would have made `vim` unusable inside a
  session.
- **What cannot be faked is tested against the kernel.** `test/app/pty_test.dart` runs `stty size`
  in a pty and reads the answer back, which proves the controlling terminal and the window size in
  one line. Everything above the byte channel is proven through a seam, on the fake clock, like
  the rest of the interface.

**Going back in a task's output.** The task's tmux keeps the output and draws it, so the wheel and the page keys are its
own, and the window sees to three things around it:

- **A trackpad's gesture counts as the wheel, every pixel of it** (`TrackpadAsWheel`). macOS hands on the scrolling of a
  trackpad, a fine wheel and some remote desktops as a gesture, and a scroll view takes one only once it is longer than
  18 pixels, so a wheel whose every notch is a short gesture scrolled nothing.
- ***Earlier output* takes the terminal's place, never a part of it**, and only its button opens it: opening a task shows
  its terminal. *Back to the terminal* and Escape lead back. The terminal goes on underneath at its size, and no key
  typed meanwhile reaches it. It shows what the task's tmux keeps, as it was drawn; the machine's recording, which holds
  what the programs wrote rather than what was seen, is read once the reader reaches the oldest of those lines, for what
  lies before them. An agent that draws its whole screen anew keeps its older output itself, and the reader is sent to
  the wheel in the terminal for it.
- **The line under the terminal names Shift+PgUp**, which every task's tmux takes; PgUp alone goes back only in a task
  whose image binds it, which the window cannot see.

**The text of a terminal has a size of its own** (`LookSettings.terminalText`), one for every terminal a person works in:
a task's on *Work* and in the side panel, its *Earlier output*, and a machine's console. `TerminalTextSize` hands it down
from the window's root, and the zoom multiplies it like everything else; the small terminals in dialogs and wizards keep
theirs. The two buttons stand in the window's own area right above the terminal, at the right end of the line there, never
on its surface: the program owns every cell of it. A press gives the keyboard back, and the machine is told the new
columns and rows as after any resize. In *Earlier output* the line in the middle of the view is brought back there after
the lines broke anew; at the newest line the view stays at the newest line. What was selected there is let go.

**Links take no height from the terminal.** What a task's program marked as links stands behind *Links (n)* at the end of
the line under the terminal, in a list with the addresses in full, the newest first, each to open or to copy. Only a
login's own page is a button in sight. The terminal keeps no link with its cells, so a click on the words opens nothing.

## The view of a task's screen

A task may have a screen of its own, which the machine says with `Task.view`. *View* in its row's menu, or on the page
of its console, opens it in TigerVNC, a program of its own: the window draws nothing of it and installs nothing.

- **The way.** The window runs `porelo task view <task> --stdio`, over ssh or `wsl.exe` where the machine is another one,
  and hands its input and output to the viewer through one connection. The first one the viewer makes is taken, no second.
- **The way in is the person's alone.** On Linux and macOS it is a socket in a folder only this account may enter. On
  Windows the viewer takes none, so it is a port of the loopback, open until the viewer has connected; the window asks
  Windows which process holds the other end and takes the viewer's alone.
- **What ends one part ends all.** The viewer closed, the command ended, *Close the view* or the window left: the
  viewer, the command and the folder go together. A killed window ends them too: its ends of the pipes and the socket
  close, which both take as their end, and on Windows both run in a job that ends with it. On Linux and macOS a window
  killed before the viewer connected leaves the empty folder of its socket.
- **A view that ended before the first byte says why**: the last 8 lines the command wrote, at most 400 characters,
  without control characters. What a login printed before the command is left out; where ssh itself failed, its words
  are shown.
- **Over ssh a view has a connection of its own**, but for a host card's machine and a Lima VM, which are reached only
  over the connection the window keeps for them.

**What the viewer is trusted with.** It is a foreign program that reads data made by code nobody reviewed yet: a fault in
it is a way from a task to this computer's account. So it is to be kept up to date, by the system's own updates. The
window starts it without the clipboard in both directions, without a password and without its own offer to connect again;
what the person sets in the viewer by hand is theirs.

**What is seen there is working state**, not what passed the gate. The viewer cannot say so, so the window alone does, in
the task's row for as long as the machine says that the view is open.

## Testing

Tests are written as Gherkin `.feature` files and run as ordinary Flutter widget tests, via
**[`bdd_widget_test`](https://pub.dev/packages/bdd_widget_test)**, which generates the tests from
the features.

- **Why that one, measured rather than assumed.** It is the only live option in this space:
  `sdk: ^3.7.0`, 63k downloads, 181 likes — against `flutter_gherkin` (declares `sdk: <3.0.0`,
  changelog ends May 2021, pins `gherkin ^2.0.2` while that is at 3.1.0, drags in the legacy
  `flutter_driver` stack), the `gherkin` package itself (`sdk: <3.0.0`, changelog ends July
  2022), and `bdd_flutter` (41 downloads).
- **It generates real tests, which is the whole point.** A feature becomes a `group` and each
  scenario a `testWidgets`. Every other Gherkin option for Dart is a *parallel runner* with its
  own reporters — `flutter_gherkin` contains no `testWidgets` and no `group` anywhere — so its
  scenarios never become `package:test` events, never reach JUnit XML, and never appear
  individually on a build server. That single fact decided this.
- **Results on the build server:** `tool/test_report.dart` reads `flutter test --machine` once and
  writes the HTML page, JUnit XML grouped by feature, a table on the run's summary page, and an
  `::error` on the line of each failing scenario. Why each is shaped that way is in
  [AGENTS.md](https://github.com/porelo-ai/porelo-frontend/blob/main/AGENTS.md), under *What the build reports*.
- **The `Feature` line says what the file tests**, in one short sentence of 70 characters at most.
  It is the group name in every report, so a reworded scenario never moves a row.
- **Steps are shared by name.** `Given the app is running` resolves to
  `test/features/step/the_app_is_running.dart` across every feature that uses it, and the generator
  scaffolds the file the first time. So step wording *is* the API: phrase a step the way you
  want to reuse it, and vary the data rather than the sentence.
- **Names are checked, not maintained.** `test/repo/features_named_test.dart` holds every `Feature`
  line to one short sentence, unique, with no requirement id in it, and `test/repo/docs_test.dart`
  holds these documents to files that exist. A table nobody checks is a table that lies.

A green row is not completeness: a feature with one shallow scenario shows as green as one
with twelve. Only reading the scenarios fixes that, and no framework changes it.

**Generated tests are committed**, formatted as the rest, and the build runs `build_runner` and
`dart format` over them and fails on a diff. Left
out, a build that did not generate them would find no tests and report green; committed and
checked, they cannot drift or silently vanish.

### How it is laid out, as measured

- **`test/features/*.feature`**, with step definitions in **`test/features/step/`** — beside the
  feature, not in `test/step/`. The generator scaffolds a stub there the first time it meets a
  step, referencing `MyApp`; replace it. A stub left unreplaced fails to compile, which is the
  right way round.
- **Generated tests land beside their feature** as `<name>_test.dart`.
- `dart run build_runner build && dart format test/features integration_test` after adding or
  editing a feature: the generator writes its own layout, which the format check refuses. Its
  `--delete-conflicting-outputs` flag has been removed and is silently ignored.
- `avoid_print` is disabled per-file in the command-line tools under `tool/` (`contract.dart`,
  `mock_daemon.dart`, `test_report.dart`): printing is their output. Two lines in `lib/` carry an
  `ignore` of their own. Every exception stands at the line it excuses.

### A move rehearsed in the window

`tool/rehearse_window.sh` drives the main scenarios of a move through the real window, unattended,
against a rented host that is already set up, acting as one test person; the scenarios are
`integration_test/rehearsing_a_move.feature`, and each step checks on the host itself, over the
contract or `porelo build status`, what the window made happen.

- **The window runs in a local VM with no desktop**, under `xvfb-run`, so no window, notification
  or keyboard focus reaches a person's display. `check` names what the VM lacks and the line that
  installs it; `run` copies HEAD there, fetches the pinned Flutter against its published digest,
  trusts only the host key it is given, and forwards the test person's ssh agent for the run alone.
  The key never enters the VM, and no token reaches a command line, a log or the report.
- **The report** is `scenarios.txt`, one `OK`, `FAIL` or `SKIPPED <name>: <why>` line per scenario
  from `tool/test_report.dart --lines=`, beside the HTML and JUnit report and a picture of the
  window for every failed scenario (`pictures/<scenario>.png`, drawn from the window's own root
  layer). The run exits 0 only where no scenario failed and one ran; the window's part stops after
  `--budget-minutes`.
- **The host's key** shown on the host's page is compared with the one read from the server as
  root; a mismatch fails the run.
- **An agent's sign-in** is driven up to its terminal showing the provider's link; the browser login
  is not driven, and the report says so. A host where the agent is signed in skips it.
- **Not driven:** a grant under *Needs you*, which the run cannot bring about, *Take Porelo off*,
  which would remove Porelo from the rented host, and the gathered push to central, which waits on
  the host taking the central token from the person's vault; each is named in the report as not run.

### An idea walked in the window

`tool/walk_idea.sh` walks a real idea through the real window to its story Finished, in a local VM under `xvfb-run`
against that VM's own `porelo` and a given planner; the steps are `integration_test/walking_an_idea.feature`, and each
reads its effect on the board, in the repositories and on the forge, never in what the window says of itself. A run
works in repositories of the test organization made for its story, deleted whole when it ends; a red step keeps them,
and the VM's state, for `resume` or `clean`. The script's head says what each command takes and needs.

A test with a file `tool/simulated-model/<test>.answers.yml` runs its real agents against a simulated model instead of a
provider: `porelo-adapters`' test program answers from that file, runs where the script runs and is reached from the VM
through an ssh tunnel, where Porelo takes it for the provider `anthropic`. The run gets no provider's key. The first
request without an answer ends the window's part at once. The report names that request, lists the answers given in
`model/requests.txt`, equal in two runs of the same course, and holds each task's `vault.log` and `resolver.log`; a run
whose tasks reached a real provider is red. What the account had of the two files the run replaces is put back on every
ending.

### Each machine planning its own projects

`tool/walk_each_machine.sh` walks `integration_test/each_machine_plans_its_own_projects.feature` through the real
window on three test machines: a laptop where the window runs headless with its own planner, a host that
`porelo-host` set up with the planner as the test person's service, and a third machine that is watched and runs no
planner. A run reverts the three to their clean snapshot (unless `--no-revert`), copies HEAD to the laptop, and plays
the scenario in two runs of the window. Between them the window closes and the laptop stops while the host is
probed, read-only, to show its work goes on and waits at the gate for the person. Then the laptop starts again, the
window approves that work, and the host reboots under a task that is running.

- **The steps read what a person reads in the window**, and where the window cannot show it, the driver's probes
  read the host itself over `porelo task list` and `porelo task status --json`: the work done while the laptop was
  stopped, the readers after the approval, the held starts and the work after Go on. A look at the host that fails
  never reads as no task. Only the driver stops, starts, reboots or reverts a machine, through one program of the test
  machines, and only when a step asks for it; whatever ends a run starts again a laptop or a planner it stopped.
- **No secret reaches a command line, a log or the report.** The laptop's vault is made anew each run, with a
  passphrase the run holds only in memory and hands over on standard input. The host's passphrase is taken out of
  the environment before any other program starts. The host is reached through an ssh agent the caller starts for
  the walk alone; the driver forwards it to the laptop for the window's runs, so the key itself never leaves the
  calling computer.
- **The report** is `steps.txt`, one `OK`, `FAIL` or `SKIPPED` line per scenario line, beside pictures of the
  window, the probes' JSON and each run's output; the walk exits 0 only where no line of either run failed. `--red`
  plays a run that must fail at a named line; `prewalk` plays a range of lines on the machines as they stand.
- **`--hold`** keeps a walk on a line that failed: the driver touches no machine and waits, with what it holds in
  memory, until a `go-on` file appears in the report folder (`ship` in it copies HEAD to the laptop first), then
  starts the window again from that line. The line stays in `steps.txt` as `HELD`, and a walk that held exits 2: it
  is no clean run.

## The mock backend

A mock daemon — a small Dart program binding a real unix socket and serving the contracts over HTTP. The
app's own client runs against it unchanged, because the socket path is the only thing that
differs. That is the same property that makes a remote backend work, so the mock costs nothing
extra to reach.

It lives in `packages/porelo_mock`, a Dart package without Flutter that the app takes only as a dev
dependency: the shipped app never carries it, and `tool/mock_daemon.dart` and the tests import it.

**It is permanent, not scaffolding until the backend is ready.** It produces states a real
daemon cannot be made to produce on demand, and those are the hard requirements:

- `MethodNotFound`, to prove per-feature degradation against an older backend. A real daemon
  always has all its methods, so this rule is otherwise unenforceable.
- An unrecognized `Outcome` value, to prove the tolerance rule. A real daemon only ever sends
  values it knows — and a generated Dart enum with no fallback case is exactly how this breaks.
- `Info` naming no `TaskControl`, to prove the client says so instead of calling into it.
- A stream cut mid-flight, for the requirement that tunnel loss reads as disconnection and never
  as an empty fleet.
- `HOLDS_WORK` on demand, without contriving a task that genuinely holds unpushed commits.
- A clearance prompt with a live deadline.

It also means the test suite needs no podman, no containers and no Linux host with a runtime —
so it runs on any hosted runner.

- **Scenarios are named for the situation, not the requirement** — `holds-work`, not
  `f09-case-2`. A finished requirement is deleted; the situation and the test guarding it
  outlive it.
- **Events are driven by the test, never by wall clock.** Otherwise stream tests are flaky, and
  flaky tests get deleted.
- **Drift is caught against a real daemon**: `test/client/live_daemon_test.dart` runs this client
  against a running `porelod` and is skipped where none is; no CI job starts one yet. The mock
  proves the client handles what it is sent; that test proves the contract is what we think it is.
  Neither substitutes for the other, and a drifted mock is worse than no mock.
- **Watch the socket path length.** Unix paths are limited to about 108 bytes on Linux and
  temporary directories in test harnesses get long enough to hit it.

## Packaging

On Linux, delivered as a `.deb` and an `.rpm`, from the same repository as the `porelo` package —
The packaging requirement is met and retired; this is what it is made of.

- **Output:** `flutter build linux --release` produces a bundle directory — the binary,
  `lib/libapp.so`, `lib/libflutter_linux_gtk.so`, `data/`. Measured at 22 MB and 11 s. The
  package installs that directory, a launcher on the path, a `.desktop` entry and an icon.
- **Dependencies:** derived, never listed. The shipped `.so` resolves the system GTK3 stack, and
  `dpkg-shlibdeps` and rpm's ELF scanner both work that out themselves. A hand-written list is a
  list that goes stale between Flutter releases.
- **Tool:** [nfpm](https://nfpm.goreleaser.com/) — one static binary, one YAML, both formats.
  **Not `rpm-maven-plugin` and jdeb**, which is what the backend uses: those plugins need
  `rpmbuild` on a Debian runner, where nfpm writes both formats from one binary. What matches the
  rest of Porelo is the package a person installs, not the tool that wrote it; that Maven runs the
  build here is no reason to change it.
- **Relationship to the backend:** `Recommends: porelo`, not `Depends:`. An interface talking to
  a remote daemon over SSH is useful with no local backend, and a hard dependency would be wrong
  for that. `porelo-client`, a small package without a daemon, is required: the window asks it for
  the organization and the person's identity. `tool/package.sh` adds it with its lowest version to
  the derived dependencies of both formats.
- **The Windows app carries `porelo-client` and the forge adapters** beside its program.
  `tool/client_parts.sh` takes the newest build of the channel by the version and SHA-256 its
  `latest.json` names, a release only a released one, and `tool/windows-prepare.ps1` checks the
  bytes again and has each program below `adapters` describe itself; where none is there or one
  does not answer, nothing is packed. The licenses of each go to `licenses/<product>`, and an
  archive without them stops the build, on Windows and on the Mac alike.
- **Where it is published:** into the same Artifactory repository as `porelo` and the agent
  packages. A dependency between packages does not resolve when they are split across configured
  sources — this is recorded in the backend's own notes and applies here unchanged. Each package,
  Windows archive and standalone `porelo-host` binary is uploaded to Artifactory by `curl` with its
  SHA-1 and SHA-256 checksums and the token passed on standard input, with no client downloaded in
  the job that holds the token.
- **A release whose upload broke off** is finished by *Re-run failed jobs* of the same run on GitHub: `porelo-release
  artifactory left` names the files not published yet, and only those are uploaded. *Re-run all jobs* builds other
  packages and is refused, since a published file is never replaced; so is a version published whole.
- **Build machine:** Ubuntu, never Fedora, because the bundle links glibc dynamically — the
  backend's own rule. Flutter adds one the CLI never had: the bundle links the GTK3 stack too,
  so the build machine's GTK is the oldest GTK the package can run against, and the build runs on
  the oldest distribution that must be supported. That is `ubuntu-22.04`: measured,
  its packages install on every system Porelo supports. The workflow proves that on each build for Ubuntu
  26.04, Debian 13, Fedora 43 and Fedora 44, in images pinned by digest; for RHEL 10 it was measured on
  AlmaLinux 10 alone, and no build repeats it.
- **The C library floor:** both packages declare the oldest glibc they need, the `.deb` as
  `libc6 (>= …)` from `dpkg-shlibdeps`, the `.rpm` as `libc.so.6(GLIBC_…)(64bit)`. `tool/package.sh`
  holds it with `porelo-release`'s `check-linkage --declared-only`, as Porelo's own packages hold
  theirs: no object may need a newer glibc symbol than declared, and the floor may not rise above
  Debian 13's glibc 2.41.
- **Architecture:** Flutter has no cross-compile for Linux desktop. Every architecture shipped
  needs a builder of that architecture.
- **Third-party notices:** `tool/package.sh` unpacks the bundle's gzip `NOTICES.Z` into one plain
  `THIRD-PARTY-NOTICES`, installed to `/usr/share/doc/porelo-frontend/` and named in the deb's `copyright`, and as a
  second license file under `/usr/share/licenses/porelo-frontend/` for the rpm, since Fedora has no shared license
  directory; a `NOTICES.Z` that is not gzip, not UTF-8 or empty stops the packaging.

### The packaged collection

- **The collection a package carries** follows its channel: a release build carries porelo-host's pinned release
  collection and refuses a snapshot one; a snapshot build reads porelo-host's rolling `snapshot` pre-release's
  `latest.json` once, checks its version, file and digest, fetches that file as strictly as a release, and compiles the
  three into its `porelo-host`, whose `--collection-info` names them.
- `tool/host_collection.sh` makes the choice for the Linux job, the Windows job and the Windows trial.
- The collection is installed 0644, so the window, running as the person, reads the check it holds, and a collection
  missing, unreadable or not the pinned one is said as which.

### Host installation channel

- **The channel a host installs from** follows the `porelo-host` that prepares it: only a plain
  `<major>.<minor>.<patch>`, compiled in from a tag, installs from `releases`; a snapshot, a pre-release or a build
  with no version installs from `snapshots`, and `--distribution` wins. A window run from source passes
  `--distribution snapshots`, since the `porelo-host` it calls is the installed one, of whatever channel.

### Where it lives

**`lib/` at the root, one package named `porelo_frontend`**, organization `org.fuin`, Linux,
Windows and macOS the enabled platforms. A `packages/` split pays for itself only once something is shared, and nothing
is; a second consumer of the client code is what would change that.

## Projects on prepared hosts

### Verified state

- Host and project actions consume Core's verified person, host and admission state.
- No wizard asks for host values, project signing keys, laptop keys or host secrets.

### Organization creation checks

- *What does creating it need?*, in the dialog of creating, shows Core's own check of founding at the typed address
  (`porelo org create <address> --check`), each need in Core's words with its next step.
- It is asked on a press, not while typing, as asking may reach the forge, and it never holds *Create it* back but for
  the adapter below: Core's own creating refuses what it must. *Create it* asks it too, before a token is handed over.
- Where several installed adapters fit the forge's address, the dialogs of creating and choosing ask which one serves
  it, with none chosen beforehand, and pass it on as `--forge-adapter`. The names come from the check or from the
  refusal `several-forge-adapters`. The window keeps no choice: Porelo writes it with the organization.

### Trusting the forge host key

- A read of the organization that meets an unknown SSH host key of its forge asks the person in the window: the keys
  Core offers (`porelo credentials trust-host <host>`) are shown, to be compared with what the forge publishes; only the
  one the person chooses is recorded, and the read is asked once more.
- A read nobody asked for, such as a timer's, never asks: it says the key was not trusted, and *Refresh* asks again.

### Host membership and connection files

- A host carries a project whole or by some of its repositories, so one project may be on several hosts. A repository is
  on one host at most, and a project carried whole keeps its repositories off every other host.
- A Machine Admin decides which projects and repositories a host carries, never which persons. A host that carries a
  project, whole or in part, gives an account to every member of the whole project. Left out is a member who is locked
  in it, and one whose card is not trusted, is revoked or has expired.
- A host's *Projects* page offers its Machine Admin *Put a project on it…*: a choice of the organization's projects that
  have a Git repository and that no machine carries whole, with those whose placing waits on this host, then the same
  dialog, signed change and following as from the project's own page, with the page's machine chosen and no other
  offered. Nobody else sees it, and it is not shown where the organization is not read. It stands in the page's head, so
  a host that does not answer offers it too.
- *Connect* makes one connection per host, whatever number of projects it carries, from the address, port and host key
  in the organization.
- A server that answers with another host key than its card names is not tried again by itself: only *Connect*, a plain
  button then, starts another ssh. Any other lost connection is raised again.
- What it writes keeps its place and its form: `frontend.json`'s `machines` with each machine's `host`,
  and `porelo/ssh/<host>.conf` and `<host>.known_hosts` beside it, `<host>` being one lowercase DNS label whatever the
  address.

### Host addresses and limits

- A card may name a host name, an IPv4 or an IPv6 address.
- Two limits stand: a server with no IPv4 default route cannot be prepared, as the host's own play stops, and on Linux
  the host vault is not opened from here for a card on another port or at an IPv6 address, as `porelo host unlock` takes
  neither, which the interface says in words; on Windows the window opens it itself, over the card's port.
- A whole preparation given by name, and any run over a real IPv6 network, have not been tried.

### Releasing approved commits to central

- *Bring it to central…*, on a project's page on a host that carries it, is the one way the window releases that host's
  approved main to the central forge: through the machine's own `PushToCentral`, after the person agreed to the commits
  it names.
- The host refuses what a person's role does not allow, and the page says it in the machine's words.

### Work on several repositories

- A task's page shows one row for each repository it works on. Work waiting at the gate leads the row, and the push
  before it stands only as the last release, so an old push is never read as the work that waits.
- Nothing is approved from that page: a repository that did not get the work offers the review, where the person reads
  what goes out. The review keeps what each repository got for the machine, project, push, commit and branch it was
  approved with, and shows it only while those are the ones on screen.
- Every word of the machine's is cleaned where it is worded (`saidShown`), so the page, the status line and the
  window's log show the same text: addresses without user information, query and fragment, unsafe characters written
  out, at most 300 characters.

### Forge forwarding

- *Open its forge*, on a connected host's row and machine page, opens the host's forge through the window's forward at
  `http://<host>.localhost:<port>/`, or `http://127.0.0.1:<port>/` where this computer has no IPv6 loopback.

- On Linux no ssh binds a TCP port of this computer: a card's forge web, Git and homeserver forwards, the homeserver of
  a machine whose chat was opened and a sign-in's redirect each go to a Unix socket of the person's own, and the window
  holds the loopback port itself (`PersonOnlyRelay`).
- It relays a connection only when `/proc/net/tcp` or `tcp6` names this account's uid as the owner of its other end, and
  closes any other before reading from it; every byte passes as it came.
- On Windows a card's ports and a sign-in's forward are still reached by every local account of this computer.

### Central forge status

- A project's row says how its machine's approved commits stand with the central forge, as the person's own daemon on
  the host lists it in `Projects` (each carried repository's `central`, `ahead` and `aheadMeasured`), asked over the
  person's connection once it is up: so many waiting, up to date, the forge moved on, or that it cannot say, which never
  reads as up to date; ahead by a count nobody gave cannot say either.
- The answer can be five minutes old and says when it was read.
- The row only says it: the work is brought there from the project's page on that host.

### Machine setup authorization

- *Set up a machine…* opens the wizard *Add a machine* for a server of the organization, for a person the organization
  names as a Machine Admin of that very machine, judged on what `porelo org --json` answers, read again before anything
  happens; a `stale` answer prepares nothing.

#### Setup prerequisites and host key

A server of the organization is prepared only once each of these holds:

1. An address answering SSH.
2. A key this computer trusts already, or one compared on the server at the step *Its login*.
3. A root login that answers with the card key.

- It names the person's own key in the line that lets them in as root, run in a terminal on the server that trusts only
  the compared key; an address the person's `known_hosts` holds with another key is said so, and that key goes only once
  the new one is compared.
- A key that changed between comparing and *Prepare* starts nothing and returns to the key's page.

#### Machine file and root access

- Before `up` starts, the interface writes the machine file whose `organization` part the host reads: the organization's
  `settings`, the central forge's lines from the person's own `known_hosts` (first use is not trusted, so none stops
  here) and a `login key` pin from every row of `hosts[].admins`, backup keys included; a row with no key refuses the
  whole pin.
- *Run the line* runs that line from here instead, only at the person's press: over ssh as the first login, trusting
  only the compared key, never waiting for input, each `sudo` as `sudo -n`; root's login is tried right after, and where
  `sudo` wants a password the terminal on the server is the way.

#### Wizard and run lifecycle

- The wizard opens at the click and does that read inside it, its first *Next* unavailable until the answer and a
  refusal shown there.
- A run belongs to the window, not to its dialog: the dialog says at once what runs and that it can take minutes, closes
  while the run goes on, and the machine's row opens the protocol again.
- No role is given at the interface's start: what a person is offered follows from the organization's answer alone, and
  *Set up a machine…* shows for an Organization Admin, a Machine Admin, or a person who reads no organization yet.
- Over ssh only the card's key is offered, so that more than six keys in the agent do not stop `up` at sshd's limit.

#### Setup result and token sources

- When `up` reports the host, its real address, ssh port, host key and service ports go on its card by `porelo org host
  change`, the machine is added and followed.
- The token is a step of its own, on the wizard's last page or behind *Give it your token…* on the machine's row: it
  names each source it asked, this computer's Porelo-Vault (the organization owner's admin token it declares, `git:admin`),
  the secrets file and the admin token typed in a terminal here, with what each answered, and a source that could not be
  asked is said as that, never as holding none. The wizard says only the token, where the vault or the secrets file holds
  one. A sign-in's token under *Central forges* is never offered: it cannot add the
  machine's read keys, which needs Administration.
- The secrets file and the typed token are asked for by `porelo-host give-token` in a terminal of the window, the same on
  Linux, Windows and macOS. Its command line holds public values only; the master password and the token go to
  `keepassxc-cli` and `ssh` on their standard input alone, and the token is cut out of what the host prints. The window
  opens that terminal with its echo off, so that nothing typed before the program runs is shown.
- `keepassxc-cli` is taken from one place on each system, never from `PATH`: `/usr/bin` on Linux,
  `/Applications/KeePassXC.app/Contents/MacOS` on macOS, `KeePassXC` in the program folder Windows names. Before a password is
  asked, each step to it is looked at, and a link or a step others may write is refused.

### Central forges

- **Everything shown of a forge comes from a machine's Porelo.** The list joins, by address, the forges the watched
  machines' adapters serve with those the person holds an account of on the machine shown. A forge's name is the one Porelo
  gives, and its address where it gives none.
- **A forge is one entry over https and over ssh**, with every key and token of the person under it. A key's address joins
  the forge at its host that has no port, else the only one there; where several stand there with ports of their own,
  nothing says which it is of, and it stays an entry of its own.
- **The table says what the forge offers and what each credential's kind can be used for** (*Git*, *Pull requests*,
  *Builds*, *Issues*), as the machine's adapters describe their services. What a very key or token is allowed to do only
  its forge knows, and the page says so.
- **A forge's page belongs to one machine**, the one shown where it serves the forge, else the first its row names. Its
  repositories, the sign-in, *Work on it* and *Changes waiting* all go to that machine. While it is not reached, the page
  shows no repository and says why; a list that broke off is said to be partial, and a refused one with its reason.
- *Connect a forge…* and *Sign in on …* run in a terminal on that machine: the forge's sign-in where its adapter serves it,
  else Porelo's own prompt for a typed token. No token passes through the window. Removing an account stands on the
  machine's credentials page.
- **A waiting change to a project's own files is taken by the Porelo on this computer** (`WaitingChanges`): the dialog
  shows what it says the merge would be, the diff whole, and the keys it can sign with, and *Take it, signed* has it make and
  push the merge. While the key waits for its person the dialog stays. An answer that is lost is said as perhaps pushed,
  and the machine is asked whether the change landed before anything is read again; no merge is made a second time.
- Where no Porelo here can sign, the dialog gives the steps with git, each value quoted for a POSIX shell, and the person
  says when it is pushed.

### Taking Porelo off

- Should `up` stop, or the card be refused, nothing is taken off unasked: the server stays as it is, and that is said
  in words.
- *Take Porelo off this machine* stands among the dangerous actions of every machine, whichever way it was added. Where
  the window has no way to run a command as root there, it stands with its reason and is off.
- The machine says what it means, by one run of its own setup script as root: what is only there and blocks it, what is
  lost, what goes, what stays and what can be undone. The window puts that into words, shows a kind it does not know by
  its name, and does nothing on an answer it cannot read.
- It then runs with the digest of exactly the answer that was shown. Where the machine changed since, nothing runs, and
  the new answer is shown and decided on again.
- While it runs, the window lets go of the machine and of its other rows that go with it: it asks them nothing, says
  *Porelo is being taken off*, and counts none of them under *Needs you*. Once it stopped, it connects to them again.
- Where further accounts there use Porelo, it is taken off them one by one first, each with only its own row in this
  window, and the machine goes with the last one. The firewall and SSH are undone only with the whole machine.
- A server's identity is named among what is lost where neither this computer's Porelo-Vault nor KeePassXC keeps it, or
  where the vault does not say whether it does.
- Sudo's password goes to the machine on standard input alone and is kept nowhere.
- *Remove it from the lists only* is offered for a server where the machine cannot be asked or something blocks it. It
  runs no command there: this window forgets it and the organization's list drops it, and the words say that Porelo, the
  accounts and all work stay. It is refused while a setup of the machine still runs on this computer.
- Once Porelo is off, the window removes the machine from its own list and the organization's; a refusal, or no answer
  within two minutes, is said in the dialog, and the row keeps *Remove the machine…*.

#### Transport and terminal paths

- SSH forwarding and unlock integration belong to the shared host transport.
- Provider sign-ins and the local vault keep their own terminal paths.

### First-token wait state

- **A host's wait for its first token is one word per host, true to the machine.**
- It comes from what the host said as root (`org status`, asked once per connection, on *Refresh* and after a token
  given here), from what the last *Connect* heard, and from a setup that just prepared the host; a failed read or a lost
  connection keeps it.
- The machine's own Porelo, whose `Projects` answer is read on every push of its work, on the quiet refresh and on
  *Refresh*, has the last word: its `hostState` replaces a kept word that says otherwise, though never by `cannot-say`.
- `HostConnections.heard` does that reconciling for every page that shows the wait, with the list of the one machine
  whose card is the organization's machine under this person's login.
- A wait is kept only for the machine the organization names now, by address, port and host key, and only for its
  Machine Admin; a token given logs in as root once, however many pages listen.

### Actions while setup runs

- While a machine's setup runs, its row offers the protocol alone, as its button does; the removals, which would race
  the setup, come back once it ended or failed.
- A wizard step whose work goes on after the wizard leaves without asking, and offers no *Back* while its action runs.
- Until the run's first line comes, the protocol says *Waiting for the first line*.
- A start whose caller has just read the organization starts `up` without reading it again.

### SSH Console

- **A machine's SSH Console** is a section of every machine reached over ssh: *Open the SSH console* runs `ssh <the
  machine's own options> -t <host>` on this computer's pseudoterminal, in the page, sized to it, ended by *Close the
  console* or by leaving the page.
- Its options are those every other command to the machine uses, never a key file or a password; a machine the window
  cannot reach as it should stands gray with why.
- A person the organization's card lists among the machine's admins also sees *My account* / *root*, and root logs in as
  `root@<host>` with the same options (on Linux over a connection of its own, not the card's shared master).

### Credentials

- **One page shows what a machine's work signs in with**: *Vault*, what its vault keeps, and *Outside the vault*, what
  lies in a file, the ssh agent or a variable; *Destinations* below. The vault has no page of its own; a place saved on it
  opens this page. Its bar opens and locks it, counts its entries as the machine's page does, and unfolds the devices that
  open it and, on this computer, the hosts whose identity it keeps.
- **The vault and the records come from one call, and the newest answer is shown in both** (`StoreAnswers`): an older one
  that comes late, or its failure, is dropped, else a secret that is there would read as missing.
- An entry reads *missing* only while the vault is open; a locked one does not say. A sign-in the machine renews with its
  next use is never called ended.
- ***Remove…* takes a credential away whole**: `CredentialForget`, then `CredentialRemove` for its secret. The machine is
  read again right before, and nothing goes where the vault is locked or the credential changed. A secret that stayed
  behind is said to lie in the vault still and offered for deleting again, never said to be removed. A file, a variable
  and a key in the ssh agent stay the person's own.
- A dialog that runs a command in a terminal shows it folded behind *Show the command*, as a person would type it.

### Leftovers on a machine

- *Health* offers *Clean up…* at the check *leftovers* where the machine knows `Prune`. The question names what would go
  and what stays with its reason; only a yes removes, and the page then says what went, what stayed and what could not be
  looked at, naming what went without having been shown. Work nobody has looked at is never asked to go with it.

### Fields in a dialog

`FieldColumn` holds a form's fields and its introduction, `Space.fieldGroup` apart. A text that explains one field is that
field's `helperText`, or stands `Space.tight` under it in a `FieldGroup`; it never stands above the field.

### Agents & providers

*Install an agent…* installs one of Porelo's agents the machine does not list, by its package manager, with the line shown
before it runs: in a Lima VM and in WSL with nothing asked, elsewhere in a terminal, where `sudo` may ask. The machine is
asked first who the account is; one that is neither root nor in a group that may use `sudo` gets the line to pass on.
*New work* opens the same dialog where no agent is installed.

- Both groups are folded each time the page opens. A folded head says how many need the person: agents that are unusable,
  providers that are not authenticated. A filter opens the groups it hits and leaves them as they stood once it is
  cleared; what leads to an agent or a provider opens its group (`GroupOpener`), also where the machine answers later.
- A provider's row names each agent of the machine that holds an API key for it: *Import the API key … has on the host*.
  For an agent signed in with a subscription *Sign in to …* stands in its place and opens the sign-in dialog on that
  machine. An agent without a sign-in of its own gets no button, and neither stands where no agent holds anything or
  the machine has not said.
- *Import from this computer…* lets a person pick API keys alone, from this computer's vault and from the local agents.
  From the vault it lists the provider's API key once, however it was stored, by the provider's name; its length is said
  only where the vault says it. An entry under any other name is not listed, not even gray, since the vault does not say
  which provider it is for. A subscription the vault keeps for the provider is gray with its reason, in a row of its
  own beside the key. The reason points to the sign-in on the host only where an agent here uses that subscription and
  can sign in by itself. For an agent signed in here with one the dialog says that it stays on this computer.
  *Sign in to … on …* closes the dialog and opens the sign-in dialog on the host, where the host has that agent. A list
  of the agents' keys that was not read is said as that.

### Storing a host forge token

- **A host's forge token is stored by the host's own command.** Where the host's Porelo answers its pull requests with
  `MissingHostForgeToken`, the window runs the `storeCommand` it names on the machine over the card's login, once by
  itself and again on *Store my forge token on … now*; one run per machine, standard input closed, its output never
  read, logged or shown, only its exit code and the last line of its errors kept.
- The pull requests are then asked for again, and the machine's answer is the verdict.
- `vault-unreadable` opens the host's vault by Core's unlock over its connection.
- A forge that refuses the person token (`forge-token`) says to renew it on the host with `porelo host forge-token`;
  nothing is run, since the host names no command for it.
- Giving a machine its first token from the token page shows that the hand-over runs and asks the host after it; closing
  the page leaves it running, and the machine's row says whether it still waits.

### Refused pull requests and vault sign-in

- **A repository whose pull requests are refused** (`refused` beside a host's `pullRequests`: `forge-access`, `forge` or
  `not-carried`, with the forge's status and the path asked) is a row of its own in *Needs you*, saying which
  repository, the reason in words, the status and path and the machine's own words; the others' pull requests read on,
  and the refused repository's rows stay, marked out of date, until it answers again, also on a watch's first answer.
- An agent `SIGNED_IN` whose `foundVia` is `vault` reads on the start dialog as signed in through the Porelo-Vault.

### Starting work

- Work is started in the `Wizard`: *Machine & project*, *Repositories*, *The task*, *More options*, then *Check and
  start*, its review (`ReviewedStep`), where *Start it* stands. *The task* also leads to the review at once.
  Every new start opens on the first step, with what is known chosen already, such as a project's only repository.
  The `Wizard` is for new work alone.
- **A task that exists is taken up without the `Wizard` and without a dialog** (`StartRun.again`): *Start again* on the
  page of a finished run and *Start it again* in the menu of an unattended task send `Start` with its project, its name
  and its repository alone, on its own machine, so it goes on in its container, branch and session. The machine answers
  only once the run is over, so it is an operation and its run's page is shown. More to do is written to its agent
  before. A list says `RUNNING` of a run that has ended while its container is up, though `Start` runs its agent again:
  `whyNotStart` reads that case from the mode and the activity.
- **The page of a start shows how far it is** (`Operation.startsWork`, set by whoever starts a task and kept in the
  operation's record): one line for each step the machine reported with its mark, then *Starting the task* with the step
  that runs now over a bar, then the state of an unattended run, then *Show the output*, folded. An unattended start
  answers only once its agent's run is over, so the bar goes away as soon as the agent runs.
- **A step's mark never says more than is known**: a step left open by a start that ended is *not known*, and a state the
  window does not know stands beside the step by its name. A wait on `podman build` is the building of the image, so it
  is at work and not waiting.
- The output of a start opens at its newest line, in the lower half of the page, and scrolls by itself; it is open from
  the start where the start failed. Every other operation, a dry run among them, shows its output at once.
- **A step is gone to by its mark in the head**: back always, forward only where every answer before it holds, asked as
  *Next* asks it, its outside check included. The review has no *Change* of its own and names several repositories by
  their number alone, so that it stays whole on the screen; other wizards keep their *Change*.
- A chosen repository's field names its real branch: where no list said the default one, its branches are read as the
  repository is chosen. A default branch that cannot be read is said under the repository with its reason, holds
  nothing, and is read again as the field is opened. Its branches are searched in the field itself.
- **The first step is *Machine & project*** (`StartPlace`, `StartPlaceView`), two lists, and the project waits for the
  machine. A machine's second line says where it runs, and one that does not answer stands grey and cannot be chosen.
  Preset is only what the start was pressed on, the only machine there is, and the only project the machine offers,
  *Default* counted, also where its list comes later; one it only carries is not, since choosing it takes it there. What
  the window looked at before is never a choice. *Next* waits for both. Another machine keeps the project
  where it has it too, and the name, the prompt and the minutes stay whatever is changed; the form lives on one machine
  at a time, so what it read of the one before is let go.
- **A start in *Default* names its repository on *Repositories*** (`DefaultSources`): a checkout on the machine, one
  of the person's forges, one worked on before, or its address. Nothing is put into *Default* before *Next*, and what
  the form put in goes out again when it is left, when another repository or project is chosen, or when the start goes
  another way, unless the work started. It is taken out only while it is still the
  same repository; what could not be taken out is said. A checkout is entered by its path alone, never by its
  origin, since its approved work goes back into it; one without an origin starts as any other. The machine names
  the entry, and one it held already is chosen as it stands and stays when the form is left.
  Pressed on a repository, in its row on the *Default* page or on its forge's page, the step opens on *Worked on
  before* with that repository chosen, once and only while the person has chosen nothing; where it or its checkout is
  gone, nothing is chosen and the step says why.
- **What a project or repository may reach is shown for one agent** (`Egress`), since the grants are the agent's too:
  the one last worked with in the project on this machine, else the one the project names, else the first
  installed. It is told in the parts of `told_parts.dart`, by what each address is for; the machine's own words, paths and
  the names of its groups stand in the details alone. Without an answer no list is shown, as an empty one says that nothing is reachable.
- **Where a guarded task's work goes is said by the machine alone** (`WorkTarget`) and worded in one place
  (`TargetWords`): on *The task* and in the review of a start, on the gate's button, in its question and in its
  result. A target the machine did not name is said as such, never guessed. Where the target of the start's last
  question is another than the one on screen, the review stays open and says so.
- Work that goes into a checkout is put there under the branch the machine names, without a question for one: nothing
  is pushed, and the window says that the person pushes it from there. Only where that branch is checked out or holds
  other work is another one asked for.
- Each step says why it holds the start (`StartWork.repositoryProblem`, `taskProblem`), and `ready` is both being
  silent. What the machine lacks, refuses or could not say stands at the top of the task.
- **The press asks `CanStart` once more on the choices as they stand, and nothing starts on an earlier answer**: a
  refusal, a cost not shown before or no answer keeps the review open with the reason. A machine older than
  `CanStart` is started on without it.
- *Repositories* (`StartSourcesPanel`) offers in a project that project's repositories alone, without tabs: one of them
  starts as one repository, several start in a new checkout. In *Default* it chooses the way by its tabs, the first
  named after the machine.
- **A folder in the start is chosen in the window's own dialog, among the folders of the machine the work runs on**
  (`FolderChoice`, `choose_folder_dialog.dart`), the same on this computer, in a WSL distribution and on a host over
  SSH. It chooses a checkout, whose path, branch and origin the machine names, the folder a new checkout is made
  in, or the one given to the task. No desktop dialog opens for it and no git runs on the window's computer. What belongs to the window's computer,
  such as the clone a waiting push is fetched into, is still chosen with the desktop's dialog.
- The dialog reads only the folder it opens, shows the first page at once and the further ones as they come, and drops
  an answer for a folder already left. Where the machine does not answer, the list says so by its name and offers
  *Try again*; it never reads as a folder with nothing in it. A name is shown with its control characters written
  out and with nothing taken from it.
- **A folder of the machine is given to a task by one choice and one press** (`StartWork.giveHostFolder`,
  `acceptTheRisk`, `host_folder_parts.dart`), and nothing but the dialog and the press writes the folder and the
  acceptance in the window. The card under *More options* is there only where the machine named the function
  `HostDirectory`, and is open whenever a folder is given. The reminder stands in it and again on *Check and start*,
  where the button reads *Start it all the same*.
- **The acceptance is for one start**: the attempt that takes it uses it up, whether it starts, is held or fails, and
  without it nothing is sent. The folder comes back with *Try again*, the acceptance never. The folder belongs to the
  very connection it was chosen on: another machine, or one that took its place under the same name, is given none.
- ***Recreate* never loses the folder without a word**: its question shows the same reminder and its yes is the
  acceptance. The task is held where a machine that offers `HostDirectory` does not say its folder, and where one that
  does not offer it names one. After the yes, before the removal and before the start, the task listed must still have
  the folder shown.
- **The same dialog chooses the file that is downloaded out of a task** (`chooseAFileToTakeOut`), under a reminder that
  this is potentially insecure. Until *Download it all the same…* is pressed nothing but the list is asked for. It shows
  the first 10,000 entries of a folder and says where there are more; a typed path opens a folder and never chooses a
  file. What the machine refuses stands in the dialog, and another file can be chosen at once. Where the window is too
  low for a few rows of the list, the reminder scrolls with it and the buttons stay in sight.
- **A download belongs to the task and the machine it was begun on** (`TakingOut`, `FileDownload`), whichever is
  selected meanwhile, and ends where that machine is no longer watched or lists another task made under the name. One
  goes on at a time in the whole window, from the press on; the task's page shows how much of it is there. Then the
  desktop's save dialog and *Replace it?* follow, as for a building block. What came of it is said in the status line,
  and the window never opens the file.
- **Who chooses *Default* stays in *Default***: a checkout whose repository a project names starts there too, with
  Porelo's own settings, and nothing is asked about its `project.yml`. Only whether a new `porelo.yml` is written is
  asked, since its yes stays in *Default*. The window does not say that a project names such a repository.
- **The question before a first start is told in short parts** (`told_parts.dart`): an icon, a title and plain words,
  taken from the fields of the machine's answer and never read out of its raw text. What must be seen before an answer, an address
  only the checkout names or a tool that could not be set up, stands in the red warning at the top, never in a part that
  opens. With such an address *No* is highlighted and has the focus. The findings and the whole file open below.
- *The task* sums up the repositories in a card; they are changed on *Repositories* alone. *More options* lists no
  credential before *Add a credential* is pressed. The window keeps nothing of a start to start it again by.
- A start refused once the machine fetched its repositories (`SourcesRefused`, `CheckoutRefused`) opens the form again
  on *Repositories* with the same choices (`StartWork.openAgain`), and *Back* leads to its machine and project. The refusal holds until what it names is changed or tried again, since
  an answer that work can start does not know of it.
- A list the machine reads (`SearchedRows`) has one question out at a time: what is typed meanwhile is asked next from
  the same reading, and a page that failed keeps the rows and says how many are still missing.
- A start goes one way alone (`StartWay`): one repository, or several put together in a new checkout. Every change of
  the way, a repository, its branch or directory, the folder or the name drops what the machine said and asks anew, and
  an answer still out for the choices before is never taken.
- A start in one repository on this computer, or in a WSL distribution on it, shows the subtrees of its checkout under
  it (`CheckoutSubtrees`), a row for each directory, and a row that holds the start says why. They are read by the
  checkout's path as soon as it is chosen, before the machine has anything of it. Without any, nothing
  of them is said. *The task* repeats under its card only those whose source moved on, with the same press
  (`MovedSubtreesView`), and one whose pull did not end well.
- **Only the person makes a start from a checkout online**: guarded is chosen under the checkout, on *Repositories*,
  and for one worked on before that is a checkout. Online says the address the machine names before anything is made,
  and cannot be chosen where it names none. Another checkout, way, project or machine puts it back to guarded; a start
  opened again after a refusal keeps it. No other start offers the choice, and a task started again sends none, as the
  machine recorded it.
- For an online start the subtrees of the checkout are shown and their addresses confirmed on every machine, a server
  included, since each goes to its own repository.
- Where the work goes back into the checkout, its subtrees are shown but ask for nothing and hold nothing, since none
  of their repositories gets anything.
- An address the checkout suggests is named in its row and waits for *Confirm*; the row has a field only where no address
  is known or another is given. It is sent without a credential, but with the user an ssh address needs. Nothing is kept
  without the press, and one typed over the suggestion is kept without the suggestion's branch. `whyNotAnAddress` refuses a password, a query and a fragment before anything is sent.
- One thing at a time changes a checkout or what is kept of it, and *Repositories* waits for it. A pull goes on while
  another repository is chosen, and its connection is closed with the form, which asks before it is left.
- *Repositories* waits for the first reading of the subtrees. One that failed holds the start only where the machine
  named subtrees before; otherwise it is said, and the machine's own check decides.
- Leaving asks only about what the person gave (`StartWork.givenByThePerson`), never about what the machine's answers
  filled in.

### Names of tasks

- **A person reads a task's readable name everywhere** (`Task.shown`; `RunningStart.shown` for a start): its caption, else
  the machine's `display`, else its container's name, on one line of at most 200 characters with unseen characters
  written out. The name of a key certified ahead (`ahead-` and eight hexadecimal digits), alone or at the end of a
  container's name, says nothing to a person: with nothing else to show, the task is *Task without a name*.
- **The container's name is what the window works with**: calls, keys, callbacks, log lines and commands to copy take it,
  each with its own machine, so an action reaches the task it was pressed for where two read alike. It is shown as *Its
  name* in the details, where it differs, and in an unfolded row.
- **A name that comes alone is looked up, by what it is**: a container's by `FleetModel.shownOf`, a name within a project by
  `FleetModel.shownOfTask`, never by a caption. What is said after an action takes the name read before it, since the
  action may take the task off the list.
- *Sorted by name* sorts by the readable name, equal ones by machine and container.
- **A certificate that is meant to end** (`certificateMeantToEnd`) is announced by no line before its end, and after it
  only by *Its certificate has ended, so its commits and pushes are refused.*, since it is not certified again. The
  machine says so; the window never reads it from a name.

### Tasks with less protection

- **The mark is one sign, an amber shield, in two forms** (`lib/src/ui/protection_mark.dart`): with its sentences where a
  person decides about the task, and alone beside a name, with the sentences as its tooltip. It draws nothing for a task
  that is not weaker on a machine that lacks nothing.
- **A name carries the sign through one widget** (`lib/src/ui/protected_words.dart`), which follows the machine's list: a
  dialog that stays open gains the sign when its task is replaced by a weaker one.
- **What is not known counts as weaker**: a task the machine does not list, one whose runtime was not recorded, and one
  the machine leaves unsaid.
- **A record of the past keeps what was true then**: a push and a message say it themselves, and a question that ran out
  keeps it with the question in the settings file, since its task may be gone.
- **The notice before the first start under a weaker runtime** (`lib/src/ui/runtime_notice_view.dart`) stands above the
  button that starts, without a question of its own; only *Start again*, which has no dialog, gets one while it is due.

### Stopped messages

- The dialog names the agent, task, project and peer using the task list and agent inventory of the message's own
  machine. A task absent from that list keeps its raw name. Personal messages retain their own authorship, and a
  missing direction makes no claim that a message is outgoing. The dialog shares `ToldPart`, `ToldWarning`,
  `ToldBox` and `ToldDetail` with the question before a first start, at the same dialog width.
- The machine says why a message waits: a `cause`, and a list of findings, each with its name, one short sentence and
  an explanation. The window words none of it and never reads a cause or a finding out of the filter's raw answer. The
  sentences stand one below the other, an equal one once; without any the window says *Why it waits was not said.*
  *The full answer of the filter* shows each finding's name and explanation, and *Copy* takes the raw answer.
- `held_reason.dart` parses the cause without guessing: unrecognized and empty words stay unknown. Its pure
  presentation function combines cause, standing and direction. A filter refusal always has a red warning and
  highlights *Keep it refused*. A held message with cause `filter` highlights *Refuse it*: an arrival says
  *Why the filter stopped it*, and an outgoing message says *The filter warns about it*. Other held messages show
  the sentence as a plain line and highlight *Release it*. The highlighted answer is filled, stands on the right
  and receives Enter. The full filter answer, with *Copy*, and the machine record open separately below, both
  closed initially.
- Message parts remain whole, selectable, inert text, with invisible characters written out. Reading, leaving,
  retained reads and decisions keep their existing paths. A delivery failure stays open, saying nothing was sent
  with the machine's explanation when supplied. Refusing an incoming message tells only this task's agent, and
  the report says the sender is not told.
- Under *Needs you*, a message has one *Read it and decide* action, its writer and receiver, and the machine's
  sentences. A filter refusal or held filter arrival says *Stopped by the filter*; other rows keep their standing.
  The expanded detail names its machine and task, without previewing the message or repeating the action.

### Repeating setup

- **A ready server's *Run its setup again*** runs `up` once more in the interface's own run, with the arguments its
  setup was made with, so a stop in it is completed from *Needs you* and the server stays listed as ready.
- **The number of people the host is for is the one choice it can change.** The question before it shows the kept
  number, and an empty field leaves the number to the host. The answer is kept in the setup's record before `up`
  starts, so a retry and a later setup send it again; where it cannot be kept, nothing starts. A value that is no
  whole number above 0 leaves the question open.

### Collection integrity

- **The collection is taken only by its digest:** `up` refuses a tarball whose SHA-256 differs from the one it was
  given before anything is copied, and the host checks the copy again with `sha256sum -c` right before
  `ansible-galaxy collection install`, so only Porelo's own tarball reaches an installer that resolves member paths
  without following links.

### Projects without a Git repository

- **A project with no Git repository yet** is one whose `opened` is false in `porelo org --json`; an answer without the
  field, or a `stale` one, says nothing of a missing repository. Such a project is on no list of *My projects* or of a
  machine: it stands on the Organization page, where its named Project Admin creates the repository, also from a row of
  *Needs you* that only they get, and anyone else reads who it waits for.

### An organization's projects

- **Each project is one row**: its repositories, its people, the machines it is on and the person's role in it. *Only
  projects I am in* is on at first where the person is in any, and the line beside the title says how many of all are
  shown.
- **The numbers of repositories are read with `porelo org --repositories`** when the page is opened and on *Refresh*,
  since that asks each project's forge. A number that could not be read now stands with the time it was read and why it
  is not new; one never read says why, and is never shown as 0.
- **A project's page names for each repository the machines it is on**, or that it is on none yet: *this machine*
  first, where the person's own computer has it, then those the organization names, then the person's other machines the
  window is connected to. A machine that carries the whole project counts for each of its repositories.
- **A person who works in the project gets it on this machine from here**, on its page and in its row's menu, and on
  its page the repositories still missing. This machine reads the project anew (`Prepare` as a dry run, so no image is
  built) and its list afterwards says what came. A project is read whole, so one repository comes with every other one
  missing. A refusal stands with the machine's words, and nothing is offered on a machine of the organization, whose
  projects its Machine Admin puts there.
- **Every repository still missing here says *Getting it…* while the project is being gotten**, in its row's chip on
  the organization's page and in its state on the machine's page. A row that asked for it shows a refusal in red on a
  line below its words; the next getting clears it. A getting of the whole project keeps its refusal above the rows.
  A repository that came stands with its ordinary state. Gettings belong to their own machine and project.

### Project page reads

- **A project's page stands at once**, its head filled from what the organization's list holds, while `porelo project
  show` takes two to three seconds. Opened again, it shows the session's last read of the project at once, marked as
  read again, and offers no change while it shows it, since a change carries the revision of the read it was made on;
  a read again that fails keeps the last read and says so.
- **While repositories are unknown and their read runs**, their section says *Reading the repositories…*, without a
  refusal or *Try again*. A reason from an earlier read stays hidden until the new read ends without the repositories;
  then its reason and *Try again* stand there. Repositories already shown stay shown while they are read again.

### A project on its machine

- **A machine's *Projects* page says of each project what is on the machine**: of an organization's project the
  repositories that are here ("2 of its 4 repositories: api, web"), of the person's own that it is in no organization,
  of one whose organization this computer does not read exactly that. *Default* stands last, and the line under the
  title counts it apart.
- **Whose a project is, is told by where it comes from**, never by its name alone: it is the organization's where the
  machine's project file comes from the organization's address for it, and the person's own where it comes from
  elsewhere. Where that cannot be told, because the organization or the project's address could not be read, *My
  projects* names it below its list as not known, with the reason, and counts it nowhere.
- **The person's own computer lists a project's repositories as it last read the project.** What the organization names
  now and the computer lacks stands as missing, with what gets it; what the organization no longer names is marked so and
  counted in no number. A repository is copied at the first start in it, which the page says until then.
- **The project's page there lists the repositories on the machine**, each with how its main stands on the forge, in
  words, and its open pull requests; below them those that are not here, each with the machine it is on. One on no
  machine has *Put it here…* for the machine's Machine Admin alone, which opens the dialog of *Put it on a machine…*
  with this repository and this machine chosen.
- **A repository nobody says is here or not** stands in a part of its own, and *Repositories here* then names no number.
  How main stands is said as not known wherever the machine does not say it, never as the same as on the forge.
- **While the machine does not answer**, the page says so with how long ago its rows were read and *Try again*; the
  menus and *Put it here…* are locked, and the rows keep their color.
- ***Start work…* stands in the head of *Default*'s page alone**, beside the menu, and in a narrow window beneath the
  name over the whole width. Of every other project work starts from its menu, or from a repository's.
- **A project of the person's own has a page under *My projects* too**: its repositories, each with its address, which
  is shown without user information. Its running work stands under *Work*.

### A review started inside Start work

- **The pull requests open from the branch of a chosen checkout stand in a field under it, on *None* at first**, so
  ordinary work is what a start does unless one is picked. While they are read, or could not be, the step goes on; the
  open list alone says so.
- **One picked takes the place of the work**: the run's name and the way to take part are gone, since the machine names
  a review. Another checkout, branch or place goes back to *None*.
- **The person chooses *Guarded* or *Online* for a review too**, in a review's own words; it needs no central forge of the
  checkout. Another pull request starts at *Guarded* again, and *Check and start* names the class.
- **A task keeps its class**: where one reviewed the pull request before, both choices are fixed on the class its row
  records, and a sentence says so. Where the row records none, that is said, and the machine judges the choice.
- **Once no task keeps the class the form took over, the person's own choice stands again**, *Guarded* where there was
  none; the picked pull request is always the one of the list read last.
- **Why a review cannot start in its class stands under the choice, once, and is scrolled to**: what an online one lacks
  as soon as the machine can be asked, else once the start was refused for it, which opens the form again; and a refused
  class with the task and the class it has. Such a refusal holds nothing: the next start asks the machine anew.
- **What a review holds back is counted from the task list alone** and stands under *Needs you* after a commit that waits
  at the gate; it is decided in the IntelliJ plugin, and the row says so.

### A machine's page

A machine has one page, in this order: what waits for the person, how it stands, *Start work…*, and what takes something
away. How it stands is one signal, the worst that is so, with the one action that helps: being set up, not answering, not
read, an unknown protocol, unable to run work, its vault shut or none, work held, ready. What was not read is said as not
known, never as fine, and the figures of a machine that does not answer are named as the last known. An action that cannot
be taken is left out; the command finder keeps naming it, with its reason. How the machine is reached, its socket and when
it was read stand only behind the information button, since a picture of the page is often shown to others. What the page
says is decided in `lib/src/app/machine_page.dart`, which draws nothing, and drawn in `lib/src/ui/machine_page.dart`; an
organization's host adds its own signal, waits and menu entries to the same page.

Stopping everything on every machine stands once, in the title bar, at every width; stopping everything on one machine
stands once, on that machine's page.

### What the menu counts

The number beside *Work* and the one beside each machine's *Tasks* are the rows of the page they open
(`Attention.rowsOn`): the starts that have a row, and the work no start of these brings up. The menu leaves the number
beside *Tasks* out while the machine's list is not read; *Work* shows a `?` then.

### Which server to rent

*Which server do I need?* follows the rule of porelo-host's page *Which server for what*. The rule is
`lib/src/app/server_advisor.dart`, which draws nothing; `test/fixtures/server-advisor-examples.json` holds that page's
worked examples, and a test holds the rule to each of them.

- A size carries the work when its CPUs, memory and disk are enough and each person's share of the memory is, as
  `porelo-host up` divides it evenly among the people, with one share more for all VMs.
- `BuildKind` holds the memory counted for each kind of build. One that was not measured counts as Java, and the page says
  so.
- Where the next smaller size lacks something other than memory, the page names it.
- The page names no provider and no price, and asks no machine.

### A restarted host

A host that says a hold of kind `restart` stands after its restart (`doc/Backend-API.md`, *A restarted host's held starts*)
shows one message in three places drawn from the same model, so they appear and go together: the host's page, a row of
*Needs you* (kind `hostRestarted`, one per host, resolved once the hold is gone) and the word *Held* at the host's own
row of the tree, which says *Held: restarted* when pointed at. The message (`lib/src/ui/host_held_notice.dart`) says which host was restarted and when, with the date
where it is not today, and that work it interrupted and work that starts by itself wait until the person lets them go on;
its *Go on* asks once, "Let <host> go on?", saying that every project of the person's account on this host continues and
that other accounts and hosts are not touched, and lifts the hold that was read, on that host alone. A hold of a kind the
window does not know is shown by its word with its own *Go on*. A host that does not answer shows no message, no mark and
no *Go on*; its page says that it does not answer. Nothing of it reaches the planning screen.

A machine's row in the tree says how it stands in words, *Held*, *Not answering* or *In preparation*, where they fit beside
its whole name, and by a sign with the same words behind it where they do not.

### Clearing a machine

The question before a clearing (`lib/src/app/clearing_words.dart`) is the daemon's dry run in words: the tasks and how many
of them run, the projects, the images and what else goes, each by name, and what stays. The dry run refuses as the
clearing would, so a task that holds commits nobody reviewed is named before anything is removed, and the yes to that
question is the one that clears it. What changed while the question stood is asked anew, and nothing is removed until then.

### An emergency stop's hold, and the host's

An emergency stop holds back every start on its machine that runs with nobody attending, the person's own included,
until the person lifts it (`doc/Backend-API.md`). The same message stands in the same three places as a restart's, above
it and apart from it, and neither ends the other: a card on the machine's page with when it was set and by whom, the row
in *Needs you* titled *Emergency stop*, and the mark *Held* at the machine's row of the tree. Its *Lift the stop* asks
once, "Lift the stop on <host>?", saying that work that starts by itself may start again there and that nothing the stop
stopped starts by this, and lifts the hold that was read, on that machine alone; one that no longer stands counts as
lifted. *Lift the stop* stands in the title bar too, on every page while a stop
holds any machine: with one held it asks the same question, with several it lists them to lift one or all. The finder offers the same lift (`machine.letRunOn`) only while a stop holds the current machine. A hold the
host set is shown with its reasons and says that only the host lifts it, with no button. A machine that does not answer
the field shows no word of a hold, neither held nor free, and a read again without it is never said to be lifted.

The stop's dialog names the hold before the press, so a machine on which nothing runs does not read as one the stop
changes nothing on, and after it says that nothing more starts there and how it runs on; a hold that could not be written
is said, and a stop that lost contact says that what it did is not known, as the machine writes its hold first.

After a restart a task says on its row what became of it (`Task.afterRestart`): held for Go on, waiting for what its reason
names and then continuing by itself, did not come back with its reason, or waiting to be opened; one brought back says
nothing. A task that did not come back, or waits to be opened, and does not run has a row in *Needs you* (kind
`afterRestart`) until it runs or is removed, whatever else names the task.

## Building blocks

A building block is a part of the interface compiled into the window that the window knows by no function: it brings
rows, pages, finder commands, panels in *Needs you*, elements on a task, lines in *About*, log files and the question
before it is left, and asks the window only through base functions. `packages/porelo_block` holds both sides'
interfaces, plain types, shared words and stand-ins;
`lib/src/blocks.dart` is the one place that names a block.

- **The trace of an action** (`packages/porelo_block/lib/trace.dart`) is found by the running code in its zone, by the
  window's as by a block's. `Trace.action` opens a person's action, `Trace.run` and `Trace.start` a span in it,
  `Trace.current` is what a call sends as `traceparent`. An action is over once no span of it ran for 2 seconds, and
  after a minute at the latest; later work of it belongs to the newest press still going on, such as the one that
  answered a dialog, else to a trace of its own that links the old one. Work nobody asked for now runs in `Trace.apart`,
  as each tick of a repeating timer does by itself. A span takes only the keys of `TraceKey`, and a text that is no
  short name is recorded as `unknown`; of an error only its type is kept. `Trace.reaches` names the machine a span works
  with, for the sink alone, which so tells each machine's collector only what was done there. Without a `Trace.sink`
  nothing is recorded, no id is drawn and no zone is made.
- **Rows** stand at the rail's top or under a machine, as the block is asked for a machine or for none. The window
  draws them; a count not known is none, never 0. A count says what it counts on pointing and to a screen reader, in
  the block's words. A block places nothing beside *Needs you*: a number there is the window's own count of the rows
  of that page that need the person.
- **A place** is the block's id, a machine or none, and a text the window keeps over a restart and never reads. A place
  of a block this window lacks, or of a machine no longer listed, is dropped at the start.
- **Containment**: each page is an element of its own (`lib/src/ui/block_element.dart`). A build error shows one line
  with *Again* in its place; a call or listenable that throws is logged under the block's id and answered as having
  nothing to say (`lib/src/app/window_blocks.dart`); an answer out of bounds is cut and said. An error in layout or
  paint is not contained, nor a call that never ends, except the leave question: a second try to close the window asks
  the person whether to close all the same.
- **Panels** (`lib/src/app/block_panels.dart`) are whole rows of *Needs you*, drawn by the block as tall as their content,
  up to most of the window's height, in which one that scrolls itself scrolls, and counted like any row but one
  somebody else answered. One that waits stands under *Decide soon*, one that finished under *Also needs you*, before the
  first of the window's own rows that waits since later, or as long on a machine named after; one that finished well
  comes last, and a question with a deadline or a row that says no time is passed by none. The filter asks the panel
  and, where that fails, its title. Put away and seen are the block's own. A notification carries title and urgency
  alone, once while the panel stands, also over a new start of the window, and none for a project the person turned
  off. A panel that is gone stands under *Recently resolved* as the block draws it then,
  or by its title.
- **A panel somebody else answered**, such as a plan's deputy, says `answered`: it stands last, in the group *Answered
  by the deputy*, the longest standing first, until the block takes it away. It is in no number of what needs the
  person and raises no notification; with such panels alone the page says that nothing waits. One that waits again under
  the same id counts and notifies as before.
- **A list of panels that cannot be read is unknown, never empty**: the rows last read stay, only a list read whole says
  that one is gone, and until then the page names the block as not read and says no "nothing waits".
- **Elements of a task** (`lib/src/app/block_tasks.dart`) stand at the line and the end of its row in *Work* and in
  *Needs you*, and at the head and among the fields of its page. A task is named by machine, project and container. A
  block is asked once for a task and again only after its `tasks` spoke. Its word on the right to push holds where the
  machine says none, before the window's own rule.
- **An end a block reports** has no row of the window's own, and that row is not said to be resolved; a question always
  keeps its own. Where the block cannot answer, or its panels cannot be read, the window says the end.
- **The host** (`lib/src/app/block_host.dart`) names a machine in every call and never takes another in its place: one
  no longer listed is refused. The vault and a forge token are reached on this computer alone. A value a block keeps is
  at most 4 MiB, and its write ends once it is on disk.
- **A file to open and a place to save one** (`chooseFile`, `chooseSaveLocation`): the window asks with the desktop's own
  dialog and answers a path or none; it reads and writes nothing, and nothing else of the person's disk is open to a
  block. The block's page has to be on screen, and an answer that comes after it was left is dropped. One file dialog
  of the window stands at a time, a block's or the window's own: a block's ask beside another is refused, the window's
  own opens nothing. A suggested name follows one rule, `whyNotFileName` of `porelo_block`, held by the window and by
  `FakeBlockHost` before any dialog: no path, no leading dot, no character that is not shown or turns text around, at
  most 255 bytes. What is chosen to open has to be a file. Where something stands at the chosen place, a link
  included, the window asks *Replace it?* with the path's hidden characters written out; a folder or device there is
  refused.
- **A service, certified keys, commands and terminals on a machine** are named in `porelo_block` without a transport:
  the window chooses how it reaches the machine, and a block never learns it. `connect` names a machine and a service, a
  socket path relative to the account's runtime directory there and, where one is needed, the command that joins
  standard input and output to it; it answers a connection from which the block opens a new socket for each call, and
  which ends (`done`) once the window lets the way go: the machine dropped, the service left, or the block closed it. A
  socket that is absolute, holds `..` or an empty segment, or a relay that names no program, is refused as wrong use
  before anything is asked. `certify` names the project, a purpose the window passes on unread (`planner/<run>`) and the
  count of unused keys the plan's stock is to hold: the machine's stock makes the keys and they never leave it; the same
  count again makes nothing, and a block never sends a difference. It tells the person's certifying step by step, how
  many of how many, and ends with how many were made and how many the stock holds. A count below one or a blank purpose
  is wrong use. Each has its typed failures, and a word the window does not know is read as refused or declined, in the
  machine's words. Beside the order a block hands a `BlockRelease`, what one press releases: `work`, what is started
  in the words its sentence shows after `Work on`, at most 300 Unicode code points, none of them of the general
  categories Cc, Cf, Cs, Co, Cn, Zl or Zp of Unicode 16.0 (a table of ranges in `porelo_block`), empty only for a start
  pressed for one offer, and never read for a kind; `purpose`, the stock (`planner/<plan>`, `planner/<run>` or
  `planner/press/<offer>`); `repositories`, each 1 to 63 of `a-z 0-9 - .` as the machine's repository names are, sorted
  by character code, each once, empty only beside `wholeProject`, which says that a task may also read every
  repository of the project; `tasks`, 1 to 1000, the unused keys that fit the release after the press; and `until`, its
  end. The order's purpose, count and end are the release's; any difference, and a release outside these bounds, is
  wrong use, refused by `BlockCertifyOrder.check` in the window and in `FakeBlockHost` alike before the machine or the
  person's agent is asked. The release's `value`, `v1:<purpose>:<work>:<reads>:<repositories>` with purpose and work as
  UTF-8 in base64url without padding, `<reads>` `project` or `own` and the repositories joined by commas, is made from
  the release alone and is at most 2048 characters; a longer one is refused with "This release is too large to be
  signed in one go. Release less of it at once." `latestReleaseEnd` answers now plus the account's certificate days on
  this computer, or nothing while those are not known; it asks nobody. A block's wizard looks as the window's own
  *Start work*: numbered marks that lead to their steps, one height for every step, the `head` it may be handed as one
  muted line under the title on every page. Its last page, *Check and start*, shows the `lead` it may be handed, then
  one card with a row a step, its lines whole; a click on a mark leads back. The button that leads there is called
  *Check and start*, every other one *Next*. Its way out is *Cancel*. What a `head` or `lead` throws stays with the
  block, as a step's does, and the way out stays. `run` and `terminal` name their machine. On this computer, on Linux, the window runs the program as the
  person's account and opens its own terminal, with the line typed and not sent. On a machine it reaches over ssh (a host card's ssh configuration, or a plain ssh
  entry) `run` goes over the same ssh options as the machine's console, without a terminal, as the person's account
  there: the account's login shell runs `env XDG_RUNTIME_DIR=/run/user/<uid> <program> <arguments>` with the uid the
  login reports, every word quoted for the far shell so none is read as syntax; a login whose uid cannot be read is
  refused (`NoLogin`) and nothing is run. `terminal` opens the window's own terminal running the ssh of that machine's
  console, the typed line typed and not sent. A machine with no command line here, reached through a socket somebody
  else forwards, refuses both as `NoCommandLine` in words saying so (the window offers them; that machine has none),
  never as not offered, and never runs on this computer. On Windows both run in the WSL distribution that is this computer,
  by `wsl.exe -d <distribution> --exec env XDG_RUNTIME_DIR=/run/user/<uid> <program> <arguments>` with the uid its `id`
  reports, the terminal as the account's login shell; one that does not run is unreachable and not started. `connect` is served on this computer, over the service's socket in the account's
  runtime directory (`lib/src/app/block_socket.dart`): before each open the window checks that the socket is the
  account's own with mode 0600, that its folder is the account's own with mode 0700 and that no part of the path from
  the runtime directory down is a symbolic link; a failed check is not proven, in words naming the path and what failed.
  No file is absent, a socket nobody listens on is refused, and each open makes a new socket until the connection is
  closed or the window host is disposed, after which an open is unreachable. On Windows `connect` reaches the service in
  that distribution (`lib/src/app/wsl_service.dart`): `stat` there proves the runtime directory, each folder below it
  and the socket the account's own, none a symbolic link, the socket with mode 0600 and its folder with 0700; then each
  open starts a relay of its own, `porelo daemon connect --socket <path>`, whose standard input and output are the
  socket. The proof holds for the connection and is made again after a relay that brought nothing; whether the
  distribution runs is asked before each relay. A relay ends with its socket, and every one with the window.
  **On Windows the same way serves a machine of a host card** (`lib/src/app/host_service.dart`): each relay is `porelo
  daemon connect --socket <path>` over an ssh login of its own, since Windows' ssh can neither keep a connection nor
  listen for one. One login proves the way: the account's number, `stat` of each step, checked as in the distribution,
  and, only once each is found the account's own, whether the socket takes a connection, tried with python3 or else read
  from the kernel's list of listening sockets; what neither can say is said as not tried. A login that failed or took
  too long is unreachable with ssh's own words. The far command writes a marker line right before the relay, and what a
  login profile printed before it is dropped. At most four logins to one host are under way at a time, whatever they are
  for, and at most sixteen relays to its services stay open, twelve of them streams; more wait in turn, and a stream
  above its bound is ended with why. A host is counted by its address and port; a plain entry whose port stands only in
  the person's ssh configuration is counted apart, as at port 22. **While a page holds its way, some relays wait ready**
  (`lib/src/app/ready_relays.dart`), in the distribution and to a host alike, as many as `readyRelays` says, which the
  person sets as *Connections held ready* in the Options menu, on Windows alone (`CarrierBudget` names its bounds and
  its default): a request takes one and the next is started; one unused is replaced after 45 s, since the planner closes
  a silent connection after 60 s; one that ended is started again after a pause that grows; one that waits gives its
  place to whoever asks. A host's daemon has its own for its calls while a watch of the window runs. Closing the way
  ends those that wait at once and leaves one in use to its socket; the machine let go and the window's end end them
  all. In a Lima VM, and on a machine of a host card, off
  Windows, `connect` adds one forward to its kept ssh connection (`lib/src/app/service_forward.dart`) from a socket in the
  account's runtime directory here to the service's socket under `/run/user/<uid>` of the account the window logs in as
  there; it first asks the machine, through its `sh`, whether that socket is there (`test -S`) and, where it has
  python3, whether it takes a connection, so an absent service and one that refuses are told apart, and it uses the
  local end only once proven made by that master, holding it by its descriptor. A machine not connected is unreachable,
  and an absent service leaves the machine's daemon connection up. The forward is shared by the connections to one
  service and cancelled once the last of them is closed, its socket here removed while it is still the one the master
  made; a machine dropped or disconnected ends the `done` of each connection to it, and two connects or a connect and a
  cancel of one forward take their turns. Any other machine is not offered for connect. `certify` refuses an end later
  than `latestReleaseEnd` as too long before anybody is asked, never shortening it, makes the release's value once,
  asks the machine's stock (`KeyStock`, with the release's work, repositories and whole-project mark) for the keys of
  that release the purpose lacks up to the count, checks each it names (a name `ahead-<8 hex>`, each once, its principal
  exactly `task:<project>:<name>`, no more than the release's tasks), has the person's agent here certify each by the
  first of the project's certifiers it holds, until the order's end or that of a key kept from an earlier order,
  whichever is earlier, with that value as the extension `release@porelo`
  (`ssh-keygen -O extension:release@porelo=<value>`; nothing of the stock's answer goes into it), and hands them back
  (`CertifyStock`), saying how many of how many; one filling per machine at a time. Where the machine names no
  certifier, the refusal names the person's identity card only if the project surely is in no organization: it lies on
  this computer, and the organization, read anew without asking the person for anything, does not name it. A start certified for itself
  carries no release. Where the machine's vault is locked, the filling waits until it reads open, then goes on for that order alone with no new
  press; cancelling the order, or the window's end, ends that wait and asks the machine nothing more. A machine whose
  daemon has no stock (`MethodNotFound`) is not offered; one not reached is refused as not connected, and without the
  account's settings nothing is asked, since how long a certificate may live is then not known. An answer the window
  cannot read is declined, and no answer after the certificates went out is said as not known. A machine a block is told of names, beside its id and the
  name the window shows, the organization's name of the host it is, as a project's row names the hosts it is placed on.
- **A task's console beside a block's page** (`lib/src/app/console_panel.dart`, `lib/src/ui/shell/console_panel_*.dart`):
  `showConsole` opens the live terminal of a listed, running task in a side panel on the right of the page area, under
  a head naming the agent and the task with *Open on the Task page* and a close button; the terminal is the one
  *Running* draws, with everything it shows there. The window holds one session: a console in the panel leaves the one
  open elsewhere, saying so, and a visit to *Running* opens its tab's terminal there and closes the panel, the panel's
  own task included. The panel is 560 to 900 wide, moved by its left edge with the pointer or the arrow
  keys, and capped so the page keeps 560 beside it; where the page area cannot hold both at 560, the panel covers it
  and closing it returns to the page. F6 moves the keyboard between the page and the panel and never reaches the agent;
  closing the panel returns the keyboard where it was. A console that cannot open is said on every page and nothing is
  thrown; `closeConsole` closes the panel only while it shows that task. `canShowConsole` is true in the window.
- **Certifying a standing task** (`certifyTask`): before work goes on in a task, a block has the window certify it anew
  until the end the person chose. One whose certificate has not ended is left as it is, and nobody is asked; one whose
  end the machine does not say is certified anew, since its push would be the first to tell. The window runs `porelo
  task certify <task> --project <project> --until <time>` on this computer and takes exit code 0 alone as certified;
  anything else is a refusal with the words the command line said. An end later than `latestReleaseEnd` is refused
  before anyone is asked, never shortened, and a task on another machine whose certificate has ended is not offered.
  Calls run one after the other, so the person is never asked for two signatures at once, and the machine's tasks are
  read again after every answer.
- **Starts under way** (`BlockStart`): `starts` gives a machine's starts, whoever began them, null while the machine has
  not said, `stopStart` ends one by its id alone, and `startStepWords` and `startTimeLeftWords` say them in one
  wording for every page. `holdStarts` hands the window the starts a block holds back or had refused, which no machine
  knows; each has a row among the tasks (`lib/src/app/task_starts.dart`) until its machine lists a start or a task of
  the same key. `openSignIn` shows the window's sign-in of an agent over the page and closes once the agent is signed in.
- **What a block says of a task** (`Block.decorate`, `lib/src/ui/block_task_elements.dart`) stands at the places
  `BlockSlot` names: the task's row, its page, and the line above its terminal or log under *Work*. There an element is
  one line of buttons high at most and one member of the line's own group, so several stand beside each other and break
  as the names do; where the room is short, the key hint and the size buttons beside them go to the line below. Where no
  block has one, nothing is added. A word of a block draws that line anew and never the
  terminal, and a fault stays in its element's place.
- **Leaving and closing**: a block is asked whether its page may be left, and told whether the window closes or the
  person goes to another page, so its question speaks of closing or of leaving.
- **Tasks** (`lib/src/app/block_task_reading.dart`): a block reads a machine's tasks and opens a task's page or
  terminal on a press; it starts, stops and reports none, and reads no task's result. A machine's list is null until it
  was read, and null again while its connection is made anew; a lost connection keeps the last list. Whether a
  task that works in no repository, such as an assistant, can start is asked of the machine, for the block's own check
  before its planner starts one.

## Planning

- **Planning is two building blocks of porelo-planner**, the board (`board`) and the plans (`plans`), which
  `planningBlocks` of its Flutter package `porelo_planning` gives together, taken by `git:` at a pinned commit with
  `path: screen`, beside which `porelo_block` is the window's own. `lib/src/blocks.dart` makes them, and no other code
  of the window names the planner, which `test/app/window_names_no_block_test.dart` holds.
- **Each block has a host, a store and places of its own, and both use one connection** to this computer's planner,
  which ends with the second of them. A block opens only its own pages, so a story or an issue opened from a plan is a
  page of the plans, and leaving the board for *Plans* asks about an unsent move as leaving for any other page does.
- **The blocks do all of it through the window's base functions**: they find the planner and say where its service
  stands, draw the board, a story, an issue and the plans, say the tasks the planner started, and show their rows in
  *Needs you* and their words on a task. What is said of the planner itself, its lines in *About* and its log under
  *Logs*, comes from the board's block alone. How is described where the blocks are kept.
- ***Board* and *Plans* are entries of each machine**: each block answers its own row for each machine the window
  watches, and nothing for none, so the window draws both directly under each machine beside its other rows and none at
  the top of the rail. The row of an open story or plan stands under the one it was opened from, since a row's parent
  is always a row of the same block. The place of a page names its machine and the page, and is kept with the machine
  over a restart of the window; it is dropped where that machine is no longer listed, or the window has no such block.
  A place that names no machine is kept as it was, and the block opens it as it chooses.
- **A block follows only the project it shows**: the planner reads and polls a project while a change stream of it
  is open, so a block opens one for the project shown alone, and the window's *Refresh* (the rail's button and
  Shift+F5) reaches the blocks, which read that project anew; the window's quiet timer leaves them alone. The
  rail's counts over every project come from the planner's list of projects, which loads no board.
  `test/features/planning_board.feature` holds both with several projects listed.
- **The feature files that show planning run over both blocks** with the package's stand-in planner, as tests of the
  whole; what a block does alone is tested in its own repository.
- **The window's part** is what a block is given by *Building blocks* above: a pressed start opens its operation over
  the block's page; leaving a page that still saves asks in the block's words, and a second press asks whether to leave
  anyway; the row of a place newly opened is unfolded, the nearest place above it standing for one without a row, and a
  folded branch standing selected for what is under it.

## Hidden addresses

*Hide addresses* covers what `HiddenValues` finds in a text: the addresses the window knows, from four characters on, and
every SSH key and fingerprint by how it is written. An address counts for as long as the window runs, since a page may
still show that of a machine forgotten since.

- **It happens in the frame that paints**, in the window's binding (`HiddenText`), for every text of every page, dialog and
  package. After layout and before painting, each text paints once onto a canvas that only notes the engine's paragraph;
  the real canvas then leaves the hidden characters out and draws blocks. So no frame shows a value first, and copying,
  the screen reader and what ssh is given keep the real text.
- **A text nobody noted is hidden whole**, from four characters on, such as one a page paints by hand. The cells of a
  terminal are shorter and stay.
- **A field for an address or a key is hidden from its first character** (`HidesFields`): what is half typed is no address
  yet that could be found. A new field of that kind is wrapped the same way.
- **What a page learns first is made known first**: whatever holds an address the window did not know tells `hiddenValues`
  before a page can show it.
- **Not covered**: the built-in terminals, the one for the first login to an organization's server included; pictures; an
  address in another spelling or behind a name; a name of the SSH configuration without a dot; the addresses of forges
  and services; the guided walk's own window; other programs, the clipboard and the logs.
- To have it before the window starts, `"hideAddresses": true` is written into its settings as described under *The
  window's log*.

## The window's log

- **`frontend.log` in `logs` under the window's state folder**, `$XDG_STATE_HOME/porelo/logs` on Linux and
  `%LOCALAPPDATA%\porelo\logs` on Windows, the folder other Porelo programs write their logs into too. One line per entry: its time
  in UTC, its level, the machine where there is one, and its words, never a credential's value. Past 10 MB a new file
  is started and three older ones are kept. Each file is closed to all but its owner before a line stands in it
  (`WindowLog.ready` at the window's start, for those already there), and lines written meanwhile follow in order. A folder that cannot be written is said once on standard error, and the
  window goes on without its log.
- **Every command for an organization, a project or its repositories leaves one INFO line**, for reads and changes:
  the fixed command words and option names, when it began in UTC, milliseconds elapsed and whether it was done,
  refused with a known reason word, timed out or not started. Values, addresses, answers and standard error never go
  into this line. Known command forms consume positional and option values even when a value looks like an option;
  an unknown form or reason reads `…`. A collector gets only *A Porelo command ended.* A refresh that times out leaves
  its one line then; its later answer adds no second line. The whole refresh keeps its deadline while host-key
  confirmation waits too. A command rerun in the forge-token terminal is measured at the same place; no terminal run
  means no command line. The source takes a clock for tests.
- **Its words stay on this computer.** Each place that logs names a sentence of its own with nothing put into it, and
  that alone goes to a collector (*Traces*); a line written while a trace runs ends with the trace's id, which leads
  from the collector to the line.
- **At DEBUG the log tells each request to a machine's `porelod`**, with a line where it starts and one where it ends,
  written at once and with nothing of what was asked or answered. Other programs may read them, so their form stays:

      2026-11-11T09:30:05.120Z DEBUG [orchard] step=17 TaskControl/List start
      2026-11-11T09:30:05.164Z DEBUG [orchard] step=17 TaskControl/List end result=ok ms=44
      2026-11-11T09:30:05.170Z DEBUG [orchard] step=18 TaskControl/Watch start stream

  `step` joins the two lines. `result` is `ok`, `failed` or `canceled`, the last where nobody waited any more. `stream`
  marks one without an end of its own, which ends when it is closed. ` trace=<id>` follows where a trace runs. The numbers
  begin at 1 again with each start of the window, whose line is `The window started.`: a request that started before
  that line and has no end was cut off with the window. A change of the level while a request runs leaves one line of
  the two.
- **What only informs goes to the log, not to *Needs you***: a row put away or resolved is written there at INFO.
- **The log level**, ERROR, WARN, INFO or DEBUG, is chosen under *Options* → *Logs*, INFO where none was, and holds
  from the next entry. To have it before the window starts, `"logLevel": "DEBUG"` is written into its settings,
  `$XDG_CONFIG_HOME/porelo/frontend.json` on Linux and macOS (the person's usual folder for settings
  where that variable is not set) and `%APPDATA%\porelo\frontend.json` on Windows, while no window runs; a file made anew reads
  `{"form": 2, "logLevel": "DEBUG"}`. Each building block is told the level on each change; what one that keeps another
  level answers is said.
- **Each log opens from *Logs*** with the desktop's opener, a building block's at the path the block names. Only a file of its own directly in the `logs` folder is opened, never a link or a path
  elsewhere, since the opener runs whatever lies at a path; a file not there yet is said with its path. On Windows
  `rundll32 url.dll,FileProtocolHandler` ends with 0 whether or not a program took the file, so a failure to open is
  not seen there.

## Traces

The window records what a person does in it and what it asks for that, and sends it to the OpenTelemetry collectors that
answer (`lib/src/telemetry/`).

- **Traces** under *Options*, between *Log level* and *Logs*, has three choices, *automatic* where none was made.
  *Automatic* sends to each collector that answers and says nothing of one that does not; *on* says such a one once per
  start, at the window's lower edge; *off* records, sends and says nothing.
- **An action** is a press, a key or a screen reader's press. It is named after the page and the first word of the
  pressed control's key, both from fixed lists, never after a text shown, a key pressed or anything typed. Each call it
  makes to `porelod` or porelo-planner is a span in it and carries its `traceparent`. What the window does by itself, a
  refresh, a watch or a new try, is a trace of its own.
- **What leaves the window**: spans, how long calls and actions took and how many failed, and the log's fixed sentences.
  No name of a task, a repository or a person, no address asked for, no words of a program and nothing typed is in them.
  Each names this computer by its host name, to a host's collector as well.
- **This computer's collector** is `OTEL_EXPORTER_OTLP_ENDPOINT`, else `http://127.0.0.1:4318`, and gets everything. **A
  host's** is `/run/porelo-telemetry/otlp.sock` there, over one more forward on the host card's connection, and gets
  only what was done on that host. It goes with the connection; on Windows, where a card's connection carries no forward,
  a host's records go to this computer's collector alone.
- **The window never waits for a collector.** What waits to be sent is bounded for each one, the oldest going first, and
  is dropped when the window closes. A collector that does not answer is looked for again every minute.

## macOS

The interface is built for Macs with Apple silicon. It knows no Porelo on the Mac itself: the entry of this computer
is there and names no socket.

- **Machines and hosts over ssh go the way of Linux:** one ssh kept for each, and a socket here for the daemon and for
  each service. macOS has no `/run/user/<uid>`, so the sockets lie in `$XDG_CACHE_HOME/porelo/ssh` (`0700`); a socket's path
  has at most 103 bytes there, and a longer name is cut short by its hash.
- **Whose a socket is** is told by its place and its listener, since macOS names no bound sockets (`mac_sockets.dart`).
  Its folder must be the person's alone (`0700`), and no folder above it may be a link or, by its owner and mode, be
  written to by another account; an access control list is not read. Then the window connects and asks the kernel who
  listens (`LOCAL_PEERPID`), which must be the ssh it started. A leftover goes only when a connection to it is refused.
- **The ports of a host's forge, Git and chat are reached by other accounts of the same Mac**, as on Windows: ssh binds
  them itself, since macOS does not name who opened a connection. Each service has its own login. The daemon and the
  planner ask for none, and are reached only through their sockets.
- **The port of a sign-in's answer is reached by other accounts of the same Mac too, and is open only while the sign-in
  runs.** The window holds it and carries each connection to a socket of its own, so the end of the sign-in closes the
  port and every connection. The window does not check the answer; one that does not belong is refused further on. What
  listens on the machine refuses it by its `state` in Porelo's own sign-in, in Pi's for Anthropic, OpenAI Codex and
  Radius, and in Oh My Pi's callback server for every provider but OpenRouter. OpenRouter's sign-in has no `state`, in
  Pi and in Oh My Pi: there the listener takes any code, and only the exchange, bound to the sign-in by PKCE, can refuse
  a foreign one. Another account can so make a sign-in fail. A machine's homeserver uses the same way while the window
  runs, behind its own login.
- **A host's vault is opened by the window itself**, as on Windows, since a Mac has no `porelo`: the person's key is
  asked over the socket `SSH_AUTH_SOCK` names, one exchange at most 30 seconds, and none outlives giving up.
- **A forward a crash left behind is not ended at the next start**, as macOS has no `/proc` to prove it by: a machine
  named by its ssh address then says that something already serves its socket. A host's is ended through its control
  socket.
- **The files** lie where they lie on Linux: `$XDG_CONFIG_HOME/porelo` (the usual folder for settings where that variable is not set), where Porelo keeps its
  configuration on a Mac too, and state, data and cache likewise. A file is kept to its owner with `chmod`, and `open`
  opens a file or an address.
- **One window over a loopback port**, as on Windows, named in `frontend.port` under `$XDG_STATE_HOME/porelo`, a file its owner
  alone reads from its creation on. A lock on `frontend.port.lock` beside it, which the system lets go when its holder
  ends, says which of two starts takes charge; the other waits for the port. Another account of the same Mac can still
  find the port and bring the window forward, or hold a stale one or the lock and keep the window from starting; it
  reads and changes nothing.
- **Notifications** go through the runner (`macos/Runner/DesktopNotifications.swift`) to `UNUserNotificationCenter`. A
  click brings the window forward and, on a waiting decision, opens *Needs you*; on an operation's it opens nothing
  further, as on Linux. macOS is asked for the permission only by the first notification of something new under *Needs
  you*, never at the start or by something that finished, such as a line of a setup; until then what finished is not
  notified. A refused permission is said once and not asked for again.
- **A device key** lies in the login keychain. The data protection keychain needs an entitlement only a developer
  account gives.
- **Terminals** are the same pseudoterminal as on Linux, with macOS's own numbers. Size and echo are set through the
  terminal itself, since macOS refuses the size on the master before a command runs; `ioctl` and `fcntl` are bound as
  variadic, since Apple silicon otherwise answers success and sets a wrong size.
- **This computer's Porelo is one in a Lima VM** (`lib/src/app/lima.dart`), a machine of the kind `lima`. Of the VMs
  that run and whose account Porelo was set up in, the one named `default`, else the first `limactl list --json` names,
  is found once and kept with its host key; from then on that VM is this computer, also while it is stopped or gone, and
  another one never takes its place. What `porelo setup` leaves tells that it was set up, the vault or the account's own
  start of the daemon, never whether the daemon answers; where Porelo is only installed, the setup is offered. A look
  that fails says why and is made again by *Try again*: it never reads as a computer without a Porelo. More are added by hand, and the first added is this computer where none was found. The window starts
  neither a VM nor a daemon by itself; a stopped VM, one without a running Porelo and one with another host key are each
  said so, with what helps. The Mac itself has no daemon, so whatever asks this computer's Porelo asks the
  VM's, while `porelo-client` runs on the Mac.
- **A Porelo in another account of the VM is used once the person names that account** (`OtherAccount`,
  `Machines.useAccount`). Where Porelo is installed in a running VM and set up in none, the page of this computer names
  the VM and the account Lima signs in with. The choice lists the VM's ordinary accounts, read from its list of
  accounts; whether Porelo is set up in one is asked after the yes and in that one alone. The window then adds the
  public half of Lima's key to that account's `authorized_keys`, working as that account and never as root, and keeps
  the machine once the sign-in worked and the list is seen saved; otherwise its line is taken out again, or the person
  is told which line it is. The VM itself judges at each step that the account is an ordinary one and not Lima's.
  Every step goes over a connection held to the VM's host key. What needs root there runs over one more such connection
  as Lima's account, whose `sudo` asks nothing, since the other account may have none.
- **This computer's VM or WSL distribution is stopped and started by a press alone** (`VmLife`, `Machines.changeVm`),
  never another one. Its state is read on the host before the window connects, so asking never starts it. For the time
  of a stop or a start the window lets its connection go, admits no second one for that machine, and connects afresh
  after it; the line, what it printed and why it failed are kept in the operations. *Stopped* is a state, no fault: it
  raises nothing under *Needs you* and no notification.
- **Everything reaches the VM over one ssh of the window** (`Tunnel._raiseLima`), in the foreground and with a control
  socket of its own, so it ends with the window and Lima's own shared connection stays. The window's other ssh calls go
  over it (`ControlMaster=no`, and `ProxyCommand=/usr/bin/false`, without which ssh would connect by itself once it is
  gone); the daemon's socket, a service's and a login's port are forwards added to it. Nothing is opened to the network.
  A socket counts only once the kernel names that very ssh as its listener (`LOCAL_PEERPID`), which it does for the
  control socket and for a forward alike, also for one added later. A connection an earlier run left at the control
  socket, a Lima VM's or a host card's, is ended only where its process is an ssh of this account with the arguments
  this window gives it, its configuration and its sockets among them; any other is left alone and said to be there.
- **The VM's port is read from Lima's `ssh.config` at each connection**, since Lima chooses it anew at a start; the host
  key stays the same over starts. While the VM is stopped nobody listens on the port, and any program on the Mac may
  take it. So the window holds the VM to the key it kept, by options of its own before Lima's file, whose first value
  wins: Lima 2.2.1 switches the check off, 2.3 and later pins the key itself. The key is read inside the VM by `limactl
  shell`; where Lima does not check it, only while the one listener on that port, on any address, is a process of this
  account at the address Lima names, before and after. Another key is taken only by a person who saw both, and only the very key they saw.
- **The app is signed ad hoc**, without which Apple silicon starts no app, and its App Sandbox is off, since the window
  starts `ssh` and terminals.
- **One wizard adds every machine** (`lib/src/ui/add_machine_wizard.dart`): this computer, on Linux itself, on a Mac in a
  Lima VM and on Windows in a WSL distribution, a machine over ssh, and a server, of a person or of an organization. Its
  steps follow from the answers (`lib/src/app/add_machine.dart`), which are kept without any password, so a setup that
  was left goes on. Until *Check and start* it only looks: the carried setup script answers with `--inspect` what the
  machine is and has. A machine Porelo runs on already is added without anything else.
- **The setup script comes from the collection the window carries**, whose digest `porelo-host` compared, and the machine
  compares the script's own digest before it runs. It runs there detached from the connection, and the window follows it
  by the name of its run: a lost connection or a closed window ends nothing, and no run is started twice. A server for
  several people without an organization then runs `up` of the same collection; one of an organization is `porelo-host`'s
  alone, from root's login on.
- **On a Mac the person can run the lines themselves**: the VM is made, the script is copied into it and run there by
  the lines shown, and the wizard then looks at the VM and adds it.
- **A VM for Porelo is made with Lima** (`lib/src/app/lima_setup.dart`), from the definition the person said yes to: no
  folder of the Mac is in it, and none of its ports opens on the Mac but Lima's own ssh, which asks for its key. Lima
  merges the person's own `default.yaml` and `override.yaml` into every VM each time it reads one, so what Lima made is read back
  before its first start, and one that differs from the definition shown is neither started nor deleted. Such a
  VM is never offered again by the wizard that made it.
  `porelo setup` asks for the vault's passphrase over an ssh of the window held to the VM's key, never over `limactl
  shell`. **What of the Mac stays in
  reach**: a service that listens on the Mac's address in the local network, its own ssh for example, can be reached from
  the VM; with a Lima before 2.3, those on the Mac's loopback too.
- **The Build's job `macos`** analyzes, runs the unit tests not tagged `linux`, builds, and checks the packed app's
  architecture and signature. A dispatch on main with `publish_only` runs only the share that builds the image,
  without analysis or tests; the image's checks stay. Linux publication waits for no Mac job. The image is attested
  after a successful Mac build and published only after that attestation and Linux publication succeed, at the same
  version as the Linux packages and standalone host.
- **The workflow *Lima*** (`.github/workflows/lima.yml`) tests the Lima way with a real VM, only when it is started
  by hand, since a slow or lost runner says nothing about the window: on GitHub's Intel Mac the window makes the VM,
  sets Porelo up in it, opens a task's terminal there and says a stopped daemon and a stopped VM each in its own words
  (`integration_test/a_lima_vm.feature`). A failure names whose it is, *Lima or the runner*, *Porelo in the VM* or *The
  window* (`tool/lima_verdict.sh`); where the app itself ended during the test, that is said, and the Mac's crash
  report is kept or said to be missing (`tool/lima_try.sh`). The Mac is kept awake for the test, and where the window
  still gets no frame for a minute, that is said, with the Mac's power log and a sample of the app kept. **It does not
  test** Apple's chip, since GitHub's Macs with one start no VM; the app as it is shipped, since this one is built for
  Intel for the test alone and never uploaded; or the organization and the identity, whose programs exist for Apple's
  chip only. GitHub's last Intel runner ends in fall 2027, and the workflow with it. Nothing waits for it.

## Windows

On Windows the interface reaches a Porelo in a WSL2 distribution of the same Windows user. A unix
socket does not cross the boundary of WSL2's virtual machine, so the way in is a relay:
`wsl.exe -d <distribution> --exec porelo daemon connect`, which joins its standard input and output to
the daemon's socket. `DaemonConnection` speaks HTTP over that byte stream as over a socket file. No ssh,
no open port, no key: `wsl.exe` runs as the Windows user, so only that user reaches the
distribution.

- **`--exec`, not `--`:** after `--`, `wsl.exe` hands the words to the distribution's shell, which
  splits them again; `--exec` runs the program with exactly the arguments given.
- **A process, never a shell pipe:** `wsl.exe` is started with byte streams of its own
  (`Process.start`). Windows PowerShell 5.1 has no `<` and re-encodes text in its pipes; measured,
  `wsl.exe` itself carries every byte both ways unchanged, a zero byte included.
- **The distributions** come from `wsl.exe -l -q`, those running from `-l --running -q`, the WSL
  version from the last column of `-l -v`, whose state column is in Windows' language. Each call into
  a distribution is preceded by that reading.
- **This computer is the distribution whose own account Porelo was set up in**, the default one first; one that is
  stopped, or did not say, counts as such, since asking would start it. Where Porelo is installed and set up in none, the
  page of this computer names the distribution and that account, often `root` after `wsl --import`, and offers the same
  choice as for a Lima VM (`Machines.useAccount`): the ordinary accounts, read from the distribution's list alone, and
  only the one chosen is asked, after the yes, whether Porelo is set up in it. `wsl.exe` runs programs as any account, so
  no key is needed and nothing is written there. The choice is kept with the entry, which stays this computer whatever
  else is found; starting, stopping and setting up go on in the distribution's own account.
- **A relay that ends without an answer is followed by one question** (`Wsl.whyNoPorelo`), only while the distribution
  runs: where Porelo is not set up in the account called as, the page says that in place of *Not answering*.
- **What runs on a machine over ssh on Linux runs through `wsl.exe` on Windows:** a task's terminal
  (through ConPTY, `lib/src/app/conpty.dart`), attaching, a sign-in, and the connection trial's checks.
- **Whether this computer has a Porelo is one question, `Machines.poreloIsInstalledHere`,** which pages ask instead of
  the system: on Linux whether `porelod` is found, on Windows whether a distribution with `porelo` in it was
  (`Wsl.lookForPorelo`: a container program's own passed over, a stopped one not asked and taken to have one,
  but not beside one found with a Porelo in another account), on macOS
  whether a Lima VM is kept as this computer.
  This computer without one stays listed, says that work runs on the machines added, and is not silent, not counted
  and offered no work (`Machines.lacksPorelo`). There the window reads the account's settings from
  `porelo-client settings --json`, opens a host's vault itself, over `SSH_AUTH_SOCK`'s agent on Linux and macOS, and
  treats a host's identity as kept nowhere.
- **A server's identity is kept and brought back by `porelo-host` in a terminal of the window** (`ServerIdentity`):
  into the person's KeePassXC file, or as a code to write down. The window hands over the key the server's verified
  card names, starts nothing without it, and keeps only public facts beside the setup (`SetupIdentity`): whether the
  offer was answered, the file, whether keys were added since, and for a setup under way the digest and the public key
  of the identity that lies on the new server. A terminal that showed a code or an answer is overwritten when its
  program ends or it is closed. `up` is told of a brought identity by digest and key, and the vault is then not asked.
  Whatever ends before `up` takes the identity over removes it from the server again.
- **A lost server is one whose setup from this computer ended, for which no command runs, and which does not answer
  ssh** at that moment; the wizard lists it and asks the same again right before it starts. Its earlier setup
  stays kept until the new one said its first line.
- **A card in the distribution is used on Windows by one press** (`CardInWsl`): the login, the key's fingerprint and
  the organization's address are read there with `porelo`, the Windows agent must serve that key, `porelo-client setup`
  takes the card over, and it is shown as done only where `identity show` on Windows answers the same login and key, in
  good order and served. Nothing is written in the distribution, a stopped one is not started, and an organization
  chosen on Windows is never replaced.
- **Setting up Porelo in a distribution that lacks it** checks, in order, the Windows build, WSL
  installed, WSL2 and not WSL1, a supported distribution from `/etc/os-release`, systemd, and Porelo
  and its daemon, and says in words where it stops. Porelo is then installed by the setup script the window carries, as
  on every machine; the vault's passphrase is typed in a terminal. Root inside the distribution (`wsl.exe -u root`) is
  used only for what the person said yes to on *Check and start*, and for turning systemd on by a button of its own. The
  repository's key is checked by that script against the fingerprint written in it. Where Porelo is installed and not
  set up for the distribution's own user, the step stops until the person names another account, which alone is then
  looked at (`Machines.addInAccount`), or chooses a new one; one that does not say so is not gone on with.
- **A machine over ssh is reached through a byte relay on Windows:** `dart:io` opens no unix socket
  on Windows, so the ssh forward of the Linux build does not work there and the window relays the
  socket's bytes over ssh instead. A socket entry carried over from Linux is said to name a path
  Windows cannot open.
- **A host's vault is opened by the window itself:** Core's `porelo host unlock` does not run on Windows, so
  `lib/src/app/windows_vault_unlock.dart` does its steps over the card's own `ssh -F <card config>`. `ssh-keyscan` of
  the card's address and port must offer the pinned Ed25519 key; the Windows OpenSSH agent
  (`\\.\pipe\openssh-ssh-agent`, where KeePassXC adds its keys) signs Core's SSHSIG; and the share derived from it by
  Core's written rule goes only on the standard input of `porelo vault unlock`, `init` or `rekey --share-stdin` on the
  host. A vault another key opened is kept.
- **Notifications are not raised on Windows yet**, and that is said once: Windows' own need the
  application registered with the shell, which the MSIX's identity would give.
- **The files:** `%APPDATA%\porelo\frontend.json`; the operations record under `%LOCALAPPDATA%\porelo`, the window's log
  in `%LOCALAPPDATA%\porelo\logs`; a file kept to its owner with `icacls`; one window over a loopback port named in
  `%LOCALAPPDATA%\porelo\frontend.port`, held with a lock on `frontend.port.lock` as on a Mac.

### Windows packages

The packages are readied by `tool/windows-prepare.ps1` and made by `tool/windows-package.ps1` in the workflow
*Windows* on GitHub's Windows runner, apart from the Build: once a night for the commit of the Build's newest green
push on main, at that run's snapshot version, by hand, and for a release tag. An ordinary dispatch on main also takes
the newest green push. A dispatch on main with `publish_only` skips tests and takes the newest green Build push or
dispatch whose Linux publication succeeded. The source must have its head repository here and its head branch on
main; pull requests are excluded even when a fork's head branch is called main. The search reads one page of at most
100 runs, passing over green runs whose Linux publication was skipped, and fails if none qualifies. Unreadable or
incomplete publication evidence fails the run; the jobs check reads at most 100 jobs without pagination.

The packages are:

| Package | Signing |
| --- | --- |
| ZIP | Not signed |
| MSIX | Signed by `CN=porelo.ai` |

- The packages have one `SHA256SUMS` and the build's provenance attestation, in Artifactory's `porelo-dist-windows`.
- The MSIX's writes to AppData are not redirected (`unvirtualizedResources`), so it reads the same `frontend.json` as
  the ZIP.
- The MSIX version takes four numbers: `0.4.2~snapshot.141` becomes `0.4.2.141`.
- The packer and `tool/windows-install-check.ps1` take the app as parameters, written in their heads: another
  repository's Windows build calls them at a pinned commit, so a change to those parameters is a change it pins against.
- Neither leaves a signing key's container or the started app's files behind; the Windows trial packs and installs a
  second app to prove both.

### The machine file

The interface keeps its machines in `frontend.json` (`$XDG_CONFIG_HOME/porelo/` on Linux). What the list may hold is a
contract with the daemon's repository, changed only after agreement in both.

The contract is the versioned schema `machines-1.schema.json` and its cases file `machines-1-cases.json`, which the
daemon's repository publishes in `wire`. `tool/pins/machines-schema` and `tool/pins/machines-cases` pin them by
address and sha256, `tool/fetch_machine_schema.sh` fetches them into `build/machines-schema/`, and
`test/app/machine_list_contract_test.dart` holds what the window stores and reads to them. `machines` stays the bare
array; `machinesVersion` beside it is absent for version 1, and the window does not write it. The window reads version
1 alone: a list of any other version (`2`, `"1"`, `1.5`, `null`) is not read and not written, the file keeps it and
its version as they are, only this computer's own machine is shown, and *Needs you* says why and to update Porelo or
edit `frontend.json`.

- **Without `kind`:** a plain `socket`, or a machine behind ssh when `host` and `remoteSocket` are set.
- **A WSL entry:** `{"name": "<label>", "kind": "wsl", "distribution": "<WSL distribution name>"}`,
  with no `socket`: the socket inside the distribution is found on each connection, from the
  distribution's user id. An `account` names another account of the distribution than the one WSL starts with, and every
  call into it names that one (`wsl.exe -u`).
- **A Lima entry:** `{"name": "<label>", "kind": "lima", "vm": "<VM name>", "hostKey": "ssh-ed25519 …"}`, with no
  `socket`: only the window's own connection makes one. An `account` names another account of the VM than the one Lima
  signs in with. The first in the list is this computer.
- **A host entry:** `kind: "host"` with `host: "<account>@<address>"`, `remoteSocket` and
  `identity`, the private key path given to `porelo-host up`. On Linux `socket` is the local tunnel
  endpoint; on Windows the daemon uses an SSH relay. Every SSH to this machine uses only
  `porelo-host`'s pinned host key and that identity, including temporary trial tunnels. The
  interface never offers to trust a different key for it.
- **`rootLogin`:** on a machine behind ssh, the login that becomes root there with its address, such as
  `root@203.0.113.10`: the one it was set up with, or the one the person named once. Every step that needs root takes
  it, since the account that runs work may have neither `sudo` nor a password.
- **`disconnected: true`:** the person disconnected this machine. The entry stays listed and nothing connects to it
  until they connect it again, also after a restart. Absent or anything else means connected. This computer's own entry
  never carries it.
- **An unknown `kind`** is kept in the file and shown as not reachable by this version, never dropped.
- **An entry that cannot be read**, for its host card or for want of a name, stays in the file as it is, whatever is
  added or forgotten, and *Needs you* names it. *Add a machine* does not take its name; an organization's machine keeps
  the name the organization gives it and stands beside it.
- **`tresorFolders`:** a map from project name to the local Tresorit folder chosen in setups before the drive left
  the host's setup, checked on load and written in the same settings file, never in `project.yml`. It is read only
  for a host key such a folder may still hold, which the secrets file takes over; nothing chooses one any more.
- **`hostUp`:** the kept setup arguments and preparation state per project, written atomically
  before `up` starts, keeping a server in preparation across restarts and refilling the setup dialog
  or `down` command without typing fields again.

### A test on a Windows machine

Not required before a push; welcome from time to time, since GitHub's runner has no WSL
distribution with Porelo. On a Windows 10 2004 or later, or Windows 11, with WSL2:

1. **Install** from the newest folder of
   [`porelo-dist-windows/snapshots/`](https://fuinorg.jfrog.io/artifactory/porelo-dist-windows/snapshots/)
   the ZIP or the MSIX, checked as the download page says; in a fresh WSL distribution (Ubuntu
   26.04, Debian 13, or Fedora 43 or 44), nothing of Porelo yet.
2. **Add the distribution** with *Add a machine…* → WSL: the setup is offered, every line
   shown, the snapshot channel chosen as Porelo's `doc/getting-started.md` says under "Snapshots";
   the distribution is reached afterwards.
3. **Start work in a project, attach its terminal**: type, resize, scroll, and go back.
4. **Approve a push at the gate**; it arrives at the upstream.
5. **No ssh and no port:** in the distribution, `ss -ltnp` shows no `sshd` and no `porelod` on TCP
   while the interface works with it.
6. **Only the owner:** a second Windows user on the same machine does not reach the distribution.
7. **Stopped stays stopped:** `wsl --terminate <distribution>`; the interface shows it as stopped,
   and `wsl -l -v` still says *Stopped* afterwards.

Where typing or scrolling fails, `porelo_frontend.exe --diagnose-terminal` writes what arrives to
`%TEMP%\porelo-terminal-diagnose.txt`. The result, with the version tested, goes in the channel; the
download page and the issue then say "tested on Windows on <version>".

