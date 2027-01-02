# The backend API

Everything this interface does, it does by calling Porelo's daemon, `porelod`: HTTP/1.1 over one unix
socket that only its owner can open. No port is involved, and no login.

## The contract

The daemon's calls stand in the OpenAPI documents of `porelo-contracts`, one for each part (`TaskControl`,
`Gate`, `Vault` and the others). The window calls through the Dart clients generated from them,
`porelo_contracts_daemon`, whose version `pubspec.yaml` pins to one commit; no name of a call or a field is
written by hand in `lib/src/client`.

A running daemon serves what it answers itself: `dart tool/contract.dart` in this repository prints what it is and
its OpenAPI document, and works against a forwarded socket too.

## The two commands the window runs here

The organization, the person's identity and card, a project's entry and the certificate of a task on a host are asked of
`porelo-client`, on Linux, Windows and macOS with the same arguments and the same JSON in UTF-8. It needs no daemon and no
vault. On Linux it is found where `porelo` is; on Windows it lies beside the window's program, on macOS inside the app, and
the forge adapters lie beside it as `adapters/<name>/adapter`. A missing or older command is said with the package to
update, and no other program is asked instead.

`porelo` keeps what this computer's daemon or vault answers: `host give-up`, `host unlock`, the vault, a local task's
certificate and `org host refresh`, which hands on a token declared in this vault. On Windows it runs in the WSL
distribution that is this computer.

- **A first read of a private organization on a computer without a vault** answers with exit 0, `stale`, and
  `stale_why.cause` `forge-token-needed`; `setup --organization` ends with 77 and that `reason`. The window then runs the
  same command once in a terminal, `org --refresh` for a read, with `--ask-token` or, where the person's KeePassXC file is
  known, `--token-from-keepassxc FILE`. The command uses the token for that call and keeps it nowhere; the window never
  sees it and reads again without a terminal. A read the window makes by itself opens no terminal.
- **A write to a private organization on such a computer**, an `org`, `project` or `identity` one, ends with 77 and
  `reason` `forge-token-needed`, and nothing is written. The window runs the same command once in that terminal, with the
  same `--base` and `--id`: exit 0 there is a write that succeeded, any other end is said by the `reason` and `words` it
  answers, and one without them leaves the first refusal. A write whose terminal ended without an answer may have been
  made, so it is asked again under the same `--id`.
- **A command that got no token**, as none was typed or the KeePassXC entry holds none, ends with 64 and `reason`
  `no-token`. The window says so in its own words and offers *Try again*, which opens the terminal anew.
- **`identity propose` that proposes nothing** answers a `reason` and `words`, which stand above the empty form; without
  them the form says nothing of it. For `forge-token-needed`, no vault here, and `usage` where no
  organization is read, so no forge is known, the window says
  it in its own words, since those of Porelo name a command.
  A command that runs in a terminal anyway, for a key in KeePassXC or a backup key, takes that option from the start; the
  terminal then asks for the token only where one is needed. `identity revoke --lost` files nothing and never takes it.
- **Before a backup key is made or used** the window runs `porelo-client --version`, so that a missing command is said before
  a file is chosen; its answer is not read.
- **An https address that is read over ssh alone** ends with 77, `reason` `address-needs-ssh` and the ssh form in
  `address`, null where Porelo cannot say it.
- **The account's settings** come from `settings --json`, the values of the daemon's `accountSettings`, where this computer
  has no Porelo, or one whose daemon does not answer and never gave them. An answer that fails or cannot be read leaves
  none, and what needs a limit refuses.
- **A change that needs the forge's API** ends without a vault with 77 and `vault-shut`; the window shows its words.

## A project's source, address and removal

### Source and address reads

No method says where a project comes from: `porelo project list --json` answers each project's `source`
(`organization`, `local` or `built-in`), `role`, `locked`, `host` and `opened`, and `porelo project show
PROJECT --json` its `address`. *Refresh* reads again; a host's effect is
`porelo-host org refresh` on the host, from the host's page. These answers are kept in `Organization`, read only when a person's
view needs one, one at a time, and for five minutes or until *Refresh*. A project with no readable
address matches no forge, and says so.

### Numbers of repositories

`porelo org --repositories --json` answers what `porelo org --json` does and, for each project, `repositories` with its
`count`, `read_at` and `cause`: `count` is null where it was never read, and a `cause` beside a `count` says why the kept
number is not a new one. A `cause` the window does not know is said as a forge that was not reached. `porelo project
show` answers a member and a non-member alike, `me` being null for the latter, and its `repositories` carry a `cause`
where their list could not be read.

### Kept and checked organization state

- `porelo org` and `porelo project show` answer the state Porelo kept at once, `stale` with its `checked_at` and
  `stale_why`, and check the organization afterwards.
- The window shows a stale answer at once as the last read, saying when it was checked and why and offering no change
  from it, then asks again with `--refresh`, which waits for the check, at most 60 seconds.
- A check refused or not ended leaves the kept state, said with what stopped it; only a host key the person declined to
  trust stops the read.
- A kept state never replaces a checked one, and a stale project's `cannot-say` repositories are said as an organization
  not reached, with when and why, never as none.

### Repository addresses

`porelo project show` names each repository's `upstream` and `central`. *Add a repository* always names the address
typed as `central`, and as `upstream` too unless a machine's local address is known. A `central` said empty means a
machine takes nothing from that row, and the project's page offers to name the row's own address by `porelo project
repository change --central`; a `central` not said at all is not warned about.

### Project removal

`RemoveProject(name, dryRun?, force?)` answers a `Deletion`. It is offered only for a project whose `source`
is `local`, and not while the source cannot be read or the answer is `stale`; the daemon refuses a project
of the organization and `default` all the same. A daemon without it is `FeatureNotSupported`, for that
feature alone.

### Leftovers

`Prune(apply?)` lists what nothing on the machine owns any more (`removes`, `keeps` with `holds`, `unchecked`) and removes
it only with `apply`; `includingWork` is never sent.

## Connecting

Locally, the socket is at `$XDG_RUNTIME_DIR/porelo/porelod.sock` — normally
`/run/user/<uid>/porelo/porelod.sock`. It is owner-only, so the filesystem is the access control;
there is nothing to authenticate against.

Remotely, forward it:

```
ssh -L /tmp/porelod-remote.sock:/run/user/1001/porelo/porelod.sock user@host -N
```

and open `/tmp/porelod-remote.sock` instead. **That is the entire difference between a local and
a remote Porelo** — one string, and the interface has one transport for both. Streaming works through the forward
unchanged; measured, an event raised on the far machine arrived 0.4 s later.

`ssh` creates the local endpoint owner-only, so the forwarded socket is no more exposed than the
original.

A building block's service on a machine of a host card is reached the same way, without a second ssh: the window adds
one forward to the card's master, `ssh -O forward -L <local>:/run/user/<uid>/<service socket>`, and cancels it with `-O
cancel` once the block's last connection over it ends. It asks over the master first, through the machine's `sh`,
whether the far socket is there (`test -S`) and, where python3 is there, whether it takes a connection, since a forward
to an absent socket or to one that refuses accepts the local connection and closes it without a byte.

## Speaking it

A call is a `POST` of a JSON object to `/<contract>/<call>`:

```
curl --unix-socket $XDG_RUNTIME_DIR/porelo/porelod.sock \
  -H 'Content-Type: application/json' -d '{}' http://localhost/TaskControl/List
