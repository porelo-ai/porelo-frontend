# The backend API

Everything this interface does, it does by calling Porelo's daemon, `porelod`, over one unix
socket. There is no HTTP, no port and no client library — the whole protocol is JSON objects
separated by NUL bytes, and Dart speaks it out of the box.

## The contract

The interface is `org.fuin.porelo.Tasks1`, defined in
[varlink](https://varlink.org/Interface-Definition) IDL. The definition lives in the backend
repository under `wire/src/main/resources/varlink/org.fuin.porelo.Tasks1/`, written in parts that
the daemon serves as one interface, and a build
there fails if a method is registered without appearing in it, or appears in it without being
registered, or reads a parameter it does not describe.

**No copy of it is kept in this repository**: a running daemon serves its own contract:

```
varlinkctl introspect $XDG_RUNTIME_DIR/porelo/porelod.sock org.fuin.porelo.Tasks1
```

or, without `varlinkctl`, `dart tool/contract.dart` in this repository, which prints the same
thing and works against a forwarded socket too. A copy checked in here would be a second source
of truth that nothing keeps honest.

## A project's source, address and removal

### Source and address reads

No method says where a project comes from: `porelo project list --json` answers each project's `source`
(`organization`, `local` or `built-in`), `role`, `locked`, `host` and `opened`, and `porelo project show
PROJECT --json` its `address`. *Refresh* reads again; a host's effect is
`porelo-host org refresh` on the host, from the host's page. These answers are kept in `Organization`, read only when a person's
view needs one, one at a time, and for five minutes or until *Refresh*. A project with no readable
address matches no forge, and says so.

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
repository change --central`; a `central` not said at all, from an older Porelo, is not warned about.

### Project removal

`RemoveProject(name, dryRun?, force?)` answers a `Deletion`. It is offered only for a project whose `source`
is `local`, and not while the source cannot be read or the answer is `stale`; the daemon refuses a project
of the organization and `default` all the same. A daemon without it is `FeatureNotSupported`, for that
feature alone.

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

```dart
import 'dart:convert';
import 'dart:io';

final socket = await Socket.connect(
    InternetAddress(path, type: InternetAddressType.unix), 0);

socket.add(utf8.encode(jsonEncode({
  'method': 'org.fuin.porelo.Tasks1.List',
  'parameters': <String, dynamic>{},
})));
socket.add([0]);          // NUL terminates the call
```

Replies come back the same way: one JSON object per NUL. Three things to know.

- **Streaming.** Add `'more': true` to the call. Every reply but the last then carries
  `"continues": true`. `Watch`, `Tail`, `Start` and `Prompts` stream; `Prompts` *only* streams
  and refuses a call without `more`.
- **Errors** arrive as an object with `error` (the fully-qualified name) and `parameters`,
  instead of `parameters` alone. They are answers, not faults — `HOLDS_WORK` from `Stop` is the
  gate working.
- **One call at a time per connection.** The framing has no request ids. Open a connection per
  stream; that is what it is for, and it costs nothing.

## Staying compatible with older backends

A fleet is not upgraded at once, so this interface will meet daemons older than itself. The
contract commits to three things, and the IDL states them in full at the top of the file:

1. **The `1` in `Tasks1` is the promise.** Within it the interface only grows — new methods, new
   optional parameters, new reply fields. Nothing is removed, renamed, retyped, or given a new
   meaning. A change that cannot be made that way becomes `Tasks2`, served *beside* `Tasks1` for
   at least one release. So a client calls `org.varlink.service.GetInfo`, reads its `interfaces`
   list, and uses the highest one it understands, never comparing version numbers to decide it.

2. **Degrade per feature, not per connection.** A method an older daemon lacks answers
   `org.varlink.service.MethodNotFound`; a client turns off that one feature and keeps the rest. An
   optional parameter an older daemon does not know is ignored, and it behaves as its documented
   default says.

3. **Unknown values are not fatal.** A client ignores reply fields it does not recognize, and
   renders an unrecognized enum value rather than throwing on it. `Outcome` in particular will gain entries,
   and adding one is explicitly *not* a breaking change — so a client that cannot survive one
   will break on a routine release. This is the rule most likely to be broken by a generated
   Dart enum with no fallback case.

`GetInfo` also reports the daemon's build version. The interface shows it, for bug reports, and
gates no feature on it.

## What is there

The IDL carries the detail, a comment per method and per field. The shape of it:

### What exists

- `List`, `Watch` (streams), `Projects`, `WatchProjects` (streams), `Agents`, `Credentials`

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
  `local` or `host`) and each of the five features (`matrix`, `forge`, `kvm`, `vm-pool`, `filter`) with its `state`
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

### A start a host certifies

- `Start` with `certify: true`, where declared, gives one `certify: {start, key, principal, key_id, valid_before,
  certifiers}` in its stream; the window checks it, has the local agent sign and answers `Certify(start, certificate?,
  refused?)`.
- A wait ends at five minutes or when the stream closes

### Keys certified ahead for a plan

- `KeyStock(project, purpose, count, until, release: {work, repositories, wholeProject})` counts only the unused keys
  whose own release covers this one, and answers `wanted: []{name, principal, key, key_id}`, `left` and `certifiers`;
  the window checks each key, has the local agent sign it with `-I <key_id>` and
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

- A row of `Projects` names its `services`: each a `service` (`git`, `review`, `build`, or a newer one) with the
  `instance` serving it (`adapter`, `address`, `path`), as the project file names them after its defaults.
- The project's page shows git, reviews and builds, one row each with its adapter and address, and no other service.
  One with a word that is not plain text is dropped; a project naming none of the three, and a machine older than the
  member, are said to name none.

### A repository on its machine

- A `Repository` of `Projects` says `carriedHere` (whether this machine, a host of the project, carries it; absent on a
  machine that is no host of it), `tasks` and `running` (its work, and how much is up), `central` with `centralWhy` (how
  the host forge's copy stands against central, as the host last said; new values may appear), and `ahead` with
  `aheadMeasured` (the commits for central, as last answered).
- The window takes each where it is said, on the project's page opened from a machine, its rows' start and the
  repositories *New work* offers; where one is absent it says what it said before or *not reported*, never 0 and never
  up to date

### A start of several repositories

- `Start` and `CanStart` take `sources`, each an `address` with an optional `branch` and `directory`, and `checkout`, a
  `name` with an optional `folder`: both or neither, and then no `repository` and no `from`. The project is `default`
  for the person's own forges, and otherwise the project whose repositories they name.
- Both inputs are looked for in `Start` and in `CanStart` before either is called; a machine that lacks one, or a call
  that lists the rows, says so in words and is sent nothing.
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
- `AddToDefault` names the `checkout` a repository was found by, each time the start's repositories are left and before
  `CanStart`, also for a repository already there: the machine then keeps for it what was kept for that checkout's
  subtrees. `NoSuchCheckout` and `NotThatCheckout` hold the step and are said.
- After `KeepSubtreeSource`, `ForgetSubtreeSource` and `PullSubtrees`, `Subtrees` and then `CanStart` are asked again.
  Only `NotThatSource` is taken as nothing changed.
- `Subtrees` that fails holds the start only where `Repository.subtrees` names some; `NoSuchCheckout` is otherwise no
  fault, and a machine without the call starts as before.
- `PullSubtrees` is sent for one directory at a time, and only its own `pulled` or `unchanged` counts as its end: no
  word, an empty or an unknown state is said as not known. `moved` absent is said as not checked, with `movedWhy`.
- The calls that ask several forges or addresses are given three minutes.
- `SourcesRefused`, `CheckoutRefused`, `NotThatSource`, `ForgeReadingGone` and `CheckoutNotClean` are each a refusal of
  their own. A step `CHECKOUT` names its `directory`, and one run shows one for each.
- `AccountSettings.checkouts` is the machine's place for checkouts; absent, it is not known.
- `Folder` lists the folders in one folder of the machine, without a `path` in the account's home, at most 1000 a page;
  `next` is the `from` of the page after it. A page that does not move on, or an entry without a name or an absolute
  path, is a failure, never a shorter list. `hidden` is sent only where hidden folders are shown.
- `Checkout` names the `branch` and the `origin` of a checkout; an empty one is said as none and never guessed.
- `FolderRefused` names the `path` and why: `NOT_THERE`, `NO_FOLDER`, `NO_ACCESS` or `NO_CHECKOUT`.
- Each `Folder` and each `Checkout` goes over a connection of its own, which is closed after 15 seconds or once the
  person goes to another folder, so a mount that does not answer holds back no other call.

### Running tasks

- `Start` creates or brings back and streams the build; `Stop` keeps it; `Remove`.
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
- A `Tail` reply without `offset` or `of` is malformed and said as a failure; only the position or `LogBefore.atStart`
  determines whether earlier lines remain.

### A restarted host's held starts

- `List` and `Watch` carry `startsHeld: ?[](kind, id, since, by)` and `restartedAt: ?string`. A reply without `startsHeld`
  is not answered and shows no word of a restart; an empty list is no hold; one entry without a `kind` or an `id` makes the
  whole list not answered; a `kind` this build does not know is shown by its word, never as none. The window keeps what a
  machine said only while it answers: a machine that does not is shown neither as restarted nor as released.
- `LiftStartsHold(kind, id)` is the person's Go on, asked on the person's own connection with the id that was read; it
  answers `listed`, the unattended tasks put on the come-back list. `NotHeld` reads the list again and counts as lifted
  unless a newer hold of that kind stands, which is shown as its own, or the list read again is not answered, which is
  said in the confirmation and never as lifted; `NotLiftable` and `NotAllowed` are said in words in
  the confirmation. A machine without the call is `FeatureNotSupported`.
- A start refused `StartsHeld` is said in words for each kind its `holds` name: a restart's with the host's page and Go
  on, an emergency stop's with the host's page and *Let it run on*, the host's as one only the host lifts.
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
  recording of the session, absent where none is kept, with `of` the opaque name of that recording (`""` without one); a
  reply without `of` is malformed.
- `ScreenBefore(task, of, before, lines, escapes?)` answers `lines`, `offset` and `atStart` for the lines before a
  position `Screen` gave as `end` or it gave as `offset` (any other is `InvalidParameter`), `lines` 1 to 1000.

The terminal's *Earlier output*:

1. Asks `Screen` for as many last lines as its buffer holds and its `end`, then `ScreenBefore` with that same `of`
   from `end` in pages of 1000 until `atStart`.
2. Matches `Screen`'s lines against the recording's from the newest line backward, across pages (trailing blanks
   ignored), drops every line equal to its counterpart and stops at the first that differs, and says above the
   terminal that the lines may overlap where fewer than all of them matched.
3. Takes lines older than the match whole.

- `atStart` says only that nothing older is kept, which is not the session's start.
- Both paging calls require `of`: omitting it is `InvalidParameter`, and a name that no longer matches is `NoSuchLog`
  even when the new output has grown past the old position.
- On `NoSuchLog`, earlier output starts again from `Screen` and replaces the previous recording; repeated replacement is
  said as a failure.
- No `end` reads as *not kept*; a refusal, a call the daemon does not serve included, is said, never shown as the
  session's start

### A task a building block orders

`Start` uses exactly the order's project, repository, agent, model, mode and prompt, and the parts the order names,
unchanged:

| Part | Condition |
|---|---|
| `now: true` | The start counts as made once Start streams the step `AGENT` in state `STARTED`, its container named there or else the task `List` newly shows. Start's final reply comes only when the agent's run ends. |
| `readOnly`, `allRepositories`, `noGate` | Only where named. |
| `place`, `readLanded`, `projectServices` | As the order names. |
| `rights` | Always: an order naming no right as `[]`, never left out, since Porelo gives an absent list its default set. |
| `credentials`, `clearance`, `upstream` | Never: an order has no member for them. |
| `writeAs` | Never: Porelo refuses it, and an order naming it starts nothing. At a pull request a task writes as the forge instance's account. |

- A machine whose `Start` declares none of `rights`, `place`, `readLanded`, `projectServices` or `noGate`
  that the order names is not asked and said as needing a newer Porelo.
- A start Porelo refuses with `StartRuleBroken` or `RightsChanged` is answered to the block in words with its
  parameters; no call answers a missing right, which a task meets in its own mailbox and at its gate.
- A task is started under the task name the order gives; none takes the repository's own.
- Further a task's issue and phase in a project kept in a tracker as `work` (refused where `Start` declares none), and
  the order's key as `callerKey`, on the machine the order names; the task's name is read from `List` by the container

### A discussion of an idea

- `Start` with the parts its order names and no repository, the person choosing agent and model; an order that does not
  read every repository read only (`allRepositories`), or holds the right `push`, is refused before the form opens,
  since the form says the discussion changes and pushes nothing.
- A machine whose `Start` does not declare `allRepositories`, `rights` and `projectServices` says so on the form before
  anything is chosen, and the form offers no Start.
- Its idea comes back as a report of its task; the window keeps nothing of it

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

### The gate

- `Pending`, `Review`, `Approve`, `Reject`; `CredentialTryPush` tries a forward with one ssh key alone; `PendingBundle`
  and `Landed` take a configuration change into the person's checkout and clear it once merged.
- `VerifyCommitSignature(commit, allowedSigners)` answers `fingerprint` and `principal` of the key that signed a commit in
  namespace `git`: the window sends the base64 of the raw commit object and the allowed-signers lines before it pushes
  a commit it made, and compares the fingerprint with the chosen key's. `CommitSignatureRefused` (`reason`, `detail`),
  `CheckImpossible` and a missing method each refuse the push.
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
- `PendingPush.sourceLevel` (`E0`, `E1`, `I1`, `A`) and `riskClass` (`C0`-`C3`) are read where given and shown before
  the start, under a warning always said: the strongest for an absent or other word, shown as `unknown`, for `E0`
  and for `C3`. Neither is sent yet.
- `Task.noAgent` and `place.gatePush.commit` are read where given, absent is false and none; a no-agent task's
  `agent` is empty, and its plain attach gives its shell. `Tell` refused with `NoAgent(task)` says the task was started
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
- A forge set up under *Central forges* that a read machine serves at no review instance is said on the forge's page. A
  project file on the machine names its forges and how their comments are read: the window writes neither.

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

### A task on several repositories

- **`Task.sources` names the repositories a checkout holds as directories (`TaskSource`)**, each with its `address`,
  `branch`, last release (`push`, a `SourcePush`) and its own `builds`, `buildReader`, `buildProblem` and
  `buildsCredential`. Empty is a task on one repository. Absent, while the project's `Repository.subtrees` names some,
  is said as a Porelo that needs to be newer; a list with an entry that is no object is not read at all.
- A `SourcePush.state` is `pushed` (its branch holds the work, from this release or an earlier one), `unchanged` (the
  task changed nothing there), `refused` or `uncertain`; another word is shown as it comes. `pushed` without a `commit`
  is not taken as pushed. `pushChecked` `false` is said until a push exists.
- `Task.built` (`pending`, `success`, `failure`) is the tile's headline, never worked out from the repositories' own
  verdicts; absent is said as not said. Builds are shown only in an online project, whatever the machine sends.
- **`Approve` counts as a forward only where `sources` says `pushed` or `unchanged` of every repository of the task.**
  `SourcePushRefused` (`name`, `sources`), any other state, a repository not named and no `sources` at all keep the
  review open; approving again sends the same commit and branch. In an offline project no repository gets anything and
  `sources` is absent, so the answer is judged as for one repository.
- For a task with `checkoutMade` the window asks for no branch and sends none, and `forwarded` and `branch` come back
  empty. A named branch is not checked here against `branch.pattern`: the machine refuses it, in its words.
- `Review` and `Approve` answer `outsideSources`, the changed files of a made checkout that no repository gets: named
  in the review before it is approved, and again after.
- `Repository.keptHere` and `subtrees` (`Subtree`, its `build` a `SourceBuild`) describe a checkout Porelo made.

### Credentials and adapters

- **A credential is one `CredentialRecord`, named by an `id` the person chooses**: its `instance` (adapter, address,
  optional path), an optional `exception` (one service and some of its functions), its `holder`, the forge `account`
  where one is known, its `kind` (`token`, `ssh-key`, `basic`, `header`, ...), `source` and `location`, and whether
  the forge `confirmed` the account. `Credentials` lists them as `records`.
- **`CredentialCheck` takes a `need`** (an instance or an address, a service, a function, the holder, the account and
  the kind) and answers the `instance` the machine mapped it to, the record that would serve, or `COLLIDES` with
  `collidesWith`, `INSTANCE_UNKNOWN` or `INSTANCE_AMBIGUOUS`. The window never maps an address to an instance itself.
- **`CredentialDeclare` records only a value that is already somewhere**; for one still to be stored it records
  nothing, answers `MISSING_VALUE`, and its `storeCommand` (`porelo credentials declare ...`) writes record and value
  together in a terminal on the machine. `CredentialForget` takes the id.
- **A token this computer keeps goes to Core by `porelo credentials declare --id --instance ADAPTER@ADDRESS --holder
  PERSON --account LOGIN --kind token --json`**, the token on standard input alone; a refusal exits non-zero with its
  outcome and detail as JSON on standard output, and a detail that repeats the token is not shown.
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
- Its `ignoreLineEndings` answers the diff without them, and is sent only to a machine whose `Review` names it, since an
  older one refuses a parameter it does not know.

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
- `PendingPush.sourceLevel` and `PendingPush.riskClass` (`?string`, not served yet; see `Contract-Gaps.md`) are shown
  above the fetch; missing or a value not known here is `unknown`, and for `E0`, `C2`, `C3` or `unknown` a warning is
  shown beside the copy and asked again before the fetch here.

### Commit authors and trailers

- **Who made a waiting push is shown as the machine reports it, and its trailer is checked here.** `Review`'s `commits`
  lists each commit newest first with `author`, `committer` (`name <email>`) and `trailers` and its whole `message`;
  where it is absent, `PendingPush`'s own `author`, `committer`, `trailers` and `message` name the head commit.
- Exactly one `Assisted-by` and no `Co-Authored-By` (keys read without regard to case, as git does) passes; a
  `Co-Authored-By` line anywhere in the message counts too, since one outside git's trailer block is in no trailer line.
- Anything else says what is wrong.
- An absent field, an empty message (one the machine could not match to its commit), or a list holding anything but
  text, is not reported, and the check is then one that cannot be made, never one that passed.

### Watching host pull requests

- **A host forge's open pull requests are watched for each project the machine carries a repository of**
  (`carriedHere`), and each is a row of *Needs you* asking for its approval and merge on that forge.
- A row closes only when the watch lists it in `ended`; a watch that ends with an error closes none, its rows read as
  possibly out of date, and it is asked again.
- Its makers are shown through the trailer check above; without the whole message that check is one that cannot be made.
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
- An attached agent that declares its rest and is not at rest answers `WORKING`; one that declares none, a question to a
  person on its screen, and an older machine answer `UNKNOWN`, shown as *Running*.
- A question for it wins over its rest.

### Stopping work

- **`Stop` refuses.** A task holding commits that never reached the gate comes back as `HOLDS_WORK` and is left exactly
  as it was.
- That refusal is a feature and needs a real place in the interface, not an error toast.

### Surviving work

- **`Stopped`'s `surviving` is read as a count or as a list of names**, and an absent or malformed value reads as not
  reported, never as none.

### Hand-in parts and limits

- **`HandIn` goes in parts, each a call of its own.** A request may be at most 4 MiB, the JSON around the base64
  included, and a single call has a deadline, so a file goes in parts of 1 MiB.
- Every part repeats the name, size and SHA-256; a part at the wrong offset is refused as `PartOutOfOrder`, which
  carries where the machine is, so a cut connection costs one part and the hand-in goes on from there.
- The file reaches the task only once it is whole and its hash matches, so nothing is shown as handed in before the
  answer carries `file`.
- The task's `handInLimit` is read first, and a larger file is refused here before a byte of it is read.
- A machine without hand-in leaves `files`, `handInLimit` and `run` absent, which is drawn as absent, never as empty;
  `by` is `"porelo"` for what Porelo hands in itself.

### Output age and inbox count

- **A task's output age and inbox count come with the task.** `Task.lastWrote` is the ISO-8601 instant its log was last
  written, or `""` without a write; changing it alone does not trigger `Watch`.
- `Task.inboxWaiting` counts messages waiting in the task's inbox for every listed task, including running, ended and
  stopped work.
- Both fields are optional: absent means not reported, so no age or inbox count is guessed.
- The last output line comes from `Tail(last: 1)`.
- An unattended run is never woken by a message; quiet is described as silence.

### Task names and models

- **A task's names and model come with the task.** A task is shown by its `label` where somebody set one, else by
  `display` (what the machine says a client shows), else by `name`; `name`, the container, is what every call takes and
  is shown only in its details.
- `model` is what its start settled, `""` for the agent's own default; `modelLabel` is shown as it comes, else the id,
  with `modelFrom` beside it.
- All are optional: absent means not reported.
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
- `SignInRefused` is said with its `detail`; after `ALREADY_SIGNED_IN` the window offers `ImportCredential` first and
  `force: true` only on a second press.
- `AgentSignInWait(agent)` answers once, when the sign-in ended: **its own deadline is 31 minutes, past the machine's
  30, not the 30 seconds of a single call, and it runs on a connection of its own**, closed when the wait is left (the
  form closed or opened again, the machine forgotten), which does not end the sign-in; a start or question still out
  when it is left opens no wait and no terminal on its late answer.
- The terminal only watches the login (`podman attach --sig-proxy=false`), so closing it ends nothing either, and while
  it is open *Sign in* opens no second one.
- Every `AgentSignInStart` answered is waited on by the container it names.
- Only `stored: true` reads as signed in.
- Against a machine without these methods a start goes as before.

### Task build fields

- **A task's builds come with the task.** `buildReader` `""` means no forge follows its pushes and nothing is said; set,
  with `builds` empty and `buildProblem` `""`, it means nothing was pushed yet; `buildProblem` says why a named reader
  does not work.
- A `Build` lists its jobs only once the verdict is `failure` or final, and a job's `log` is the name of a file in the
  task, never its text.
- All three are absent from a machine older than builds, which is drawn as saying nothing.

### Missing host credentials

- **What a host's vault lacks beside the agent is a `MissingCredential`**: `for` (`builds`, or one shown as it comes),
  its `need` (the service, its instance as adapter and address or a repository's address, the function and the
  holder, as a credential is found by), the host's `storeCommand`, which reads nothing on standard input, and
  `afterStore` (`ask-again` or `restart`, or one shown as it comes).
- The window names the need in its words: a credential for the service at the adapter and address, held by the holder.
  It keys an entry by `for` and the need, so two instances of one service are two entries. A need with a word that is
  not plain text, or none at all, is named by no name, never by a vault entry or a forge.
- `CanStart`'s `missing` lists them; they hold no start back, and are empty off a host and with a shut vault.
- A task's `buildsCredential` is the one its start found missing, with `afterStore` `restart`, while `buildProblem`
  keeps the sentence.
- The command runs in a terminal on that host over ssh, in the login shell, and never on this computer; one with a word
  that is not plain text is neither shown nor run.
- After `ask-again` the window asks `CanStart` again; after `restart` it says that only the task's next start follows
  its builds.
- A machine older than these fields sends neither, and the window adds nothing.

### Workflow runs and verdicts

- **A build's `runs` give the tile one line per workflow run**, each `name` with its `result` as the forge spells it
  (`queued` and `in_progress` while it is not finished; one not known here is shown as it comes and is no pass).
- The tile says passed only where the verdict is `success` and every run succeeded; a failed run is named whatever the
  verdict says; a verdict other than `success` is said as it is beside the runs listed so far; and `runs` empty beside
  `success` says no workflow ran.
- Where `runs` is absent (an older machine), the jobs are grouped by their `"<workflow> / <job>"` name instead.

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
  `plan-<uuid>`.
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
- An omitted field from an older daemon means not reported, rather than never used.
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
