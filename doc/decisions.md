# Decisions

What holds and what it costs, including the risks that were looked at and accepted. **A decision
here is not a rule** — rules live in [AGENTS.md](https://github.com/porelo-ai/porelo-frontend/blob/main/AGENTS.md) — and it is not an open question,
which is an issue. What it records is a choice somebody would otherwise make again. When one was
taken, `git log` answers.

| What was decided |
|---|
| [The interface can do what a console can](#the-interface-can-do-what-a-console-can) |
| [No browser: the interface is a desktop application over a unix socket](#no-browser) |
| [The interface raises and supervises its own ssh forward, and a cut stream is a disconnection](#the-interface-raises-and-supervises-its-own-ssh-forward) |
| [A connection trial may ask the machine for its uid without a question, to name a wrong one](#a-connection-trial-may-ask-the-machine-for-its-uid-without-a-question) |
| [A socket that answers is refused rather than deleted; the remaining race is accepted](#a-socket-that-answers-is-refused-rather-than-deleted) |
| [`XDG_RUNTIME_DIR` is trusted, and that is not a hole worth closing](#xdg_runtime_dir-is-trusted) |
| [An agent's login redirects to localhost, forwarded here, rather than asking for a code](#an-agents-login-redirects-to-localhost-forwarded-here) |
| [A key sent from this computer goes into the vault, and only the private key is asked for](#a-key-sent-from-this-computer-goes-into-the-vault) |
| [A unit that refuses is a failure, and a start without one is watched for two seconds](#a-unit-that-refuses-is-a-failure-and-a-start-without-one-is-watched-for-two-seconds) |
| [A project comes from the organization, or from a file on one machine](#a-project-comes-from-the-organization-or-from-a-file-on-one-machine) |
| [A project's settings are changed only in its repository; the window never writes a `project.yml`](#a-projects-settings-are-changed-only-in-its-repository) |
| [A person's card is made from what Core found](#a-persons-card-is-made-from-what-core-found) |
| [A refused project signature is a state of the project, and it is put in front of a person](#a-refused-project-signature-is-a-state-of-the-project) |
| [Work always starts in a repository somebody chose; the project stays the unit of navigation](#work-always-starts-in-a-repository-somebody-chose) |
| [Daily work in front, setting up apart: the window opens on *Work*](#daily-work-in-front-setting-up-apart) |
| [Needs you shows what a machine knows, not what a terminal seems to say](#needs-you-shows-what-a-machine-knows-not-what-a-terminal-seems-to-say) |
| [Needs you shows only what needs a person; everything else is under *Work*](#needs-you-shows-only-what-needs-a-person) |
| [Needs you has ranks, and a question with a deadline is always first](#needs-you-has-ranks-and-a-question-with-a-deadline-is-always-first) |
| [A held message is read whole, as text, before it is decided, and one the filter refused can still be delivered](#a-held-message-is-read-whole-as-text-before-it-is-decided) |
| [A person's own words reach a task's agent in its inbox: why a push was dropped, why a message was refused, or anything else](#a-persons-own-words-reach-a-tasks-agent-in-its-inbox) |
| [Whom work may talk to is the project's: its rules declared in its repository, only the brake set here](#whom-work-may-talk-to-is-the-projects) |
| [An authorization is granted in a browser, its link shown whole, and the wait ends outside the interface](#an-authorization-is-granted-in-a-browser) |
| [A tile keeps its actions, each offered only where it can be honored](#a-tile-keeps-its-actions-each-offered-only-where-it-can-be-honored) |
| [A row says its state; its agent's lines are under Running](#a-row-says-its-state-its-agents-lines-are-under-running) |
| [One session at a time, in its tab under Running](#one-session-at-a-time-in-its-tab-under-running) |
| [Handing off work from another device needs no feature of its own](#handing-off-from-another-device-needs-no-feature-of-its-own) |
| [The settings file is written atomically and owner-only, and a bad entry is dropped rather than fatal](#the-settings-file-is-written-atomically-and-owner-only) |
| [What was run is kept for thirty days in one owner-only file, and an unseen failure still waits](#what-was-run-is-kept-for-thirty-days-in-one-owner-only-file) |
| [The window becomes root on a machine only for a step the person starts, and keeps no secret for it](#the-window-becomes-root-only-for-a-step-the-person-starts) |
| [The window asks no forge and keeps no forge token; a token goes from the person's terminal to Core](#the-window-asks-no-forge-and-keeps-no-forge-token) |
| [The review only shows; the whole push is approved or rejected](#the-review-only-shows) |
| [A waiting push is read in the person's own clone, and never built there](#a-waiting-push-is-read-in-the-persons-own-clone-and-never-built-there) |
| [Clearing a machine or a project is one action, and the forge's part is the person's](#clearing-a-machine-or-a-project-is-one-action-and-the-forges-part-is-the-persons) |
| [A chat opens in the person's own Matrix client, never in the window](#a-chat-opens-in-the-persons-own-matrix-client-never-in-the-window) |
| [The homeserver starts with a machine's first conversation, not with the machine](#the-homeserver-starts-with-a-machines-first-conversation-not-with-the-machine) |
| [A push that changes only documentation starts no build](#a-push-that-changes-only-documentation-starts-no-build) |
| [Where a Dart or Flutter skill says otherwise, this repository's measured rules win, and what was left is named](#where-a-dart-or-flutter-skill-says-otherwise) |
| [The license is GPL-3.0-only, and *or-later* is not decided](#the-license-is-gpl-30-only-and-or-later-is-not-decided) |
| [The client is generated from the contracts, and what the window shows is not](#the-client-is-generated-from-the-contracts-and-what-the-window-shows-is-not) |
| [A WSL distribution is reached through `wsl.exe` and the relay, never over a port](#a-wsl-distribution-is-reached-through-wslexe-and-the-relay-never-over-a-port) |
| [The organization and the identity are asked of `porelo-client` on this computer, never in WSL](#the-organization-and-the-identity-are-asked-of-porelo-client-on-this-computer) |
| [A stopped WSL distribution is never started by the interface, but for the restart a person asked for](#a-stopped-wsl-distribution-is-never-started-by-the-interface) |
| [The Windows build is checked on GitHub's Windows runner; a test on a Windows machine is welcome, not required](#the-windows-build-is-checked-on-githubs-windows-runner) |
| [The rename to Porelo carries nothing over: the interface is installed afresh](#the-rename-to-porelo-carries-nothing-over) |
| [A work's terminal keeps the cursor its program sets; the sign-in and passphrase terminals always show one](#a-works-terminal-keeps-the-cursor-its-program-sets) |
| [The interface takes the website's colours and shapes, not its motion, and keeps a light mode](#the-interface-takes-the-websites-colours-and-shapes-not-its-motion) |
| [`porelo-host down` never says Porelo is off while its down play did not finish](#porelo-host-down-never-says-porelo-is-off-while-its-down-play-did-not-finish) |
| [`porelo-host` is a command of its own, and the playbook runs on the host itself](#porelo-host-is-a-command-of-its-own-and-the-playbook-runs-on-the-host) |
| [Porelo rents no server: one is given by its address and host key](#porelo-rents-no-server) |
| [The interface calls the `porelo-host` its own package ships by path, never by `PATH`](#the-interface-calls-the-porelo-host-its-own-package-ships-by-path) |
| [An agent on a host is signed in at task start, and every ssh trusts only the key `porelo-host` pinned](#an-agent-on-a-host-is-signed-in-at-task-start-and-every-ssh-trusts-only-the-key-porelo-host-pinned) |
| [Tresorit's installer runs only when signed under a pinned CA, checked on the machine](#tresorits-installer-runs-only-when-signed-under-a-pinned-ca-checked-on-the-machine) |
| [A task's program may write this computer's clipboard, never read it](#a-tasks-program-may-write-this-computers-clipboard-never-read-it) |
| [Each repository's agent is started one after another, a stopped one brought back, and leaving does not cancel](#each-repositorys-agent-is-started-one-after-another) |
| [Host joining uses verified signed state and SSH](#host-joining-uses-verified-signed-state-and-ssh) |
| [One set of servers, called machines, and two lists of them](#one-set-of-servers-called-machines-and-two-lists-of-them) |
| [A row's actions are behind one menu, and a page's lists are cards](#a-rows-actions-are-behind-one-menu-and-a-pages-lists-are-cards) |
| [A change that adds to or takes from a list closes onto a provisional row](#a-change-that-adds-to-or-takes-from-a-list-closes-onto-a-provisional-row) |
| [Each organization role answers for the one below](#each-organization-role-answers-for-the-one-below) |
| [Planning is porelo-planner's, and the window keeps none of its own](#planning-is-porelo-planners-and-the-window-keeps-none-of-its-own) |
| [The window only shows a task's reports; the planner reads its own](#the-window-only-shows-a-tasks-reports) |
| [A building block's ask for a forge token follows the person's declarations](#a-building-blocks-ask-for-a-forge-token-follows-the-persons-declarations) |
| [A task on a host is certified by this computer's agent, which is never forwarded](#a-task-on-a-host-is-certified-by-this-computers-agent) |
| [The release in a key certified ahead comes from the window, never from the host](#the-release-in-a-key-certified-ahead-comes-from-the-window-never-from-the-host) |
| [An organization may be created at an https address, with a word that no machine can follow it](#an-organization-may-be-created-at-an-https-address) |
| [The side bar is a folding tree, and only a leaf shows a list](#the-side-bar-is-a-folding-tree-and-only-a-leaf-shows-a-list) |
| [The scenarios' stub agent is the newest snapshot, checked by its own digest](#the-scenarios-stub-agent-is-the-newest-snapshot-checked-by-its-own-digest) |
| [A machine elsewhere's last device is revoked at the machine, never from the window](#a-machine-elsewheres-last-device-is-revoked-at-the-machine) |
| [An API key is carried to a host sealed to the host's one-use key, and the window never holds its value; a subscription sign-in never goes](#an-api-key-is-carried-to-a-host-sealed-to-the-hosts-one-use-key-a-subscription-sign-in-never) |
| [The window hosts building blocks and knows none by function](#the-window-hosts-building-blocks-and-knows-none-by-function) |
| [A block reaches a machine's service through one more forward on the card's master](#a-block-reaches-a-machines-service-through-one-more-forward-on-the-cards-master) |
| [A block reaches a service in WSL through a relay for each connection](#a-block-reaches-a-service-in-wsl-through-a-relay-for-each-connection) |
| [The window sends its traces with code of its own](#the-window-sends-its-traces-with-code-of-its-own) |
| [A folder of the machine is given to a task after a reminder, for one start at a time](#a-folder-of-the-machine-is-given-to-a-task-after-a-reminder) |
| [A file out of a task is potentially insecure, and a person may download it all the same](#a-file-out-of-a-task-is-potentially-insecure) |

## The interface can do what a console can

The interface stands in for working at the console, so what a person can do there with `porelo` is,
as far as it goes, reachable here too — stopping a daemon because starting one is, rather than
leaving one half to a terminal. Where an action costs something, the question before it says what;
where the machine cannot be asked, the action is shown as unavailable with its reason. What stays out
is what the contract rules out on purpose: a passphrase typed here, a secret's value on the socket.

## No browser

The interface is a Flutter application talking to a unix socket, and reaching a remote Porelo is an
SSH socket forward rather than a server. A browser interface is the one thing that would force the
daemon to bind a network interface, and leaving it out is what keeps local and remote the same code.

## The interface raises and supervises its own ssh forward

Three choices Porelo's remote access leaves to the client:

- **Which tunnel shape: a unix socket forward**, `ssh -L <local socket>:<remote socket> <host> -N`.
  The daemon never binds a network interface, so local and remote are the same code over the same
  socket. A socket somebody else forwarded is also accepted, and is opened as it is — nothing
  raised, nothing supervised, nothing taken down.
- **The interface manages `ssh` itself** for a machine described by where it is: one process per
  machine, `BatchMode=yes` so it fails with ssh's own sentence rather than prompting, and
  `ExitOnForwardFailure=yes` so a forward that cannot bind does not read as connected. When a
  login is refused, the refusal is explained in plain words beside the machine on *My machines* as well
  as when it is added, naming the key `ssh`'s configuration resolves for the host or saying that
  none is named. It owns only what it raised, and closing the window takes those down.
- **A cut stream is a disconnection, never an empty machine.** A forward that drops is raised again
  without being asked, and a machine that stops answering is tried again every two seconds; a
  `Watch` that ends without its final reply reports a lost connection. Nothing is re-derived from
  silence.

## A connection trial may ask the machine for its uid without a question

When the check at the end of an installation finds the forward up and nothing serving, it runs
`ssh -n -o BatchMode=yes <host> id -u` and compares the uid with the one in the machine's socket path, so
a socket in somebody else's runtime directory is named as that rather than as a missing daemon.

**Why without a question**, when starting a daemon asks first: `id -u` reports the caller's own uid,
needs no privilege, reads nothing of anybody else's and changes nothing — and it runs only for an
installation the person started. The rule it relaxes exists for commands that change a machine.

**What would change the answer:** any second command added beside it, or one that reads more than
the caller's own identity. A trial that needs more than that asks, the way a start does.

## A socket that answers is refused rather than deleted

The endpoint of a managed forward may belong to another program of this user that happens to sit at
that path. Taking it away to put ours there would break it silently, so the forward is refused and
says so; only a socket that answers nothing is removed as a leftover.

**Accepted risk:** the probe and the delete are not one operation, so a socket that comes alive in
between is still removed. What would change the answer: an ownership marker or a lock protocol,
which nothing else on either side of this implements, or a per-instance directory. It needs another
process to bind that exact path inside a millisecond-wide window, and a second instance of this
interface — the likeliest candidate — is already prevented by the single-instance socket.

**A forward this interface left behind is ended, not refused.** Each ssh forward raised here is recorded under
`$XDG_RUNTIME_DIR/porelo-forwards` with its pid, start time, boot id and arguments, the directories 0700 and the record
0600, all of this account, written without following a link. At a start, after the single-instance socket is taken, an
endpoint that already answers is ended only when its record still names that very process, of this account, forwarding
this very endpoint and not held by this run; the signal goes through a pidfd, and an endpoint still answering two
seconds later is refused as before. Elsewhere than Linux nothing is swept. SIGINT and SIGTERM let go of every forward
as closing the window does, within five seconds; SIGKILL and a crash leave what the next start ends. No parent-death
signal is used: Linux sends it when the starting thread ends, and Dart starts processes from pool threads.

## `XDG_RUNTIME_DIR` is trusted

Both the local endpoint of a forward and the single-instance socket are placed under it, from the
environment. **Accepted risk, and deliberately not defended against:** anybody who can set that
variable for this process can already run code as this user, so a check here would buy nothing and
would break the legitimate use — a test or a sandbox pointing the interface at a directory of its
own, which is how `tool/e2e.sh` isolates a run.

## An agent's login redirects to localhost, forwarded here

Signing in is pressing the link in the terminal and signing in in the browser here, with no code
typed back. The login's redirect to `localhost:<port>` is forwarded from this computer to the same
port on the machine for as long as the login terminal is open, and taken down after. Only a login
terminal may ask for it, for one port that is not a privileged one, and only once.

**What it costs**, measured at the machine: a listener on a rootless container's own loopback
cannot be reached by publishing its port, so the login container runs with the machine's network.
Its processes can then reach whatever listens on the machine's own loopback. It is a throwaway
container with no vault, no broker and no egress ruleset either way. **What would change the
answer:** an agent whose login must run with a credential or a workspace inside it.

## A key sent from this computer goes into the vault

A private key sent from here goes into the machine's vault, and never into the SSH folder there. Only the
private half is asked for, because the machine works out the public half. A key that is already in
the SSH folder is chosen where it lies, so the case of a key in the SSH folder is covered without this interface
ever writing a private key to a disk.

A token or a passphrase is not sent from here at all: it is typed into a terminal on the machine. The one password typed
into the window itself is the one `sudo` asks for on a machine; it goes to that `sudo` alone and is not kept.

**What it costs:** somebody who wants their key as a plain file on the machine puts it there
themselves, and then chooses it from the list.

## A unit that refuses is a failure, and a start without one is watched for two seconds

- **A unit that is loaded and refuses is a failure**, reported with systemd's own words and exit
  code. Starting the binary behind it would run a daemon nobody supervises, next to a unit that
  says it is stopped.
- **Only with no unit loaded** — none installed, or no user manager to ask — is the binary started
  directly.
- **Such a start is looked at two seconds later**, and a daemon that has already ended is a failure
  with its exit code and the last lines it wrote. Two seconds is enough for one that cannot read
  its configuration and short enough not to hold every start. A daemon that dies later is found by
  the connection trial that follows every start.

Measured at a machine with a user unit installed: the start line reports *"started by systemd"* and
the daemon comes up in `app.slice/porelod.service`.

## A project comes from the organization, or from a file on one machine

A project is the organization's, and a person has it because a project admin made them a member and
a host carries it. Its `project.yml` lives in the project's own repository, and what is wrong with
it comes back as the machine's named reasons, never as rules worked out here. The interface makes no
project from a repository.

A project registered on a machine alone comes from a `porelo task start` from a project's file, or
from `$XDG_CONFIG_HOME/porelo/projects/<name>/project.yml`, written by the person. Only such a project
is removed here, with `porelo project remove`, and only on this computer: `porelo project list` says
whose a project is, for this computer alone.

## A project's settings are changed only in its repository

The window never writes a `project.yml`: the file in the project's repository is the one source of
truth. A repository without one is said to be no Porelo project, and nothing is offered for it. What
a project may reach is shown, with where each host comes from, and said to be changed only in its
`project.yml`.

Porelo changes no project file that exists either. Where a person adds, changes or removes a
project's repository, changes its review policy or fills a project from a checkout, the window shows
the entry Porelo says to write, verbatim, with the file it goes in and a way to copy it, and the
project's admin commits it signed; for a removal, Porelo's words say what to take out. Nothing of it
is signed in the window. An older Porelo that still writes the change itself and answers the
revision it wrote is taken as written, and the pages are read again, so that nothing is asked twice.
Opening a project asks whether its person works alone, and a yes opens it with review optional.

What stays in the window is what is no setting of the project: letting running work reach a host it
was refused, for that run or that work; and the brake on a project's messages to a peer.

**What it costs:** a project is made and changed in YAML, in an editor of the person's own.
Accepted, because a second way to write the file would be a second source of truth.

## A person's card is made from what Core found

*Make my card…* takes what Core found and where each came from. The login comes from a token or `ssh -T`. The key comes from
`git config user.signingkey` where it names an SSH key, then from a key in the agent that the forge lists for signing, then
from one it lists for authentication. Name and email come from `git config`, then from the forge's public profile. The
window shows them in one line with *Sign*, asks only what was not found or found more than once, and shows the `ssh-add`
line for a key that is not in the agent. Porelo reads no private key.

## A refused project signature is a state of the project

When a machine turns a project commit away, the project's header says so as a state of its own —
what is in force, what was turned away, and why — and the project is also **under *Needs you***,
because a commit signed by a key the machine was never given is either somebody putting a project
file past it or a legitimate commit signed with the wrong key, and both need a person. **Which
states need a person is Porelo's to say** (`needsAPerson`), never worked out here: an unreachable
repository may answer by itself on the next pass, a refused signature never will.

## Work always starts in a repository somebody chose

A project is one or more repositories. The project stays what the tree navigates by, with no level of
its own for repositories; the project's header has a line per repository, and the gate lists what
waits in every repository. **Starting work names a repository somebody chose**: preselected only where
the project has exactly one repository to work in, so there is nothing to choose. *This exception
waits for the operator's confirmation in a coming test run.* *Start again* and *Recreate* keep the
repository the work was in.

**A project whose file names `repositories:` is never worked in itself**: its own repository holds
the file and the planning, only the named repositories are offered for work, and the project's
header says which is which. Without `repositories:`, the project is its one repository, and that
one is worked in.

## Daily work in front, setting up apart

Machines say where work runs, forges where its repositories are, and projects how it runs; they are
set up rarely, while tasks are the daily work. So the rail holds *Work* and *Needs you* first, and
under *Set up* *My machines*, *Central forges* and *My projects*, with the refresh and the stop for every machine
at its foot. **The window opens on *Work***: every piece of work on every machine, grouped by what
it asks, each tile naming its machine, narrowed to a machine or a project, *Default* among them.
Work is shown only there; a machine's or a project's page leads to it, narrowed.
A rail entry always lands on the first page it opens, whatever was open under it: *Work* from the rail shows all work,
and only a machine's or a project's page leads to it narrowed. *Refresh* at the rail's foot also reads the page shown
again, a machine's page by `org status`, which only reads. A machine's own *Fetch now* is what makes it fetch the
organization at once, and the page says when the machine last answered. The quiet refresh leaves the store and the
machines alone.

- ***New work*** opens the start at once, where the machine, when more than one answers, and the project are chosen,
  *Default* among them, and nothing is chosen for the person but the only one there is.
- ***My machines*** and ***My projects*** list them, each opening a page of its own with its tools.
  *My projects* holds only the person's own: each project a machine holds that is in no organization. On a machine
  that is not one of the organization's, a project is the person's own whatever its name, unless that machine calls it
  an organization's. The organization's projects stand under *Organizations*, *Default*, the project every machine
  has, on each machine's own *Projects* page, and the rail counts exactly the rows of the page. A repository is put
  into *Default* from its card on its forge's page.
- **A project has one page in each of its places**: the organization's page of it says what belongs to it and who works
  in it, a machine's page of it says how it runs there. Each stands inside the place it was opened from, whose menu
  entry stays marked, and leads back there.
- ***Central forges*** lists the forges the watched machines serve and those the person holds an account of on the
  machine shown; a forge's page lists its repositories with a filter, each card saying on which watched machines it is
  worked on. Each count on the side bar is its page's rows with no filter counted; the organization
  page's *Projects* and *Machines* count the whole organization, whatever *Only projects I am in* leaves out.
- **The first start**, while there is no work anywhere, leads through a machine that answers, a
  project or none, and the first work, each step saying when it is done.
- **Problems needing a person go to *Needs you***, a machine that does not answer included, so daily
  work needs no visit to the machines.

## Needs you shows what a machine knows, not what a terminal seems to say

Work first rather than navigation first, one pane for every machine, one tile per piece of work with
its state legible and its actions on it, and the machine as a property of the tile rather than a
mode of the window. **Not taken:** leading with model, context and cost, and detecting *awaiting
permission* by reading a session's terminal. Inside a task an agent's own permission prompts are off
by design — the container is the answer — so an agent stopping to ask is a defect rather than a
state to display. What a person is asked is a clearance question, which the machine knows. A quiet
task is drawn as a guess, and a guess is never drawn like a known state.

## Needs you shows only what needs a person

*Needs you* lists open questions, agents that ended, and work waiting at the gate, from every
connected machine, and says which machines are silent. **Working, quiet, unseen and stopped work is
not in it**: it is under *Work*, where the same tile carries the same menu.

**Why:** the reason to open the window is a short list of things that need answering. At fifty tasks
a list of every tile is fifty tiles of which two need anybody, and a filter added later to fix that
would hide something without saying what. Nothing is hidden this way; it is placed.

**An answered question or a resolved row moves into *Recently resolved*** below the open rows, newest first, kept in
memory with its buttons disabled until a set time passes (one hour by default, or removed at once with 0); it does not
survive a restart, and keeps the confirmation of an answer from vanishing with the click that gave it. **A held message
stays an open row until a person decides on it or it no longer waits on the machine**: reading it decides nothing. **A
question that ran out is a row of its own and counts until a person presses *Seen***, across a restart too: the window
cannot tell whether anybody looked when it ran out. The settings file keeps it with the address it asked to reach, in
plain words, and keeps up to fifty seen ones for a week, so a machine sending the same one again does not bring it back.

**An operation somebody started that failed waits there too, until it has been opened** — from its
card, from the session record, or by having been open while it failed — so a failed start is not
found only by going to its machine. **No dialog reports an outcome**: the question before something
runs on another machine stays, and afterwards a failure goes to Needs you and a success to the
status line. A start from *Add a machine* still shows its outcome in that dialog, where
somebody is waiting for the trial, and a failure there is recorded as well, so closing the dialog
does not lose it.

**A task whose agent ended before finishing its prompt is in it**, in the machine's words: the
error as the agent or the provider gave it, and when. A provider's refusal (credits, key, limits)
is named as the provider's, so the person looks there and not at Porelo. The end wins over the
activity: such a task is never said to be working or idle, and its row stands in *Needs you* until
it is opened or put away. An agent that finished its prompt needs nobody and is not listed.

## Needs you has ranks, and a question with a deadline is always first

Tiles order by what they are — an open question, then an agent that ended, then work at the gate,
then working, quiet, unseen and stopped — and within a rank by the nearest deadline, a question with
none sorting after every one that has one, then by the oldest question.

**So a week-old review can never sit above a question with two minutes left.** The page stands its
rows in cards: *Decide soon* holds the questions and the held messages, *Reviews* the work at the gate,
*Also needs you* the rest, and *Answered by the deputy*, last, what a plan's deputy answered in the person's place.

**It counts every row that needs the person, one number**, in its subtitle, on the side bar's badge and among the
facts of *My machines*, work at the gate like any other: a count that left such a row out said two things about one
page. What a deputy answered is no such row: it is there to be read, and counting or announcing it would call the
person for a decision already made. Work that ended with a failure
or left something a person has not seen is a row until it is opened or put away; what was put away is
kept in the settings by machine, work and end, so a later end is a row again. Work that finished with
nothing waiting is no row and stays under *Work* alone. The rows that are no work, such as a silent
machine, a host's stop, a failed operation or an authorization, stay and count.

## A held message is read whole, as text, before it is decided

A message waiting for a person is in *Needs you*, and **what was read is what is decided**: the
decision names the message that was shown, who wrote it, which way it was going and why it waits. It
is shown as selectable monospaced text and never interpreted: no markup, no link that can be pressed,
nothing fetched, because it has not been cleared. It is released or refused, never edited.

**A message the filter refused is read in full too, and can still be delivered**: a person decides
whether it is still delivered, and to decide must first see it whole and then act on it. That
reverses the earlier rule that it be shown only by a masked
excerpt. Delivered that way it is said as *delivered despite the filter*, never as released, and a
person delivering to an `external` peer is told that its own filter checks it again. What the filter
could not check at all is never offered.

**What it costs:** a refused message's text is on a person's screen. Accepted, because the person is
the one deciding, and nothing on the screen can act on it. **Not measured:** delivering a message the
filter refused, since the machines measured on run the filter without `--blocking`, so only an
inbound message from an `external` peer is refused by content.

## A person's own words reach a task's agent in its inbox

Dropping a push asks why, and refusing a message has a field for it; both are optional, and the
words go to the task the work or the message came from, so its agent knows why instead of handing
the same thing over again. The task is told that the push was dropped even without words; where no
task of that name is left, the interface says nobody was told. **Writing to a task's agent** puts a
person's words straight into its inbox, marked as a person's. It never leaves the machine, so it is
neither signed nor filtered: all three, by decision.

**What it costs:** a new way for content to enter a task. Accepted, because it carries only what a
person typed at their own interface, and it is said as such where the agent reads it.

## Whom work may talk to is the project's

A task's peers follow from its project and are **declared in the project's configuration, in its
repository** (`mail`), with the project's message rules: whether a message is allowed, asked about
or denied, for the project's other work, for the people in its chats and for anyone else. The
defaults are the machine's, so a project writes only where it differs. Nothing on the socket writes
them, and nothing here offers to: the machine reads them from the verified `project.yml`.

**What stays in the window is the brake**: holding messages to a peer, per conversation and peer, for
every task of the conversation, one started later included, and for no other work of the project; the
tasks in no conversation are held together. A peer with everything held is never shown as reachable, and `off` is said as what it is: nothing is asked, and the filter still
runs. **A person never writes to a peer from the window**: they write from their own Matrix client,
as themselves, in the plan's chat.

## An authorization is granted in a browser

Work that needs an authorization nobody granted asks a person, in *Needs you* and where the start was
refused, naming the credential, the work and the project. **The link is shown whole**, as it came from
the machine, selectable and kept on screen after it is opened; only an http or https address with a
host is ever opened here. For a redirect, the port its answer comes back to is forwarded over the
machine's ssh connection before the page is offered. **The wait says it is decided in the browser and
that the machine hears the answer**, never a spinner that implies the interface is doing the work.
Who granted it, and when, is shown from the machine's record.

A token that never expires, as GitHub's OAuth apps give one, is kept as it is, and
*Granted* carries the machine's words that removing it there cannot revoke it: only the person can,
at the service. A grant the machine would not keep is said as the machine's refusal, never as the
person's in the browser.

**Not measured:** a grant the service revokes while work spends it (`ended`).

## A tile keeps its actions, each offered only where it can be honored

The actions belong on the card when the view is used from elsewhere. The interface runs where the
person is and reaches every machine over ssh, so attaching is `porelo task attach` over ssh in a
terminal of the window's own and a diff is fetched over the socket — see *Handing off from another
device needs no feature of its own*. An action a machine cannot honor from here is shown as
unavailable with its reason rather than removed: working in a task by hand, for one, is unavailable
for a machine reached through a socket somebody else forwarded, because there is no host to log into.

## A row says its state; its agent's lines are under Running

An unfolded row on *Work* shows its state's whole sentence, its facts and its way on: *Open its terminal*, *Follow its
log*, or *Read its log* once its work has stopped. It shows none of its agent's lines: those are in its tab under
*Running*. Its *Tokens used* is read when it unfolds, and every thirty seconds while running work's row stays unfolded;
where to go next is said in *Needs you*, since no row of *Work* decides.

**What it costs:** a row of work in a terminal, folded too, is asked every thirty seconds, one call at a time, whether
its session is there (`Screen`), so its row and its tab can say when it has ended.

## One session at a time, in its tab under Running

Two sessions over one terminal make leaving one look like leaving both. So:

- **One session is open at a time.** Working by hand in other work leaves the one that was open,
  without asking: nothing at the far end stops, and opening it again shows its last lines. The status
  line says which was left.
- **Terminals have one place, *Work* > *Running***: a tab per running agent. Asking for a session
  anywhere goes there.
- **Changing the tab, or leaving the page by a menu click, leaves the session.** The agent runs on, and
  coming back shows the same tab, which opens its session again. Nothing else is a way out of it.
- **A tab looks before it opens**, through `Screen`, since attaching to a session that ended would start
  a new one nobody asked for. That one says so, with *Open a new terminal* as its next step.
- **Ctrl+PgUp and Ctrl+PgDn go to the next agent and never reach the far end**; every other key does.

## Handing off from another device needs no feature of its own

A session on a remote machine is `porelo task attach` over ssh in a terminal of this window's own,
and a diff is fetched over the socket and handed off here. Both are what the interface already does,
so neither is a separate capability.

## The settings file is written atomically and owner-only

Written beside itself and renamed over it, and `0600` before the rename. A write in place is not
one step: a crash halfway leaves truncated JSON, which the reader cannot tell from a first run, so
*"why are my machines gone"* would have no answer in the file. The mode matters because the file
names the machines somebody watches and the accounts they log in as — not secrets, and not
everybody's business.

**A malformed entry is dropped and the rest kept.** A throw during the load happens where nobody
awaits it: the window opens with the machine list silently reduced to the local daemon, which is
indistinguishable from having lost it. A machine with no name or no socket cannot be watched or told
apart from another, so it is not one.

## What was run is kept for thirty days in one owner-only file

Every operation — what ran, on which machine, what it printed and how it ended — is kept in
`$XDG_STATE_HOME/porelo/operations.json` (the default state folder without it), and
the list of what was run shows earlier ones beside this run's, marked *earlier*, and names the file.
The finder opens it with the desktop's opener.

- **Thirty days**, and every line an operation printed, kept in a file of its own beside
  `operations.json` (one JSON string a line, appended as it is printed). A record read back holds only a
  bounded window of its lines, opens at its end and reads older ones from the file when scrolled to,
  until its start. Older operations, and their lines, are dropped when the file is read, and the list says
  how many.
- **One file for every machine.** One place to open, and forgetting a machine does not forget what
  was run on it.
- **A failure nobody opened still waits under Needs you after a restart.** Whether it was seen is
  kept with it, so closing the window before reading a failure does not count as reading it.
- **Written the way the settings are**: beside the file and renamed over it, mode 600, because it
  names hosts. A start, an end and being seen are written at once; the lines of a busy operation are
  gathered for a second, so a build that prints thousands of lines is not thousands of writes.
- **An operation still running when the window closed comes back as a failure nobody has seen**,
  saying that how it ended is not known. Nothing watched it end, and reporting it as finished well
  would be a guess in the direction that costs.
- **Nothing read back is announced again.** A desktop notification for yesterday's build on every
  start would teach somebody to ignore them.

## The window becomes root only for a step the person starts

Setting a machine up, installing on it, adding a user and taking Porelo off mean packages, accounts and `/etc`, which is
root there. Each of them is started by the person, and what will run or change is shown first. The window's connection
to the machine is never root's: it logs in as the account the tasks run as.

The window keeps the name of the login that becomes root on a machine, root itself or one that may use `sudo`, because
the account it works as often may not, and the person would be asked for it at every such step. It keeps no key and no
password for it: SSH decides whether the login still opens, and what `sudo` asks for is typed each time. The setup
script is Porelo's and carried in the window, because installing Porelo is Porelo's knowledge and a machine must not be
told to run what it fetched unchecked.

**What it costs:** a person who can rent a machine is trusted with root on it for a few minutes,
inside one dialog, and whoever holds this computer's unlocked SSH key reaches that login. Accepted, because the
alternative is a terminal, which a person new to Porelo does not have.

## The window asks no forge and keeps no forge token

What the window shows of a forge, its accounts, repositories, branches, names and published ssh host keys, comes from the
Porelo of a machine, which asks the forge with the credential its own vault holds. The window has no forge client and no
token of its own: it reads none from this computer's secret store and starts no git with one. A forge's page names the one
machine it reads from, and everything pressed there goes to that machine.

An account at a forge is a credential of the forge's instance on a machine, made in a terminal on that machine: by the
forge's sign-in (`porelo credentials sign-in`) where the machine's adapter serves it and the instance has its client,
otherwise by `porelo credentials declare`, whose own prompt reads a typed token into that machine's vault. The machine names
the instance and the window checks the record by the need it serves. No form takes a token, no token crosses the daemon
socket, and none enters a command line, the settings or an operation record. A typed token replaces the person's own
record of that instance, since two of one instance keep each other from being used.

`porelo org create`, `porelo project open` and a building block's ask need a forge token in the vault of this computer.
Where it is missing, the window opens the vault first and then has it stored there the same two ways, at the instance Porelo
names for the repository's address. Where several installed adapters fit the address, the person says first which one
serves the forge.

A change that waits at a machine's gate for a project's own repository is signed and pushed by the Porelo on this
computer, with the person's key and the credential it holds: it says what the merge would be and which keys can sign it,
and the window shows that, never the other machine's words for it. Without such a Porelo, or without a key it can use, the
window shows the steps with git.

The one token the window still hands on is the organization owner's admin token, to a machine that has no account at the
central forge, once and on its own command's standard input: the one this computer's Porelo-Vault declares for `git:admin`,
handed on by Porelo, the one in the person's own secrets file, or one the owner types, the last two in a terminal here that
pipes it to the machine's command. A sign-in's token is never handed to a machine, since Porelo's app grants no
Administration. With the admin token, the machine adds its own read-only key to the organization's repository and to each
waiting project's, and copies the project's repository to its own forge. It holds the token in memory for that run alone,
which is read on one host and not checked against the token itself. For that, the token needs the repository's
Administration (write) and Contents (read).

A token an earlier window kept in this computer's secret store is neither read nor removed;
`porelo-host key forget <forge address>` removes it.

**What it costs:** without a machine that answers and holds an account, the window shows no repository of a forge.

**The exposure:** each machine holding the owner's admin token can use its repository rights for that run. Keep its
scope to the repositories it needs, with Contents for git, and Administration only while a machine is given it to add
its read key. **What would change the answer:** a forge
login that grants narrower access without requiring repository administration.

## The review only shows

The ranked review shows what a push changes, the machine's order and reasons first, and what the task
was asked apart from what it touched. No entry in it offers anything of its own: what is decided is
the whole push, approved or rejected. The order is the machine's, and the screen says that it
detects nothing.

## A waiting push is read in the person's own clone, and never built there

Beside the review, the `git fetch` the machine names for each waiting push is shown whole and
selectable, with the host this computer reaches the machine by, and copied with one button. It
says the work is the agent's and not yet reviewed: open it in the IDE's safe mode, and never build
or test it on this computer, where it would run with the person's rights. Nothing is fetched by
itself. When the person asks, the fetch also runs here, into a clone they choose that names the push's repository, as
git with the line's address and refspec and never through a shell; it brings objects only, and nothing is checked out
or built. A push whose source level or risk class is untrusted, high or not named gets a warning shown beside the copy
and asked again before the fetch here, since checking it out or opening it in an IDE can run hooks, build scripts or IDE
tasks on this computer.

## Clearing a machine or a project is one action, and the forge's part is the person's

*Clear this machine…* and *Clear this project from the machine…* list what the machine's dry run
says will go, then clear it with one press. The machine removes what Porelo put there. The interface never
contacts the forge or edits signing policy while clearing. If the daemon names a legacy key in its removal or clear
answer, the interface shows its name and the daemon's words verbatim, leaving its removal to the
person. The person's token stays in each machine's vault until explicitly forgotten. One report says, thing by thing, what was removed and what was
left and why, and one refusal does not stop the rest.

## A chat opens in the person's own Matrix client, never in the window

The work of a plan talks in one chat, a room on the homeserver of its machine. *Open its plan's chat* on a piece of that
work, and the planning screen, open it in the person's own Element, started at that room; the window shows no message
of it. Work started in a chat of another name offers *Open chat*, which opens that one the same
way; work in no chat offers neither.

**The machine says where everything is**: the room's address comes from `RoomMembers` and the port from `Node`, and
nothing is put together here. An address that is no room's alias, a port outside 1024 to 65535, or a room the machine
refuses, does not know or cannot reach opens nothing, and a dialog says why.

**One sign-in for each machine.** The person is asked once for the name they go by in a machine's chats, a host taking
the login of its card; the window keeps no password. Element runs in a profile of its own for each machine, so its
session there serves every chat of that machine and no other machine's.

**One forward for each machine**, where it is not this computer: shared by its chats, kept while the window runs and not
only while a chat is opened, since a Matrix client that loses its homeserver says so only later, and what was written
meanwhile never arrives. The window first tries its saved local Matrix port, or the machine's Matrix port when none is
saved: a plain SSH machine supplies it in its Node answer, and a host card names it for its shared tunnel. A port taken here is replaced by a free
loopback port, so two machines with the same Matrix port can both be reached. Both ends are remembered in the settings;
the held local address is given to the person's Matrix client. The forward is raised again when the window starts or
when it drops; one that cannot be raised is under *Needs you*. It closes at once when the machine is disconnected or
taken off the list. For a host card, the Matrix service still reaches the card's remote socket; its local port may move
on every platform, while the card's forge web and Git ports remain fixed and refuse a conflict. The Matrix client's
address keeps the card's scheme and host and follows the held local port. The Node answer must still match the card's
remote Matrix port: the card is what the person took in.

**What it costs:** a Matrix client already signed in keeps its homeserver address. When a saved local port becomes
unavailable, *Needs you* says the new address the client must use; Seen puts that notice away like other machine
notices. The sign-in redirect comes back through the held local address or the client's callback scheme.

## The homeserver starts with a machine's first conversation, not with the machine

Setting a machine up starts no homeserver; its first conversation does, and every later one is a room on it.

**What it costs:** the first conversation of a machine waits about ten seconds for it. Accepted, because a homeserver at
machine setup costs every machine about 165 MB of memory at rest, whether it ever carries a message or not.

## A push that changes only documentation starts no build

A build runs the tests, leases a machine for the integration tests, installs and publishes a
snapshot — all of it for a package that has not changed when only documentation did. `build.yml`
ignores pushes whose every change is under `**.md` or `doc/**`; a push that changes code
as well runs in full, and `workflow_dispatch` still forces a run. On a push whose tree a run already
proved with the leased leg green, the build skips leasing again and names the run it took the
proof from; a tag always runs the leg.

**The cost is that CI does not check such a push**: the decisions index and dead links are held by
`test/repo/docs_test.dart` run before the commit, not after the push.
`test/repo/packaging_test.dart` fails if the filter goes or grows to cover anything but documentation.

## Where a Dart or Flutter skill says otherwise

The whole of `lib`, `test`, `tool` and `integration_test` has been read against the sixteen skills
`AGENTS.md` names, each checked against its SHA-256. Every finding was fixed with a test that fails
without the fix, or is named here.

**Where a skill and a rule recorded in `AGENTS.md` disagree, the rule stands**, because each of these
was measured here and the skill was written for an application that is not this one:

- **Tolerant readers**, not fast-failing ones: `dart-use-pattern-matching` and
  `flutter-implement-json-serialization` throw on an unexpected shape; a client that dies on an
  unfamiliar reply dies on a routine backend release.
- **`Outcome` and the other values that arrive from a backend are not Dart enums**, and every switch
  over one has a `_` arm; exhaustiveness is what the tolerance rule is about.
- **No `freezed`, `provider`, `get_it` or `lib/data`/`lib/domain` layout**
  (`flutter-apply-architecture-best-practices`): `lib/src/app` is what the interface knows and
  `lib/src/ui` draws it, models are `ChangeNotifier`s passed in, and the frame talks to
  `FleetBackend`.
- **`World.settle`, never `pumpAndSettle`**; **stand-ins that act, never `mockito`**; **`integration_test`
  under xvfb, never `flutter drive`**; **no breakpoint compared outside `window_size.dart`** — each
  recorded in `AGENTS.md` with what it costs.
- **Processes are driven with stand-in scripts in temporary folders, not `package:test_process` and
  `test_descriptor`** (`dart-build-cli-app`): the scripts are the far end's own programs, `ssh`,
  `systemctl`, `xvfb-run`, put first on a `PATH` the test builds, and what is held is what the real
  script does with them. `tool/contract.dart` stays one dependency-free file, run as
  `dart tool/contract.dart <socket>`, with no `bin/` and no command framework around it.

**Not done, on purpose:**

- **Primary constructors** (`dart-use-primary-constructors`) are on by default at Dart 3.13, and new
  code may use them. Moving every class to them would reflow every file, which `AGENTS.md` rules out.
- **`package:checks`** (`dart-migrate-to-checks-package`) would rewrite every assertion in the suite
  and find nothing.
- **Dialog widths 520, 540 and 560** are three tokens, as they are three values. Whether they are
  meant to be one width is a design question, not a defect.

**Found, measured, and not confirmed** — so not changed, and no test kept, since a test that passes
with and without a fix proves nothing:

- Settings written from several places at once: 50 writes started together, three runs, the last one
  landed every time and nothing was left beside the file.
- A stream whose final reply is followed at once by the peer hanging up: five runs, it ended quietly.

**Measured and accepted:**

- **A 7 MB reply blocks the interface for about 250 ms**, 1 MB for about 25 ms. Reading it byte by
  byte is not the cost: reading up to each NUL at once measures the same, so the time is the
  transfer and the decoding. Replies that size are rare — a very large review. What would change the
  answer: decoding in another isolate, if a real review is ever felt.
- **The operation record is encoded once a second while something runs**: 22 ms for fifty operations
  (8 MB), 64 ms for two hundred. Thirty days of ordinary use is far below that.

**Left, named, because each is taste rather than a defect:** a few decisions made in a view rather
than its model (`_setsIn` in the shell and the egress view, reading a key file in `_sendAKey`);
`check!` read several times where one local would do; a file's label cut at `/` on a Linux-only
application; a review's diff built as one list rather than lazily; `PickAFile`'s `title` parameter,
which is the confirm button's words.

## The license is GPL-3.0-only, and *or-later* is not decided

The rest of Porelo is GPL v3, and the packages, the POM and `LICENSE` here say `GPL-3.0-only`.
**What is not decided is *or-later*.** It is the operator's to settle: `-only` cannot be relaxed
later without every contributor's agreement, while `-or-later` cannot be tightened at all. Nothing
depends on the answer.

## The client is generated from the contracts, and what the window shows is not

The calls to the daemon and to the planner go through the Dart clients generated in `porelo-contracts`, pinned to one
commit in `pubspec.yaml`, over HTTP/1.1 on the daemon's own socket. A client written by hand read each field by a
string, so a field renamed or left out of an answer showed as absent and nobody was told; now it does not compile, or
the answer is refused whole. **The types the window shows stay its own:** they hold what a page needs, among it the
words for a value not known here, and a contract that changes reaches the pages only through them.

**Not a connection kept open for several calls:** a stream would hold back what is asked beside it, and through a relay
one call that hangs would hold back all of them.

**What it costs:** a change of a contract needs its commit pushed and the pin raised before the window can use it, and
one required member missing makes a whole answer unreadable.

## A WSL distribution is reached through `wsl.exe` and the relay, never over a port

`porelod` answers only on its unix socket, which a Windows program cannot open across WSL2's
boundary. The interface runs `wsl.exe -d <distribution> --exec porelo daemon connect` and speaks
HTTP over its standard input and output, as Docker Desktop and Podman Desktop reach their WSL
machines. **Not `porelod` on TCP at localhost:** WSL2 forwards such a port to Windows, where any
program of any user could start tasks, approve at the gate or open the vault; the socket's file
permissions are the only guard, and a port would remove it. Not an ssh server in the distribution
either: it is one more service and key for what `wsl.exe` already does as the Windows user.

## The organization and the identity are asked of `porelo-client` on this computer

A person has one identity and uses it from every computer, with or without a Porelo on it. So the window asks one
command, `porelo-client`, on every system, and on Windows the identity is the Windows account's and its ssh agent's,
**not the WSL distribution's**: a distribution holds a Porelo of this computer, not a second person. A card made inside a
distribution stays there and is not read. **Not `porelo` where one is found and `porelo-client` elsewhere:** the same page
would then answer from two places, and differ when a distribution is stopped.

**What it costs:** on a computer without a vault, the first read of a private organization asks for the forge's token in a
terminal, and so does each change to it. **What would change the answer:** a vault that
`porelo-client` can open by itself.

## A stopped WSL distribution is never started by the interface

`wsl.exe -d <distribution> -- …` starts a stopped distribution, with its memory and CPU. The
interface reads each one's state with `wsl.exe -l --running -q` and `-l -v`, which start nothing,
calls into one only while it runs, and shows a stopped one as stopped for the person to start. **The
one exception** is turning systemd on, which needs the distribution restarted: asked as a question of
its own, saying that shells, services and running Porelo tasks in it end, the answer no unless the
person changes it; after a yes, `wsl.exe --terminate` and the next call starts it again.

## The Windows build is checked on GitHub's Windows runner

There is no Windows machine here, so the rule that the whole workflow runs green on the VM before a
push has one exception: the Windows build's regular check is GitHub's Windows runner, its unit,
feature and documents tests, the ZIP and the MSIX built and signed, and the MSIX installed and
started once after a copy signed with another certificate is seen refused. The operator tests on a
Windows machine from time to time, as [design](design.md#a-test-on-a-windows-machine) says how;
such a test is welcome, not required before a push or before an issue is finished. Until one is
done, the download page and the issue say "untested on a Windows machine", then "tested on
Windows on <version>".

**The exposure:** until such a test, nothing has shown the interface on Windows reaching a WSL
distribution, a terminal attached through ConPTY, a push approved at the gate, or that a second
Windows user cannot reach the distribution.
**What would change the answer:** a Windows machine here would make the test part of every
hand-over.

## The rename to Porelo carries nothing over

The interface installs as `porelo-frontend`, keeps its settings in `porelo/frontend.json` and speaks
`porelod`'s contract; nothing reads the old name's settings, socket or packages. The MSIX is a new app,
`ai.porelo.frontend`, beside the old one rather than an update of it. The old name stays only where
a sentence says what it was - the changelog's released sections and the line that announces the
rename - and `test/no_old_name_test.dart` holds every other tracked file to the new name.

**The exposure:** a person who used the interface under the old name connects their machines again
and removes the old package and app themselves. **What would change the answer:** people outside
this project who installed a release under the old name.

## A work's terminal keeps the cursor its program sets

The sign-in terminal and the vault's passphrase terminal always show the cursor while they wait for
the person, whatever runs in them hides: a pasted code has to be seen to land. The terminal of a
piece of work honours what runs in it, since Claude Code hides the terminal's cursor and draws its
own, and a second cursor there would point at the wrong place.

## The interface takes the website's colours and shapes, not its motion

The interface looks like Porelo's website - its ground, cyan, magenta, lime and amber, its rounded
surfaces with a hairline border and its logo - so the two read as one product. Unlike the website it
keeps a light mode beside the dark one, the same hues darkened for a pale ground, and every text and
mark in either holds WCAG AA (`test/ui/theme_contrast_test.dart`). Its surfaces are the website's
frosted glass laid opaque, and its moving background, glitch and typing effects stay on the website:
a blur and motion cost a tool open all day more than they give. The terminal stays dark in both
modes.

## `porelo-host down` never says Porelo is off while its down play did not finish

The down play copies the host's last state off, the drive's sync and the Matrix chats among it, before it removes
Porelo. When a step does not finish, or the host cannot be reached, the failed step says what failed and what would be
lost, and the last line says that Porelo is still on the machine and to run `down` again. The window takes Porelo off by
the machine's own setup script instead, and keeps the machine and its recovery record until that said it is done.

**What it costs:** a machine that can no longer be reached keeps whatever stands on it. Saying otherwise would let a
person take a server for clean that still holds accounts, keys and work.

## `porelo-host` is a command of its own, and the playbook runs on the host

Putting a project on a server and taking it off again is a standalone command, `porelo-host`, built
from `packages/porelo_host/` for Linux and Windows, rather than a subcommand of `porelo`: Porelo
does not run on the person's computer before the host exists, and does not run on Windows at all.
`porelo-host` copies the collection's tarball and the first play's inventory to the server with
`scp`, installs `ansible-core` there, and runs `ansible-playbook -c local` on the host itself,
while Porelo on the host writes the second play's inventory. The person's computer needs only
`porelo-host`, `ssh` and `scp` — no Python and no Ansible locally.

## Porelo rents no server

A server is rented outside of Porelo. `porelo-host` and the window set up a server the person gives by its address and
SSH host key, over ssh, and take Porelo off it again; neither holds a provider's key, creates a server or deletes one.
The host key comes from the person, since a keyscan trusts whatever answers first on the network, and it is pinned
before `ssh` connects.

**What it costs:** the person rents at the provider, reads the host key there and ends the contract themselves. In
return any server fits, whoever its provider is, and Porelo holds no credential that can spend money or delete a machine.

## The interface calls the `porelo-host` its own package ships, by path

The Linux packages install `porelo-host` at `/usr/lib/porelo-frontend/porelo-host`, and the Windows
ZIP and MSIX place `porelo-host.exe` beside the interface, compiled from the same commit with the
package's version baked in; the packaging refuses a binary that reports another version. The
release's collection tarball is packaged beside `porelo-host` for the setup adapter. The interface starts `porelo-host` by that path,
never by `PATH`, so neither an older copy on the machine nor a binary placed earlier on `PATH` can
stand in for the one built with the interface.

## An agent on a host is signed in at task start, and every ssh trusts only the key `porelo-host` pinned

`porelo-host up` installs agents and starts no task; when it finishes, the host is added as a
machine and an agent is signed in there when starting a task needs it, through the existing
machine sign-in and its reply forward. Every SSH connection uses the person's identity and trusts only
the accepted host key, refusing to scan or trust another key on screen: one sign-in
path for every machine, and no on-screen trust of a key nobody checked.

## Tresorit's installer runs only when signed under a pinned CA, checked on the machine

**What holds.** Tresorit serves one Linux installer at a fixed address and replaces it without notice, so it cannot
be pinned by its digest. Its line 2 is an RSASSA-PSS SHA-512 signature over everything from line 3 on, and line 3 is
the signing certificate with the CA that issued it. The machine wizard's drive step installs the client for a user
only when that CA's SHA-256 fingerprint is the pinned one, the CA issued the certificate, the certificate is made for
code signing and both are valid now, and the signature covers the file from line 3 on as it is. Lines 1 and 2, which
the signature does not cover and the file runs from, may only be `#!/bin/sh` (or `#!/bin/bash`), a comment to the
shell, and `SIGNATURE=` with hex, an assignment, checked here and again on the machine. The installer's own
`CHECKSUM` is a CRC and is not relied on.

**Where each check runs.** This desktop fetches the installer, splits lines 2 and 3, and takes from the chain exactly
the certificate with the pinned fingerprint, which needs only the SHA-256 the interface has. The rest runs on the
machine, as the user the client is for, with its own `/usr/bin/openssl`: `verify -partial_chain` against that one CA
alone, the extended key usage, and `dgst` with PSS over the file from line 3 on. Only then does the installer run, as
that user, never as root or Porelo's account; the folder it was sent to goes on every ending. Every machine Porelo
sets up is Ubuntu or Fedora, which carry `openssl`; this interface's own cryptography reads no certificates and has
no RSA-PSS, and Windows desktops set up machines too.

**Where the pin comes from.** The fingerprint of "Tresorit Code Signing CA 2020" was read for the host's drive, from
the installer as Tresorit's site serves it, fetched twice by separate ways, by curl and in the operator's browser,
both byte-identical. Tresorit publishes no fingerprint that could be read instead. The CA's root, "Tresorit Root CA
2014", is not in the file.

**What would change the answer.** A fingerprint Tresorit publishes, which then replaces the one read; a new CA when
this one expires at the end of 2029, which stops the drive step, naming the pinned fingerprint, until the pin is read
again in the same way.

## A task's program may write this computer's clipboard, never read it

**What holds.** In a task's terminal, what the program copies itself (OSC 52, as tmux's copy mode sends it with
`set-clipboard on`), up to a megabyte, is held and asked about in a bar under the terminal, with its size and a preview
that shows line breaks and every character that would not show, and reaches this computer's clipboard only on *Copy*.
**No write goes through without a word**, not even one of exactly the text the person just dragged across: no program
in the task is told of a drag this window selects itself, so a write that matches it is a guess, or text the task
staged on the screen for the person to drag, which no reading of the screen can tell apart. A request to read the
clipboard is never answered, since that would hand whatever was copied here to the container.

**The accepted risk:** text the person allowed with *Copy* lands on the clipboard and may be pasted elsewhere later;
the preview is what they judged it by. It stays because copying out of tmux is otherwise impossible while tmux takes
the mouse, and other terminals allow the same write without asking. The window's own copy keys copy its selection
without a question, and a paste into the interface's own terminals goes to the task it came from. What would change
the answer: copies asked about so often that people allow them without reading.

## Each repository's agent is started one after another

**What holds.** *Start an agent for each repository* starts one attended task per repository that names an agent,
one after another, each with `now: true`, and a refusal stays that row's answer without stopping the others. A
repository whose agent already runs in an attended task is not started again; a stopped one is brought back with its
session (`RESUME`), and the summary says it continues. One chat, chosen as in *New work*, holds for every task it newly
starts: once one is started the chat is locked, so a start tried again joins the others. A stopped task keeps the chat it
has, since the machine refuses to bring it back into another, and its line says so. Leaving the wizard does not cancel a start in flight, since
cancelling `Start`'s stream may stop a task half made; the wizard says the start may keep running.

## Host joining uses verified signed state and SSH

Host and project actions use the current person's agent identity and Core's accepted host and project-admin
signers. Retired VPN, local trust, host-secret and laptop-key setup paths are removed. The typed replacement
boundaries fail before an operation starts when their served implementation is unavailable; fakes do not
establish interoperability.

Existing system trust and network artifacts are not automatically deleted: removal needs an ownership check so
unrelated configuration is preserved.

An ssh to a host that the interface starts takes `IdentityFile=none` and its own configuration, never a forced
`IdentitiesOnly=yes` without a named identity, which would shut out the agent's key too. A person's own
`GIT_SSH_COMMAND` for the registry checkout is kept as it is: its shell syntax cannot be rewritten safely, so
non-interactive ssh stays that command's own concern; without one, `ssh -o BatchMode=yes` is used. The central
forge token reaches the host's push or pull only as the bare line on that command's standard input, read from the
secrets file inside a terminal; it is never on a command line, in a file, or in this program.

## One set of servers, called machines, and two lists of them

To a person there is no difference between a host and a machine, so nothing a person reads says host; *SSH host key* stays, as
ssh's own term a person compares. *Organization* lists every machine of the organization and is where a machine is connected,
prepared and managed. *My machines* is the person's own list, of those they connected to or added, and it is not joined from the
organization. A server has one page, from either list.

Taking a machine down has one name, *Take Porelo off this machine…*, as the machine itself stays the person's.

*Connect* stands on a machine's row in *Organization* and on a project's row, and connects at once. *Disconnect* ends this
computer's connection and asks nothing, as *Connect* undoes it: the machine stays under *My machines*, and nothing connects
to it by itself, after a restart either, nor does *New work* offer it. *Forget* takes the entry off the person's list and
leaves it in *Organization*, warning a machine's admin first that the server keeps running. This computer's own machine is
never disconnected or forgotten. A machine added over ssh or WSL is private: it stands only under *My machines*, and
*Forget* deletes it. A machine's row says *Connecting…*, connected or the refusal, never a forward, and a retry after a
refusal keeps the refusal on the row. Taking a machine down names the projects still on it, says that only what reached
the central forge is safe, and stays possible. A Machine Admin with no record on this computer is offered it by the
organization's card, and is told what is missing where the card is not enough.

**What it costs:** a person who wants to work on a server connects to it first, and only then finds it under *My machines*.

## A row's actions are behind one menu, and a page's lists are cards

Every row of *Organization*, of a machine's page and of a project's page holds its actions in one ⋮, as *Machines*,
*Projects* and *Forges* already did, because a row with five actions is wider than the pane. One stands beside the
row: *Connect* while not connected. A person sees only the actions
of their roles, so a row with none shows no menu, and what cannot be run stays greyed with its reason. What adds to a
section, and *Add me*, is on no row and stays visible.

A page of several lists draws each as a card: a header band with its title and count, a magnifier that opens its filter,
and a sort menu, by name and by state, and by machine for projects, the choice kept per list. No card starts folded
because it is long.
An empty one starts folded, its count 0 and its head's actions still usable; it folds when emptied and opens with its
first row, unless the person folded or opened it, which the window keeps until it closes.

**What it costs:** an action is two clicks and cannot be seen at a glance. Tabs or a table sort more naturally, but hide
the rest of the organization or cut off a row's words, which a person's roles need.

## A change that adds to or takes from a list closes onto a provisional row

Adding or removing a member, a repository, a project, a machine or an owner closes its dialog at once, and the row stands
marked as running until the source has answered and the page has read again. A refusal stays on that row in the
source's words, with a way to ask again or to drop it. A change with no row of its own, such as an address or *Create the
organization*, keeps its dialog and says what runs, through the reads after it. Nothing is shown as done before the
source's own answer.

**What it costs:** a refusal outlives the page, so it is kept with the organization per project. One change runs at a
time, so the others wait visibly. Closing the window mid-change loses what makes asking again safe, and the page then
reads what stands. None of it shortens the wait, which is the forge's.

## Each organization role answers for the one below

Owners answer for owners and Organization Admins. An Organization Admin answers for cards, projects, machines and the
admins of projects and machines. A Machine Admin answers for the machine's card, the projects it carries, its token and
taking Porelo off. A Project Admin answers for developers, repositories and the project's address. Each level may create,
change and delete in the one below, and the owner acts rarely. A Project Admin or a Machine Admin names no further admin of
their own level, which the Organization Admin does under *Organization*. A machine leaves the organization by its Machine
Admin or an Organization Admin.

A project is put on a machine by that machine's Machine Admin alone, from the project's row or page or from the
machine's *Projects* page, all through one flow and one signed change, and taken off from the same three places. An
Organization Admin does it by first naming themselves its Machine Admin, a signed change like any other. A Machine Admin
changed or replaced by an Organization Admin takes effect on a running server at its next follow, without the former
admin's confirmation. While `porelo org` names no `organization_admins`, owners act as Organization Admins.

A project under *Organizations* opens for everyone who reads the organization, a member of it or not; only its
Project Admins change it there.

## Planning is porelo-planner's, and the window keeps none of its own

The board, its moves, a story's work, its starts and reports and the way to the planner are porelo-planner's, written
once in its Flutter package as two building blocks and tested there without the window. The window lists them in
`lib/src/blocks.dart` and names the planner nowhere else, so either side changes without the other as long as the base
functions hold.

**What it costs:** a change to planning is the planner's to make, and reaches the window only when the pin moves; the
window's planning features run on the package's stand-in. What the window kept of planned starts is not carried over.

## The window only shows a task's reports

A task reports back to whoever started it through Porelo's `Report`, a one-line kind and a text, numbered per task.
The planner reads the reports of the tasks it started itself, through Porelo, and keeps the last number it read. The
window hands it nothing and takes nothing from a task: it shows a task's reports when its row is opened, and keeps per
task only the last number the person has seen, so the row can say how many are new.

## A building block's ask for a forge token follows the person's declarations

A block may ask for the person's forge token on this computer. The window has it stored in this computer's vault, by the
forge's sign-in or typed at Porelo's prompt, as it does for an organization: only for a forge named as an https origin alone, one hand-on at
a time, and following a declaration the vault already holds for that forge without ever changing it.

**What it costs:** a person whose declaration for the forge names another source than the vault changes it themselves.
**The exposure:** a program of the person's own account that Porelo lends that token to can use every right of it.

## A task on a host is certified by this computer's agent

A host starts no task without a certificate for that task's own key. The window asks for it in `Start` itself, and this
computer's ssh agent signs. The window never starts through the command line and never forwards the agent:
`ForwardAgent=no` stays. Before signing, the window checks what the host asked for, as the command line does: one
Ed25519 key, the principal `task:<project>:<task>` of the start the person asked for, and at most seven days. Renewing
runs `porelo task certify` here, since only the command line asks the agent for that. A released plan's keys are
certified the same way ahead of its starts, when the person who released it presses: the window asks the machine's stock
for that plan's purpose, checks each key it names as one of that plan in that project, never more than the count pressed
and never past the account's certificate days, and the agent here signs each; the agent never leaves this computer.

**What it costs:** a card key missing from the agent stops the start; the window names the key beside the start.

## The release in a key certified ahead comes from the window, never from the host

Each key the window certifies for a stock carries the extension `release@porelo`: what is started, its repositories,
whether its tasks read the whole project, and as the certificate's end the end the person was shown. The window makes
the value from the block's `BlockRelease` alone, before the machine is asked, and signs that one value into every key of
the press. `KeyStock` is told the release only to count the keys that fit it; its answer names keys and certifiers, never
a release, and where it asks for more keys than were released none is signed. An end later than the account's
certificate days is refused, never shortened, so the certificate never names another end than the sentence did.

**Not the release the host names:** the host is what the release limits, so a release it wrote would limit nothing.
**Not a shorter end in place of a refusal:** the person released until the end shown, and a key that ends earlier
leaves work standing that the sentence said would run.

**What it costs:** a release of more than about ninety repositories cannot be signed in one press, and a host without the
new check refuses every key with the field, so hosts get it before the first such key is signed.

## An organization may be created at an https address

A machine follows a Porelo organization with an ssh key of its own, so it cannot follow one at an https address. Creating
one there is still allowed: once such an address is typed, the dialog says that no machine can follow it and asks for the
ssh form, and preparing a machine later names Core's way to move it, `porelo setup --organization <its ssh address>
--replace`. It is not refused, as that stops a person who needs no machine, and not converted, as that needs an
authentication key the person may not have.

**What it costs:** a person who wants a machine later moves the organization first.

## The side bar is a folding tree, and only a leaf shows a list

The side bar folds open to each machine and each organization, and those to their sections, so a machine's credentials or
an organization's people are reached in a few clicks and never through a menu; a section opened under a machine shows that
machine's, whichever is current. An entry with entries under it shows facts and actions, never a list of what is under
it; only a leaf lists, under one head: the path line, a large title, a subtitle counting every row, a filter and its
main action. An action with no command yet is a greyed, dashed button saying that it waits for one. The fold and the
chosen place are kept across a restart, and a first start unfolds *My machines* and the current machine. The side bar
stands beside the page from 600 wide and is a drawer only below; the stop for every machine stays in the title bar at
every width and never goes into its overflow.

**What it costs:** a section's action is a click further than in a machine's menu, and the tree grows with every
machine and organization, so it scrolls under its foot.

## The scenarios' stub agent is the newest snapshot, checked by its own digest

A snapshot uses snapshots throughout, so the stub agent the scenarios fetch is no named version: at run time,
`integration_test/step/the_test_machine_has_porelos_stub_agent.dart` reads its folder's listing on Artifactory, takes
the newest snapshot by version order, and checks the binary against that version's own `porelo-agent-stub.sha256`. It
refuses, saying why, where the listing names no snapshot, the digest is malformed or the binary does not match it, and
names the version and digest it took. The folder keeps the newest 20 versions, and its retention stays as it is.

**What it costs:** a run cannot be repeated with the same stub once a newer snapshot is published, and the digest is
only as trustworthy as the folder that holds both it and the binary.

## A machine elsewhere's last device is revoked at the machine

Revoking a vault's last device leaves only the passphrase to open it, typed at the machine after every restart, and
the entries are lost for good without it. Before that revocation the window says so in those words. On this computer
and a WSL distribution, where the person sits, it revokes after that; on a machine elsewhere it says what it would
cost and how to do it there (`porelo vault revoke <id>`), and offers no *Revoke*. The only way into a vault with no
passphrase is never revoked from the window. Whether anyone still knows the passphrase nothing can say, and the
dialog says so.

**What it costs:** a person at another computer goes to the machine for the last device; what it saves is a vault
shut for good from a window that cannot see who knows its passphrase.

## An API key is carried to a host sealed to the host's one-use key, a subscription sign-in never

A host's provider row offers *Import from this computer…*: this computer's vault entries of the provider and the API
keys the local agents hold, side by side. A subscription sign-in is neither carried nor taken over from an agent, since
a copy cannot be renewed and ends by itself: the window says so and leads to the agent's sign-in on the host. The host makes a one-use key (`CredentialReceiver`), this computer's Porelo
seals the one chosen to it (`SealCredential`), and the host opens it under the name and kind sealed
(`ReceiveCredential`). The window holds only the ciphertext, for the one call that hands it on; no value or
ciphertext is shown, logged or put in a command line. A kept entry is replaced only on asking, with a fresh key and a
fresh seal, since the host's key is spent after one receipt. This computer's own page and a WSL distribution's offer
no carry.

**What it costs:** a key kept here reaches a host only while both Porelos answer these calls, a host's providers are
read again after each carry, and a person with a subscription signs in once on each host; what it saves is a person
typing or copying a key onto each host, and work that stops when a copied sign-in ends.

## The window hosts building blocks and knows none by function

A part of the interface with a subject of its own is a block compiled in, and the window offers it base functions that
name no subject, so a change of the block changes no window code. A block runs in the window's process: it is trusted
as the window's own code is, and containment keeps its mistakes to its element, not an attacker out. What is not
contained is an error in layout or paint, and a call that never ends.

## A block reaches a machine's service through one more forward on the card's master

A block's connect to a service on a machine of a host card adds one forward, `ssh -O forward -L <local>:<far>`, to the
ssh master the window already holds for that card, from a socket in the account's runtime directory here to the
service's socket in the runtime directory of the account the window logs in as there. No second ssh is started, no port
is opened and the block learns no address: it gets a connection whose every open is a new socket. Before each connection
the window asks the machine, through its `sh`, whether the socket is there and, where it has python3, whether it takes a
connection, since through a forward an absent socket, one that refuses and one that answers look alike until a byte
comes, and the local end is used only once it is proven made by that master and held by its descriptor; one not made by
it is refused as not proven and the forward cancelled. The forward is cancelled when the last connection over it is
closed or the machine's connection is let go.

**What it costs:** every new connection asks the machine once over ssh, about the time of one round trip, and a service
a block uses is reached only while the machine's connection is up; a restarted service is reached again without a new
forward.

## A block reaches a service in WSL through a relay for each connection

On Windows a block's connection to a service in the WSL distribution that is this computer starts
`wsl.exe -d <distribution> --exec porelo daemon connect --socket <path>` for each socket it opens, the way the window
reaches the daemon itself. The relay checks nothing of the socket it is given, so the window proves it first with `stat`
there: the runtime directory, the folders and the socket the account's own, no link among them. A distribution started again
may run programs as another account; the proof is made anew for that one.

**Not one relay carrying every connection:** that needs a protocol of its own at both ends, and a planner's change
stream would hold up what is asked beside it. **Not the service on a port at localhost,** for the reason the daemon is
not.

**The proof is made once for a connection, not before each relay:** only the account itself and root can change what
lies in a runtime directory proven the account's alone, and a `stat` there costs as much as the relay.

**What it costs:** about a quarter of a second for each relay, the start of `wsl.exe` and of `porelo`, and before it one
call of `wsl.exe` that asks whether the distribution runs. Between asking
whether the distribution runs and starting the relay it can be stopped, and is then started again; `wsl.exe` has no call
that refuses to.

**The same way serves a host from Windows:** there `connect` to a machine of a host card starts the relay over an ssh
login of its own. Windows' ssh can listen neither on a unix socket nor on a named pipe and cannot keep a connection for
others. **Not a port of the loopback address:** every other account of that computer could act as the person through it,
since the planner asks for no login. A login costs more than the relay itself, so some relays wait ready, their login
done and nothing asked, in the distribution and to a host alike; the person sets how many. Each one costs the host about
27 MB while a page is open.

## The window sends its traces with code of its own

The window writes OTLP over HTTP as JSON itself, in `lib/src/telemetry/`, and finds the trace a call belongs to by the
zone it runs in, in `packages/porelo_block`.

**Not a package from pub.dev:** OpenTelemetry maintains none for Dart yet, only others do. The window needs a small part of the
protocol, spans, three measures and log lines, as JSON, which every collector takes beside protobuf. A package would
bring its own way of keeping the running span, which a building block and the window would have to share, and would send
to one collector, while each host's records may go to that host's alone.

**Only a fixed sentence of each log line is sent, not the line with names taken out:** most lines hold a program's or a
person's words, and no pattern finds a name in them.

**What it costs:** the protocol's form is held by this repository's tests alone, and who reads a line in a collector
looks up its words in `frontend.log` by the trace's id.

## A folder of the machine is given to a task after a reminder

A person may give a task one folder of the machine it runs on. The window says that this is potentially insecure, names
the folder and the machine, and lets the person do it all the same: it protects them from the task, not from their own
choice.

**The reminder comes each time a task is made with a folder, and its answer is never kept**: a remembered yes would be
given to a folder or a machine it was not meant for. A stopped task that is started again keeps its folder and asks
nothing. **The reminder says that Porelo changes the folder's access list**, since that change
stays on the person's own files.

***Recreate* gives the same folder again and asks with the same reminder.** Where the folder would be lost it holds the
task instead of making it without one.

**What it costs:** a person who starts many tasks on one folder reads the same reminder each time, and a task whose
record the machine cannot read is not recreated from the window.

## A file out of a task is potentially insecure

A person may download one file out of a task, running or stopped, to this computer. It does not pass the gate, nobody
reviewed it, and its name and content are the agent's. So a sign stands wherever it is offered, and a reminder before
each file says why; the button under it is the answer for that one file, and nothing of the file is fetched before it.
It is not refused, since Porelo protects a person from the agents and not from their own choices.

**No "do not ask again":** each file is another one, and an answer kept would speak for files nobody has seen.
**The window never opens the file:** saving runs nothing, opening may.

**The file stands at its place only once it is whole.** Its parts go into a folder beside that place, of a random name
and closed to every other account, and it is moved once its size and SHA-256 are the ones first named. The move itself
refuses a file that came meanwhile, unless the person had agreed to replace one. **Not a file of a known name beside the
place:** another program could wait for it, or a link of that name lead elsewhere.

**What it costs:** a window that is killed leaves that folder with what had come. Some file systems, a network's among
them, know no move that refuses; there the window looks right before it, and a file made in that moment is replaced.