```

- **One answer** is a JSON object with status 200.
- **A stream** is asked for with `Accept: text/event-stream` and comes as server-sent events: `more` for each answer
  but the last, `last` for the last, `error` for a refusal after the stream began. `Watch`, `Tail` and `Start` answer
  either way; `Prompts` only streams and refuses a call for one answer.
- **A refusal** is `{"error": "<name>", "parameters": {...}}` with a status of 400 or above, told apart by its name.
  It is an answer, not a fault: `HOLDS_WORK` from `Stop` is the gate working.
- **Each call has a connection of its own**, closed when its answer is whole or its caller leaves. An answer that is
  no stream has 30 seconds unless its call says otherwise; a stream has no limit. One answer, and one event of a
  stream, may be at most 8 MiB.

`lib/src/wire` holds the connection and what the generated clients send through; `lib/src/client` holds the calls and
the types the window shows.

## Meeting a daemon of another version

- **Whether a daemon can be talked to is decided by `Info`**: it names the contracts it serves, and one with
  `TaskControl` among them is a Porelo. No version is compared.
- **What it offers is said by `Describe`**, asked at each connection right after `Info`: the functions, each a contract
  by its name, and the protections it keeps for a task. `TaskControl` is the core and always offered. A call of a
  function `Describe` does not name is never sent, and its pages, rows and actions are not shown for that machine. A
  daemon without `Describe` is one this window cannot use, and is shown so.
- **A protection it does not name counts as missing** and is said on the machine's page and at each of its tasks, but
  for `security_label`, without which tasks start too: a task that lacks it says so itself. A word this window does not
  know is shown as it is. The machine's page asks `Describe` anew when it is opened and at *Check again*, since a
  protection the machine could not check in time is left out of that answer too.
- **What one task lacks is said by the task itself**, beside what its machine lacks: `Task.weaker`, `runtime` and `lacks`.
  A weaker task carries a mark wherever the window names it, its own protections first, no sentence twice. `weaker`
  absent reads as true, and a runtime that was not recorded reads as not known, never as protected. The same three on
  `PendingPush` and `ReviewAnswer` keep the mark once the task is removed.
- **A message names its sender's protection itself**: `HeldMessage`, `TalkEvent` and `TalkAnswer` carry the three only for
  a sender that is a task of this machine. Without them nothing is claimed of the sender.
- **After a task's start, made here or elsewhere, the window asks `Describe` twice**: at once, and again 31 seconds
  later. A start can give the machine a protection back or be the first to run without one, and the daemon repeats one
  reading for 30 seconds, so the first answer may be from before the start.
- **A call a daemon lacks although it offers its function costs one feature, not the connection**: it answers
  `MethodNotFound`, and the window turns that feature off and keeps the rest.
- **A value not known here is shown, never thrown on**: `Outcome` and the other closed lists arrive as plain text, and
  a member the window does not know is passed over.
- **An answer that lacks a member its contract requires, or has one of another type, is refused whole**:
  nothing is shown from it. It is said as an answer the window cannot read, never as lost contact, and the machine
  stays connected.

`Info` also reports the daemon's build version. The interface shows it, for bug reports, and gates no feature on it.

## What is there

The OpenAPI documents carry the detail, a comment per call and per field. The shape of it:

### What exists

- `List`, `Watch` (streams), `Projects`, `WatchProjects` (streams), `Agents`, `Credentials`
- `Agents` is also asked once for each connection as soon as the machine lists a task, a start or a waiting message, for
  what it calls its agents (`label`). An agent it has no such name for, or every agent where it refuses, keeps its word.

### How long the window waits

- `Limits()`, read once per connection: the four factors (`services`, `machines`, `polling`, `retries`) the window's
  time limits for that machine follow, and the limits line, which the window passes on unchanged as `--limits` to a
  Porelo program it starts.
- A daemon that does not answer it is said in the machine's details, and its waits stay at what it last gave, 1.0 before
  the first read; what must run before the first read runs with what the machine last gave.
- `AccountSettings()`, read right after: the person's settings in whole days; a host's certificate is signed for at most
  `certificateDays` days and five minutes, and none is signed while this computer's Porelo has not given them

### What a machine has installed

- `Installation()`, read when the machine's *Installation* entry opens and again on its *Read again*: `kind` (`minimal`,
  `local` or `host`) and each of the features (`matrix`, `forge`, `kvm`, `vm-pool`, `filter`, `gvisor`) with its `state`
  (`installed`, `absent`, `installing`, `removing`, `partial` with the run that `stopped`, or with none
  where Porelo set nothing up in it yet, or `unread` with its `reason`), `before` (every part stood there before
  Porelo), `missing` (the parts a partial one lacks, in words to show) and its `holders`, each as
  `porelo feature holders --json` gives it. `InstallationUnread(reason)` refuses the whole answer, said with its reason.
- `before` and `missing` come with every feature; an answer without them is refused. A feature with `before` is said to
  be already on this machine and is not offered to be taken out.
- After a change the window reads `Installation()` once more, waiting for the connection where the change ended it; until
  the answer is there the features read before stay, said to be of before, and no change is offered. A call that loses
  the connection while the machine stays connected is tried four more times over 15 seconds, then its problem stands.
- `kind` is not shown. It decides the call of the installation's entry: wherever it is not `host` an install names the
  machine's own login with `--person`, and a removal after which nothing needs the set-up asks whether that goes too.
- A kind or a state the window does not know is refused by its name, and a refused or unserved call is said as not
  read: neither is ever shown as minimal or absent. A feature the answer leaves out is shown as not read.
- The window reads porelo-host's records only through this call, never from the files.
- Each known feature has a short description and an information button explaining its purpose, requirements and
  removal. An unknown feature shows its name without an explanation or a change button.
- *Install* and *Take out* read a plan, then open a dialog for confirmation before anything runs as root. The same
  dialog holds the manual command behind *Show the command*, with the final removal flags and the machine's login
  where required. A missing login or installation kind is said in place of an incomplete command. Dismissing the
  dialog drops the plan. The filter warning, the question about unneeded setup and the removal checks still apply.

### A start a host certifies

- `Start` with `certify: true` gives one `certify: {start, key, principal, key_id, valid_before,
  certifiers}` in its stream; the window checks it, has the local agent sign and answers `Certify(start, certificate?,
  refused?)`.
- A wait ends at five minutes or when the stream closes

### Keys certified ahead for a plan

- `KeyStock(project, purpose, count, until, release: {work, repositories, wholeProject})` counts only the unused keys
  whose own release covers this one, and answers `wanted: []{name, principal, key, key_id, until}`, `left` and
  `certifiers`; the window checks each key, has the local agent sign it until the earlier of the order's end and the
  key's `until`, since a key kept from an earlier call keeps that call's end, with `-I <key_id>` and
  `-O extension:release@porelo=<value>`, the value it made from the press alone, and hands the lines to
  `CertifyStock(project, purpose, certificates)`, which answers `left` or `StockCertificateRefused(name, reason)`. The
  answer carries no release, and nothing of it goes into the value.
- Both refuse `VaultLocked` while the machine's vault is locked; the window then waits until `credentials()` reads
  open and asks again for that order alone, until the order is cancelled.
- `MethodNotFound` on `KeyStock` means the daemon has no stock: certifying is not offered there. Every field of both
  answers is required; an answer without one is not read.

### A carried project

- A row of `Projects` with `carried: true` and an empty `file`: the host carries it and this person has not taken it
  here.
- `TakeProject` takes it, once, at a person's act, and answers `{file}` or `{reason, words}`; a list never takes

### A project's services

- A row of `Projects` names no services yet (see `Contract-Gaps.md`).
- The project's page has a place for git, reviews and builds, one row each with its adapter and address, and no other
  service; until the contract names them it says that the machine names none.

### A repository on its machine

- A `Repository` of `Projects` says `carriedHere` (whether this machine, a host of the project, carries it; absent on a
  machine that is no host of it), `tasks` and `running` (its work, and how much is up), `central` with `centralWhy` (how
  the host forge's copy stands against central, as the host last said; new values may appear), and `ahead` with
  `aheadMeasured` (the commits for central, as last answered).
- `tasks` and `running` come with every repository; the others may be absent. The window takes each on the project's
  page opened from a machine, its rows' start and the repositories *New work* offers; where one is absent it says
  what it said before or *not reported*, never 0 and never up to date

### A start of several repositories

- `Start` and `CanStart` take `sources`, each an `address` with an optional `branch` and `directory`, and `checkout`, a
  `name` with an optional `folder`: both or neither, and then no `repository` and no `from`. The project is `default`
  for the person's own forges, and otherwise the project whose repositories they name.
- **The start goes only on `READY` with one `READY` check for each source, in their order**: a failed, late, unreadable
  or missing answer holds it in every mode, and so does an outcome the window does not know. `pushChecked` other than
  `true` is a warning, never a refusal.
- `ForgeRepositories` and `RepositoryBranches` answer a `reading`, which a later search gives again, and `paged` where
  there are more rows; `ForgeRepositoriesPage` and `RepositoryBranchesPage` read on by the `reading` in `paged`. A row
  that cannot be read, or a page that does not move on, is a failure, never a shorter list.
- `Subtrees` names a checkout by its path, or by project and repository; `KeepSubtreeSource`, `ForgetSubtreeSource` and
  `PullSubtrees` take it the same way. An `addressFrom` of `remote` or `project`, or one the window does not know, is a
  suggestion until it is kept.
- A start in a checkout on this computer, or in a WSL distribution on it, sends `repository` alone. `Subtrees` is
  asked by the checkout's path until the machine has the repository, then by project and repository, and `CanStart.sources` holds a check for each subtree and for each
  submodule beside one: any that is not `READY`, and a `READY` answer that leaves a subtree out, hold the start.
- `AddToDefault` takes either `upstream`, an address, or `checkout`, a folder on the machine, never both. The window
  sends a checkout by its folder alone, each time the start's repositories are left and before `CanStart`, and takes
  the entry the answer names. `NoSuchCheckout`, and `InvalidParameter` for a checkout without a commit, hold the step
  and are said.
- `CanStart.target` says where approved work would go: its `kind` is `CHECKOUT` (an `address` that is a folder on the
  machine), `FORGE` or `SOURCES`. With `CHECKOUT` nothing of a subtree holds the start. It is absent in an offline
  project and without a gate.
- `Start` and `CanStart` take `online`, sent only as `true` and only for a start from a checkout in *Default* the
  person chose it for. `Machine/Checkout.central` is the address shown for it before the start, and `CanStart.target`
  after. The task works on an entry of its own, so its `repository` is not the one named at the start.
- `ONLINE_REFUSED` holds a start, a guarded one too, in the words of `detail`. `FORGE_CREDENTIAL_MISSING` is shown with
  the address and the command of `missingForgeCredential`, `SIGNING_KEY_MISSING` with `addKeyCommand`; both hold the
  start until the machine is asked again.
- After `KeepSubtreeSource`, `ForgetSubtreeSource` and `PullSubtrees`, `Subtrees` and then `CanStart` are asked again.
  Only `NotThatSource` is taken as nothing changed.
- `Subtrees` that fails holds the start only where `Repository.subtrees` names some; `NoSuchCheckout` is otherwise no
  fault, and a machine without the call starts as before.
- `PullSubtrees` is sent for one directory at a time, and only its own `pulled` or `unchanged` counts as its end: no
  word, an empty or an unknown state is said as not known. `moved` absent is said as not checked, with `movedWhy`.
- The calls that ask several forges or addresses are given three minutes.
- `SourcesRefused`, `CheckoutRefused`, `NotThatSource`, `ForgeReadingGone` and `CheckoutNotClean` are each a refusal of
  their own. A step `CHECKOUT` names its `directory`, and one run shows one for each.
- `AccountSettings.checkouts` is the machine's place for checkouts.
- `Folder` lists the folders in one folder of the machine, without a `path` in the account's home, at most 1000 a page;
  `next` is the `from` of the page after it. A page that does not move on, or an entry without a name or an absolute
  path, is a failure, never a shorter list. `hidden` is sent only where hidden folders are shown.
- `Checkout` names the `branch` and the `origin` of a checkout; an empty one is said as none and never guessed.
- `FolderRefused` names the `path` and why: `NOT_THERE`, `NO_FOLDER`, `NO_ACCESS` or `NO_CHECKOUT`.
- Each `Folder` and each `Checkout` goes over a connection of its own, which is closed after 15 seconds or once the
  person goes to another folder, so a mount that does not answer holds back no other call.

### Running tasks

- `Start` creates or brings back and streams the build; `Stop` keeps it; `Remove`.
- `Start` takes `hostDirectory`, a folder of the machine by its whole path exactly as `Folder` named it, only together
  with `hostDirectoryAccepted: true`. The form and *Recreate* send both or neither; a task started again, a review, the
  starts of several agents, a dry run and a planner's order send neither. Both go by the function `HostDirectory`, which
  counts as offered only where `Describe` named it. `HostDirectoryRefused` names the `path` and why: `NOT_ACCEPTED`,
  `NOT_THERE`, `NO_FOLDER`, `KEPT_CLOSED`, `NO_ACCESS_LISTS` or `REPLACED`; it answers a task started again too.
- `Task.hostDirectory` holds the `path` of the task's folder, empty for none. Left out it means *not known* only from a
  machine that offers `HostDirectory`, and *Recreate* then holds the task; any other machine gives no folder, so there
  the task has none.
- `CheckoutPullRequests(checkout, branch, cursor)` gives the pull requests open from a checkout's branch, page after page
  until no `cursor` comes: a page may be empty and still have one, so that none is open is said only at the end. A
  cursor named twice ends the reading as a failure. A reading nobody waits for any more is given up.
- `StartReview(checkout, url, agent, text, certify, online)` streams as `Start` does and names the review's `task` on
  every reply. The machine puts the checkout into `default` itself. `agent` is left out only where one is installed.
  Before it the window asks `CanStart` with `default` and the agent alone, without a repository, so
  `NO_REPOSITORY_CHOSEN` there means that nothing else is in the way.
- `online` is sent as `true` for an online review and left out for a guarded one. A task that reviews again keeps its
  class, read from its own row (`Task.securityClass`), so for an online one `true` is sent every time. The other class is
  refused with `ReviewKeepsClass`, said with its `task` and `securityClass`; an empty one cannot be read there.
- Before an online review `CanStart` is asked with `online`, the checkout's `repository` in `default`, the pull request as
  `place` and the rights `reply` and `openThreads`. A task that is there is asked about as a new one, so only
  `SIGNING_KEY_MISSING` is taken from that answer, and the rest from the question above.
- `CanStart` judges `online` on a repository of `default` alone, so a checkout not in it yet is not asked about as online.
  A missing key is then told by the start's reason `certification_refused`, with the last reply's `output` as its words.
- `Start` and `CanStart` leave out an input whose function the machine does not offer where it asks for nothing (`null`,
  `false`, an empty list or map) or is the window's own addition (`certify`, `from`). What a person or an order chose is
  sent, and its refusal shown. `rights` belongs to the core and is always sent as given.
- Where `Gate` is not offered, the start form, its `CanStart` and the dry run send `noGate: true` and no repository: the
  task works in an empty folder. A task whose `workspace` is `none` is started again with `noGate` on every machine. One
  that is `readOnly` or `allRepositories` has no gate and never carries `noGate`; without `Gate` it is started again with
  that input. Any other task is not recreated there, since the machine could not make it again.
- Memory: `Task.endedBy` (`memory_limit`, `person_memory_limit`, `machine_memory`) says which bound ended the latest run,
  read only while that run is over, for a task a person works in too; another word changes nothing. `CanStart`'s
  `MEMORY_SHORT` holds the start in every mode until it is asked again, and `Start` refuses with `memory_short`.
- Runtime: `Task.runtime` and `Task.lacks` say what the task's container runs under and which protections it is without,
  shown in its details for every runtime but `standard`. Both absent is said there as not known. `CanStart`'s
  `RUNTIME_UNAVAILABLE` holds the start in every mode, and `Start` refuses with `machine_unsupported` or `gvisor_being_taken_out`.
- Runtime notice: `CanStart` answers `runtimeNotice` (`runtime`, `lacks`, `id`) until a start on the machine named its
  `id` in `runtimeNoticeShown`. The form, *Start agents*, *Start again* and *Recreate* show it before anything is sent, and
  the window keeps nothing of it. *Start again* and *Recreate* ask `CanStart` for it alone: a check that fails, or a
  machine that does not answer it, stops neither, and the notice stays to be said. The form holds the start where the
  notice came or changed with the last check. `StartReview` has no member for it.
- Helpers: `Task.helpersEnded` names each helper that is gone because memory ran out, with the bound where it is known
  (`memory` where it is not). Absent says only that nothing is known, never that all helpers are well.
- `Tail` follows a log. Every reply's `offset` is the byte position of its first line in the log named by its opaque
  `of`.
- The first reply fits one encoded message and may hold fewer lines than `last`, which does not mean no earlier lines
  exist.
- `LogBefore(task, log, of, before, lines, formatted)` answers a page of the lines before a position `Tail` or
  `LogBefore` gave, with the `of` that `Tail` gave for that log, as `{lines, offset, atStart}`, read when a log is
  scrolled to its top.
- Any refusal, a missing method included, is said with *Try again*, and `NoSuchLog` keeps the lines held and reads again
  from `Tail` where it still serves the log.
- A new `of` on a later `Tail` reply replaces the previous run and its positions.
- A `Tail` reply without `offset` or `of` is refused whole and said as a failure; only the position or
  `LogBefore.atStart` determines whether earlier lines remain.

### The starts under way

- `List` and `Watch` carry `starts: ?[]RunningStart` beside `tasks`: every start from the moment its arguments were
  accepted, whoever began it, and a failed one as long as the machine keeps it. A reply without `starts` says nothing of
  them, which is never shown as none. Starts and tasks are taken from one and the same reply, and a `List` answered after
  a newer `Watch` is dropped, so a start is never gone before its task is there.
- A task with a start in state `STARTING` is not up yet, though its container may be: its row is the start's, and no
  terminal is offered. Once that start is gone and the task runs, it is *Ready* until its terminal was opened in this
  window; the window keeps that for itself, and only while it runs.
- `done` and `of` are shown only where both stand, `secondsLeft` only where it stands and the machine answers. A failure
  is said from `refusal`, else from `detail`, else from the failed step's `cause`; `reason` is never shown.
- `StopStart(id)` ends the start of that `id` and no other: `STOPPED`, `ALREADY_OVER`, which is no error, or
  `NOT_STOPPED` with its `detail`.

### A restarted host's held starts

- `List` and `Watch` carry `startsHeld: ?[](kind, id, since, by)` and `restartedAt: ?string`. A reply without `startsHeld`
  is not answered and shows no word of a restart; an empty list is no hold; one entry with an empty `kind` or `id` makes
  the whole list not answered; a `kind` this build does not know is shown by its word, never as none. The window keeps what
  a machine said only while it answers: a machine that does not is shown neither as restarted nor as released.
- `LiftStartsHold(kind, id)` is the person's Go on, asked on the person's own connection with the id that was read; it
  answers `listed`, the unattended tasks put on the come-back list. `NotHeld` reads the list again and counts as lifted
  unless a newer hold of that kind stands, which is shown as its own, or the list read again is not answered, which is
  said in the confirmation and never as lifted; `NotLiftable` and `NotAllowed` are said in words in
  the confirmation. A machine without the call is `FeatureNotSupported`.
- A start refused `StartsHeld` is said in words for each kind its `holds` name: a restart's with the host's page and Go
  on, an emergency stop's with the host's page and *Lift the stop*, the host's as one only the host lifts.
- Kinds read: `restart`, `emergency` (an emergency stop's, lifted by the person) and `host` (set by the host, with its
  `reasons`, such as `lock` and `down`, and `NotLiftable` for the person). `by` is `<kind>:<id>` (`person:cli`,
  `person:socket`, `host:porelo-host`), said in words where the window knows it and by itself where not.
- `Panic` answers `hold`, the emergency stop's hold that stands after the stop (on a dry run the one already standing),
  and `holdFailed`, why it could not be written; a stop always sets it, also with nothing running, and its preview says
  so. Both are words of the stop's dialog only: what the window shows of a hold is read from `List` and `Watch`.
- `LiftStartsHold("emergency", id)` lifts the stop's hold alone and answers `listed` empty.
- `Task.afterRestart` (`HELD`, `WAITING`, `BACK`, `NOT_BACK`, `PERSON`, or a word this build does not know, shown by
  itself) and `afterRestartWhy` are read from `List` and `Watch`. `TaskRecord.resumedAt` is not read.

### A task's terminal session read without attaching

- `Screen(task, last?, escapes?)` answers `lines`, `live`, `of` and `end`, the byte position of the end of porelod's
  recording of the session, absent where none is kept, with `of` the opaque name of that recording (`""` without one).
- `ScreenBefore(task, of, before, lines, escapes?)` answers `lines`, `offset` and `atStart` for the lines before a
  position `Screen` gave as `end` or it gave as `offset` (any other is `InvalidParameter`), `lines` 1 to 1000.

The terminal's *Earlier output*:

1. Asks `Screen` for the 10,000 lines a session keeps at most and shows them. The recording is not asked yet. Nothing in
   the answer says whether the session dropped older lines, so that is never concluded from it.
2. Once the reader reaches the oldest line, asks `ScreenBefore` with that same `of` from `end` in pages of 1000 until
   `atStart`, with `escapes`, and draws each line itself: a program moves the cursor over a gap instead of writing
   blanks, and the plain text loses it.
3. Matches `Screen`'s lines against the recording's from the newest line backward, across pages (trailing blanks
   ignored, and the blank lines at the recording's end, which `Screen` leaves out), drops every line equal to its
   counterpart, stops at the first that differs and takes the older ones whole. Where fewer than all matched, a line
   between the two says that the recording's may repeat the terminal's.

- `atStart` says only that nothing older is kept, which is not the session's start.
- Both paging calls require `of`: omitting it is `InvalidParameter`, and a name that no longer matches is `NoSuchLog`
  even when the new output has grown past the old position.
- On `NoSuchLog`, earlier output starts again from `Screen` and replaces the previous recording, and a line says
  so; repeated replacement is said as a failure.
- An `end` of 0 under several lines on the screen is a program that draws its whole screen anew and never ends a line,
  as Claude Code does: nothing of its recording comes back, so `ScreenBefore` is not asked, and *Earlier output* sends
  the reader to the wheel in the terminal, never saying that nothing older is kept.
- No `end` reads as *not kept*; a refusal, a call the daemon does not serve included, is said, never shown as the
  session's start

### A task a building block orders

`Start` uses exactly the order's project, repository, agent, model, mode and prompt, and the parts the order names,
unchanged:

| Part | Condition |
|---|---|
| `now: true` | The start counts as made once Start streams the step `AGENT` in state `STARTED`, its container named there or else the task `List` newly shows. Start's final reply comes only when the agent's run ends. |
| `readOnly`, `allRepositories`, `noGate` | Only where named. |
| `repository` | Left out beside `allRepositories`, where Porelo refuses it. |
| `place`, `readLanded`, `projectServices` | As the order names. |
| `rights` | Always: an order naming no right as `[]`, never left out, since Porelo gives an absent list its default set. |
| `credentials`, `clearance`, `upstream` | Never: an order has no member for them. |
| `writeAs` | Never: Porelo refuses it, and an order naming it starts nothing. At a pull request a task writes as the forge instance's account. |

- A start Porelo refuses with `StartRuleBroken` or `RightsChanged` is answered to the block in words with its
  parameters; no call answers a missing right, which a task meets in its own mailbox and at its gate.
- A task is started under the task name the order gives; none takes the repository's own.
- Further the order's key as `callerKey`, on the machine the order names; the task's name is read from `List` by the
  container

### A task's reports

- `Task.reports`, the number of its last report, makes `Watch` send a row; a row whose number is past the one the person
  last read says how many are new.
- `Reports(task, after?)` is read only when the row is opened, after the last report shown, and answers `reports`
  (`seq`, `kind`, `text`, `at`), `last` and `more`; *Read more* reads on after the last one shown.
- Kind and text are shown with every control and direction character written out, kind as one line of at most 80
  characters, text at most 65,536.
- A refusal, a missing method included, is said, never shown as no reports; an answer whose numbers are out of order,
  past `last` or at or before `after`, or `more` with no report, is the machine's fault

### A task's drafts

- `Shown(task)` is followed while the task's page is open, one watch per page: its first answer's `drafts` is every
  draft the machine keeps, each later answer what changed, a pushed-out draft again with `dropped`. A task's drafts
  outlive the task, and a task that showed nothing lists none.
- `ShownContent(task, number, offset)` is read from offset 0 in pieces until `more` is false, once per draft, for its
  preview or its opening; more bytes than `size`, fewer, or another SHA-256 than `Shown` named open nothing, and the
  row says why.
- `name` is display text only. A copy is written as `<task>-<number>.<kind>` under the cache folder's
  `porelo/drafts/<machine>/<task>/`, folders `0700`, files `0600`, and goes when the window removes the task. An SVG is
  drawn by the window itself, refused where it holds anything active or any reference outside the file, and opened as
  a PNG the window rendered from it, never as the SVG.
- A machine without `Shown` shows no Drafts section.

### Builds of a push

- `Task.builds`, `buildReader`, `buildProblem`, `buildsCredential` (no method: `Watch` carries them)
- `Task.sources` with each repository's own, and `Task.built` over all of them

### Files handed in

- `HandIn` (in parts), `TakeBack`, `HandIns` (the record, also after the task is gone)

### Files taken out

- `FilesOf` lists one folder of a task in pages, `TakeOut` gives one file of it in parts; both also for a stopped task
- Both belong to the contract `TaskFiles` and are offered together by the function `TakeOut` of `Describe`, apart from
  the hand-in

### The gate

- `Pending`, `Review`, `Approve`, `Reject`; `CredentialTryPush` tries a forward with one ssh key alone; `PendingBundle`
  and `Landed` give a waiting configuration change for its merge and clear it once merged.
- `SignedMergePrepare(project, name, commit, bundle, address)` and `SignedMergeMake(preparation, commit, branchCommit,
  fingerprint)` are asked of the Porelo on this computer alone, with the bundle `PendingBundle` of the other machine
  gave: the first answers what the merge would be, whole, the second signs it with the person's key and pushes it. The
  second may take six minutes, since the key can wait for its person; an answer that is lost is followed by `Landed`,
  never by a second merge. Without the calls, a key or room for the change the window shows the steps with git.
- `Reject(project, upstream?, repository?, name, reviewed, reason?)`, without the `force` the window never sends, takes
  `reviewed`, required: the full commit `Review` named, so the request is dropped only once a review names one.
  `NewerPushWaits(name, reviewed, now?)` drops nothing: the window says the push changed since its review, what it
  holds `now` or that nothing waits under its name any more, and reads the gate again. A `reviewed` that is not a full
  commit id is refused as `Failed`.
- `Approve`, `Reject` and `Landed` answer `endUnkept`, the machine's sentence when the push's end could not be kept in
  its task's record: said verbatim after the action's result, on one line, its unsafe characters written out and then
  cut at 300 shown characters; absent or blank says nothing more

### A push's review

- `Review(project, upstream?, repository?, name, against?, ignoreLineEndings?)` answers `commit`, the commit
  `Approve.commit` then takes (the push is forwarded only once a review names one), `cut` where the diff was cut to fit
  one answer, and `paged` where a part holds its first page alone: each part's size, its next page's position and the
  `base` read against.
- A `paged` whose next does not match what the answer holds is malformed and said as the machine's fault.
- `ReviewTooLarge(name, bytes, limit, command)` is said with its numbers and command
- `PushTooLarge(name, commit, limit)`, from `Review`, `ReviewPage`, `Approve` and `PendingBundle`: the push is said to be
  too large to review, with the limit; `Reject.reviewed` then takes this `commit`, and nothing is forwarded or merged

### The rest of a review

- `ReviewPage(project, upstream?, repository?, name, commit, against, ignoreLineEndings, part, from)` with `Review`'s
  `commit` and `paged.base` and only positions the machine gave; answers the part's `files`, `commits` or `text`, and
  `next`.
- Every page of `files` and `commits` is read before the review is shown, and a page that holds nothing, does not move
  on, or goes past the size `paged` named stops the reading and is said, the file list then not shown and the push not
  forwarded from the window; the diff's pages are read one at a time at the person's click and joined as one text; the
  log's are not read.
- `MovedSinceReview` reads the review again from the top once and says the push moved; any other refusal, a missing
  method included, is said and that part not asked again; a lost connection lets the same page be asked again

### A waiting push's checks

- `ReviewSummary(project, repository, name, commit)` answers `openFindings`, `openThreads` and `runs`, each `{name,
  completeness, findings}`.
- The push's page asks it at the commit its review is of, each waiting push's line in the gate's list at the commit it
  names, and a push without a commit asks nothing and shows no counts.
- `repository` is required and has no default: it is always the repository the push waits in. A push the machine
  names no repository for asks nothing, and says "Checks: not reported, since the machine names no repository for this
  push".
- Only `completeness: complete` is finished: `partial`, `failed`, `unknown` and any word this build does not know are
  shown as the daemon said them, and their zero findings read "0 findings so far", never clean.
- `NoSuchPush` and `MovedSinceReview` are said as the review says them; a missing method reads "Checks: not reported",
  and an answer without its counts is said as the machine's fault, never as zeros.
- The findings and threads themselves are read and answered in the IntelliJ plugin or with `porelo gate comments <name>
  --project <project> --repository <repository>`, which the page shows; the window never reads or writes them

### A waiting push's trial container

- *Run its tests in a container of its own…* starts, on the push's own machine and in a terminal, `porelo task start
  --project=<project> [-r <repository>] --place push:<name>@<commit> --no-agent --detach --json`, `<commit>` the full commit the
  review named; only once a review names a full one, and not while a trial of that push stands.
- Before it, on *Start it*, `CanStart` is asked once with `project`, `repository` as given to `-r`, `place.gatePush` with
  `name` and the full `commit`, and `noAgent` true, and nothing else, since the start names nothing else. Only `ready`
  true starts. Any other outcome, a refusal and no answer within the usual limit of a call are said in the dialog, which
  stays and asks again on the next press; leaving it ends the call. `PlaceUnreadable` with the reason `MovedSinceReview`
  closes it, and what follows is as for the start refused so; with another reason its `detail` is shown.
- The terminal mixes standard error into standard output, so the answer `{task, commit, mode, noAgent}` is taken only
  at exit 0, as the one JSON object among its lines and the last of them, with `commit` the reviewed one, `mode`
  `SHELL` and `noAgent` true; any other answer offers only to stop and remove the task it names.
- Exit 69 with `PlaceUnreadable: MovedSinceReview` as a whole word makes nothing: the window says so and reads the gate
  and that push's review again. Exit 64 is said as start options refused together. After any other failure, or an
  answer it cannot read, `List` is read for a no-agent task of the project on that push and commit, which is offered
  only to be stopped and removed.
- Then `porelo task attach <task>` in a terminal, which gives a no-agent task's shell; on its first attach alone the
  kept command is typed once the shell first printed, each argument quoted for the shell and no line end. An argument
  holding a C0 or C1 control character or DEL is refused in the dialog and when the settings are read. `porelo task
  exec` does not exist. Once it is put away, the review is read again; while the trial holds another commit than the
  one reviewed now, only stopping it is offered.
- The trial's task is the one `List` shows with `noAgent` true, of the project, on the push by its `place.gatePush`
  name and `commit`, never one by its name alone; where the list shows none it is read again once, then the window
  says so and does nothing. *Stop and remove it* calls `Stop`, then `Remove`, with that task's container, each said
  apart.
- `HostPullRequest.trailers` holds `Porelo-Gate: none` where the work came from a task without a gate; its row and its
  details in *Needs you* say so. Without that line nothing is claimed.
- `PendingPush.sourceLevel` (`E0`, `E1`, `I1`, `A`) and `riskClass` (`C0`-`C3`) are shown before
  the start, under a warning always said: the strongest for an absent or other word, shown as `unknown`, for `E0`
  and for `C3`. Neither is in the contract yet, so both are `unknown`.
- `Task.noAgent` comes with every task and `place.gatePush.commit` where there is one; a no-agent task's `agent` is
  empty, and its plain attach gives its shell. `Tell` refused with `NoAgent(task)` says the task was started
  without an agent.

### Clearance

- `Prompts` (streams, and only streams), `Decide`

### A host forge's pull requests

- `WatchPullRequests(project)` (streams), `PullRequests(project)`; a reply too large for one message carries `paged` and
  is read whole with `PullRequestsPage(project, reading, from)` before it is shown, one snapshot at a time, only the
  newest of those that came meanwhile next; refused with `MissingHostForgeToken(credential, storeCommand)`,
  `HostPullRequestsRefused(reason, message)`, or on a page `PullRequestsReadingGone(project, reading)`

### The forges a machine serves

- A watched machine's forges are the `review` instances `Adapters()` names, each with its adapter, its address and
  `comments` (`TRUSTED` or `EXTENDED`, as its project file chose or by default); absent `comments` is said as not said.
  A `git` instance is no forge, and an address's port is part of its host.
- Each watched machine is read once for each connection to it, again on a refresh, and a minute after it could not be
  read; a missing method marks it older, never as serving no forge.
- A project file on the machine names its forges and how their comments are read: the window writes neither.
- *Central forges* joins these with the instances of the person's own records in `Credentials()` of the machine shown, by
  address, `https://` and `ssh://` of one host as one forge. A forge's name is `forgeName` of either, else its address is
  shown.
- The `services` of each adapter (`git`, `review`, `build`, `issues`), with their functions and the kinds of credential
  each takes, say what a forge offers and what a credential can be used for.
- `ForgeRepositories` answers every forge the machine's accounts reach: a forge's page keeps the rows of its own instance
  and reads on while there are pages. A refusal for that instance is said with its reason, and a right to push that is
  not answered is said as that.
- `RepositoryBranches` by the repository's address gives the branches a push can be approved onto, and the default branch
  a waiting change goes to; where it is not answered the person types the branch.

### A host's main brought to central

- `PushToCentral(project, repositories)` (streams each repository's `stage`, then `pushed` and `upToDate`);
  `NothingToPush` names what central had already, and `CentralVaultShut`, `MissingCentralToken`, `CentralTokenRefused`,
  `HostPushTokenUnavailable`, `CentralPushRefused`, `CentralPushUncertain` and `HostPushRefused` each refuse with their
  parts, earlier pushes kept

Worth knowing before designing around them:

### Push credentials and refusal

- **`Approve` refused for its key is `PushRefused`**, before the forge is reached where no single key is declared for
  the address (`NO_CREDENTIAL`) or the declared one cannot be used (`KEY_UNAVAILABLE`), and after it otherwise
  (`PUSH_REFUSED`).
- It carries the key used by fingerprint, `forge` `DEPLOY_KEY` only where the forge said so, and the next command as
  arguments; never the forge's own line.
- The window lists `SshKeys` (an agent's with `found: AGENT`), tries one with `CredentialTryPush`, which writes nothing,
  and keeps one with `CredentialDeclare` before it calls `Approve` again: kind `ssh-key` at the instance
  `CredentialCheck` names for the refused address, the exception `git` `push`, and `location` the fingerprint
  (`AGENT`) or the path (`FILE`).

### Where approved work goes

- `PendingPush.target` names it as `CanStart.target` does, and is absent in an offline project. The window takes the
  branches it offers from the target's address, never from the repository's entry.
- With `CHECKOUT` `Approve` is sent without a branch and answers `forwarded` and `branch` and no `sources`. The work is
  then a branch of that checkout, which the person pushes.
- `BranchCheckedOut` (`branch`, `checkout`) and `BranchExists` (`branch`, `at`) of a checkout wrote nothing: the next
  approval asks for another branch. `BranchMoved` (`branch`, `now`) means the forge's branch went on, and has the task
  brought up to date.

### A task on several repositories

- **`Task.sources` names the repositories a checkout holds as directories (`TaskSource`)**, each with its `address`,
  `branch`, last release (`push`, a `SourcePush`) and its own `builds`, `buildReader`, `buildProblem` and
  `buildsCredential`. Empty is a task on one repository.
- A `SourcePush.state` is `pushed` (its branch holds the work, from this release or an earlier one), `unchanged` (the
  task changed nothing there), `refused` or `uncertain`; another word is shown as it comes. `pushed` without a `commit`
  is not taken as pushed. `pushChecked` `false` is said until a push exists.
- `Task.built` (`pending`, `success`, `failure`) is the tile's headline, never worked out from the repositories' own
  verdicts; absent is said as not said. Builds are shown only for an online task, whatever the machine sends.
- **`Approve` counts as a forward only where `sources` says `pushed` or `unchanged` of every repository of the task.**
  `SourcePushRefused` (`name`, `sources`), any other state, a repository not named and no `sources` at all keep the
  review open; approving again sends the same commit and branch. In an offline project, and with a `target`
  of `CHECKOUT`, no repository gets anything and `sources` is absent, so the answer is judged as for one repository.
- With a `target` of `SOURCES` the window asks for no branch and sends none, and `forwarded` and `branch` come back
  empty. A named branch is not checked here against `branch.pattern`: the machine refuses it, in its words.
- `Review` and `Approve` answer `outsideSources`, the changed files of a made checkout that no repository gets: named
  in the review before it is approved, and again after.
- `Repository.keptHere` and `subtrees` (`Subtree`, its `build` a `SourceBuild`) describe a checkout Porelo made.

### Credentials and adapters

- **A credential is one `CredentialRecord`, named by an `id` the person chooses**: its `instance` (adapter, address,
  optional path), an optional `exception` (one service and some of its functions), its `holder`, the forge `account`
  where one is known, its `kind` (`token`, `ssh-key`, `basic`, `header`, ...), `source` and `location`, and whether
  the forge `confirmed` the account. `Credentials` lists them as `records`.
- **`Credentials` answers two lists**: `credentials` are the vault's plain entries, by the name the person chose, and
  `records` are all credential records, a forge's and a provider's alike. A provider's API key or subscription is a
  record: its `id` is `<provider>-<kind>`, its `instance.adapter` the provider's name, its holder `PERSON` and its
  source `VAULT`. A record says no length.
- **`CredentialCheck` takes a `need`** (an instance or an address, a service, a function, the holder, the account and
  the kind) and answers the `instance` the machine mapped it to, the record that would serve, or `COLLIDES` with
  `collidesWith`, `INSTANCE_UNKNOWN` or `INSTANCE_AMBIGUOUS`. The window never maps an address to an instance itself;
  where the person chose the central forge's adapter, it asks with that adapter's instance at the forge.
- **`CredentialDeclare` records only a value that is already somewhere**; for one still to be stored it records
  nothing, answers `MISSING_VALUE`, and its `storeCommand` (`porelo credentials declare ...`) writes record and value
  together in a terminal on the machine. `CredentialForget` takes the id and leaves the secret; `CredentialRemove` with
  `credential/<id>` deletes it from the vault, and its `NO_SUCH_CREDENTIAL` means that it is gone already.
- **A typed token goes to Core by `porelo credentials declare --id --instance ADAPTER@ADDRESS --holder PERSON --kind
  token`** in a terminal on the machine, at the command's own prompt: the window neither reads nor feeds it. The `id` is
  the person's own record of that instance where `CredentialCheck` answers one, so the token replaces it.
- **`Adapters` lists each adapter's services with their functions and credential kinds, the git addresses it covers,
  its instances with `signIn` (`READY`, `NO_CLIENT_ID`) and why one was refused.** The wizard offers only what it
  lists, and a forge's sign-in (`porelo credentials sign-in --instance ADAPTER@ADDRESS`, in a terminal with the login
  reply forwarded) where the instance's sign-in is `READY` or not named yet; with `NO_CLIENT_ID` the token is
  pasted.

### Review line-ending counts

- **`Review` counts each file twice where the machine can**: `added` and `removed` as git counts them, and
  `addedIgnoringLineEndings` and `removedIgnoringLineEndings` without what changed at line ends (git's
  `--ignore-space-at-eol`, which also leaves out spaces there).
- Absent is not zero.
- Its `ignoreLineEndings` answers the diff without them.

### A waiting push's fetch, source level and risk class

- `PendingPush.fetch` is shown with the host this computer reaches the machine by, copied, and run here only when the
  person asks, into a clone they choose: only a line of exactly `git fetch <ssh address>
  <ref>:refs/remotes/porelo/<name>` is run, as git with that address and a forced refspec of the same name built here,
  after `git rev-parse` and `git remote -v` in the folder showed a clone of the push's repository.
  git runs with the environment variables that would override its folder, its ssh or its config cleared, and through
  ssh with the options the window reaches the machine with: a card's own, or none; a machine reached otherwise is
  refused.
- A waiting push's ref follows from its name: a rescue, named `<task>-rescued`, waits at `refs/porelo/rescued/<task>`,
  every other push at `refs/porelo/incoming/<name>`; Porelo refuses a task name ending in `-rescued`. The fetch line,
  a bundle taken and merged here, and the refspec of a key tried for a refused forward all name that ref.
- `PendingPush.sourceLevel` and `PendingPush.riskClass` (not in the contract yet; see `Contract-Gaps.md`) are shown
  above the fetch; missing or a value not known here is `unknown`, and for `E0`, `C2`, `C3` or `unknown` a warning is
  shown beside the copy and asked again before the fetch here.

### Commit authors and trailers

- **Who made a waiting push is shown as the machine reports it, and its trailer is checked here.** `Review`'s `commits`
  lists each commit newest first with `author`, `committer` (`name <email>`) and `trailers` and its whole `message`;
  where it is absent, `PendingPush`'s own `author`, `committer`, `trailers` and `message` name the head commit.
- Exactly one `Assisted-by` and no `Co-Authored-By` (keys read without regard to case, as git does) passes; a
  `Co-Authored-By` line anywhere in the message counts too, since one outside git's trailer block is in no trailer line.
- Anything else says what is wrong.
- A field `PendingPush` leaves out, or an empty message (one the machine could not match to its commit), is not
  reported, and the check is then one that cannot be made, never one that passed.

### Watching host pull requests

- **A host forge's open pull requests are watched for each project the machine carries a repository of**
  (`carriedHere`), and each is a row of *Needs you* asking for its approval and merge on that forge.
- A row closes only when the watch lists it in `ended`; a watch that ends with an error closes none, its rows read as
  possibly out of date, and it is asked again.
- Its makers are shown through the trailer check above, which cannot be made there: the answer has no whole message.
- The window never asks the forge itself: it opens the host card's forge forward at the project's name, the last part of
  the repository's address (as the host names its copy) and the positive number.
- A missing token is said with the store command to copy and run on the machine; a refusal in words for its reason, with
  the machine's message.

### Done tasks

- **A task whose agent said its work is done** has activity `DONE` and state `done`, whether its container is up or
  stopped.
- It is shown as done, never as running, and no count of running work here counts it; it needs a person only for what
  else it holds, such as work at the gate.

### Agents at rest

- **An attached agent at rest** has activity `AT_REST`: its screen shows it at its prompt by the agent's own declaration
  of rest, on two looks apart, so it is shown as *At rest* and never as a guess.
- An attached agent that declares its rest and is not at rest answers `WORKING`; one that declares none, and a question
  to a person on its screen, answer `UNKNOWN`, shown as *Running*.
- A question for it wins over its rest.

### Stopping work

- **`Stop` refuses.** A task holding commits that never reached the gate comes back as `HOLDS_WORK` and is left exactly
  as it was.
- That refusal is a feature and needs a real place in the interface, not an error toast.

### Surviving work

- **`Stop` answers `surviving`, the names of the helpers that outlived the stop**; an empty list is none.

### A task's view

- **`Task.view` is there only where the task has a screen**, and its `open` says whether a view of it is open, whoever
  opened it. The row's line follows it alone, never the viewer this window started.
- **`CloseView` ends the open view and leaves the task running**; `closed` is false where none was open. `ViewNotClosed`
  is told in words, with the view still open.
- The screen itself is no call: `porelo task view <task> --stdio` carries it, as `porelo task attach` a session.

### Hand-in parts and limits

- **`HandIn` goes in parts, each a call of its own.** A request may be at most 4 MiB, the JSON around the base64
  included, and a single call has a deadline, so a file goes in parts of 1 MiB.
- Every part repeats the name, size and SHA-256; a part at the wrong offset is refused as `PartOutOfOrder`, which
  carries where the machine is, so a cut connection costs one part and the hand-in goes on from there.
- The file reaches the task only once it is whole and its hash matches, so nothing is shown as handed in before the
  answer carries `file`.
- The task's `handInLimit` is read first, and a larger file is refused here before a byte of it is read.
- `files` lists what the task was handed; `by` is `"porelo"` for what Porelo hands in itself.
- `from` on a file is the https address the task's own MCP server said it fetched it from, never checked; it is absent
  for what a person or Porelo handed in. `by` names only the account the task runs as then, so the window says *fetched
  from* the address, without its user information, query and fragment, and never that the person gave the file.

### Parts and lists of a file taken out

- **`TakeOut` gives a file in parts of at most 2 MiB, each a call of its own.** The first call, at `offset` 0 without a
  `copy`, has the machine keep a copy of the file and names it, with the file's size and SHA-256; every later one asks
  for that `copy` where the parts received end. A reply that was lost is asked for again with the same `copy`.
- `accepted` says that the person answered the reminder of the risk for this one file; without it the machine refuses as
  `ReminderNotAccepted`.
- **Every part is checked before a byte of it is written**: the same copy, size and SHA-256 as the first, the offset
  asked for, no more than a part or the file may have, and none empty before the end. One that does not fit ends the
  download and is never asked for again.
- The copy is let go by a last call whose `offset` is the size. Nobody is told where that call fails, since the machine
  drops a copy by itself; `CopyGone` ends the download, and no new copy is asked for in its place.
- `takeOutLimit` of the task holds back a file listed as larger; the first part is held against it too.
- An entry of `FilesOf` is a folder where it says `folder` and a file where it has `bytes`. One whose name cannot be
  read has no `path`: it is shown and cannot be chosen. A page may be short. One that does not move on, or is empty and
  promises more, is a failure.
- A machine that never said what it offers is offered neither call.

### Output age and inbox count

- **A task's output age and inbox count come with the task.** `Task.lastWrote` is the ISO-8601 instant its log was last
  written, or `""` without a write; changing it alone does not trigger `Watch`.
- `Task.inboxWaiting` counts messages waiting in the task's inbox for every listed task, including running, ended and
  stopped work.
- The last output line comes from `Tail(last: 1)`.
- An unattended run is never woken by a message; quiet is described as silence.

### Task names and models

- **A task's names and model come with the task.** A task is shown by its `label` where somebody set one, else by
  `display` (what the machine says a client shows), else by `name`; `name`, the container, is what every call takes and
  is shown only as *Its name*. A name that is a key's certified ahead (`ahead-` and eight hexadecimal digits) is never
  shown in their place: the task is then *Task without a name*. A start under way is shown by its `display` likewise.
- `certificateMeantToEnd` is required: `true` where the task's certificate is not to be renewed, so the window asks nobody
  to certify it for another week and says only that it has ended.
- `model` is what its start settled, `""` for the agent's own default; `modelLabel` is shown as it comes, else the id,
  with `modelFrom` beside it.
- The start form asks `ProviderModels(project, repository?)` of its own machine and fills its model with the entry whose
  provider is the one `CanStart` names (`""` from `agent` reads as the agent's own default); not served or failed, the
  field stays empty.
- `Start`'s `model` is sent only when the field holds one; *Recreate* sends the task's own, and *Start again* and a
  start of an agent for each repository send none.

### Agent sign-in

- **An agent's sign-in is the machine's own login, which is no task.** Before a start, and once for every agent of a
  start of several, the window asks `AgentSignIns()`; every state but `SIGNED_IN` holds the start (`VAULT_LOCKED` and an
  unknown one too), and `CanStart` still has to clear.
- `CANNOT_SAY`, and a wait ended as `CANNOT_SAY` or `NO_PROVIDER`, leaves it to `CanStart`: answered ready, the start
  goes and no sign-in is offered; not answered, or holding, it holds.
- *Sign in* sends `AgentSignInStart(agent, remote?)`, `remote: true` for a machine this window reaches from another one,
  which starts the login or answers the one that runs (`started` false: never a second).
- Its `attach` is run on that machine in a terminal, as any command the machine names (over ssh in the login shell); the
  person follows the link and pastes the code there.
- `SignInRefused` is said with its `detail`; after `ALREADY_SIGNED_IN`, which speaks of an API key alone, the window
  offers `ImportCredential` first and `force: true` only on a second press. Where that import answers
  `SIGN_IN_INSTEAD`, *Sign in* is offered again.
- `AgentSignInWait(agent)` answers once, when the sign-in ended: **its own deadline is 31 minutes, past the machine's
  30, not the 30 seconds of a single call, and it runs on a connection of its own**, closed when the wait is left (the
  form closed or opened again, the machine forgotten), which does not end the sign-in; a start or question still out
  when it is left opens no wait and no terminal on its late answer.
- The terminal only watches the login (`podman attach --sig-proxy=false`), so closing it ends nothing either, and while
  it is open *Sign in* opens no second one.
- Every `AgentSignInStart` answered is waited on by the container it names.
- Only `stored: true` reads as signed in.
- Against a machine without these methods a start goes as before.

### What an agent holds of its own

- **Only an API key is taken over or carried.** `ImportableCredentials()` lists the API keys the machine's agents hold,
  each with its agent and provider. It is slow, so *Agents & providers* shows its providers without waiting for it and
  asks it once each time they are read. Refused or not readable, it offers no import and claims nothing.
- `ImportCredential(agent, provider)` names both, so the key is stored under that provider.
- An agent is signed in with a subscription where `Agents` finds it `SIGNED_IN` to the provider without `foundVia` and
  `ImportableCredentials` lists no key of it. One with a login of its own (`canLogIn`) is offered its sign-in on that
  machine.
- `SealCredential` takes a `name`, or `agent` and `provider` for a key an agent holds. The `name` is a provider's for the
  credential its record keeps, else a plain entry's; a record's `id` finds nothing. The host stores what comes under a
  provider's name as its own record of that provider.
- `SIGN_IN_INSTEAD`, from `ImportCredential` and `SealCredential`, stores and seals nothing. It is said as a sentence,
  with `detail` behind it, and the sign-in is offered where an agent can make it.

### Task build fields

- **A task's builds come with the task.** `buildReader` `""` means no forge follows its pushes and nothing is said; set,
  with `builds` empty and `buildProblem` `""`, it means nothing was pushed yet; `buildProblem` says why a named reader
  does not work.
- A `Build` lists its jobs only once the verdict is `failure` or final, and a job's `log` is the name of a file in the
  task, never its text.

### Missing host credentials

- **What a host's vault lacks beside the agent is a `MissingCredential`**: `for` (`builds`, or one shown as it comes),
  its `need` (the service, its instance as adapter and address or a repository's address, the function and the
  holder, as a credential is found by), the host's `storeCommand`, which reads nothing on standard input, and
  `afterStore` (`ask-again` or `restart`, or one shown as it comes).
- The window names the need in its words: a credential for the service at the adapter and address, held by the holder.
  It keys an entry by `for` and the need, so two instances of one service are two entries. A need with a word that is
  not plain text, or without a service, a holder or a place, is named by no name, never by a vault entry or a forge.
- `CanStart`'s `missing` lists them; they hold no start back, and are empty off a host and with a shut vault.
- A task's `buildsCredential` is the one its start found missing, with `afterStore` `restart`, while `buildProblem`
  keeps the sentence.
- The command runs in a terminal on that host over ssh, in the login shell, and never on this computer; one with a word
  that is not plain text is neither shown nor run.
- After `ask-again` the window asks `CanStart` again; after `restart` it says that only the task's next start follows
  its builds.
- `buildsCredential` is absent where nothing is missing, and the window then adds nothing.

### Workflow runs and verdicts

- **A build's `runs` give the tile one line per workflow run**, each `name` with its `result` as the forge spells it
  (`queued` and `in_progress` while it is not finished; one not known here is shown as it comes and is no pass).
- The tile says passed only where the verdict is `success` and every run succeeded; a failed run is named whatever the
  verdict says; a verdict other than `success` is said as it is beside the runs listed so far; and `runs` empty beside
  `success` says no workflow ran.

### The none build verdict

- **A build's verdict `none` is final:** the forge will not build that push, and the tile reads "No build for this
  push", never running, passed or failed.
- `unknown` is not final, and is said as it comes.

### Clearance timeout

- **`Prompts` has a deadline.** A task is *blocked* while a clearance prompt is unanswered and the watcher gives up
  after its own timeout.
- This is the one place where interface latency costs something real, which is why it is a stream and not a poll.

### Conversations

- **`Task.conversation` names the conversation a task is in**, inside its project; absent for a task in none. A plan's is
  `plan-<uuid>`. `Start` takes it as `conversation`, sent only where the person named one, and refuses with
  `conversations_unreachable` where the task cannot take part in it. The names offered are those of the tasks `List`
  answered when the form opened.
- **`RoomMembers` answers a conversation's room**, its address and everybody in it or invited. With `paged`, the rest comes
  from `RoomMembersPage`; every page is read, and pages that do not fit together are an error, never a shorter list.
- **`MessageMembers` names whom a join recorded**, not somebody only a task's start invited. Where it does not name the
  person, `JoinMessages(project, conversation, person)` is asked, and its `login.user` is the `id` looked for in
  `RoomMembers`. `MemberExists` is no failure there. Every join is an invitation of the person's own login, with no
  password; the answer holds `transport`, `login` (`homeserver`, `user`, `room`, and `port` where the homeserver is the
  machine's loopback) and `shown`, nothing else.
- **`Node.matrixPort` is the port the machine's homeserver is reached at**, `matrixPortRefused` why it gives none. The
  port in a join's login is never used.

### Messages that wait

- Messages wait when `Credentials` answers `readable: false` and a task of the machine has a `conversation`; its `vault`
  is the path shown. It is asked only while such a task is listed, and an answer that fails keeps what was known.

### Project last use

- **`Project.lastUsed` is the latest task start or message event for that project on that machine.** It is an ISO-8601
  string, or `""` when none exists.
- The interface words the elapsed time using its clock.

### Project watch cadence

- **`WatchProjects` is slower than `Watch`, on purpose.** A project scan runs the container runtime and reads the gate's
  refs for every project, and what it answers changes on human timescales - a project created, a push arriving at the
  gate, an environment prepared.
- It sends the whole list on change and nothing in between; measured quiet for twelve seconds with nothing happening,
  and firing within the interval when a project appeared and again when it went.
- Unlike `Watch` there is no age to exclude: `behindMeasured` moving *is* a change, because the age drawn beside the
  number resets with it.

### Prompt deadlines

- **`Prompt` says when it runs out.** `deadline` is ISO-8601 and `""` when there is none - and `""` on a settled event
  too, because nothing is waiting on an answer that arrived.
- It is measured from when the question was asked rather than from `at`: `at` is when the connection was blocked, and a
  watcher that has fallen behind would otherwise send a deadline already past.
- An open question carries `deadline`, `at` and `prefix`.
- **The deadline belongs to the question, not to the packet:** a dropped connection is retried, so the same destination
  arrives again while one question is open - `at` moves with each event, the deadline does not.
- Measured against a real blocked connection: four events for one destination, one deadline, and `""` on the verdict
  that ended it.

### Announcing destinations

- **A destination is announced as open at most once.** The watcher sees every retry of a dropped connection but does not
  publish a key it has already answered, so a settled question is never put back on screen.

### Settled prompt events

- **`Prompts` streams the answer too.** A settled prompt arrives again with `verdict` set, and `"timeout"` is the only
  way a client learns one expired.
- Match it to the question by `task` and `key`; the other fields deliberately differ between the two events.
- **`"withdrawn"` ends a question whose answer came after its granted name was withdrawn: nothing was decided.** The
  window says so, and says "kept blocked" only for `"deny"`; a verdict it does not know is named as the machine wrote
  it, never read as a refusal.
- **`Decide` answers `ok` and, only with `ok: false`, a `reason`**: one line of display text, shown on the question as
  the machine wrote it (folded to one line, cut at 200 characters) and never matched as a code, until the stream's
  verdict settles it or the person answers again. A reply that arrives after the verdict leaves nothing behind.
