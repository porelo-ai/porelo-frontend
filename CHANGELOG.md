# Changelog

All notable changes to this project are recorded here.

The format is [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and this project
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Security

- The window's log `frontend.log` and its older files can be read by their owner alone, whatever the umask, before the first line stands in them. Files already there are set right when the window starts, and one that cannot be is said on standard error.
- The line after an approval, a refusal or a drop writes out control and direction characters in the push's subject and name, the branch, the pull request's address and the machine's words, and cuts each where it is too long.
- The machine's words on a refused start write out control and direction characters, also where it refuses a name, a host's key or a repository's settings. They keep their lines and are not cut short, so a command among them is whole.
- The lines a person copies to set Porelo up in a WSL distribution compare the package repository's key with the fingerprint the window carries, and stop on another one, naming the fingerprint that came, as the lines for a Lima VM and the window's own run do.
- A refused forward's address, and any address inside a machine's words on a push or a build, is shown without its user information, query and fragment, and one that cannot be read is not shown. A build's reader, verdicts, jobs and logs are written out on one line, so a job's name with a line break no longer forges a line.
- A recorded session's earlier output writes out the characters drawn as nothing, as the rest of the window does, where it left some unseen and deleted others without a sign.
- Text from outside shown in one line, such as task reports and a push's end, also writes out the deprecated format characters, the Hangul fillers and the interlinear annotation marks, which passed unseen.
- Where this computer's porelo-planner refuses the *Planning* board for want of the person's forge token, the planning screen's offer has the token typed at Porelo's own prompt in a terminal, straight into this computer's Porelo-Vault, as an organization's hand-on does: only for this computer's own planner, only for a forge named as an https address alone, one hand-on at a time, and following a declaration the vault holds for that forge without changing it; one naming another source is refused in words. The log names the forge's host, never the token.
- The window's own call to porelo-planner, setting the planner's log level, is signed and sent only to a planner that proved it holds the account's token; the token itself is no longer sent. A listener on the planner's port that cannot prove it does not get the level, and the window's log names why and the port.
- The Porelo the window hands the planner it starts may lie in a folder a group may write only where that group is the person's own private one: their primary group, with no other account in it. A group shared with other accounts is refused as others are, and the planner keeps the same rule.
- On Linux, a host's forge, Git and homeserver ports, a joined homeserver's and a sign-in's redirect port are held by the window itself and let in only connections of the person's own account; ssh forwards a socket in a folder of the person's alone and binds no port another local account reaches. A port another program holds is refused as before. On Windows nothing changes yet.
- A task's terminal asks about every copy its program makes (OSC 52) before it reaches this computer's clipboard, also one of exactly the text the person just dragged across in that terminal, since no program in the task is told of that drag: a bar under the terminal shows its size and a preview that shows line breaks (LF, CR and CRLF alike), controls, format and direction characters, every default-ignorable character and combining marks, and it is copied only on *Copy*; where it is shortened, what is left out is counted in the characters that would be copied. The window's own copy keys copy its selection as before. An empty copy, and one meant for another selection than the clipboard, change nothing (one that names no selection is taken as the clipboard's); an unpadded one is read; a request to read the clipboard is never answered; a copy still asked about is dropped when the terminal is closed or its program ends. The setup's and the sign-in terminals ask the same way.
- The window removes a machine's socket, a card's endpoints or its own one-window socket only while it is the very socket file its own ssh or window was seen listening through, or a leftover no process holds; a file, a socket another program put there, before or after, and one only bound are left and said. Sockets are made only in a folder that is the person's alone, and a second window that cannot tell whether one already runs stops and says why instead of taking its place. Whatever the person's ssh config says, ssh is told never to remove what is at a socket path before it binds there.
- On Windows, a host's daemon is reached over a bounded number of ssh relays per machine: one for each of its four watches (tasks, prompts, the room, authorizations), held while the watch runs, one for each log and each project's pull requests it follows, and 4 for every other call, of which a stream that ends, such as a start or a sign-in's wait, holds at most 3. A call past them waits for a place, in turn, and is never refused; a call or stream left while it waits starts no ssh. The cap of 48 in all now counts what comes in bursts - these calls and streams that end - beside the forge's and homeserver's connections and the readiness check (still 16 per machine, 8 starts a second); a call waits there in turn too, a stream that ends never holds the last place, which is kept for a call, and a relay that does not end when closed is ended by force so its place is free again. The watches and the follows stay outside it: they are as many as the person set up and opened, nothing a program drives, so every machine's watches come up at once however many machines there are.
- `porelo-host up` checks the collection's SHA-256 again on the host, before anything there reads it, and refuses a tarball changed there after the copy; both refusals name the digest found and the one expected.

### Changed

- A plan runs without its deputy unless you switch it on. In a project whose work rules name a role for the deputy, the switch stands on a running plan's page, in the line above its picture, and in the dialog that releases a plan, where it is off each time the dialog opens. A plan no longer waits for its deputy: where the deputy is on but not running, the page says why. Update porelo-planner together with the window, since plans work only with matching versions of the two. After the planner's update the deputy of every running plan is off.
- The head of the *Planning* board counts the open issues that are not on the project, and a press on the count scrolls to them.
- A plan's assistant and its deputy each have a figure of their own, on the board, on the plan's page and in its picture.
- The number of tasks proposed at a plan's release counts the tasks of its deputy and its assistant too, and says how many they are.
- An agent keeps its color in a plan's picture as long as the plan exists.
- Work that is done stays in a running plan's picture: a paler bar with a check mark over the time it was built, in its agent's row.
- The list of a plan's stories stands in the plan's own order, and a story keeps its color when it moves.
- A story whose last known end lies before one of its issues starts, or one of whose issues waits for your answer, shows a dash in place of that end. Such an issue says *waits for your answer* in the plan's picture.
- Wherever the window names a task that runs with less protection, it says so: in the lists, the emergency stop, the stop of a VM, held messages, the consoles, the gate and its reviews, pull requests, the dialogs of one task, the removal of a project, *Take Porelo off* and the notification of a task that asks. The words, or the sign that holds them, name what the task itself lacks and then what its machine lacks. A task whose runtime is not known is marked as well, and a push keeps its mark after its task is removed.
- Before the first task under a weaker runtime starts on a machine, the window says once which runtime it is and what it does not protect: on the last page of *Start work*, in *Start agents*, in *Recreate*, and in a dialog before *Start again*. *Start again* and *Recreate* ask the machine for it first.
- The details of a task whose container runtime was not recorded say that it is not known.
- The page of an estimation on the *Planning* board says for each issue what makes its size and minutes uncertain, and no longer repeats the plan and the acceptance of the analysis.
- An analysis on the *Planning* board names no size and no minutes any more, neither for an issue nor for one it proposes; the estimation gives both once the analysis is accepted.
- On the *Planning* board, *Accept* on a story without issues starts a pre-analysis: the start of an assistant opens, filled in with the request to analyze that story, and the story stands in *In Pre-Analysis* until you agree to its first issues. *Open the terminal* on its card leads back to its assistant, and the card says why one cannot start yet.
- The starts of the *Planning* board, *Start Assistant* among them, propose an end of at least 8 hours. Where a rework goes on in a task whose certificate has ended, the press that sends it also has the window certify that task anew until the end you chose; where that fails, the board says why and sends nothing.
- The *Planning* board asks you about a task that ended without handing in any work. *Accept* and *Reject* are gone from a finding once all its questions are answered.
- Every list, dialog and message names a task as a person knows it: by its caption, else by the name its machine shows, never by an internal one such as `ahead-49cf2746`. One that has nothing else reads *Task without a name*. The container's name stands as *Its name* in the details and in an unfolded row, and *Sorted by name* follows what you read. A task whose certificate is meant to end is no longer offered another week; the window says only once it has ended.
- The menu shows beside each machine's *Tasks* how many it has, and the number beside *Work* counts the starts under way, as the pages do. An agent is called by its own name, such as *Claude Code*, in the rows, above its terminal and in a task's details.
- The window offers to take over or carry only an API key an agent holds, and names the agent. For a subscription, whose copy would end by itself, it leads to the agent's sign-in on that machine instead: on the provider's row under *Agents & providers*, and in *Import from this computer…*. An agent's key is now stored under the provider whose row it was imported on.
- Two buttons right above a terminal, *Smaller terminal text* and *Larger terminal text*, change the size of its text and of its *Earlier output* alone, in steps from 8 to 32. The size is one for the terminals of tasks, in the side panel too, and for the consoles of machines, and it is kept. The zoom of the whole window stays as it is.
- A building block can put a link into the line above a task's terminal or log under *Work*, after its names and buttons.
- A start that brings a project's repositories up to date says so, with how many of how many, where *Preparing the files* looked like a new download. The first step of every start says that it gets the project.
- A start from the *Planning* board that is refused says in plain words what is wrong and what puts it right. Where an agent must sign in first, the button for it stands beside the words.
- *Tasks* and *Work* show every start from its first second, whoever began it: the step it is at, how many of the repositories are there, a bar of how much is done, about how long it still takes, and *Stop*. One that waits says for what, and one that failed or was refused says why, with *Sign in* or *Unlock the vault* where that puts it right.
- No terminal opens by itself after a start any more. Work that came up is *Ready* in the list until you open it, and every running task you work in by hand has *Open the terminal* on its row.
- *Start Assistant*, a small robot above the *Planning* board's table, takes the place of *Discuss an idea*: you say what you want done, or an idea to talk over, choose the agent and the model, and it opens in a terminal. It reads the board and writes to it at once, and asks you before it closes, moves or comments on an issue. Where the project's file does not allow it yet, the first step shows the lines it lacks, to copy. A mark on it shows whether the assistant is starting, ready or failed.
- The drop area of each working state on the *Planning* board says what a drop there starts, such as *Start analysis*, also while a story is dragged over it.
- *Who* in *Start work* of a story shows one block for each repository, with its agent, model and number of issues; *Change…* opens its choices, its issues and its work order. Helpers of a task are no longer chosen there.
- The wizards of the building blocks, such as the board's *Start work*, look and work as *Start work* on a project does: numbered steps you can click to go back, one size for every step, and *Check and start* at the end with all your answers in one list.
- In a narrow window the steps of a wizard no longer run into each other: where a step's name does not fit at its mark, the name of the step you are on stands whole under the row. *Check and start* puts each answer under its question there.
- The shade behind an open dialog, and behind the menu of a narrow window, is lighter. A list to choose from that cannot be used now is gray as a whole, with its name and its border.
- Porelo Control Tower is built with Flutter 3.50.4. On Windows a screen reader hears of a button that is not available that it is not.
- When a repository's `porelo.yml` sets something this machine has not allowed yet, *New work* asks in a step of its own, *Settings*, after *The task*: by subject, in plain words, with the button in sight and the settings as the file names them one click away. Once the machine allows them, the step is gone. In a low window *The task* needs less room around its fields.
- A message that waits for you says in plain words who wants to write to whom and why it waits, and what each answer does. Where the filter found something, each finding stands in a red warning at the top, and refusing is the highlighted answer and the one Enter gives. The filter's whole answer and what the machine recorded open below.
- The window log records how long each organization command took and how it ended, without addresses or values.
- Missing repository rows say when they are being gotten and show a failed getting beside the row that asked for it.
- The question before a first start in a checkout asks in its title whether to set up this kind of project for work, and says in short parts what is set up, what the work may reach and what each answer does. An address only the checkout names, and whatever could not be read, stand in a red warning at the top; with such an address *No, start without it* is the highlighted answer and the one Enter gives. Everything that was found and the whole file, with *Copy*, open below.
- Each project stands where it belongs: *My projects* holds only your own, which are in no organization, your organization's projects stand under *Organizations*, and *Default* stands on each machine's *Projects* page. A machine that is not connected is named below your projects. A project opens inside the place you opened it from, with its menu entry marked, and leads back there.
- Your organization's *Projects* shows in one row each project's repositories, people, machines and your role, with *Only projects I am in*, and opens every project, also one you are not in. A number of repositories that could not be read now says when it was read and why it is not new.
- An organization's project page lists its repositories with the machines each is on, your own computer among them, and its members with their roles. Whoever works in the project gets it on this machine from there or from its row, and the repositories still missing from the project's page.
- A project counts as your organization's by where its file comes from, not by its name: one of your own with the same name stays under *My projects*, and one that cannot be told is named there with the reason.
- A machine's *Projects* page says which of a project's repositories are on that machine, and marks your own projects and those of an organization this computer does not read. A project's page there shows how main of each repository stands on the forge, in words, with its open pull requests, and lists the repositories that are not on this machine, each with *Put it here…* for its Machine Admin.
- `porelo-host up` writes each package that comes with Ansible into the server's record before it installs them, so taking Porelo off takes them away again. It installs `ansible-core` without what apt only recommends. What it needs only while it runs, its collection among it, lies below one folder, which goes when it has ended, after a failure too.
- *Plans* says of a draft whose analysis could not be made that it could not and why, and tries it again at your next read of the draft or at its release. A further release says how many tasks it adds and how many there are then, a waiting plan names each repository that needs one, a release button held by its end says why, and a proposal cut to 1000 tasks says so. The window neither proposes nor takes an end of a release more than 168 hours from now. A block of answers to an analysis's questions is taken when one of them was answered already, such as on the console, and the page names that question; a question added meanwhile no longer moves you away from the one you are on. Accepting an analysis names every issue the board refuses and why, and the accepted analysis of such an issue can still be rejected. *Board* says when Porelo's restart hold keeps a plan's starts, and how to lift it.
- The page after *Start work* shows how far the start is: each step in one line with its mark, what happens now with a bar under it, and what was printed folded behind *Show the output*. A failed start shows the failed step with its reason and its output open. *Recreate* and *Start again* show the same.
- *Take Porelo off this machine* stands on every machine's page, whichever way it was added, and says from the machine's own answer what is only there, what is lost, what goes and what stays before anything is removed. While something is only there it is off and says what to do. It runs only on the answer that was shown, and shows a changed one anew.
- A machine's page has *Add to this machine*: a further user, which moved there from the small menu, and the person's encrypted drive, which is not installed again where it is there already.
- Without an organization the button reads *Choose a Porelo organization…*, and the page and its dialogs speak of their own buttons and lists instead of terminal commands.
- Setting Porelo up in WSL says what comes next, and the name of a WSL distribution on this computer is hinted at as one.
- The dialog that gives a machine a forge token names the organization owner's token where only that one can be given.
- *My cards & keys* says once that a card ended, and names the two people first where Windows and WSL hold different cards.
- On the *Planning* board, *Move to…* of an issue under an archived story offers the states the issue can still enter, so it can be finished or rejected, and says why where no state is open. An issue's or story's attachments say which file is being added, saved or removed, and a file whose adding or removal is held is named.
- Work started in a checkout goes back into that checkout once you approve it, under the branch Porelo names, and you push it from there. *New work* and the gate say where the work goes before you start or approve: the checkout's path or the forge's address. A checkout without an origin can be worked in too, and the subtrees of a checkout no longer ask for an address when their work goes back with it.
- A start from a checkout lets you choose *Guarded* or *Online* for that one task, as `porelo task start --online` does. Guarded is preset. *Online* names the central forge each push goes to at once, without a review, before you start; a missing credential for the forge or SSH key to sign with is said with the command that helps.
- On a Mac and on Windows, the page of this computer stops and starts its VM or WSL distribution: *Stop the VM…* says before the press which tasks end and what memory comes free, and *Start the VM* stands there, on *Work* and in *New work* while it is stopped. *Work* then says that the VM is stopped, in its head and in the side bar too, in place of the first steps and a count of 0. A stopped one is shown as *Stopped*, no longer as a fault, and nothing under *Needs you* or a notification comes from it.
- *Connect a forge…* asks for GitHub or Forgejo by name, installs what the machine lacks for it, and goes on to the sign-in with only what that needs. The empty page *Central forges* says what a connected forge gives you.
- In every dialog the text that explains a field stands close under it, and the next field starts after a clearly larger gap.
- *Installation* says under each feature what you get from it, and an *i* beside its name explains when you need it, what it brings and what taking it out means. *Install* and *Take out* open their plan in a dialog, which holds the command to copy.
- *Agents & providers* installs an agent: *Install an agent…* offers those the machine does not have yet, shows the line that runs and installs it, in a terminal where the machine asks for a password. *New work* has the same button on a machine without an agent. Where your account may not install, it says so and shows the line to pass on.
- *Agents & providers* says that it is reading while it reads, reads the agents and the providers at once, and says what the providers are.
- While an emergency stop holds a machine, *Lift the stop* stands in the title bar on every page, beside the hand that set it. With several machines held it lists them, each with who stopped it and when, to lift one or all; a hold only the host lifts is said there with its reason.
- A machine's page says in words what could be better on a machine that runs work, and what to do, where it named the checks alone. That a machine cannot carry messages to other machines, as on every new one, is said by *Health* only.
- On a Mac or a Windows computer without a Porelo, the first step on *Work* says that work can run on this computer too, and *Set up this computer* opens the page that sets it up.
- *Add a machine…* is one wizard for every machine, in place of the four ways to set one up: this computer on Linux, on a Mac in a Lima VM and on Windows in WSL, any machine over ssh, a server of your own, and a server of an organization. It asks where the machine is, looks at it and changes nothing, asks what it is used for and what it gets, and shows every answer with what will run before the one button that starts. A machine that runs Porelo already is added at once. Porelo is installed by the setup script the window carries, followed while it runs, also after the window was closed; a setup you left is offered again with its answers, or discarded. The window no longer runs installation lines of its own; on a Mac *Run the lines myself* shows them for a terminal.
- A server set up without an organization can serve several people: the wizard asks how many, shares its memory out by that number, and says that its forge and its chat serve the first person alone.
- The window keeps the login a server was set up with and takes it for every later step that needs root, such as installing a package or taking Porelo off. Where it does not know one, *Take Porelo off* and *Add a user…* ask for it.
- *Start work* chooses the project already where the machine has exactly one, *Default* counted.
- *Start work* on a checkout lists the pull requests open from its branch. Pick one, and an agent reviews it in place of new work, guarded or online as you choose. One reviewed before is reviewed again by the same task, and what waits for you stands under *Needs you*.
- On a Mac, the window asks for the right to notify only when the first question for you comes up under *Needs you*, no longer while Porelo is set up.
- *Board* and *Plans* offer the planner's installation on a machine without one, also right after the machine was set up, without a restart.
- A page whose machine left the list leads to the machine that took its place, or to *My machines*. *Central forges* shows one *?* in place of a count not known.
- *Central forges* is a table: each forge with what it offers (Git, pull requests, builds, issues), and under it each of your keys and tokens there with what its kind can be used for. A forge you reach over https and over ssh is one entry, so the count on the side bar can be lower than before.
- *Credentials* shows on one page what a machine's work signs in with: what its vault keeps and what lies outside it, with *Destinations* below. *Vault* is no longer an entry of its own in the side bar; its block on the page opens and locks it and names the devices that open it. The page asks its machine once for both, and while it asks again, the list it shows is not called unread.
- *Remove…* in a credential's row takes it away whole, its description and its secret in the vault, where *Forget* left the secret behind. A file, a variable and a key in the ssh agent stay; a secret that could not be deleted is said to be there still, and its deleting is offered again.
- *Add a credential* asks in plain words, without *instance*, *adapter* and *system*.
- A dialog that runs a command in a terminal shows the command only on *Show the command*, and as you would type it.
- *Installation*, *Health*, *Destinations* and the repositories of an organization's project show their states in one column and their actions in another. *Installation* shows a feature's console line on *Show the command* and says which program uses a feature in plain words.
- *Agents & providers* folds its two groups at first; a folded one says how many agents are unusable and how many providers are not authenticated.
- A host's forge token is asked for by `porelo-host give-token` in the same way on Linux, Windows and macOS: typed, from a variable or from a KeePassXC file. KeePassXC's command line is taken only from its own place, and refused where others could have changed it.
- The window asks `porelo-client` for the organization and for your identity on every system, on Windows without a WSL distribution. The Linux packages require it, and the Windows app carries it with the forge adapters. On Windows your identity is that of your Windows account and its ssh agent, no longer that of a WSL distribution.
- On a computer without a vault, the first read of a private organization, and each change to it, your card's among them, that needs the forge's token has you give it in a terminal, typed or from your KeePassXC file; it is used once and kept nowhere. An https address that is read over ssh alone there is answered with its ssh form.
- On Windows, a person who has a card in their WSL distribution uses it with one press on *My cards & keys*: the same login and key, with nothing changed in the distribution. Where Windows' agent does not hold the key, the page names the two settings of KeePassXC that serve it. On a computer without a Porelo the page says how to use a card you have already, and opens the choice of your organization.
- On a computer without a Porelo of its own, a Windows without WSL among them, the window is ready for use: it says that work runs on the machines you add, and no longer calls this computer silent or WSL missing. On Windows *This computer* is a WSL distribution with a Porelo in it, no longer any distribution, and its page offers to set one up.
- `porelo-host` keeps a server's identity in a KeePassXC file or shows it as a code to write down, and brings a lost server back from either.
- A story's card on the planning board shows its labels as symbols, each named in its tooltip, and a story or an issue named briefly shows its tracker's own short name.
- *Start work* waits for one check whether work can start at a time: one that another choice replaces, or that runs when the dialog is closed, is ended, where each was waited for to its end.
- *Start work* and a task's details name the agent a person works with (*You work with … in its console*), where they spoke of a shell driven by hand, and a bare shell is called one without an agent. Where no model is named, the last step says that the agent runs its own default model, and in a narrow window these lines wrap until they are whole.
- Taking a name back from running work says, before and after it, that new connections to the name are refused, unless another granted name covers it, and that running ones go on; it no longer counts addresses, which Porelo's contract `Egress` 2.0 does not answer any more.
- Letting running work reach something new for this run only says that it stays when the task is resumed and that the next task starts without it, where it said that resuming the task loses it.
- *Stop asking entirely*, for a blocked connection of running work, says that nobody is asked and that what was not already allowed stays blocked, where it said that nothing is refused.
- The window asks a forge nothing itself and keeps no forge token. *Central forges* lists every forge your machines' projects name and every account the machine shown holds, and reads repositories, branches and names through that machine; a list that was not read to its end says so, and a forge is connected with the same wizard as any other credential. The window's own list of forges is gone.
- A forge token is typed only at Porelo's own prompt in a terminal, where the forge offers no sign-in, and goes straight to the machine's vault. The window does not read a token it kept earlier; `porelo-host key forget <host>`, such as `porelo-host key forget github.com`, removes one from this computer's secret store.
- *Changes waiting* shows what the Porelo on this computer would merge - where it goes, its commits, files and whole diff, the message and the key - and signs and pushes exactly that, without a clone or a token in the window. A change pushed again after it was read is not signed. Where it cannot sign, the git commands to do it by hand are shown.
- An offered host key says whether the forge publishes it, and a forge and its pull requests are named as Porelo names them.
- Creating or choosing a Porelo organization asks which adapter serves its central forge where several installed ones fit the address, before a token is handed over; where one fits, nothing is asked. Where Porelo refuses without an answer the window can read, the window shows what Porelo wrote instead of saying that it did not say why.
- The window works with a machine that offers only Porelo's core: it shows its tasks, starts, watches and stops them, and asks by itself only for what the machine offers. A Porelo that cannot say what it offers is shown as one this window cannot use.
- Pages, rows and actions of a function a machine's Porelo does not offer are no longer shown for that machine, in the menu, on the pages and in the finder; a place kept on such a page opens the machine's page. *Stop everything on every machine* names each machine it does not stop this way.
- On a machine without a gate, work starts in an empty folder without a repository: the start form leaves out the steps that do not apply and says before the start that nothing is committed and that all is gone when the task is removed. Such a task is started again and recreated without a gate too, and a task such a machine could not make again is not removed by *Recreate*, which says why.
- Work can be started in a project whose file the machine does not have, where the machine lists repositories for it.
- On *Plans* and the board, a start that waits because this machine's Porelo lacks a function says which one it does not offer, where the page showed an error.
- On *Plans*, stories and issues are picked in a list that shows an issue's details beside it. A draft's page starts from an example while the draft is empty and gathers its checks by kind, and a draft without a name is listed by the day and time it was made.
- The *Planning* pages name the tracker a project's stories and issues are kept in as its adapter names it, where they said GitHub, and offer only the priorities that tracker has. A story or an issue counts as blocked by one rule on every page.
- A running plan has a page of its variants, opened with *Variants*, and a line above its picture that says what happened since and unfolds to the report.
- A machine's page names each protection for tasks that its Porelo lacks, and each of its tasks carries a mark that names them.
- The window calls Porelo's daemon through the clients generated from the shared contracts, over HTTP on the daemon's own socket, and no longer speaks varlink: it needs a Porelo of the same state. An answer that breaks its contract is refused whole and said so.
- The *Planning* pages read porelo-planner through the models generated from the shared contracts, and need a planner of the same state.
- Dropping a waiting push's request names the commit you reviewed, and *Drop the request* is offered once the review names its commit, in a repository with SHA-256 commit ids too, where running a push's tests is now offered as well. When a newer push waits under its name, nothing is dropped and the window says what waits now.
- On *Plans*, a plan is released in one sentence that shows its latest end, and the release asks once when it needs more. A plan's draft chooses each story's work mode before the release. On the board's analysis page, agents analyze and estimate the stories and a whole draft and set its order; their questions are answered a block at a time, and the plan's whole picture opens from the analysis.
- Each key certified ahead, for a plan, a Start from the board or a start pressed for one offer, carries what was released, made on this computer from what the start showed: the work, its repositories, whether it reads the whole project, and its end. Nothing new is shown on a page. An end later than your certificate days is refused instead of cut short, a machine that asks for more keys than were released gets none signed, and a release too large to sign says: "This release is too large to be signed in one go. Release less of it at once."
- A block's wizard, such as the planner's Start work, names its page in its title with the step's number beside it, says under it what the work is, and on its last page shows what is released above one box with a row for each step; its way out is *Cancel*. The window's own wizards look as before.
- A machine's homeserver whose Matrix port is taken on this computer is reached through a free local port instead of refusing the chat, and a host card no longer refuses its connection for that port; its web and Git ports are still refused when taken. The local port is kept across restarts, Element is opened at it, and two machines with the same Matrix port are reached at once. A kept port taken later is replaced and said under *Needs you*, naming the new address, since a Matrix client already signed in reaches the homeserver there. On Linux a host card whose local Matrix listener closes goes down and takes a free port on the next connect. This computer's own homeserver raises no forward.
- A start refused because a state path holds its container name names that path and the machine, and says that 'porelo doctor' there says more.
- A removal whose machine could not count the files only the task held says that this is unknown, where it said nothing about them.
- Element, opened from *Open chat*, no longer asks about analytics, and where it asks a person who signed in with that account elsewhere before to confirm their identity, they can skip that and reach the plan's chat.
- A plan's picture on the *Planning* page shows beside each issue's build its readings, its VM run, its push, the forge's Build and a raised pin, each as long as the work rules set it.
- Work rescued from a task is fetched, taken, merged and tried with a key from `refs/porelo/rescued/<task>`, where Porelo now keeps it apart from every task's own pushes.
- While the only machine you have does not answer, the first step on *Work* names it, says whether it is stopped, and offers *Try again* instead of *Set up a machine*.
- Once the row behind an open dialog of *Needs you* is resolved, the dialog's buttons can no longer be pressed, and for a machine that was away it says that the machine is reached again.
- The page of a machine in WSL and its *Health* say that the distribution is stopped and how to start it, also while the window tries it again, instead of saying only that it does not answer. Another reason why it is not called into, such as WSL1, is shown there too.
- A plan on *Plans* is released once for all its work: the release asks for the latest end and a reserve of keys, and the plan's tasks draw from one stock of keys. Where more keys are wanted than are certified, the plan says so and offers *Certify more*.
- A piece of a plan's work offers *Open its plan's chat*, and a plan's page on *Plans* has the link *Open chat*, which opens the one chat the plan's new tasks start in: your own Element starts at the chat's room, signed in through your login on that machine. You give your name once for each machine, every chat of a machine shares one sign-in and one forward, and where the chat cannot be opened a dialog says why. A start that waits because the plan's chat cannot be reached says so, and the planner tries again by itself.
- A press on *Board* in the menu opens the board with every story, on the project shown last, also while stories wait for your review; its row still counts them, and *Needs your review* is chosen on the board.
- *Start again* on the page of a finished run starts that same task at once, with its workspace, its branch and its session, and asks nothing; *Start it again* in the menu of an unattended task opens the page of its run at once.
- A project's page has *Start work…* in its head, beside the menu. It opens the start with the page's machine and project; where no work can start there, the button is gray and the reason stands beneath it.
- A checkout chosen in *Default* starts in *Default*, also where a project names its repository; the start no longer moves into that project by itself, and the window no longer says that a project names the repository too.
- *New work* opens the start at once, with no dialog before it. Its first step, *Machine & project*, has two lists: the machine, each with where it runs, and then the project on it. Nothing is preset but what the start was pressed on or the only machine there is, and both can be changed while the name, the prompt and the minutes stay.
- *Choose a checkout* and *Choose folder* in the start open a dialog of the window's own, which shows the folders of the machine the work runs on, the same for this computer, a WSL distribution and a host over SSH. A host offers both now. The work starts from the branch that machine says the checkout is on.
- *Repositories* offers in a project that project's own repositories alone, in a searched list, one of them or several in a new checkout. A word all chosen repositories begin with stands once in the name suggested for that checkout: `porelo`, `porelo-adapters` and `porelo-frontend` give `porelo-adapters-frontend`. In the *Default* project it names the repository there: a checkout on the machine with the subtrees it holds, several from your forges, one worked on before, or its address. It goes into *Default* only as you go on, and out again when you leave without starting. A branch is chosen from a searched list in the repository's row. *Add a credential* opens the list of credentials. A step is gone to by a press on it in the head, and *Check and start* shows every answer in three cards, reached from *The task* at once or through *More options*.
- A save a run made that the planner could not write says so on its card in *Needs you*, and offers *Save again* where its run can save it once more, checked against the board as it stands now. On the *Planning* board, running work no longer refuses moving an agent's issue into a working state, changing who works an issue or saving a new story; the run asks you afterwards. An issue in no story that needs you in a project not shown opens as that issue, no longer as a story under its id.
- Starting work asks in four steps, the machine and project, the repositories, the task and more options, and then shows every choice once more before *Start it*. Every new start opens on the first step, with what is known chosen already. At the press the machine is asked once more whether the work can start: what it refuses, or a cost it names only then, is said on that last page, and a press on the step in the head leads to it. Leaving asks first only about what the person gave.
- A machine's *Projects* page lets its Machine Admin put one of the organization's projects on that machine, with the same steps as from the project's own page, and take repositories off it.
- A machine has one page for everything: what waits for you there first, such as work a restart stopped or a token a host needs, then how the machine stands with the one thing to do about it and its tasks, projects and vault, then *Start work…*, and apart what takes something away. *Managing this machine* is gone; a host keeps its *Machine Admins*. Where the machine is reached, its socket and when it was read stand behind the information button, an action that cannot be taken is left out of the page and still named in the command finder, *Check again* reads health, work and vault together, and *Run its setup again…* asks first. The question before *Clear…* names every task, project and image that goes and who holds commits nobody has reviewed, and a machine's row in the side bar says *Held*, *Not answering* or *In preparation* in words. *Stop everything* for every machine stands in the title bar alone, no longer in the side bar too.
- *My forges* is now *Central forges* and lists and counts only the forges work is brought to, such as GitHub; a host's forge reached through a tunnel is no longer listed or counted there beside them.
- A machine's *Installation* entry installs each absent feature and takes out each installed one itself, whatever is set up there: the first install that needs it sets the machine up for the person's own login in the same run, and taking out the last feature that needed the set-up asks whether that goes too, naming its packages and the console line that takes it out later; on a host it asks nothing. It shows the steps the run will take first, then runs Porelo's installation as root (through the system's password dialog on this computer, `sudo` with the password the person types for a host, root in a WSL distribution), keeps the whole list of steps with each one done, running with its time or still to come and the time left, opens a step on a click to its inner tasks and the packages it changes, and shows how it ended and the new state of the features by itself, also after Porelo was restarted by the change. A run that was going when the window closed, or whose connection was lost, is followed again with the same list and title; while how it ended is not known no other change is offered, until it is read again or the person leaves it. A feature another program holds is shown with each holder and why; a run that ended, failed, was refused or whose record was lost says so, with what the run noted beside its steps. Taking out the message filter asks first, naming what it no longer guards. After a run that touched the set-up a WSL distribution offers to be restarted. A machine reached over ssh says before its first install that it becomes a computer of the person's own, not a host, and a login of root or another system account is refused with why.
- Setting up a host chooses its features one by one - the Matrix homeserver, the forge, KVM, the VM pool with its systems and accounts, and the message filter - where it chose the forge and KVM; the VM pool takes the forge and KVM along, and leaving out the filter asks first. `porelo-host up`, `down` and `check` take `--features` and the pool's settings in place of `--forge` and `--kvm`, `porelo-host up` refuses a run without a host name before anything is changed, and the host is set up with inventory version 3. A host set up earlier is read with the features it was given.
- On a machine whose host settings Porelo cannot read, the start form offers no start in any mode and says why, as Porelo refuses every start there.
- The planning screen keeps plans only on a computer with the Matrix homeserver, says so where it is missing with a way to the machine's *Installation* entry, and names the issue a refused new story met and the issues it took.
- Each machine in the tree has an *Installation* entry: each feature (the Matrix homeserver, the forge, KVM, the VM pool and the message filter) as installed, already there before Porelo, absent, being changed, stopped halfway, there in part with what is missing, or not read, with the reason, every program that holds it and why, and the console line that installs or takes it out. A feature that stood there before Porelo is never offered to be taken out. A block's screen can open a machine's *Installation* entry (`openMachine` with the section `installation`). What porelo could not say is shown as not read, never as absent.
- A held save in *Needs you* that creates an issue or a story names what it creates and where, and says when whether its last try made it is not known; its *Resend* then asks first, saying it may make a second one and naming an item already standing under that title, and *Resend all* leaves it out. A held save that was tried says when it was last tried.
- The *Planning* screen follows only the project it shows: the planner reads and polls that project alone, and *Refresh* of the window and Shift+F5 have it read only that project anew from its tracker. The rail's count and *Needs you* still count every project, from the planner's list of projects; a story of another project opens once that project is shown.
- After a planner restart on a large board, the *Planning* screen shows what it waits for and how far the board's read has come, and asks the planner for its projects again soon where they were not answered yet, saying meanwhile that it waits for Porelo to list them.
- *Board* and *Plans* stand directly under each machine, each with pages of its own: *Plans* opens the plans that machine's planner keeps, and a story opened from a plan stands under *Plans* and leads back to the plan, which stays open over a restart of the window. What the window kept for *Planning* before, such as folds and the page left open, is not taken over. On a phone-wide window every page's title starts right beside the menu button, so a short page name such as *Board* or *Plans* stands whole at 390 wide.
- The *Planning* board hands each move to the planner at once, shows a move the planner has not written yet as being saved, and puts back a card whose move was refused, with its reason; a move the planner held stays under *Needs you* with its reason, *Resend* and *Drop* until it is resent or dropped; leaving *Planning* or closing the window no longer waits or asks for those moves.
- The *Planning* board takes a story into another state only on the boxes at the top of its columns, a working state's to start its work, and *Reopen*, in the first state's column, takes a closed story back there. A column's name, count and boxes stay in view while its cards scroll. *Start discussion* is a button at the top of the column holding the first state, no longer an entry of the board's … menu.
- A start *With you* and an assistant, ordered on the *Planning* pages, open their task's terminal by themselves once the task runs.
- On another machine's *Planning* board, the held plan's *Lift on <machine>'s page* opens that machine's page, not the current machine's. A save the planner holds that would set its issue back from where it stands says so on its card in *Needs you*, offers *Drop* first and *Resend anyway*, and *Resend all* leaves it out; a held save whose change the tracker already holds leaves *Needs you*, and its count, by itself.
- The integration steps read porelo's task, project, default, agent, held message and vault listings and a task's forge branch by their `--json`, never by printed columns or words: a listing whose format changed fails the step naming the field, where a removal check read it as nothing left. Whether the test machine has a vault is asked of `porelo vault status`'s exit code.
- The *Planning* board says each reason why the project's plan starts nothing now, such as the account's starts held or a locked vault, and *Lift on <machine>'s page* opens that machine's page, where the person lifts the hold; a hold only the host lifts offers no way there. Where a locked vault holds the plan, the board says when its placements were read.
- After an emergency stop, the machine's page and *Needs you* say that everything there was stopped, when and by whom, and that work that runs unattended does not start until the person lifts the stop, also after a restart of the window and when the command line set it, and the machine's row of the tree is marked *Held*. *Lift the stop* asks once and lifts that hold on that machine alone; a hold the host set is shown with its reason and offers no lift, and a restart's hold stands beside both, none ending another. The stop's preview names the hold, so a machine with nothing running no longer reads as one the stop changes nothing on; a stop cut off says that what it did is not known, and a start held by the stop says so and names *Lift the stop*.
- A building block can have the window certify a task on this computer anew until an end the person chose, before work goes on in it; one whose certificate still holds is left as it is. Where it was not certified, the block gets the reason in words.
- A building block can have the keys of a released plan certified ahead: the window asks the machine's stock for the keys the plan lacks, checks that each is one of that plan's in its project and no more than the count asked, has your agent here certify each no longer than your certificate days, and hands the certificates back, saying how many of how many. A locked vault holds the order until it is open, and it then goes on with no new press; a cancelled order stops waiting and asks nothing more. A machine without a stock is not offered, and nothing is asked of a machine while your account's certificate days are not known.
- After a restart of a host, this computer or another, the host's page, *Needs you* and the host's row of the tree say the same: which host was restarted, when, and that work the restart interrupted and work that starts by itself wait until the person lets them go on. *Go on* asks once and lets the account's work on that host continue, touching no other host or account; a host that does not answer is never shown as restarted or as let go. A task that did not come back, or waits to be opened, says so on its row and in *Needs you*, and a start the host held says so in words.
- The board and the plans are entries of each machine: where a planning block answers its entries for each machine the window watches, its row stands under each of them and none at the top of the rail, and the page's place, kept over a restart of the window, names its machine.
- A building block's `run` and `terminal` work on any machine this window reaches over ssh: `run` goes there as the person's account with the runtime directory `/run/user/<uid>` named from the uid the login reports, each argument quoted as one word for the far shell, and `terminal` opens the window's terminal on that machine with the typed line typed and not sent. A machine reached through a socket somebody else forwards has no command line here and refuses both in words.
- A building block can connect to a service on a machine of a host card, on Linux: the window adds one forward to the card's ssh connection, to the service's socket in the runtime directory of the account it logs in as there, and lets it go once the block's last connection closes or the machine is dropped. A machine not connected, a service that is not there and one that refuses are told apart, and a socket at the forward's local path that the window's ssh did not make is never used. A service not there leaves the machine's connection up.
- A building block can connect to a service of this computer over its socket in the account's runtime directory. Before each open the window checks that the socket is the account's own with mode 0600 in a folder of the account's own with mode 0700, and that no part of the path is a symbolic link; a socket that fails is refused as not proven in words naming the path and what failed, so a block never hands its words to another account's service. A service that is not there, and one nobody listens on, are told apart. A service of a machine that is neither this computer nor one of a host card is not offered.
- A building block's count no longer stands beside *Needs you*, where it read as something waiting on a page that said nothing waits. The block shows it on its own row, which says what it counts on pointing and to a screen reader, and leads where it counts.
- A building block is told whether the window closes or a page is left, so its question can speak of closing. A panel it brings into *Needs you* names the project it is about.
- A building block reaches a machine's service without naming a transport: `connect` names the machine and the service's socket under the account's runtime directory, with the command that relays to it where one is needed, and answers a connection that opens a new socket for each call and says when the window let it go. `certify` names a purpose and the count of unused keys the plan's stock is to hold; the machine's stock makes the keys, which never leave it, and the same count again makes nothing. `run` and `terminal` name their machine. A socket outside the runtime directory, a count below one or a blank purpose is refused as wrong use before anyone is asked. The window refuses `certify` as not offered. A machine a block is told of names the organization's name of the host it is.
- The inventory written for a host's setup no longer names a host network.
- A commit this window makes to a project's configuration is checked by the daemon of the machine the project is on (`VerifyCommitSignature`) before it is pushed, no longer by `ssh-keygen` on this computer. Where the daemon says another key signed it, that it is unsigned, that it cannot check, or has no such method, nothing is pushed and the sentence says which.
- What a host lacks beside the agent is named by the need the machine gives: a credential for the service at its adapter and address, held by whom, as in "holds no credential for build at github https://github.com/, held by you". Two instances of one service are two entries. The forge and the vault entry's name are no longer read; an entry without a need is named by no name.
- A project's page lists its git, reviews and builds, one row each with the adapter and address serving it, as the machine names them; it says so where the machine names none. Another service is not shown there, and one with a word that is not plain text is shown nowhere.
- Where an agent's provider holds no credential, the start form offers the agent's own sign-in into the vault (`porelo vault login`) first, as the machine names it. Copying the sign-in found on the machine (`porelo vault import`) comes after it, as the other way. A provider the machine says cannot sign in here, such as one granted by `vault authorize`, gets no sign-in.
- A machine's token page no longer offers the token kept under *Central forges*. A sign-in's token cannot add the machine's read keys, which needs Administration. The token now comes from the organization owner's admin token: the one this computer's Porelo-Vault declares for `git:admin`, which Porelo hands on, or one typed without echo in a terminal here, which pipes it to the machine's command. This window never sees it. *Sign in under Central forges* is gone from that page.
- A credential a sign-in granted that has ended is signed in again under its own id, so the new grant replaces it instead of standing beside it, and a host's token page says to sign in again. One Porelo could not renew just now is said as that, with Porelo's words, and the window asks for no token and runs no sign-in: try again in a moment.
- Planning is porelo-planner's building block: its board, starts, reports, rows in *Needs you*, *About* lines and log come from it through the window's base functions, and no other code of the window names the planner. At the change no planned task runs, no start is pending or refused, and no offer that Porelo is already asked to start still stands on a board: what the window kept of planned starts, of refused ones and of rows put away is not carried over. A pressed start opens its operation at once, also where Start says nothing on the way. On Windows planning has no planner for now: the window no longer starts one, and the block looks for none there. The row of a page opened from elsewhere is unfolded in the side bar, and a building block's finder commands are no longer cut at 100.
- A project the person removes, from the organization or from the last watched machine that lists it, is removed from this computer's porelo-planner as well, which then neither polls it nor opens it again at its next start; where no planner answers, the status line says that it may still keep the project.
- On Linux the window no longer starts a porelo-planner of its own: it uses the planner that answers at the account's address file, the user service `porelo-planner`. Where none answers, the planning place says where the service stands. Not installed: *Open a terminal with the install command* opens a terminal with `sudo apt install porelo-planner` or `sudo dnf install porelo-planner` typed in, not run. Stopped: *Start the planner service* first says that the account then lingers and the planner starts with the machine, that a Porelo-Vault unlocked without `--for` stays open until `porelo vault lock` or a restart, also while nobody is signed in, and how to stop it again, then runs `loginctl enable-linger` and `systemctl --user enable --now porelo-planner`, each refusal shown in its words. Where the service's planner is an older build than the package installed, *Restart the planner* restarts the service. While the planner's vault is locked, the board's notice opens the window's own unlock. `PORELO_PLANNER_START` is gone.
- No window ends a planner any more: on Windows the planner the window starts on the person's ask runs on its own, without `--end-with-input`, and the next window finds it at its address.
- The Windows ZIP, MSIX and `porelo-host.exe` are built and published once a night, for the commit of the newest snapshot of `main`, at that snapshot's version, and for every release tag only after Windows passed for it; a snapshot of `main` no longer waits for GitHub's Windows runner. `porelo-host.exe` in `porelo-dist-host/<channel>/<version>/` is checked by its own `SHA256SUMS.windows`.
- While porelo-planner reads a project's board whole and holds none to answer from, the planning screen shows that read's progress (entries read of all) and asks again when the planner says, instead of failing on a timeout. Once a new read of the board starts after a read was refused for want of forge access, its progress takes the refusal's place and the forge access offer; the refusal shows again only when that read is refused too.
- A save the planner holds under *Needs you* opens in place to what it changes, the value last read on the forge with its time, the reason, the forge's answer word for word with its request id and *Copy*, and every try; identical saves stand as one line. While the project's board is not read, the kept row shows the same details read-only, without *Resend* and *Drop*.
- A machine stored with a host and no `socket`, as the IntelliJ plugin or a hand edit can leave it, gets the window's own endpoint for it and is reached; one naming neither a host nor a socket stays listed and says which fields are missing instead of being dropped or shown with an empty path, and the tunnel refuses an empty socket path in those words before it checks a folder or starts ssh.
- *Central forges* lists the forges each watched machine's adapters serve, each marked *kept by* its machine with its adapter and how its tasks read its comments, as its project file chose. A machine not read yet, one that refused to list its adapters (in its words) and one whose Porelo is older say so in words and are never shown as serving none; nothing is changed on a machine from these rows.
- A task can no longer be named `people`, `person` or `review`, the names Porelo keeps for itself: the window refuses them before a start, and a repository named so suggests the task name `work`.
- Saves a project's planner could not write and holds for you stand in *Needs you*, one row for each planning board that holds any, naming its project and machine: each command with its state and reason, with *Resend* where the planner sends the save again and *Drop*. The row counts until a whole read of its board holds none; while its board is not read, it shows what was held and says that Resend and Drop return once the board is read. A partly written move also names the issues it moved.
- *porelo-host* takes `--limits <line>` before its verb, as every Porelo program does, and refuses a malformed line before any work; the window gives it this computer's limits line, so its ssh connect timeout, a server's command and copy, the machine check and the keyring prompt wait as long as this computer's factors say.
- While *Putting <project> on <machine>* hands on the token your Porelo-Vault declares, it names the step it is in (connecting, reading the declared entry, handing it on, waiting for the machine's answer) and the seconds since the hand-over began, so a slow step is told apart from a hung one.
- A start a machine refuses for a task's rights is said in words: that a task keeps the workspace, equipment and rights it was started with; and which of Porelo's own rules a start broke, such as the right to push held without work of its own, with the part that breaks it as the machine names it. A rule the window does not know is said by the machine's own name for it.
- A task's page lists what the task was started with, as its machine recorded it: its workspace (its own work, another task's work with the push or pull request it reads, read only, or none) and the tasks whose landed work it reads, whether it holds the project's services, and its rights in plain words. Where the machine did not say one of them, the page says "not said", never none or a default; a task holding no right says "none". *At the gate* and the build line follow the right to push, no longer a read-only mark. A task a planner started through this window also shows its role, by the name its project gave it.
- A push that waited at a project's gate and that a task holding the right to reject rejected is said so above the list when the gate is opened or read again: which task rejected it, and on which day and at what time where the machine says. The line stays until it is dismissed. A push the person dropped themselves, and one the machine does not say a task rejected, get no such line.
- A task a planner orders is started with exactly the parts its order names: its workspace (read only, every repository, none, or the push or pull request of another task it reads), the tasks whose landed work it reads, whether it gets the project's services, and its rights, an order naming no right as none at all, never Porelo's default set. The window adds, drops and derives none of them, and reads no decision from a role's name: a role a project defines in its own words is started and shown by that name, a discussion and the task whose terminal opens are what the order marks, and "Reading" follows how the role ends. A discussion ordered with the right to push, or not over every repository, is refused before its form opens. A machine whose Porelo does not take these parts is not asked to start the task and is said to need a newer Porelo.
- A server is prepared only in the *Set up a machine* wizard: *Enter the key again* on a run the machine refused for its key opens the wizard at the key, with the machine and its address given, and the stopped run is let go only once the new one starts. A preparation that stops in the wizard offers *Prepare again*, *Enter the key again* or root's line once more, an edit under *More settings* holds *Next* until it is used, and the dialog that takes Porelo off a machine scrolls in a short window.
- A project's menu shows starting an agent for each repository, the gate and building the environment at its top, the rest in the submenus *Upstream and forge*, *Messages* and *Look*, and clearing and removing the project last in their warning color, on *Projects*, on a machine's page and on an organization's project pages.
- A machine's menu shows starting or stopping Porelo, the check, refreshing and reconnecting at its top, the rest in the submenus *Vault*, *What it connects to*, *Users and agents* and, for a prepared host, *Server*, and clearing and forgetting the machine last in their warning color; it is the same menu on the machine's page, in the side bar and on an organization's machine pages.
- A task's menu shows the actions reached for most at its top, *Remove it* last in its warning color, and the rest in the submenus *Run*, *Write and hand over*, *What it may reach* and *Name*; a right click on the task opens the same menu. A submenu none of whose actions can run now is still opened, grey, with each reason inside, and the command finder opens the submenu holding the action it goes to.
- Scrolling back in a task's log or a session's earlier output after a new run starts again from the newest output, keeping the two runs' lines apart.
- The *Planning* board of a project whose planning is kept in a local directory names that directory, and *Choose…* picks another with the desktop's folder dialog.
- The *Planning* board shows an open story in the state its issues give it, and an issue closes only by its own end.
- The pull requests on a host's forge are read whole when the machine gives them in pages: each list is shown only once all its pages are read, and one that keeps changing meanwhile still reaches the window. Pages that do not fit together are said and leave the list marked out of date; they are asked for again once the machine is reached anew, never on a timer.
- A large push is reviewed in pages: its whole file list and commits are read before the review is shown, and a list the machine could not give whole shows no file and offers no forward, saying why; the diff shows its first part, says how much of it is read, reads the next part on *Read the next part of the diff*, and marks a file whose patch is not read yet, the last file read in part and a file the machine left out. *Copy the diff* reads *Copy the diff read so far*, and the forward and its branch dialog say how much was read, while it is not whole. A forward sends the commit the review shown is of; a review that names none is not forwarded from the window, nor one while a part of its diff is being read. A push that moved while its pages were read is read again from the top and said so. This needs a Porelo that serves `ReviewPage`; one that does not is said when the next part is asked.
- A waiting push larger than the machine reads for a review says that it is too large to review, with the limit, and *Drop the request* rejects it; it is neither forwarded nor merged.
- An idea a task proposes is handed to the planner without reading its board first: a new issue that joins no story names no item it changes. A refusal of it is said once and the idea is handed again at the next start of the window, never at once.
- The *Planning* board names the workflow's first state *New*, and a new issue too long for the forge is refused at once, naming its field, never tried again.
- An idea a task hands in is no longer refused for a size a forge accepts: a title may have 256 characters, what must be true 65,536 characters, and the idea 1 MiB, and a stage's result may have 1 MiB. Anything larger is still said as not handed, with its bound. A task's proposal still meets the bounds its machine's Porelo holds proposals to first.
- A setup or host run's record keeps every line it printed, no longer only the last 2000, in a file of its own beside the record of what was run. Opening a run read back shows its end, holds only a bounded window of its lines, and reads older lines from the file when scrolled to, until its first line.
- The *Planning* board stays open to moves while it reloads or saves, and queues a move of another card or a card's next move; a move to a closed state first asks for an optional reason in one sentence; a card shows whole, with only its issue list folding; an issue in a state the workflow does not know stands in a column of that state, warned, and an issue outside the project can be added to it; a story's description no longer shows the planner's hidden mark of the request it was made from.
- The settings menu takes the keyboard when the keyboard opens it, so the arrows walk its entries and submenus rather than the page behind it, and gives it back to where it was after Escape or a choice; opened with the pointer, Enter presses none of its entries; in a guided walk the zoom leaves the walk's panel at its own size.
- The *Planning* board is headed *Board* and gives a folded column its number; a Reload's progress stands beside its button; *Needs your review*, and its number beside *Needs you*, count the stories in review; a card's count of issues leaves out the rejected ones.
- The window zooms everything, text and icons, as a browser does: Ctrl+Plus, Ctrl+Minus and Ctrl+0 (the keypad's keys too), or the *Zoom* row of the settings menu with − and + and the size in force between them, from 50 % to 200 %; the zoom is kept for the next start.
- The settings menu offers *Appearance*, *Refresh automatically*, *Log level* and *Logs* each as one entry opening a submenu, which marks the choice in force; a log is named there by its file alone, such as `frontend.log`. The finder still finds each choice by its whole words.
- The title bar names the planning page open, *Board* or *Plans*; a story opened from either stands under it in the menu, and Back returns to that page, to the board with its filter, also after a restart. Beside *Needs you* the number of stories waiting for the person's review, as the planner counts them, stands as a count of its own, with the board's review mark and its whole number, over every project, shown only while every board is read and live. A story's issues stand in groups by state.
- The *Planning* board shows a project's issues in no story in a card of their own, per state, each offering *Hang into a story…* and *Move to…*; a story's or an issue's details are read without waiting behind a change still being saved, and say so while one is; a change of the board is sent again once the board it moved still holds the value it changed.
- While porelo-planner reads the whole board, at the first look, at *Reload planning* or at its own poll, the *Planning* page shows a progress bar and one sentence, such as "Loading the planning from GitHub: 600 of 1,384 entries", in place of a timeout; until the planner knows how many entries there are, the bar moves without a share. A Reload's bar stands over the board shown, whose cards can be moved meanwhile, and the button comes back when the read ends. A read that fails is still said, named as the planner names it.
- The *Planning* board shows a tracked project's stories and issues by their tracker reference alone (`<repository>#<number>`), with no old id beside it, and names a file it gives a task with `-` in place of `#`; where the board is refused for want of the person's forge token it offers to hand the token on.
- A planned stage of a project kept in a tracker is started with the issue and phase its planner names, so the task knows which issue it works on; on a machine whose Porelo cannot take them the start is refused, never made without them.
- *Start work* on the *Planning* board preselects the planner's proposed agent where it can work on the machine, else the first agent the planner offers that can, with its model, and names the agents passed over with why; only the main agent is preselected.
- *Start work* on the *Planning* board runs as the window's own wizard: one question a step, with room for each field, a single choice said rather than asked, and a last step listing every answer with *Change* beside it before *Start <state>*; an agent not signed in on the machine is named with why, and the model and effort lists are the agent's own on that machine.
- Where the machine cannot list an agent's models, *Start work* still offers the agent with its model typed and says under the model field why the list is missing; *Start* is never held for it.
- *Start work* closes as soon as the planner took the order and the first start is under way; the start's operation stands in front with its steps, and a start refused after that is said in the operation and under *Needs you*.
- The last step of the window's wizards (setting up a server, the first start, a connection, *Start agents*) lists each step's answers with *Change* beside it; *Change* opens that step, and its *Next* comes back to the review, which runs each step's own check again before the start; a start that fails says why and can be pressed again, and *Leave* waits while a start runs.
- Where a host this person administers waits for their forge token for a project, and this computer's Porelo-Vault declares a token for that forge and organization, the window hands it on by itself, once per wait, without the token's page and without reading it: the project's row says *handing your … token on from this computer's Porelo-Vault* while it runs, and *Putting … on …* says *Handing on the token your Porelo-Vault declares …* and then that the host takes the project, or offers *Give it my … token…* with why, as before, where nothing is declared or the token did not help. A host that waits for no token (Porelo's exit 65) is nothing to do.
- Where a host this person administers waits for their forge token for a project, and this computer's Porelo-Vault declares a token for that forge and organization, the window hands it on by itself, once per wait, without the token's page and without reading it: the project's row says *handing your … token on from this computer's Porelo-Vault* while it runs, and *Putting … on …* says *Handing on the token your Porelo-Vault declares …* and then that the host takes the project, or offers *Give it my … token…* with why, as before, where nothing is declared or the token did not help. A host that waits for no token (Porelo's exit 65) is nothing to do. A hand-over that could not run, the host not reached or a press giving to it meanwhile, is tried again, and a project that waits again after the host took the token is a new wait.
- Where a host this person administers waits for their forge token for a project, and this computer's Porelo-Vault declares a token for that forge and organization, the window hands it on by itself, once per wait, without the token's page and without reading it: the project's row says *handing your … token on from this computer's Porelo-Vault* while it runs, and *Putting … on …* says *Handing on the token your Porelo-Vault declares …* and then that the host takes the project, or offers *Give it my … token…* with why, as before, where nothing is declared or the token did not help. A host that waits for no token (Porelo's exit 65) is nothing to do. A hand-over that could not run, the host not reached or a press giving to it meanwhile, is said in *Putting … on …* with the button and tried again by itself at most once a minute; a project waits anew only once the host took it, never because it passed through another state.
- A story moved to *Finished* on the *Planning* board takes its issues in *Review* along in the same move, after the warning, which now says their files are deleted as each is closed; the board shows the story and those issues in *Finished*.
- A task a planner ordered says on its row which issues of which story it works on and at which stage, *<issue> of <story>, in analysis*; an analysis, an estimate or a reader shows no *No build yet* until it has pushed, and implementing work keeps its build line as before.
- A planned stage (*In analysis*, *Estimation*) is started with its repository read only, no gate and nothing pushed, and with its issues as the planner holds them; at its end the window hands its `analysis.json` or `estimate.json` to the planner, or one line of why there is none, and reports the end only once the planner answered. A refused result is said with the planner's faults; a planner not reached is tried again.
- A repository's row on a project's page shows how it stands against central (at central, N commits ahead of central, central moved on, cannot say) as a state chip of its own at the row's end, toned by what it asks of the person, instead of one clause in the row's grey line; a row that is ahead offers *Bring it to central…* in its menu.
- While a machine starts an agent's sign-in, the sign-in panel shows a progress mark, what the machine does (the first sign-in on a machine builds its login container, which can take a few minutes), the time so far in minutes and seconds, and after two minutes that the machine's log says why if it does not move. The start waits up to 15 minutes for the machine's answer, on a connection of its own, instead of being cut off as failed after 30 seconds while the machine still builds.
- A start refused because an agent is not signed in on its machine says which agent on which machine, in a start's operation, a restart and the start of several agents, instead of `org.fuin.porelo.Tasks1.SignInNeeded`. Start's other refusals read in words the same way.
- When a host's forge refuses one repository's pull requests, *Needs you* says which repository, what the forge answered and the path it was asked, and what to do, while the other repositories' pull requests still show and the refused one's stay, marked out of date; a forge that refuses your person token says to renew it on the host. An agent signed in through the Porelo-Vault reads so when you start work.
- A move in *Planning* whose story or issue planning meanwhile shows in that state already reads as done, with the quiet note "Planning already shows … in ….", instead of the red "it was not moved".
- A host that says your forge token is missing for its pull requests has it stored by the window, once by itself and again with *Store my forge token on … now* under *Needs you*: the window runs the command the host names, over your own login there, and shows only what came of it. A host whose vault is locked offers *Unlock the vault on …* on the same row. Once stored, the pull requests are asked for again.
- Planning builds only the cards in view, so a board of hundreds of stories opens and folds without holding the window.
- *My cards & keys* shows your key, its validity, your SSH agent, your organization card and your central forge keys in the page itself, with *Change my key…* there, instead of in a dialog over an empty page; *My key and card…* in the title bar opens the page.
- *Planning*'s first-time words stand under the board's head and a story's or an issue's breadcrumb, not above them, and the page shown when no board is read keeps its *i*.
- A page in *Planning* has one title: the board's head and a story's or an issue's breadcrumb carry the page's *i*, with no second *Planning* head above them. Planning also takes porelo-planner's newest screen: a story whose state was given offers to follow its issues again, an issue's page is laid out anew, and a sub-issue's page names its parent.
- Every page has its *i* beside its title, which opens what the page is and what you do there, standing open the first time: now also *Planning*, *My cards & keys*, a machine's page and each of its sections (also for a machine an organization's card names), a project's page and an organization's project, a forge's page, and the pages opened over the window (a piece of work, operations and one operation, the gate and a review, egress, backups and a log), each page with one *i* only. *Organizations* keeps its explanation apart from one organization's page.
- On a wide window, a row's state stands left of its ⋮ menu or buttons, on one line with them and centered in the row, instead of above them in its top corner: a repository's *review required* on a project's page, *My projects*, a host's readiness, a machine's agents, credentials and destinations. State and buttons take the width they need there, never cut; where they would leave the row's name too little room, the state stands under the name and the buttons under both.
- A snapshot window carries porelo-host's newest snapshot collection, named by the snapshot's published pointer and taken only by its digest, and its porelo-host names that collection; a release keeps carrying the porelo-host release it pins and refuses a snapshot one.
- The planning board has no *Show Finished and Rejected* filter any more: the closed stories stand in *Done*, which starts folded, and unfolding it shows them whole. *Retry planning* is gone too; the one *Reload planning*, on the board and on a story's or issue's page, also opens a stream that is down again.
- A pushed commit the forge will not build reads *No build for this push* on its tile, instead of *Build: none*.
- A move on *Planning* is saved at once, as the preview of what it would do showed it. Where it would stop work at hand, the board warns first.
- A story's row in *Needs you* whose work stopped, or whose save or next step was refused, offers *Start again…* in the window's own *Needs you* too, before the planning board was ever opened.
- The dialog *Repositories of the Default project* refuses to take out a repository a task of *Default* works on, naming the tasks, and words a removal as the page of *Default* does.
- A save on the planning board that porelo-planner answers late shows as still saving, then as saved, instead of failing.
- Every view that reads when it opens says so the same way: a thin bar and, until the first answer, one sentence of what is read where the answer will stand. What a project may reach, its backups, the gate and a push there, the start form, a project's room, the destinations and *Default* no longer show their empty words while still asking, and the first three no longer show the previous project's answer under the next one's name, or under the same name on another machine, while it is read: an answer that comes for a project no longer shown is dropped, and a restore considered for one project's backup is no longer offered under the next one, where *Restore it anyway* restored the next project from the first one's bundle. A read that fails in a way nobody named ends its bar and says what went wrong. A list still being read says *Reading…* in its card instead of *not read*.
- An open ⋮ menu follows its view: an entry turns runnable as soon as a read or change ends, and grey with its reason as soon as one begins, without closing and opening the menu again. Before, *Forget* on *Credentials* stayed grey after the read that follows storing a key, and choosing it did nothing. An open menu follows only the row it was opened for: a list that draws another row in its place greys it, and it runs nothing of that row. The title bar's overflow menu and *Options* are still drawn once: nothing in them changes while they are open.
- On Windows, a host's card connects without an OpenSSH master: its config, written under `APPDATA`, names no `ControlMaster`, `ControlPath` or `ControlPersist`, and its paths with forward slashes; on Linux it is unchanged.
- On Windows, a host's card is no longer refused: its daemon is reached through `ssh -F <card config> ... porelo daemon connect`, its forge and homeserver through loopback ports the window holds itself, exclusively on IPv4 and IPv6 from the first Connect until the card is disconnected (a port the system lets go takes the card down, naming it, and the next Connect holds every port anew), each connection carried over an ssh of its own that runs `porelo service connect <role>` on the host (no `-L` or `-R`), which says on the card when the porelo there does not know the service, when the host serves none or it does not answer or the host refused its socket, and when a connection broke off while carried, bounded in connections, rate, buffered bytes, handshake time and the time an ssh may leave a full buffer untaken; the card counts as up only once its daemon answered through the relay, a card with no forge or homeserver too; and each command opens a connection of its own, since Windows' OpenSSH holds no master; a host's state is read as root through Windows' own OpenSSH, never another `ssh.exe` on the `PATH`. The card's config, written under `APPDATA`, names no `ControlMaster`, `ControlPath` or `ControlPersist`, and its paths with forward slashes. On Linux it is unchanged.
- A repository's menu on a project's page offers only the review policy the repository does not have, as the project's own menu does; a repository whose policy was not read still offers both.
- A machine's *Credentials* page keeps *Add a connection* and each connection's *Forget* in its ⋮ menu instead of on the page and on every row; a row now only says what the machine reaches its address with.
- A task's terminal sends the cursor and page keys with Shift, Alt or Ctrl as xterm writes them - `ESC [ 1 ; m A` for an arrow, Home or End and `ESC [ 5 ; m ~` for the page keys - so Alt+Up no longer reaches the far end as Ctrl+Up and Shift+PageUp reaches tmux on the alternate screen, where it scrolls back. Once the far end asks for focus reports, the terminal tells it when it gains and loses the keyboard (`ESC [ I`, `ESC [ O`), also when another session is shown in its place.
- A `logs` folder the window makes itself takes no line of its log before it is closed to others; what was said meanwhile follows once it is.
- A release of a held message that Porelo refuses keeps its dialog open and says, in the error's colour, that nothing was sent, with Porelo's words whole; before, it was a plain notice gone with the dialog.
- A project's page and the organization's pages show the state Porelo kept at once, saying when it was checked last, and replace it with the checked state when that answers; a project's page offers no change until then, and a read whose check failed says so, with when and why, instead of passing for the project as it stands.
- *Reload planning* has porelo-planner fetch the project's repositories again before it reads the board, so a story or issue pushed meanwhile is no longer said to be missing. The board's faults stand in one folded line that opens on demand, and the board takes all the height left below it.
- The window follows porelo-planner to a new address: it reads the planner's address file again every two seconds, so a planner restarted on another port is reached without restarting the window, and one gone for good is started again.
- A project page and the organization's pages no longer stay on the state Porelo kept on the machine: a stale answer is checked again before it is shown, for at most a minute, and a declined forge host key stops that read. One that stays stale says when it was checked last and why - Porelo's cause, such as a key the forge refused, with git's own lines - instead of only that the repositories could not be read; the project page's head says only that they were not read.
- A view of the organization kept from before, when its store cannot be reached, says how old it is: its read time is when the store answered last, no longer when the window asked.
- *Needs you* has one row per thing a piece of work waits for: each question, an ended agent nobody has looked at and a push at the gate stand apart, so none hides another, and each row offers only its own action. A row no longer holds the task's tile, menu or buttons, which stay in *Work*; what the tile said - no enforcement, let through before, a question's deadline, changed files that never reached the gate, a question about work not listed yet - is said on the row. What came out of a question goes under *Recently resolved* even where its work still holds a push.
- *Needs you* offers *Seen* only on what informs: a silent machine, an ended agent with nothing outside the gate, a question that ran out (its *Got it* is now *Seen*), dropped questions, and now also the notice of machines set aside, a story's ended work and a failed operation, which no longer has to be opened to be put away. An agent that left changed files outside the gate stays until they reach it, whatever is opened or read. A mark holds when its cause happened, so the same question running out again, or a story's work ending again, is said again; a mark made before the settings were read no longer replaces the stored ones, and a question that ran out stays seen for a week, also when its machine says it again meanwhile; work that runs out on the same question again before anybody looked is one row, said at its latest time.
- Each task the window started for a story is reported to porelo-planner: that it started, on the machine it runs on, and each new end of its agent, as Porelo recorded it, once, also when the end came while the window was closed. The tasks porelo-planner answers with are started once each, also across a restart, and a refused one starts none after it; a story's work stopped on the board stops its tasks on the machines they run on, and so does a task porelo-planner no longer answers for. A refused report never stops a task; it is said on the project's board.
- An end the window reports to porelo-planner carries the reason the task gave where its row shows how it said its work ended, `BLOCKED` with its reason or `FAILED` with the run's error, instead of the agent's error alone; the declared outcome is read from the row and goes with the end once porelo-planner's end record takes it.
- *Start work* on a story starts each task porelo-planner orders with Porelo's *Start*, one at a time, on the watched machine that carries the project (its host where one does, otherwise the machine the window is connected to), exactly as ordered; a refusal shows on that task in the machine's words and starts none after it. The order's offer is kept in the window's settings beside the machine and the task's container until the task is removed, and a task started *With you* opens in its terminal.
- *Planning* — the board, a story, an issue and *Start work* — is built from porelo-planner's Flutter package `porelo_planning`, which the window embeds and which is analyzed, formatted and tested there. The window no longer reads planning from its machines: until it reaches porelo-planner, the *Planning* place says in one line that planning comes from porelo-planner and is not reached yet, and shows no board, no count, no planning entries in *Needs you*, no planning commands and no question on leaving.
- A project's page answers a press at once: while Porelo reads the project, its head says what the organization's list holds of it, and a project opened again in the session shows its last read, marked as being read again and offering no change until the new read lands. Every read again of an open page does the same, and one that fails says the page shows the project as last read; a project read that answers while the organization is read waits for it, so its members' cards are no longer all said as not yet asked about, and one the organization's cards cannot be said for is refused.
- A host the window prepares installs Porelo from the window's own channel: `releases` from a released window, `snapshots` from a snapshot or a window run from source; `porelo-host --distribution` still wins, and an unknown one is refused before anything starts.
- A project added in one step whose repository was refused after the project was added is asked again, with *Try again*, as the same change, so Porelo makes the repository instead of refusing the project as one that exists.
- The window now reads the planning part as the daemon serves it.
- Where a host cannot say how its copy of a repository stands against central, the repository's row says why in words, never the daemon's token.
- A project whose host waits for the person's token says so wherever it is shown, is never called carried there, starts no work, and offers *Give it my … token…* to that host.
- While a host waits for the token for one repository of a project, the repositories it has taken still read carried and start work, on the machine's and the organization's pages alike; only the repository that waits offers the token.
- A task's menu offers *Open its project’s room*, and the project's page a button *Open the project’s room*.
- The footer's refresh and actions counts name the machine they count, and a refresh that lost contact says so.
- *Join* in a project's messages that invites a Matrix account the person has already says to accept the invitation in their client, with no password shown or offered anew.
- *Put it on the machine* stays open until the organization answers: a refusal is said there, and a placing taken always goes on in its own dialog to its end.
- A machine's page of a project lists the repositories it carries first and folds the others under *Not carried here*, with their count; the host's `not-carried` reads as "not carried here".
- A saved story move on *Planning* counts as made once the machine moves the story's least advanced issues, as the machine chooses them, rather than staying pending with *The machine did not confirm this destination* when the card shows the story ahead of its issues.
- On Windows a porelo-planner the window started is asked to end by closing its input, and ended hard only when it still runs three seconds later, which the window's log then says; on Linux it is still ended with SIGTERM, then SIGKILL.
- A start the machine answers by running an ended agent again in its container (`RERUN`) counts as a start that went through, and says the branch the work goes on from, as one that brought a task back does.
- Where nobody can certify the tasks of a project in no organization on this computer, the window says that your identity card is missing or has ended, and where *My cards & keys* makes or renews it.

### Fixed

- Work started on a server is certified also while this computer's Porelo does not answer: the person's account settings, which say how long a certificate may live, are then read without it, where such a start was refused.
- On a Mac, a server whose setup or take-down runs in another command is shown as busy, in place of a system error.
- `porelo-host give-token` interrupted with Ctrl-C while the host works always says that the token was already sent. Where ssh ended a moment earlier, it ended without a word.
- An analysis or a plan that stopped because the tokens its agents used could not be read says so, and for a plan the window also says how it goes on: by another usage bound, once the model answers again. Before, the window said that its bound was reached.
- Where *Start again* on a stopped story of the *Planning* board waits for another task of that story, the window says so. Before, it named only what had stopped the story.
- The *Start work* dialog closes after a start that succeeded over a stopped issue, and the keys released in it are certified. Before, it stayed open and asked to start again.
- Where a board lacks the text field *Plan*, the window no longer says that a project kept in a local directory keeps no plans.
- Where your card is kept on this computer and the organization did not take it, such as for a person who may not push to its repository, the window names `porelo org join` on the organization's pages and what that command needs first. Before, *Add me* stayed there and was refused each time.
- *Add a project* makes the project and its Git repository also where the Porelo organization's repository was chosen by an SSH address. Before, the window refused it, since it could not tell the forge from the address.
- Where this computer's Porelo service is not running, *Add a project* says so and names `porelo setup`, which starts it. Before, it said only that the forge token handoff could not be confirmed.
- A plan's picture opens with its work over the whole width. Before, a promised end or time limit hours later squeezed the work together; it is now found by scrolling.
- The logs of two tasks of the same name on two machines are kept apart. Before, opening the second one showed the first one's lines.
- *Start work* on the *Planning* board names an installed agent that cannot be used, such as one whose adapter is too old, with the reason, and starts the work with any other agent. One such agent kept the whole work from starting.
- An analysis on the *Planning* board whose agents could not be started says why in one sentence, with the start's whole output below it, line by line.
- On the *Planning* board, *One more round* on a reading's blocking findings has them reworked before the work is read again; the button was called *One more reading*.
- On the *Planning* board and its pages, a move whose saved board reaches the window before the planner's answer no longer stays at *Saving…*.
- A page's way to an assistant nobody has opened yet, such as *Open the terminal* on a story's card, and its tab under *Running* open its first terminal, also while its task is still starting. They said that no terminal was open in it.
- A terminal you open while its task is still starting stays open and shows the agent once it is up. *Running* closed it again and said that no terminal was open in it.
- An analysis started on a board opened from the menu's *Board* row shows its page, where the window said that the planner is no longer available. *Analyze* on a story without issues, and dropping one on *Start analysis*, make its analysis at once and open it.
- Choosing an agent, in the starts of the *Planning* board and in *Start work*, *Ask again* makes each agent say whether the vault holds its sign-in now, also below its name, where it kept saying *not signed in here* although the start was free. No empty colored bar stays below the choice.
- A start that ended without its task says its cause in a sentence for every cause the machine names, where 21 of them showed the machine's bare word, such as `starts_held` or `sources_refused`.
- A machine whose watch of its tasks failed is watched again by itself, after 2 seconds and then after a pause that doubles up to a minute, and at once with *Refresh*; before, its tasks changed only by *Refresh* until the window was started again. The status line says *not live, trying again* meanwhile; *not live* alone stays for a machine that cannot tell its tasks by itself.
- *The task* in *Start work* names, under the card of the chosen checkout, each directory whose source has newer commits, with *Bring it current*, as its row on *Repositories* does.
- *Recreate* removes no task that the window cannot name for the new start, and says why instead.
- *Cancel* in *Import from this computer…* stops the carry: no further step starts, and the host is given nothing. Once the host was given the key the dialog stays, says that it is too late to cancel, and then what became of it.
- On Windows, *Add a machine…* no longer advises making an account and naming it in `/etc/wsl.conf` where *Use another account…* is offered and the WSL distribution, which starts with `root`, has another account to choose. The Windows guide names the steps for an account in which Porelo was never set up.
- A saved host that cannot be read, or a saved machine without a name, stays in the window's settings file whatever is added, connected or forgotten; a new machine of its name removed it without a word. *Add a machine* and the dialog for a further user do not take the name of such a host and say so: *A saved machine called build cannot be read. Choose another name.*
- On Windows, *Add it* in *Add a machine* puts a WSL distribution into *My machines* also under the name *this computer*, in place of the entry that says *No Porelo*; it was dropped without a word. The same holds on a Mac for a Lima VM. After *Add it*, *Add a machine* no longer offers to go on with the setup that is finished. A machine that was not added, since its name, its distribution or its VM came onto the list meanwhile, is said with the reason.
- *Import from this computer…* no longer offers API keys this computer's vault keeps under other names. Such a key went to the host under its own name and the window said that it was carried, while the provider kept its old key. To carry one as the provider's key, store it here under the provider's name first.
- *Import from this computer…* lists the API key this computer's vault keeps for the provider, whether it was typed in, imported from an agent or received from another machine. Before, it said *No entry for this provider.* A subscription the vault keeps for the provider is shown gray with its reason, which points to the sign-in on the host only where an agent here can make it.
- *Certify again* works for a start that waited, such as for your identity card: its key is certified until the end it was made with. Before, a later end was asked for, and the machine refused it each time.
- *Earlier output* takes the whole place of a task's terminal instead of dividing the page with it, with *Back to the terminal* to return, and only its button opens it: a turn of the wheel no longer does. It shows the lines as the terminal drew them, each once, where words had lost their spaces and lines were broken. Under an agent that keeps its older output itself, such as Claude Code, it says so and that the wheel in the terminal scrolls to it.
- On Windows, *Add a machine…* says where Porelo is installed in the WSL distribution chosen but not set up in the account WSL starts with, and offers to use another account of it, also beside a distribution that is this computer already. It set up a second, empty Porelo without a word, or for `root` said only to make an account.
- On Windows, a stopped WSL distribution beside the one with Porelo in another account no longer hides that Porelo: the page of this computer offers to use that account.
- On Windows, a Porelo set up in another account of a WSL distribution than the one WSL starts with, often `root` after an import, is no longer shown as a machine that does not answer: the page names the distribution and the account, and the window uses the account you choose from then on.
- On a Mac, a Porelo set up in another account of a Lima VM than the one Lima signs in with is no longer passed over as *No Porelo*: the page of this computer names the VM and the account, and the window signs in as the account you choose, or sets up a new Porelo.
- The board's search and a story's filter of its issues open with the cursor in the field, so that typing goes into it right after the click.
- The *Start work* dialog keeps showing what was chosen until it is gone. Before, it said for a moment while closing that no project was selected, after a start and after *Cancel* alike.
- After a task's start the window asks the machine for its protections again, so a warning about a missing one goes once the machine has it, and appears once it has lost it. Before, a warning the start had settled stayed beside the running task.
- A project says it is reading its repositories until the read ends, then shows any refusal with Try again.
- *Start work in* a repository of *Default*, and *Work on it in the Default project* on a forge's page, open the start with that repository chosen under *Worked on before*. Before, it opened on another tab with nothing chosen. Where the checkout is gone, it says so.
- What a project or a repository may reach is shown for an agent the person chooses among those installed; at first the one last worked with there, else the one the project names, else the first installed. Before, a machine with several agents refused the page, which said only *Refused: Failed.* above empty lists. The page says in short parts what the agent itself needs, what the project or repository needs and why, and what the agent asks for and does not get; an address only the repository names is marked in red. The groups of addresses the machine knows and where all this is read from open below. A refusal says the machine's reason, or that the machine could not say which agents are installed, and no list stands beside it.
- After the consoles of *Running* were shown, the keys work in the list again. Before, the console left behind took every key, so Return in a task's menu and Ctrl+K did nothing.
- An open ⋮ menu of a row stays where it was opened while its list sorts itself anew, and a click still acts on the row it was opened on. Before, it moved away with its row from under the pointer, and in an organization's lists it turned grey.
- An open menu keeps its submenu, the marked entry and the keyboard while its task changes. Before, an entry locked or unlocked meanwhile closed the submenu, so the arrows went on to *Remove it*, and a marked entry that was locked, or one above it that was freed, gave the keyboard to another one, which Return then ran.
- A screen reader is given every entry of an open menu and of its submenus as a button with its name, a locked one with its reason. In a list only the first row's menu reached it, and its entries were read as mere texts.
- *Try again* on a page of a machine that does not answer connects to it anew; it only read again over the lost connection, so the page went on saying that the machine does not answer.
- A message the filter refused or held stays under *Needs you*, and is counted there, until you decide on it or it no longer waits on its machine. Opening it, or *Leave it for now*, no longer moves it to *Recently resolved*.
- *Installation* says of gVisor what it does for a task and that it is chosen in the project, and names its limit to projects of the class offline as one.
- A terminal of *Add a machine* that ended without making the vault stays with its last words, such as why a passphrase was not taken, until you press *Check again* or *Open it again*.
- While Porelo is taken off a machine, the window lets go of it and no longer calls it *Not answering* or counts it under *Needs you*. Should that stop, it connects again at once.
- A machine's name that differs from one on the list only in capitals is refused, since on a Mac both would share one socket.
- *Add a machine* finds the Porelo that runs for your login also where the machine's list of accounts lacks it, instead of asking for root to install it, and takes a login whose `sudo` on Ubuntu 26.04 asks for a password as one that may install.
- New lines of something that still runs no longer pull the page to its end while older lines are read.
- With a pull request picked in *Start work* you still choose between *Guarded* and *Online*, and the review starts in the class you chose. Guarded, its comments wait for your release and its commits for your approval; online, comments signed with the task's key go out at once, an unsigned one waits, and the agent may change no code. A task that reviewed the pull request before keeps its class, which the window shows, and a missing key is said under the choice with the command that helps.
- The wizard for *A new machine* goes through to a connected machine again; before, four faults stopped it. It refused every person at its first step, since the window never gave it their card: it now logs in with your card's key, and says whether the card or the key in the SSH agent is missing and where to mend it. It could not read what the server can install, since a line of its own stood before that answer. It installed Porelo from the releases also for a window of the snapshots, and that daemon did not answer the window. And it prepared the server with the last release's script, which refused a server for a program Porelo no longer needs.
- The wizard for *A new machine* says at each step what it changes on the server, above all that *See what it can install* already installs base packages and sets up Porelo's package source; before, it said that nothing changes until you run the script.
- The terminals in the wizard for *A new machine* no longer end with the server's address.
- *Watch another machine* no longer says that a machine cannot be reached after a few quick tries. Each try opened five connections to read the machine's SSH host key, and a current OpenSSH server refuses an address for a while after a few of these; now it asks for one kind of key, the one you trusted or else Ed25519, and shows its fingerprint alone. Where no key comes back, the window shows what `ssh-keyscan` said.
- *Watch it*, at the end of the wizard for *A new machine*, stays on the machine's page while its Porelo is only starting: a machine that gives no answer yet is asked again for about 15 seconds before the window goes to *Health*; before, it went there at once, though nothing was known to be missing.
- An unfinished setup of a new machine is continued also once its script has run; before, connecting it then failed.
- Where the path of your home holds a blank, the entry that wizard writes into your SSH configuration is one ssh can read.
- *Central forges* lists every forge the machine shown has a credential for, also where an adapter of the same name on another machine serves something else.
- On Windows and macOS, of two starts of the window at the same moment one takes charge and the other brings it to the front; before, both opened. A window that closes no longer removes the port file of another.
- Where the path of your `known_hosts` holds a blank, as in `C:/Users/Max Muster/.ssh/known_hosts`, a machine's key is looked up in that file and an accepted one is written to it, no longer to a file named after the part before the blank.
- A server that answers with another host key than its card names is no longer tried again by itself: the window says so once, and only *Connect* tries it again.
- *Make my card* says why nothing is filled in, and a change refused after the token was given says that refusal instead of asking for a token again.
- The dialog that asks for a forge token no longer calls the organization private, and after an empty token the page says that none was given and offers *Try again*.
- A change that got no answer keeps its id also where no token is given as it is asked again, so it is never made twice.
- On Windows a connect to a server looks at its host key while the daemon is asked, no longer after it; the vault is still opened only once both are well.
- A terminal made narrower keeps the beginning of a question in sight, and the cursor behind it.
- The count of *Needs you* and the row of a machine that does not answer stay while the window tries it again.
- Closing the window says that what runs on a machine that was not read is not known, where it said that nothing is running.
- A task's terminal goes back in its output with a trackpad and with a wheel that a Mac hands on as short gestures, as from a remote desktop, where such a wheel moved nothing. The button of *Earlier output* is readable on the dark terminal. The line under the terminal says how to go back.
- The links a task's program printed no longer take the terminal's height: *Links (n)* in the line under it opens a list with the addresses in full, the newest first, each to open in the browser or to copy.
- On a Mac the app shows Porelo's icon, where it showed Flutter's.
- A sign-in that renews itself with its next use is no longer marked as ended.
- On a slow machine or connection, a task's terminal no longer puts characters nobody typed, such as `[?1;2c`, into the agent's input line when it is opened.
- Where a server of your organization answers with another SSH host key than its card names, the window says so, and that a Machine Admin files a key changed on purpose with *Change address and key…*. It told you to run `porelo-host up` again, which does not help there.
- A machine that is shut down while the window reads its projects anew no longer leaves an unhandled error behind: what was read before stays, and the next change asks again.
- On Windows, a server's SSH host key is read by Windows' own `ssh`, which offers no login of yours there. Windows' `ssh-keyscan` reads no key from a current OpenSSH server, so such a server was said not to answer, and none could be set up from Windows or have its vault opened by the card's key.
- The organization can be read again once a machine's card lists its services, and a machine's address and ports can be changed: the window reads and writes the services as Porelo names them, and keeps those it has no use for.
- A checkout's draft for a project opens again: the credentials its build tools' settings offer are read as Porelo names them.
- *My cards & keys* shows your card whatever number of days before its end your settings ask to be told, and offers to renew it when Porelo says it is due.
- A task on a machine your organization names is certified again: the window names your login on that machine, as Porelo asks for.
- The board, the plans and the analysis open for a project whose tracker names its stories and issues in a form of its own, such as `NOMBA-123456`, and sort them in the tracker's order.
- On Linux a screen reader or a test tool is told that a control can be used exactly while it can: a gray button was reported as usable, and a tab or a list to choose from as not.
- On Windows, a block's file dialogs refuse a name Windows keeps for a device, such as `NUL` or `COM1`: a file saved there would be gone.
- A task whose commit waits at the gate is told once on *Needs you*, under *Reviews*, and counts once. It stood under *Decide soon* as well, and its row and terminal said that it asks for an answer, though nothing was asked.
- Buttons that show only an icon, the menus, folds and filters among them, say their name to a screen reader on Linux, where they were read out as buttons without one; so do the boxes that take a repository into the work.
- The list of agents in *Start work* says each agent's sign-in whole, on a line of its own, where it was cut off. It no longer says that this cannot be told of an agent the start found signed in. A machine with several agents asks to choose one without naming an option of the `porelo` command.
- A repository chosen from *From my forges* keeps its name, its forge and its full name when the search no longer finds it, also once it is reached over SSH, where it turned into its bare address.
- A screen reader or a test tool that asks where a control stands gets the right place at once on Linux, where each such question froze the window for 25 seconds and the place came back one pixel off or without the window's header bar.
- The dialog that starts work keeps its place and size: its search, fields and buttons no longer move under the pointer when a list or an answer of the machine arrives, and *Cancel* stands on every step. What the machine lacks for a start is told between the fields and the buttons.
- On Linux the window no longer stands still for up to 25 seconds where the keyring does not answer: it goes on, and says after ten seconds that the keyring does not answer. Keys of devices are kept under a new entry of the keyring, so each device is enrolled once more; where the machine lists a device called like this computer and no key is found, the window says so.
- *Escape* leaves a dialog of several steps from each of them, after its question, where after a step with no text field the keys went to the window behind the dialog.
- Repositories of *From my forges* that take no push over HTTPS can be reached over SSH with one press, *Use SSH for these repositories*, where the machine holds a key for them; where it holds none, the start says for which place one is missing.
- A problem several repositories of a start share is told once, with all of them named, where each row and the card repeated it.
- A start the machine refuses for a repository says the reason once, where it stood twice in the card, and names the *Repositories* step to change it, where it pointed to a row of another step. Work a person drives by hand is no longer told about unattended runs.
- A save on the *Planning* pages of a project kept in a local directory, of which nothing failed but which the disk did not confirm, is told in the planner's own words alone, without *Pushed* and *Moved* added to them.
- *Start work* *With you* on the planning board starts in a repository that project.yml names otherwise than the forge does: its key is certified for the repository's key in project.yml, where the machine refused the forge's name. Where project.yml names no such repository, the board says so and nothing is certified.
- The *Log level* submenu keeps the width of its levels where a planning page says at length why it keeps a level of its own: the reason wraps and is read whole.
- On a narrow window, a repository chosen under *From my forges* in the start's *Repositories* step keeps its name readable, with its branch below it, and the forges searched stand below the search field. The name was squeezed to one letter per line, and the forges hid what the field is for.
- A menu of actions opened near the window's edge keeps a small distance from it, so that its outline is whole. It lay flush against the edge, where the outline was cut off.
- A start that waits for a server's host key says that this key is not confirmed yet. It said that the agent cannot authenticate and that a container would have to be cleared up.
- Signing in to a forge that several installed adapters fit names the forge and says why it asks for the adapter. It asked without either.
- A text that names one of the window's commands, such as *Create the Porelo organization…*, shows its name without asterisks
  around it.
- An identity whose forge names no page of a person's keys, or none to add one, is shown with its key's state and without that link, where the whole identity was refused.
- A task or discussion that reads every repository of a project starts again. The planner asked for it in a form Porelo refuses.
- On Windows the window no longer opens a Unix socket when it starts, where it looked for the mock machine: Windows itself could go down when a program with such a socket ended.
- A machine whose daemon ends in the very moment the window connects to it is said as lost, as at any other moment. That error was not taken as a lost connection, so what had asked said nothing of it.
- Run pages reflect the run state, and connection failures use plain words with diagnostics kept in the window log. Suggested checkout names fit Porelo's 63-character limit, and longer typed names are refused.
- Each story card on the *Planning* board shows again the bar of its issues' states, a badge for each open state and what is left to build by size and time.
- On Windows the window no longer starts a stopped WSL distribution by itself. It ran Porelo's command line there, such as to read your identity, without asking first whether the distribution runs; every such command now says that it is stopped, and starts nothing. A distribution stopped in the very moment the window asks it something can still start again: stop it once more then, or close the window first.
- On Windows, *Start the planner service* starts it in the WSL distribution, where it failed with "Could not enable linger".
- A repository whose branches the machine cannot read says why in words in the start's *Repositories* step. It showed the name of the machine's error and its fields.
- The name suggested for a new checkout is numbered on where the machine says that it is taken, by a repository of the project or by an earlier checkout in that folder: `porelo` and `porelo-host` give `porelo-host-2`. It stood there refused, and *Next: the task* stayed closed until another was typed. A name you typed is never changed.
- On Windows the window warns that no WSL distribution was found only where there is none, and once. It warned at every start, before it had asked `wsl.exe`.
- On Windows, *Board* and *Plans* reach the porelo-planner in the WSL distribution that is this computer, and a block's command or terminal there runs in that distribution. They looked for the planner on Windows itself and said that it does not answer. A distribution that does not run is not started.
- *Start it again* can be pressed for an unattended run that has ended while its container is still up, where the window said it is already running.
- A subtree's address confirmed in the first step of a start is not asked for again by the first start in *Default*, whether the checkout's repository is new there or was added earlier and never started. A checkout the machine refuses, as it is gone or now another repository's, is said and holds the step.
- A start that is not sent, as its machine is no longer watched, keeps neither the job asked for with *Keep it to start again* nor the repository put into Default for it. A job that could not be saved on this computer is said, where it was lost without a word once the window closed.
- A move on the *Planning* board over running work stops that work before the move is saved, after one question that names the tasks. Where other work runs by the time the person confirms, nothing is moved and the screen asks again; where the planner cannot tell what runs, nothing is moved and the screen says so.
- A save made on the *Planning* screen is made once, also when its answer is lost: the screen then looks up what became of it and shows how it ended, and the same save pressed again makes nothing new. Where the planner no longer knows what became of it, the screen says so and asks to look at the board before it is sent again.
- The planning pages of this computer offer to start the planner's service where it does not run, also once it stopped while the window is open, where they said only that it does not answer.
- Starting a task again whose record names no mode, or one this version does not know, asks how you are involved instead of sending an empty mode, which a Porelo that reads calls strictly refuses.
- A waiting push's checks are asked for always naming the repository it waits in, which the machine requires: a Porelo that reads calls strictly no longer refuses the summary. Where the machine names no repository for a push, its row says the checks are not reported, and nothing is asked.
- On Windows, the window starts again with its blocks: a block's way to a service of this computer asks for the account only once there is a socket to prove, so a computer without a runtime directory says so in words instead of failing on a POSIX call it lacks.
- *Set up this machine* finishes on a host whose setup lists its services in porelo-host's general form (`forge-web`, `forge-git`, `transport`, each with its port), where it stopped at its last step with "The host completion needs valid forge service ports"; a list out of shape is refused, and a service this version does not know is passed over.
- A start the machine refuses because the network rules loaded for the task differ from the ones the start prepared, or could not be checked against them (`egress_rules_differ`), says so, instead of naming the bare word.
- A question about a blocked connection that the machine ended because its granted name was withdrawn says so under *Recently resolved*, that nothing was decided, instead of that it was kept blocked; a verdict this build does not know is named as the machine wrote it. An answer the machine did not take shows the machine's reason on the question until the question ends, instead of reading as taken.
- On a machine's page, the finder's *Lift the stop on this machine* acts on that machine, as *Stop everything on this machine* does: it is offered where an emergency stop holds that machine, says why not from that machine's holds, and stays on that machine's page, whose *Lift the stop* lifts that machine's hold; it no longer leads to the current machine's page and hold.
- An emergency stop whose answer names helpers that outlived it, in its whole list or under a task, is titled *Stopped, but some helpers still run*, no longer *Everything is stopped*, and lists each of them once; the stop on every machine says on that machine's line how many helpers outlived it and that they have to be killed on the machine by hand. An answer that does not say which helpers outlived the stop is titled *Stopped* and says so, and one the machine marks as a preview is never titled as everything stopped.
- An emergency stop's answer that comes after its dialog was put away, or after a newer stop was asked, no longer appears in a later emergency stop dialog, also one opened for another machine, nor replaces the newer stop's lost contact or refusal.
- A machine whose forward's local socket path is longer than the 107 bytes a unix socket path may have says so, naming the path and its length, and starts no ssh; it no longer says that whether something serves the path could not be told.
- A building block's panel in *Needs you* is notified once while it stands, no longer again at each start of the window, and not at all for a project whose notifications are turned off; one that grows more urgent is notified once more.
- A write to a project's repository or a reviewed project that ends after its window was closed is refused in words that say so and that nothing was written, and opens no dialog.
- A window closed while another runs no longer stops that window's automatic reconnects.
- A building block's rows for a machine added after the window started are unfolded and drawn anew like those of a machine known at the start.
- A log level a building block refuses when the application starts is shown in *Options*, *Log level*, with the block's words until a later level is taken, once however many windows open, and covers nothing else the window says at its start.
- Opening Needs you from a building block or a notice moves the keyboard focus into that row, so Tab goes on from there; where the row is gone, the focus lands on the page's filter.
- An opened Work row whose task has no terminal open says so once, not twice.
- A saved machine list of a version this window does not know (`machinesVersion` other than 1) is no longer read as this version's and saved back in its form: the window leaves the list and its version as they are in `frontend.json`, shows only this computer's own machine, and says under *Needs you* why, and to update Porelo or edit the file.
- `tool/e2e.sh` gets a tree's dependencies itself where nobody got them yet, as in a fresh clone or a copied tree, and leaves a package configuration the build got as it is.
- A machine whose adapters could not be read, because it was not reached or refused, is read again by itself a minute later, so the forges it serves show without a refresh.
- A machine added while the saved machine list is of a version this window does not know says it is watched for this run only and not kept, and why: a host made ready says so where its setup is said, a machine added in the add-machine dialog says so on it, and the organization's *Connect*, which closes such a connection, names the version in its refusal.
- Where a machine's emergency stop cannot say beforehand what it would stop, because the machine refused or contact was lost, the dialog says that what would stop is not known and still offers Stop everything, with Leave it running as the default. A stop that failed can be pressed again in the same dialog, and a preview that answers after the stop changes nothing. A machine without the call says so and offers no stop.
- A joined homeserver whose forward resets the connection while the window tries it counts as not answering and is raised again; the reset no longer escapes the window's periodic look as an error.
- Work whose agent has ended reads as done, not "running" or "Running for …", also while its container is still up. A task started again no longer shows its previous run's end or last answer, and reads as running.
- On Windows, a server's identity is read over the key its record pins, also where this computer has no ssh configuration folder. Wherever ssh must ignore the person's configuration, it is given an empty configuration file of its own, since Windows has no `/dev/null`.
- A server that still answers root with "Please login as the user …" stops the setup at once with those words, and that nothing is changed on it. Only a login as root stops this way, and only on the provider's whole sentence offering another login.
- Where the window started the planner because none was serving, *Planning* says so in its page's info rather than in a line that stood above every planning page: each start by the window opens that info once more, also for a person who saw it before, and closed it stays closed until the next start.
- A server prepared with no project is no longer raised under *Needs you* as not answering, nor tried as a machine: its row in *Machines*, its page and its mark say *No project yet*, its status line says *No project yet*, *Refresh* and *Reconnect* are unavailable there, and it no longer keeps the Work and *Needs you* counts unread; it counts as any other machine once a project put on it gives it a socket.
- A machine set up again that stops on this computer's SSH files of its earlier setup no longer has its token step say it could not be reached: the step says the files of an earlier setup are in the way, and names them.
- A machine handed the token for a project is no longer said to wait for it while it takes the project's repositories: its page shows the project as *Token given, being taken*, with how long ago and how many repositories it took where the machine lists them all, and offers the token again only where the machine still waits five minutes after, saying so. Closing *Putting <project> on <machine>* reads the machine once, so its page follows at once.
- A task the planner ordered at another task's end, such as a reader, is no longer lost when the window closes before Porelo makes it: the window tells the end again after it opens, and starts the order where its machine lists no task for it. While that machine's tasks are not known yet, the order waits, and the window says so once.
- A program the window runs in a terminal on this computer that cannot start no longer gets a refusal saying that a session lives in a container; one that is missing or cannot be run is named.
- A host set up again under its name, as once rebuilt, is no longer refused for the SSH files of its earlier setup. Forgetting a host now takes along its files that still hold exactly what the window wrote; anything else stays. A setup that finds files in the way names all of them at once.
- A porelo-planner that restarts at once keeps its new address file: the window, taking away the file of the planner that ended, no longer deletes the one the new planner wrote between its read and its delete, which left *Planning* out of reach.
- The *Planning* board takes back the line that the planner has no access to a forge, and its offer to hand on the token, as soon as the planner reports a new read of the board, not only once the whole board has come; a Reload of a project whose first board is still being read is answered at once.
- An address file a porelo-planner left when it ended no longer keeps *Planning* out of reach: the window takes a dead planner's file away (by its process id, or where it names none, by a port nothing listens on) and starts its own planner, also when the planner dies while the window runs. A start that fails offers *Start the planner* on the *Planning* page, and the window gives a planner it ends 3 s after SIGTERM, so the planner takes its file away itself.
- *New work* in default on a repository added by its address starts again: the window no longer asks this machine for a first-start proposal by the repository's name, which Porelo never takes, and which refused every such start; a repository's own settings are allowed by the start as for any other.
- *Stop work* on a story's row in *Needs you* works right after the window starts; it no longer waits, disabled, until *Planning* was opened once.
- Where a machine refuses to read a project's pull requests with an error of its own, *Needs you* says the machine refused, with the reason it gave, and the state *Refused*; only a watch that ended without a word or lost its connection still says the machine stopped answering, as *Not answered*.
- A planning row under *Needs you* says why it needs you in a sentence only, such as *saving its findings was refused* or *its work was stopped*, no longer the planner's code (*SAVE_REFUSED*, *STOPPED*) as a line of its own, and a finding's severity reads *Blocking* or *Note*; the window's log still names the code.
- *Tokens used* on a row of *Work* says the input and the output apart, *12 k in · 3 k out*, and beside them the reasoning within that output and how much was read from and written to the cache, instead of one sum of every kind that reached 1.5 M within a minute with the cache, counted reasoning twice for agents that name it, and said *at least* for every task. *At least* now shows only where a reply left its input or output out; a kind an agent's format never reports is no gap.
- A task a planner ordered names a stage on its row only where its order says one (*in analysis* or *estimation* for a result file, *reading* for a reader), and otherwise says only *<issues> of <story>*, instead of *implementing* for a task started from the board for *In analysis* whose order named no result file; its build line stays as before.
- A task its machine lists as read only, or a planned stage that hands back a result, shows no *Commits at the gate* fact and no build line on its row under *Work*, and a read-only task's details show no *At the gate*: such a task has no gate and pushes nothing.
- *Open task* on a *Planning* story or issue finds its task by its name within the project as the planner names it; where the task is not found, the line names the machine it was looked for on instead of *this machine*.
- A story whose run was stopped can be started again: the window reports the end of each task a Stop names once it has stopped it, also when Stop is asked again of a run already stopped, and stops a task whose start the planner answered with a refusal after offering it and reports its end, each end told once.
- A story whose run was stopped can be started again: the window reports the end of each task a Stop names once it stands stopped, also when Stop is asked again of a run already stopped.
- A task whose start the planner could not save, which halts its run, is stopped by the window and its end reported. A stop or an end that did not go through is kept, and the next Stop tries it again; each end is told once.
- A stopped reading or a story's ended run marked *Seen* under *Needs you* now leaves the planning board too: its story card no longer says *needs you* and the board's own Needs you no longer counts it, until a new reason, state or end says it again.
- A refused discussion or planned Start is said once, in the planning board's own line, no longer also in a notice across the window's foot, and its words begin with Porelo's reason rather than the table of what it checked.
- *Putting <project> on <machine>* stands as wide as the window's other dialogs, its words wrapped there, instead of stretching across almost the whole window, and scrolls where it is taller than the window.
- On a machine's *Give … your … token, once* page, the give button shows a spinner and *Handing the token to <machine>…* from the press until the machine answers, and the page says while the machine is asked what it says now that it has the token. A line above *Close* says that the hand-over goes on after the page closes; it now really does, and the machine's row stays busy until it ended, where before a close during the run lost the machine's answer, so its row could keep saying it waits for its token.
- A selection dragged with the mouse past a terminal's top or bottom edge scrolls its history, line by line while the pointer stays there, so it reaches lines out of view; the selection keeps where it started. This holds for every terminal in the window, the SSH Console's among them.
- While a machine is prepared, its protocol says *Waiting for the first line* until one comes, and `up` starts without reading the organization twice more first, which kept the pane black for up to minutes. The Prepare step offers no Back while it runs and leaves without a warning, as the preparation goes on; the machine's row in the organization offers its protocol alone until the preparation has ended.
- A project's page opened from its machine no longer says the machine waits for the token, offers the token or refuses work there once that machine's Porelo answers the project carried: Porelo's own word on the project takes the place of what the machine said as root when it was last asked. A watch of a machine's work that the machine ends is opened again a moment later, so what it pushes, and the project list it has read anew, keep arriving.
- The organization's list of your projects and its rows and pages of a machine no longer say the machine waits for the token, or offer it, once that machine's Porelo answers the project carried, as the machine's own project page does.
- Revoking the last device that opens a machine's vault says first that afterwards only the passphrase opens it, typed at the machine, that it stays shut after every restart until someone types it there, that its entries are lost for good without it, and that the window cannot tell whether anyone still knows it. A window away from the machine does not revoke the last device and says how to at the machine, and the only way into a vault with no passphrase is not revoked at all.
- The menu of a repository on a project the machine carries and you have not taken yet agrees with its row: *Start work in …* starts there, taking the project as the project's own *Start work* does, and what needs the project taken says so instead of calling the repository not on this machine.
- A project's page opened from its machine no longer says the machine waits for the token, offers the token or refuses work there once that machine's Porelo answers the project carried: Porelo's own word on the project takes the place of what the machine said as root when it was last asked. A watch of a machine's work that the machine ends is opened again a moment later, so what it pushes, and the project list it has read anew, keep arriving. A watch the machine cannot serve, or that fails, is not asked for again in a loop. A watch opened again reads the project list anew, and of what the machine said as root and what its Porelo lists, the later read stands.
- *Import what the agent already has* answers under its button: what was stored, that nothing was there to import and what to do instead, or why it was refused, instead of below every provider, out of sight. It says whether it reads on the host or on this computer, and a refused import no longer marks the providers as not read.
- Where the read after a token was given is refused, a machine's page says why and does not ask the machine as root a second time; a machine it was not connected to is read once its connection comes up, and one connected while no token was given is read too. A refusal of a read is no longer said to someone who stopped being the machine's Machine Admin meanwhile, and a machine moved to another address while it was read is read anew, never shown with the old machine's answer.
- A story's description and an issue's text in *Planning* are shown in the format the planner's store names, Markdown rendered, instead of as their raw signs.
- A machine's page no longer says it waits for your forge token where that is not so now: not for a machine moved to another address or taken out and added again under its name, not to someone who is not, or stopped being, its Machine Admin while it was read, and not once its connection came up while it was asked. A machine that took its token is asked how it stands once, as root, wherever the token was given and whatever else asks it then, instead of two or three times, and a press that gave no token asks it nothing. A read refused after the token was given is said, as is why no token was given for a project, from its row or once the connection went; before, these were lost. A machine whose read failed is read again once its wait ends, and one taken out and added again is asked again.
- Setting Porelo up in a WSL distribution takes Porelo from the window's own channel: the `snapshots` package repository from an installed snapshot or a build from source, and the `releases` repository from a release. The packages now stamp the window with its version, which tells the two apart and which the About dialog shows instead of *built from source*.
- A machine's page says that the machine waits for your forge token, and offers *Give it my … token…* there, whenever the window last heard so - from *Set up a machine*, a *Connect* or an earlier read - also while the window is not connected to it or its own read of the machine failed, with the time it was heard; before, the page only said to connect, and the person waited for an admission that never came.
- A machine whose setup stopped before installing porelo-host now says so on its page, with *Set up this machine…* to go on, instead of the last line `env` printed there, which on Ubuntu 26.04 read *use -[v]S to pass options in shebang lines*.
- The packages install the carried host collection readable by every account, not by root alone, so *Set up a machine* runs its check again; where the check cannot be offered, the setup now says which of a missing collection, one this account cannot read, one with another digest or one without a check stands in the way, instead of saying of each that it holds no check.
- A task the window finds again by its start's key, after the window ended before Start answered, is taken only when it is of the offer's project; one whose row names no task lets its start go instead of keeping it for ever; and two starts of one project at once are each paired with their own task by their key.
- While a machine is being opened or reconnects, every page draws it as not answering yet, and an action on it changes nothing and says so in a notice; before, what was done on it then, a project chosen, a line said or the saved place, was lost without a word. A run started unattended follows its machine through a reconnect.
- A Start the planning place asked for, a discussion or a story's task, that the machine refuses or that starts no task is written to the window's log with the machine's words and shown at once in a notice, beside the planning screen's own line; one turned away in the dialog is neither.
- A task porelod names `porelo_<task>` in project porelo or `porelo-<project>_<task>` in another shows as `<task>` on its tab, as one named before does, and a new task's name in project porelo is measured as `porelo_<name>`, so a name that fits there is no longer refused.
- The page of the project *Default* lists every repository the machine holds in it under *Repositories*, opened from its machine; it showed none. A row an older Porelo answered named *default* is still left out.
- A task the window started for a planner's offer is reported to the planner under that offer, its start and its ends, also when the window ended right after the machine started it and before it kept the offer: each start gives the machine the offer as the task's own key, and after a restart the window finds the task by it. A machine whose Start takes no such key starts the task as before.
- A task started for a planner's offer is told to the planner as started once its agent runs, no longer when the agent's run ends, so the next offer of the story starts at once instead of waiting on a builder that works for half an hour.
- A forward's record is dropped only where the system says its process is gone, never on a lookup that failed; a connection a probe gave up on is cancelled when it starts late; no directory descriptor or half-written record is kept when memory runs out; a late connection's failed socket is handled; a temporary record that cannot be removed no longer throws over what failed before it; and the tunnels are stopped all at once rather than one after another, so each one that ignores the end is killed within the five seconds the window gives its end.
- While a machine reconnects, or a host's card is replaced, the window no longer shows an error in place of its pages: that machine shows as not answering yet until it is watched again, and a reconnect whose connection could not be taken down leaves the machine connected as it was.
- An ended discussion whose idea was handed in stays on its machine while the machine's listing still holds back ideas it proposed, so those ideas are not removed with it before the planner has them.
- On Windows the planning board finds porelo-planner's address file where the planner itself writes it.
- The idea of a discussion the person left is handed to the planner even when the machine first listed its task as stopped with no result file, before it started: a missing result is looked at again for a minute before the window says the discussion wrote no idea. What the window says of an idea also goes to its log.
- A window whose saved machines list a host card before another machine no longer throws `Null check operator used on a null value` while it opens them, and neither does one where another machine speaks while a machine reconnects: *Needs you*, notifications and the planning read a machine that is listed and not opened yet as one that does not answer, and a stop, the removal of a handed-in discussion or the read of a task's result on it is refused in words; while the selected machine reconnects, where the person was stays saved as it was.
- A machine's socket path that something else serves is no longer removed when the window closes or lets go of the machine, and a socket is removed before a forward is raised only where connecting to it was refused or found nothing; a probe that fails for another reason, or gets no answer in time, leaves it alone and says that it could not tell.
- The ssh forwards the window raises for a machine, a homeserver or a login end with it also when it ends without asking: SIGTERM and SIGINT (such as `q` in `flutter run`) take them down before it exits, within five seconds. One a kill or a crash left behind is found again at the next start by the record the window kept of it, under `XDG_RUNTIME_DIR`, ended and raised anew (also where the C library has no `pidfd_open`, as glibc before 2.36 on Ubuntu 22.04), so its machine is no longer shown down as already served, nor its port refused as in use; only a process provably that very forward is ended, and an endpoint anything else serves is still left alone.
- A porelo-planner the window started because none was serving ends with the window, so it no longer holds the planner's address file and keeps the next planner from starting. The window starts it with `--end-with-input` and holds its standard input until it ends; closing the window, SIGTERM or SIGINT end it with SIGTERM, then SIGKILL after two seconds, and a hard kill of the window ends it as the pipe closes. A planner that served before the window started, or one that took the started one's place, is left running. A started planner that ends before it says where it answers, as one that does not know the option, is said with its exit code at once instead of after the wait.
- A *Needs you* row put away with *Seen* while its machine was being tried again is written to the window's log as put away, not as resolved.
- A host's pages say how it stands again: the window runs `porelo-host` over root's SSH with none of the session's environment, only a path and a locale, as `porelo-host` refuses the `DBUS_SESSION_BUS_ADDRESS` and `XDG_*` a root login carries. Its status, a refresh, a refresh with the central token and a person's purge when a host is taken down are run so.
- Taking Porelo off a machine offers to delete only the accounts the machine can purge - locked, listed in no project, no Machine Admin and past their purge day, as its `org status` says - and names every other holder with why it is not offered, instead of confirming accounts the machine then refuses, which stopped the take-down.
- The window asks a host by the programs it has now: a machine's progress by `/usr/sbin/porelo-host org status --json` and *Fetch now* by `org refresh` as root, the take-down's membership read and purge by `porelo-host org status --json` and `porelo-host person purge`, and *Give it my token* feeds `porelo-host org refresh`. The removed `porelo-host-person` and `porelo-host-push` are no longer called, so these no longer fail on every host. How a project stands with central on *My projects* is now the person's own daemon's answer on the host, asked once the connection is up, and a repository said ahead with no count reads as cannot say, never as up to date.
- A machine that does not answer, and a server being prepared, are named once on their rows under *Needs you*, no longer as "this machine · this machine" or "demo server · demo server"; a row's state and action there take only the width they need, so its title is cut only where the row has no room left, no longer at half of it, and a state stands under the name where next steps leave the name little room.
- A machine just prepared stays in *My machines* and its count while *Connect*, asked again as it waits for its follow or its token, raises its connection anew; before, it left the list for the whole raise.
- A task in an `online` project, whose pushes go to the forge without review, is no longer said to wait for review, counted under *Needs you* or offered a review, whatever its machine says of its own work; *Work* says that nothing is reviewed in an online project. A push its gate still lists is shown as before, and an empty or unread class is never taken for online.
- A pull request under *Needs you* no longer reads as merged or closed when its host stops carrying or listing its project for a while: it stays, as possibly out of date, and a resolved one says *Merged*, *Closed* or *No longer open on the forge*.
- A watch of a host forge's pull requests that ends without a word or loses its own connection is said and asked again; refreshing the machine or opening *Needs you* asks again at once.
- A store command for a missing forge token with a control or line-separator character is never offered to copy, and the words then point at no command.
- The rail's and a machine's running counts, and a project's and a repository's, leave out a task whose agent said its work is done.
- *Open the pull request* waits for the connection to its host, and a forward that could not be raised is said beside it.

### Added

- *Start work* can give a task one folder of the machine it runs on, chosen under *More options* among that machine's folders. A red reminder says what is potentially insecure about it and names the folder and the machine, and the start then reads *Start it all the same*; each start asks anew. *Recreate* shows the same reminder and gives the new task the same folder, and holds a task whose folder would be lost. The task's page names it as *Machine folder*. Only a machine that offers it has the choice.
- *Download a file out of it* in a task's menu and on its page saves one file of the task on this computer, also of a stopped task. A sign and a reminder say that such a file is potentially insecure, since nobody reviewed it, and nothing of it is fetched before you download it all the same. You choose the file in a list of the task's folders and then where it is saved; it stands there only once it is whole, and a file that was there is replaced only after a yes. A file above the project's limit is said to be too large before the press. The task's page begins with *Files*: what was handed in, its record, a running download and the buttons for both ways.
- *View* in a task's menu opens the task's own screen in TigerVNC, on this computer and on machines reached over ssh or in WSL, on Linux, macOS and Windows. Its row says that the view is open and that it shows the task's own working state, and *Close the view* ends it while the task goes on. The page of the task's console has one button for both. Without TigerVNC the window names the command that installs it, and a view that ends at once shows what the command said.
- *Start work* has a *Chat* under *More options*: tasks of one project on one machine started with the same name talk in one chat. The chats the project's tasks are in already can be picked. A task in such a chat has *Open chat* in its menu. *Start an agent for each repository…* has the same field for all the tasks it newly starts; a stopped task it brings back keeps the chat it has, and its line says so.
- *Which server do I need?* on *My machines* asks for the people, agents, builds and VMs a server is for, what you build and whether it runs Forgejo, and shows at once the CPUs, memory and disk to rent, the kind of server and why.
- *Hide addresses* in the Options menu covers the addresses of your servers and every SSH key and fingerprint with plain blocks, in every page and dialog and while you type them, and leaves them out of the desktop's notifications, so that you can record the window. What you copy stays the real text. The built-in terminals are not covered.
- *Health* cleans up what earlier projects and tasks left on a machine: *Clean up…* shows first what would go and what stays, and removes it only after your yes.
- On Windows, the planner's page works for a connected host, over ssh connections of its own. Some connections wait ready for each service, so a press need not wait for a login. *Connections held ready* in the Options menu sets how many wait for each service, from 0 to 4; a change holds at once.
- On Windows without WSL and on a Mac the window sets up a new server, gives it its token and takes Porelo off it again, over the system's own ssh.
- Terminals open on macOS, with the window's size from the first line on.
- On a Mac, a Porelo in a Lima VM is this computer's own: the window finds the VM by itself and reaches it over its own ssh connection, so no port of the VM opens on the Mac.
- On a Mac, the window makes a Lima VM for Porelo and sets Porelo up in it, each after a yes to the lines shown; the vault's passphrase goes over a connection that checked the VM's own key. The page of a VM whose Porelo is missing or was never set up says so and offers it there.
- On a Mac the interface reaches machines and hosts over ssh as on Linux: the daemon and a host's services come through sockets that no other account of the Mac can open.
- The interface can be built for Macs with Apple silicon, and its unit tests run there in the Build.
- The interface for Macs with Apple silicon comes as a disk image with its checksum and the Build's attestation; the download page says how to check it and how to open it past Gatekeeper.
- After a server was set up, its page offers to keep its identity: in your KeePassXC file, or as a recovery code to write down, which *Show the recovery code…* in its menu shows again. *Set up a machine* then brings a lost server back from either, with the same host key and the same card, also on the computer it was set up from. The code and the private keys pass through no file, no log and no argument, and the terminal is overwritten once it is closed. *Needs you* says when the entry in KeePassXC is older than the server.
- The details of a task that runs under gVisor name its *Container runtime* and say in a sentence each which protection it lacks. A start refused because the project's runtime cannot run on the machine, or is being taken out of it, says so and offers no way around it.
- Setting up a host offers gVisor among the features, off at first: a kernel of its own for the tasks of projects that ask for it. The check of the server before the setup then also asks what gVisor needs. A machine's *Installation* entry lists gVisor too, with the same install and removal as the other features.
- At the log level DEBUG the window's log tells each request to a machine's `porelod` where it starts and where it ends, with a number that joins both, how it ended and how long it took, whether traces are on or not.
- A file a task had fetched from an address says so, *fetched from* with the address, among what the task was handed, in its record and where a file is taken back, and no longer reads as given by you.
- Beside a running plan, a story's panel shows and takes the bound of what the plan's assistant may add to that story, in issues and minutes, and says how much of it is used.
- The planning screen shows the files attached to a story or an issue, and attaches, saves and removes them.
- A building block, such as the planning screen, can ask for a file to open and for a place to save one through the desktop's own dialogs, while its page is on screen. A suggested name that holds a path or hides what it says is refused, a file that is there already is replaced only on your word, and the window opens one file dialog at a time.
- A server's set-up takes the number of people the host is for: under *More settings* in the wizard, in the question before *Run its setup again…*, which shows the kept number, and as `--people <n>` of `porelo-host up` and `check`. Left out, the host works it out itself, 4 GiB of memory for each person.
- A task whose agent was ended because memory ran out says so, with which bound was reached - the task's own limit, the person's on that machine, or the machine's memory - and what the machine said of it, under *Needs you*, in *Work*, on its own page and under its output; a task a person works in then stands under *Needs you* too. Where too little of the person's memory is free for one more task, the start form says so with the machine's figures, offers no start in any mode and has *Ask again*; a start refused for it names that cause.
- A task that lost a helper because memory ran out says so, on its own page and in short in *Work*: which helper it was, what does not work without it, which bound was reached where Porelo knows it, and what brings it back.
- The window traces what a person does in it: each press starts a trace that its calls to Porelo and porelo-planner carry on, and spans, durations and log lines go to the OpenTelemetry collector on this computer (`OTEL_EXPORTER_OTLP_ENDPOINT`, else `http://127.0.0.1:4318`) and, for what was done on a host, to that host's own. *Options* → *Traces* chooses *automatic*, *on* or *off*. This computer's host name is sent with them, but no other names, no addresses, words of a program or typed text; a log line leaves as a fixed sentence, and `frontend.log` names its trace.
- What a plan's deputy answered stands last under *Needs you*, in a group of its own, *Answered by the deputy*, until it is marked seen. It is not in the number beside *Needs you* and raises no desktop notice.
- A block's page can show a running task's console in a side panel on its right, under a head naming the agent and the task with *Open on the Task page* and a close button; the page stays usable beside it. The panel is 560 to 900 wide, its left edge moved with the pointer or the arrow keys, and the page keeps at least 560 beside it; where the window cannot hold both, the panel covers the page until it is closed. F6 moves the keyboard between the page and the panel. The window still holds one session: a visit to *Running* opens its tab's terminal there and closes the panel.
- A start on several repositories can be kept as a job with their branches: it runs again in its checkout, and where that is gone offers to make it anew, asking for the folder and the name again. A repository the machine refuses only after fetching it, such as one with a submodule, opens the same choices again with the refusal on its row.
- Starting work takes several repositories at once, from the person's own forges or from the project, and puts them together in a new checkout: they are chosen from a searched list read page by page, each with its branch and its directory, and a forge that does not answer is named above the list. The checkout's name is suggested from the repositories' names; on this computer its folder can be chosen, elsewhere the machine's place for checkouts is named. The machine checks every repository before the start: one it refuses holds the start and says why on its row, and one whose push nobody could check is warned about there and in the review. The Default project's start leads there with *Several from my forges*. A machine whose Porelo is too old says so and is sent nothing. A name the machine refuses for it is said with the machine's own reason.
- A start in a checkout on this computer, on Windows in its WSL distribution, shows the subtrees it holds in its first step: each directory with its address, its branch, whether it is squashed and what the machine's check says of it. One added without `--squash`, a submodule beside a subtree, an address not known or only suggested, and every other check that is not ready hold the start and say why on that row. A suggested or typed address is kept on this machine by one press and forgotten by another; one with a password in it is refused before anything is sent. A source whose branch moved on is brought current on its row, a checkout with work that is not committed is said with its files, and what could not be checked is never shown as current. A start the machine refuses for a subtree is offered in no mode.
- Work on several repositories shows one row for each: its directory, address and branch, whether its changes wait for review, were pushed, refused and why, may not have arrived, or that the task changed nothing there, and in an online project its own build with the failed jobs' logs. The tile shows the machine's one word over all builds, and never says passed while a repository may lack the work or its build could not be read. Approving says what each repository got; where one did not get it the review stays open, and *Approve again* sends the same commit and branch. Work in a checkout Porelo made is approved without a branch asked, and changed files no repository gets are named in the review and after approving. A machine whose Porelo is too old to say so is named as that.
- The *Planning* screen's rail row *Plans* counts and lists every plan of the machine, running, drafted and ended, from which a plan opens by its id, a settled draft is released, a draft deleted and a running plan renamed or ended; a plan is drafted from chosen issues, and its picture takes changes by dragging a bar, taking an issue or a story out, and setting a lane's sub-agents, the WIP limit, the end and the usage.
- The *Planning* board's Labels dialog offers the platform labels windows and macos, under their own heading beside the topics, and the board shows them as chips.
- A start that ended without its task says its cause in a sentence written from the machine's word, beside the exit code, also in its operation; a word the window does not know is shown by itself.
- The page of a start from the start form that failed offers *Try again* while the window stays open, which opens the form on the same start, ready to be sent once more. Where the machine refused the repositories or the new checkout, *Change the repositories* stays the way back; a run that failed in a task that stands is not offered it.
- A running task's tab in *Running* shows what a building block says of that task at the end of its row, as the task's row in the list does, and nothing of another task; it is cut to the tab's height.
- A building block can name a service it connects to and keys it has the person certify, with their typed failures and stand-ins, before the window offers either; this window answers both as not offered.
- A start that took another name than its repository's, because that name was held, says why in its operation, in the machine's words.
- The window can host building blocks compiled into it: each brings its rows, pages, finder commands, lines in *About*, log files and the question before it is left, and an error in one takes nothing but its own element down.
- A building block can start, follow and stop tasks on a machine it names and read their result file; a refusal keeps the machine's own name and parameters, and a start whose answer was lost is told apart from one refused.
- A building block's panels stand in *Needs you* among the window's own rows by urgency, time and machine: counted, notified by title and urgency, found by the filter, and kept under *Recently resolved* once gone. A list of panels that cannot be read keeps its last rows and is named as not read, never as none. A building block's elements stand on a task's row in *Work* and *Needs you* and on its page, for exactly that machine's task, and an end a block reports itself has no second row.
- A task's page lists the pictures the task showed its person under *Drafts*, newest first, as its machine's Porelo keeps them: each with a preview, its number, time, kind, size and pixels, and the name the task gave as plain text, never as a path or link. A draft shown while the page is open joins the list, and one pushed out leaves it. A click or Enter opens the window's own copy in the person's image viewer: fetched through the machine, opened only when its size and SHA-256 are the ones the machine named (else the row says why), kept as `<task>-<number>.<kind>` in a folder of the person's alone under the cache folder, and removed with the task. An SVG is drawn by the window itself with no script and no network, refused in words where it holds anything active or a reference outside the file, and opened as a PNG the window rendered from it, never as the SVG. The window hands no draft to a browser: only its checked copy goes to the person's own opener for that picture's kind. A machine whose Porelo hands out no drafts shows no *Drafts*.
- Beside a waiting push, *Fetch it into a clone here…* runs its `git fetch` on this computer, into a clone the person chooses, when they ask: the machine's line is taken apart into its address and refspec and refused unless it is exactly `git fetch <ssh address> refs/porelo/incoming/<name>:refs/remotes/porelo/<name>` of plain characters (the refspec fetched is built here from that name, forced, so a push sent again is fetched again and no other remote's ref moves), the folder must be a git work tree whose remotes name the push's repository (the one expected is named otherwise), and git runs with those two arguments, never through a shell, in a terminal of the window's own where a host key or a passphrase can be answered, with the environment variables that would take over its folder, its ssh or its config cleared, and through ssh with the card's own options where the machine has a card; a machine reached through ssh settings the fetch cannot carry is refused. Afterwards the review says which folder holds the push under which ref, read from the clone, or git's own reason; nothing is checked out or built, and the folder is offered again for the next push of that repository. The push's source level and risk class stand above the fetch, `unknown` where the machine does not say, and a push of `E0`, `C2`, `C3` or unknown levels is warned of beside the copy, and asked about once more before it is fetched here.
- A waiting push's review offers to run its tests, by the flask beside *Copy the diff*: on the push's own machine, a new container of the project's image, pinned to the commit the review read, started without an agent, task secret or vault credential, and, as the machine promises for a no-agent start, without MCP or a right, nothing it does reaching the gate. Before it starts, a warning is always said beside the push's source level and risk class, the strongest where the machine does not say them (shown as `unknown`), for `E0` and for `C3`; the build or test command is kept per machine and project one argument per line, and an argument holding a control character is refused. The start runs in a terminal; its answer is taken only as the one object it ends on, naming the reviewed commit, a shell and no agent, and anything else, or a failed start that left a container, offers only to stop and remove it. A push that moved since its review makes nothing, and the review is read again. The container's shell then opens with the command typed, once the shell answered and only on its first opening, and not run; once it is put away, the review is read again, and its trial line beside the decision offers to open the shell again while it holds the commit reviewed now, or to stop and remove it, which touches only the no-agent task of that project, push and commit the machine lists and says the stop and the removal apart. Words for the agent of a task started without one say so.
- Before the window starts a container to run a waiting push's tests in, it asks the machine whether that start would work. What stands in the way is said in the dialog, where the command stays and *Start it* asks again, and nothing is started; the same where the machine gives no answer. Leaving the dialog ends the question, and a push that moved since its review is read again. Where the repository's server does not answer, the dialog and *Start work* say so without naming a number of seconds.
- When a forward from the gate's review, a drop from the gate or a merge brought into the person's checkout is done but the machine could not keep where the push ended in its task's record, the result line says so in the machine's own sentence, on one line, its control, direction and invisible characters written out. The action stays done; nothing is asked again.
- *Start work* for a story names the open issues its start leaves waiting, each with why, such as the blocker it waits on, in the window's own wizard and in a narrow window.
- An issue's build that the planner starts once its blocker is done runs under a task name of its own, the first of `<repository>-2` to `-9` no task of the project holds, stopped tasks included, never on the repository's running author task; with no such name left it is refused before its offer is spent.
- A run's row in *Work* says its role and where it works, as its machine records them: "as reviewer at pull request owner/repo#17", "as author at the gate push build-7" or "at its own pull request"; a run the machine records neither for says nothing of them.
- A start of a planner's task that Porelo refused after its offer was handed to Start is reported to that planner as refused, with Porelo's reason, so the issue stands under *Needs you* instead of waiting for a task that never came. The values of a refusal go along only for the reasons the planner names; the report is kept until the planner takes it, also across a restart of the window. It names the run's push at its gate where it has one, else its offer, and goes through the planning screen's run where that run handed the offer to Start. A start refused before Start, a lost connection and a failed run after Start are not reported so.
- A reviewer the planner orders starts under a task name of its own, `<repository>-reviewer`, or the first of `-2` to `-9` no task of the project holds, stopped tasks included, so it is never the push it reviews and never an earlier round's reviewer taken up again; where every name is held, the start is refused in words before anything is handed to Start.
- A forge's page names each watched machine whose adapters serve no review instance at its host, so its tasks cannot reach it: a project file on the machine names the forges its tasks reach and whether they trust their comments, and the window writes neither.
- A waiting push's page shows, at its head, its open findings and open review threads and each check run with its completeness in the machine's word and its findings, and each waiting push's line in the gate's list shows the two counts and how many checks are not complete, both read at the commit the push names. Only a complete check that found nothing reads "no findings": a check that is partial, failed, unknown or in a word this build does not know reads that word and "0 findings so far", a push no check ran on says so, a Porelo older than the summary reads "Checks: not reported", and a refusal is said in its words, never as zeros. The window never reads or writes the comments themselves: the page names the IntelliJ plugin and shows `porelo gate comments` with the push, project and repository, quoted for the shell, to copy.
- A server given again under a host name whose identity this computer's Porelo-Vault keeps is set up with that identity: its SSH host keys, the organization's read key and each project's repository key reach `porelo-host up --given` on its standard input alone, are checked there before any connection (at most 256 KiB, the same host, one valid ed25519 host key, no control character), written on the host into a folder of root's alone and checked by SHA-256, and removed again where the setup stops; once set up the server is pinned by the identity's host key. A vault that is shut, a Porelo that cannot keep identities yet, or one that does not answer keeps the setup from starting, with the reason, and is never taken for a vault that keeps none. The window keeps a server's identity in this computer's vault after a setup ends done, after a token is handed on and before Porelo is taken off, read as root over the pinned connection in memory, within 30 seconds and 256 KiB; one not kept is a row in *Needs you* with *Keep it again*, and, where the vault keeps another, *Replace the stored identity…*, which asks first. A give-back waits for the keeping: one not kept leaves only *Give it back anyway*, which says that the keys the central forge knows stay there until removed by hand. Closing the window waits for a keeping that runs, and says so. *Give this host up for good…*, in a server's *Server* submenu, in the finder and in the Vault page's list of hosts whose identity this computer's vault keeps (a host given back already among them), asks first, then runs `porelo host give-up` in a terminal, where a token the vault does not keep is typed unseen, and says each key removed and each kept with why; a kept key's link is a button only on the organization's own central forge, read afresh, and shown as text otherwise. It is unavailable, with why, while a setup or a keeping of the host runs, while the vault is shut, and where the vault keeps no identity of the host. A give-up cancelled, one that left keys, or one whose identity changed meanwhile says that give-up may be run again.
- A task's terminal no longer loses what lies past its 10,000 lines: *Earlier output* at its top shows what the task's terminal keeps, read only, and at its oldest line goes on into the machine's own recording of the session, in pages of at most 1,000 lines, until the machine says nothing older is kept. Lines both have are shown once; where not all of them match, a line between the two says the older ones may repeat. Ctrl+C and Ctrl+Shift+C copy what is selected there and never reach the program in the session. A refusal, a call the machine does not serve included, is said as the machine's own answer with *Try again*, never as the session's start. The window holds at most 50,000 lines and says so when it stops there.
- A task's log no longer drops its lines past 5000: scrolling to its top reads the lines before the oldest shown from the machine, a page of a thousand at a time, until the log's start, which is then said. The window holds at most 5000 lines, letting go of the newest while earlier ones are read, then offering *Show the newest*, and of the oldest while a log is followed, which scrolling up reads again (while reading back, lines past the window are not taken in at all, so what is read never moves, and turning *Follow* on reads the log from its end); what is read stays where it was when earlier lines arrive above it, and scrolling to the top lets go of following. A refusal, one of a missing `LogBefore` included, is said with *Try again* and is never shown as the log's start, and a log a new run replaced is read again from its end, saying so.
- The window's time limits for a machine follow the factors its Porelo sets: every wait for an answer from outside (`services`) and for a program, container or machine (`machines`) is its default times that machine's factor, read from its daemon once per connection; the limits tied to no machine follow this computer's. A machine whose Porelo does not give them is said in its details, and its waits stay at what it last gave, 1.0 before the first read; factors other than 1.0 are named there too.
- How often the window looks at something again follows the `polling` factor, and how often and after what pause it tries something that failed follows the `retries` factor: three refused vault passphrases at 1.5 are five, and a machine that stopped answering is tried again after its pause times the factor. The planner the window starts gets this computer's limits line as `--limits`, and the planning screen's waits on the planner follow the same factors; the window starts and reads the planner only once this computer was asked for them.
- The longest certificate a host may ask this computer to sign follows the person's `task.certificate_days` in their account's config.yml, as this computer's Porelo gives it, plus five minutes for the clocks; while this computer's Porelo has not given the account settings, no certificate is signed and the machine's details say why.
- A project a host carries, whose room is not set up yet, offers *Set up the room, taking the project here* on its page. The room is set up before the first task and then opens. A refusal says the machine's words.
- A remote host's provider row offers *Import from this computer…*. A small dialog lists this computer's vault entries and the local agents' own sign-ins for that provider, never their values. Those that cannot go are greyed with the reason. The one picked is carried to the host's vault, sealed to the host's one-use key, so the window passes only ciphertext.
- *Import from this computer…* speaks porelo's interface for carrying a credential (`ImportableCredentials`, `CredentialReceiver`, `SealCredential`, `ReceiveCredential`) parameter by parameter and field by field, and once the dialog closes the host's providers are read again, so a provider whose credential was carried reads as authenticated.
- A machine reached over ssh has an *SSH Console* in its tree: a shell on it in a terminal that fills the console's page, grows and shrinks with the window and tells the shell each new size, as your own account, by the key your agent holds for it and the host key it was pinned with. This computer and WSL have none, and a machine that does not answer says so and starts nothing.
- A machine's *SSH Console* offers a switch between *My account* and *root* to a person the organization lists as that machine's admin, and to nobody else, an Organization Admin not listed included. As root it logs in with the same pinned host key and the key from the agent; on Linux it opens a connection of its own instead of riding the card's open one, which would log in as the person. A root login the machine refuses shows ssh's own answer in the terminal.
- An ended discussion whose idea was saved, and that stayed only while ideas it proposed waited, is removed from its machine on the first sweep after none of them waits or is held back, once, also after a restart of the window. One whose idea was refused or never written stays as before.
- Once a task's idea is in the planner, or will not be sent there, the window takes it from the task, so Porelo lists the ideas it held back behind it; one handed in before is taken at the next start of the window.
- On Windows, connecting a host's card opens its vault as on Linux, without Porelo installed on this computer: the window checks the host's key against the card's pin, has the card's Ed25519 key in the Windows ssh agent (as KeePassXC adds it) sign for the vault, derives the vault's share from that signature as Porelo does, and sends it to the host's `porelo vault` on standard input alone. A vault that does not exist yet is made; one opened by another key is kept.
- Each repository on the page of the project *Default* says where it comes from and goes, the checkout's path or the remote's address, and its menu offers *Take it out of default*: it leaves *Default*, its mirror and anything waiting in it stay, and each deploy key the machine forgot is said. It is refused, naming the tasks, while a task of *Default* works on it.
- A reader porelo-planner offers after a build is started naming the tasks whose work it reads, so Porelo hands it their landed branches, read only. Each task's end tells the planner where its work landed, as Porelo names it, and work that still waited at the gate when its task ended is told once it has landed, once, also across a restart of the window.
- Every row in *Needs you* can be put away: a planner's stopped reading carries *Seen* too, and stays away past a restart of the window until its reason or the issue's state changes, or its board, read whole, no longer says it and says it again. Putting it away is written to the window's log.
- A planner the window starts is given Porelo's own path in `PORELO_EXECUTABLE`: the account's own install, else the package's, absolute with its links followed, and only where neither it nor any folder above it can be written by another account; an inherited value is never passed on, and on Windows none is given.
- The planning board's start dialog offers an effort beside each model and starts with the one chosen.
- A tile of an attached agent says *At rest* where the machine reads from the agent's screen that it waits at its prompt for its next turn, and *Working* where it reads it at work; neither is marked as a guess. A question about it still comes first, and a machine that cannot say, or an agent that declares no rest, shows *Running* as before.
- An idea a task on a watched machine proposed while it worked goes to porelo-planner as a new issue in Idea of the task's repository, with its title and what must be true as the task wrote them and no size, once per idea, also after a restart of the window and however often its row is seen. An idea out of the bounds Porelo states for one, or one the planner refuses, is said once where the window shows planning problems, without quoting it, and not sent again; one that waits for a planner or for a machine to name its repository goes once they answer, the task's later ideas behind it, and an ended discussion handed in stays while one of its own waits. The issue names the task the idea came from.
- The command finder lists, beside a planning action that cannot run now, the way on porelo-planner names for it, such as the run that needs attention, as an entry that runs; it never runs the action itself, and an action that can run offers none.
- About names the porelo-planner the window runs beside porelo's version: its version, with the first twelve characters of the commit it was built from where it names one, read from the planner's `/health`. Where no planner is reached, or the planner names no version, About says so in words.
- Where no planner was serving and the window started one itself, the head of *Planning* says so and names the program it started, as long as that planner is the one answering; a planner the window found running gets no such line.
- A discussion of an idea the window started for the planner hands its idea to the planner when it ends: the result file it wrote, read from the machine it ran on, goes once with the discussion's offer, also after a restart of the window, and the story it was saved as is said in the window's log; a discussion that left no idea, or an idea the planner refused, is said with the planner's faults, and the file stays in the task.
- *Options* → *Logs* sets how much the logs hold, *ERROR*, *WARN*, *INFO* (the usual) or *DEBUG*: the window's log follows at once, and the planner is told the level when the window finds it and on each change; where the planner is at another level, or cannot take it, *Logs* says so.
- `tool/e2e.sh` says before a run when the stub agent the scenarios pin is about to leave its folder on Artifactory, which keeps the newest 20 versions, or has left it, naming the pin to move; the pin moved to 0.5.1~snapshot.497.
- The .deb and .rpm carry the licenses of all third-party code built into the window as one plain file, `THIRD-PARTY-NOTICES`, the text *View licenses* shows: in `/usr/share/doc/porelo-frontend/`, named by the deb's `copyright`, and in `/usr/share/licenses/porelo-frontend/` for the rpm.
- *Options* has a *Logs* section, also in *Find a command*: *Open the window’s log* and *Open the planner’s log*, each naming its file, open that file with the program the desktop opens it with (`xdg-open` on Linux, the shell's file association on Windows). A log not there yet is said with its path instead, a planner whose `planner.json` names no `log` is said to name none, and an opener that fails is said in its own words. Only a file directly in the shared logs folder is opened, never a link or a path elsewhere that `planner.json` names.
- The window keeps a log of its own, `frontend.log` in `logs` under its state folder (`$XDG_STATE_HOME/porelo/logs`, `%LOCALAPPDATA%\porelo\logs` on Windows), one line per entry with its time, level, machine and words, at INFO and above; past 10 MB a new file is started and three older ones are kept. It holds what the window said only on its terminal before, a machine that could not be reached or refused, each connection, refresh, stop, removal, start and operation and how it ended, and every row that leaves *Needs you*, resolved or put away. A folder that cannot be written is said once and the window goes on.
- A *Needs you* row of messages that wait on something the window cannot act on, and one of pull requests that cannot be read, says what to do and where.
- *Discuss an idea…* in the planning board's menu: once porelo-planner orders the discussion, the window asks which agent and model take part, offering the planner's first, and starts one task over every repository of the project, read only, that changes nothing and pushes nothing, with the person leading the talk. It belongs to no story: no run is told of it. A machine whose Porelo cannot start such a task says so on the form before anything is chosen, and offers no Start; one that refuses at the start says so in its own words, and one turned away starts nothing and keeps the planner's offer for another try. A started discussion opens its session at once.
- *Planning* shows the boards porelo-planner serves. The window finds this account's planner by the address it writes in the runtime directory, or starts it once where none runs and waits at most 20 seconds for it; it tells the planner each project's own repository by the upstream a watched machine names, and says in words where the planner is not installed, cannot be reached or did not answer in time; *Refresh every machine now* looks for a planner not yet reached again, never starting a second one. Moving stories and starting their work are refused in the planner's words until it offers them. On Windows the window looks for `porelo-planner.exe` on the path's folders from a drive's root, starts it only when the person asks with the place's one button *Start the planner*, never by itself, and reads and follows its address in `%LOCALAPPDATA%\porelo-planner`; where it is not installed, the place says to install porelo-planner for Windows.
- Where a host's vault holds no forge token of the person's for its builds, *New work* and *Start an agent for each repository…* say so beside the start, naming the host and the forge where the host names it ("build's vault holds no token of yours for github", with *Store your github token on build*), which goes on all the same, and offer to store it on that host: the host's own command runs in a terminal there over ssh, never on this computer, and then the host is asked again. A task started without it offers the same command beside its builds, and says that only its next start follows them.
- *Read the organization now* on a machine's page has the machine read the organization at once, rather than at its next round within five minutes, through `porelo host follow` in the person's own account there, and says when the read is done or why it could not start, in the machine's own words; a Machine Admin sees what the machine says of itself after the read at once. A machine whose Porelo offers no such start greys the action with that reason, and nothing is run on it.
- A project's page on its host offers *Bring it to central…* once the host says its approved main is ahead of central: it names the commits it brings, asks first, brings them through the machine's `PushToCentral` and says on the page what reached central; a refusal is said as the machine names it, a refused token as refused, and a missing central token offers its store command in a terminal on the machine.
- The mock daemon's situation `central-ahead` has a host whose main of payments-api is ahead of central until it is brought there, and `t` has central refuse the token.
- *Needs you* names each pull request open on the forge of a host that carries a project, as "pull request 1 of foo-1 waits for your approval and merge", with its head commit's makers through the trailer check and *Open the pull request*, which opens it on the host's forge; the row closes when the host says it was merged or closed, stays as possibly out of date while the host is asked again, and a missing forge token or a refused read is said in words, the store command to copy.
- A task whose agent said its work is done is shown as done in *Work* and under *Needs you*, never as running, and no running count counts it.
- The mock daemon's situation `pull-request` has one pull request waiting on the host's forge, merged with `m`, and a task that said done.
- Planning stories can be dragged to pending states, undone individually, and saved atomically with revision checks and daemon refusals.
- Story issue rows stage individual state changes in the same pending batch and atomic Save as story moves, retain applicable moves after a revision conflict, and display daemon refusals beside the affected issue.

- Planning cards and issue rows open live story and issue details with breadcrumbs, web links, reader findings and sub-agents.
- Stories can start and stop work from the planning board, choosing a watched machine, main agents, proposed participants and reading limits; *With you* opens the returned task, and ended work and stopped readings offer decisions in *Needs you*.

- *Planning* shows a project’s stories by workflow phase, with live updates, priority and search filters, folding, issue progress and reading rounds; a stopped reading leads to *Needs you*.

- *Set up a machine* offers *Run it for me* for the bootstrap line: on your press it runs the line on the server as the first login, trusting only the SSH host key you compared, and tries root's login right after; where sudo wants your password it says so, and the terminal stays the way.
- *Open its forge* on an organization's machine row and its machine page opens the host's forge in your browser while connected, and says why it is unavailable otherwise.
- *Put it on a machine…* offers the whole project, chosen to begin with, or some of its repositories; a repository already on a machine is named with it and not offered. A machine's page lists the repositories it carries of a project carried in part, each with *Take it off this machine…*, whose question says the machine deletes its read key for it and takes that key off the central forge. Needs a porelo whose `org host carry` takes `--repository`.
- A project's own page offers *Put it on a machine…* and *Take it off the machine…* to whoever administers the machine, with the same dialog, words and follow afterwards as its row on *Organization*.
- *Central forges* also lists, and counts, the forges the machine shown already holds a credential for in its git connections, saying where each comes from (its vault, a file, a variable or the ssh agent) and whether it is there now, beside a forge set up here for the same host rather than twice, marks the Porelo organization's forge, and asks for no token for one the machine holds.
- *New work* in Default shows what a repository's `porelo.yml` sets that this machine has not allowed yet, only what is new, changed or removed, and allows exactly that with one press before it asks again whether the work can start; a file changed after it was shown is not allowed. In an organization's project, a `porelo.yml` changed without a signature is said with its file and commit, and nothing here allows it.
- *Image settings* and what a project may reach list what a repository's `porelo.yml` took away from its project's settings, and what took it away.
- Before the first task on a repository in Default with no settings of its own yet, the window shows what the machine proposes - what it found, the hosts it opens, the settings - and a yes keeps them on this machine only and allows them; a no starts with Porelo's own settings, and closing the question starts nothing.
- A first start from a checkout names the file it writes, and where the machine keeps the repository in Default, the work starts on the checkout's repository there rather than as a project of its own.
- *Image settings* in *Work*, on an opened row and on *Running*, shows what a task's image was built with and where each thing comes from.
- *New work* on this computer can start from a checkout there, asking the same question as a first start in a terminal before it writes `project.yml`, with what the plugins say of the checkout above it and beside each thing found; on another machine it says that nothing is detected there.
- Work started from a checkout on this computer starts from the branch that checkout is on, for the repository it is a checkout of; once started, the work says which branch it started from and why: the checkout's, the project's base branch or the repository's default. A detached checkout names none, and a machine whose Porelo takes no branch is not told one.
- A checkout's `project.yml` that is not taken is a warning in *New work*: why, what to write, and that this start uses Default and not that file.
- A file in a review that changed mostly at its line ends, such as CRLF to LF, says so with the count without them beside git's own, and the diff can be read without them where the machine can leave them out.
- A forward refused for its ssh key says in the review what happened and which key was used, lists the account's keys from its ssh-agent and its files, tries one alone without pushing anything, keeps one for that address and forwards again, and opens what only a terminal can do in a terminal on the machine once you start it.
- *New work* asks the machine whether the task's agent is signed in there, and where it is not, says so and offers *Sign in*: it starts the machine's own login, or finds the one running, and opens a terminal on that machine attached to it, where you follow the link and paste the code; nothing starts until the machine says the agent is signed in and that work can start, and closing the dialog leaves the sign-in running. Where the machine already holds a sign-in of the agent, it offers to use that one first, and a sign-in of its own only as a second choice. *Start an agent for each repository* asks once for every agent and signs the missing ones in one after another before it starts any. Where the machine cannot say whether the agent is signed in, its answer to whether work can start decides, and no sign-in is offered. A repository the machine does not carry is never offered to start in, also from a job, *Continue* or *Restart*, nor started from its row or among the agents for each repository. Needs a porelo that serves `AgentSignIns`; with an older one the start goes as before.
- *New work* shows the model the task will run, as the machine names it for the provider it uses, and lets you change it; *Continue*, *Restart* and *Recreate* keep the task's own. A task's row and its terminal's header name the model and where it came from, and a task is shown by the name it was given at its start. *Start an agent for each repository* sends none, so each task takes its repository's default. Needs a porelo that serves `ProviderModels` and the task's model; with an older one the field stays empty and the machine takes the provider's default.
- A project opened from a machine says of each repository whether the machine carries it, how it stands against central and how much of its work runs, as the machine's own Porelo says, also for a person who is no Machine Admin; a repository the machine does not carry offers no start. Ahead with no count says the count is not reported, a central state not reported yet is never at central, and one of a later Porelo is shown as it comes. Needs a porelo whose repositories carry these.

### Changed

- A waiting push's review also reads each commit's whole message for a Co-Authored-By outside the trailer lines, and where the machine does not report the message, says the check cannot be made instead of passing it. Needs a porelo whose `Review` and `Pending` carry `message`.
- Joining a project's room on a host running its own homeserver sends you to Element instead of a join the host would refuse: where Element is installed here, *Open Element signed in to this host* starts it with the host's homeserver set and its SSO sign-in first, by default as a separate instance with its own profile for that host; otherwise *Install Element* and the way by hand, with the homeserver to copy. Elsewhere, the room of an organization's project on a host carrying it offers only the logins it admits to join as, and says where the organization is not read yet or could not be read; Element that cannot be started says why.
- *Agents & providers* shows an unfolded agent's facts as label and value in two aligned columns, the hosts it needs and those it is refused as chips with their note under them, and what it fetches with its sha256 shortened and a button that copies it whole.
- A waiting push's review opens with its commit and names the author, committer and trailer lines of each of its commits where the machine reports them, with a chip that says whether a commit holds exactly one Assisted-by and no Co-Authored-By, or what is wrong; where the machine does not report them it says so, and the check is never shown as passed; the fetch into your own clone follows the files. Needs a porelo whose `Review` lists `commits` or whose `Pending` names the author.
- A work tile names each workflow of its commit's build with its own verdict, and says a pass over the workflows that have run so far, never as the whole build: one that passed alone is named as a workflow, a workflow that failed, timed out or could not start is named in the headline, every one skipped reads *No workflow ran*, and a pass given without its workflows is said as the machine's word, not as green.
- Where the machine lists a build's runs, a work tile shows one line per run with its own verdict, also while it is queued or running, names every failed run, and says passed only when the machine says success and every run succeeded; no runs beside a success reads *No workflow ran*. Needs a porelo whose `Build` carries `runs`.
- A machine an organization's card names has one head: its path, name and state, its Porelo and when it last answered, with *Open its forge* as a button beside *Disconnect*; where the forge gives no answer through this computer's forward the page says so, and *Open its forge* raises the forward anew before opening. Its managing leaf is *Machine Admins*, their list with *Add a Machine Admin* and *Make a backup key* alone, while this computer keeps *Managing this machine*. A project opened from a machine shows each of its repositories there, carried, not carried or held, its state at central and the tasks running in it, with the project's own page as one link and no list of that machine again. *New work* on a machine that carries one project besides Default opens in it, with *change* for another.
- An organization's machine row shows its state before the machine's name, and its buttons right-aligned inside the row, wrapping together when narrow.
- A machine's Prepare protocol keeps its last line in view until you scroll up, says with *Following* whether it follows, and follows again at the end or when *Following* is turned on.
- Right after Prepare, while the machine has not yet made your account on its first follow, the side bar and the machine's row say that they wait for it to admit you instead of showing a refusal; a turn-away after five minutes is a refusal again.
- *Give it my token…* while putting a project on a machine turns into *Handing the token over…* until the machine was asked whether it took it, does not come back once given, and the dialog then says *Done*.
- A task's terminal sends the mouse wheel to the program as wheel reports when it asked for mouse reports, so tmux scrolls its history; where the window scrolls its own lines, new output leaves the view where you read and *Jump to latest* goes back to the end.
- Leaf pages distinguish unread lists from empty ones, keep their names on phones, retain a back link to the list they came from, and show the state actually read beside each item without adding controls to read-only rows.
- *Work* and *Needs you* keep their totals consistent with the side bar through filtering, unread machines, refused connections and lost contact, and count waiting notices even before a work list arrives.
- *Work* and *Needs you* use the leaf page head and state chips, with *New work* above the List/Running switch and a Needs you total matching its badge above separate group cards; Running keeps room for its terminal on phones and tablets and across view changes, with filtering and sorting in List only.
- Forge and project pages have clear page heads, visible filters and state chips; each organization section keeps its own head and controls for retrying failed reads while displaying provisional changes, with distinct role and status words and setup actions kept in reach.
- Each machine’s Tasks, Projects, Vault, Credentials, Agents & providers, Health, and management open as pages from its side bar, keeping their data and actions on that machine, with the vault's contents in view and action results on the same page.
- A machine's Tasks page names its path and title; leaf paths start right under the title bar with even spacing, long state chips end in an ellipsis, filters show their whole hint where there is room, counts of one read in the singular, and the side bar's entries start right of their parents' names, one row height each; from tablet width up the organization's button stands left of the title bar's actions.
- A machine's Vault, Health, Credentials and Agents & providers are pages in the list look, with no panel to close: entries as rows with a state chip, the vault's never showing a value. *Managing this machine* names the machine once with its state, shows Connection, Vault, Work and Health as tiles, gives each action that cannot run now its reason beside it, and keeps *Stop everything* and *Clear this machine…* apart in a danger zone. *Declare a provider…* is gone: a sign-in is imported and a key added as a connection.
- The side bar folds into machines and organizations with facts and actions on their parent pages, stays beside the page on tablets, keeps a stop for every machine in the title bar, retains machine actions and page explanations, and keeps machine setup and organization return paths on the right page.
- A refused organization change says when this computer's Porelo-Vault is shut, which Porelo reads your forge token from, and offers *Open this computer's Porelo-Vault* beside the refusal.
- *Give it my … token* while a project is put on a machine gives the token this computer's Porelo-Vault declares in one press; only where it declares none does the token's page open.
- *Start work* says how long each mode runs: a shell driven by hand has no time limit; an unattended run asks *Minutes it may run*, 30 unless you change it, and a run still going then is ended, keeping what it made.
- Setting up a server as a machine is a wizard of one question per page, each page opening only once its answer holds: the machine, the server's address answering SSH, its SSH host key fetched when you ask and compared on the server, an address your `known_hosts` holds with another key said so, root's login handed over in a terminal on the server until root answers with your card key, and the check. Its last page, also behind *Give it your token…*, names each source of a forge token with what it answered.
- Putting some of a project's repositories on a machine lists full names and project keys with searchable checkboxes. *All* and *None* affect the visible choices; repositories carried elsewhere stay listed with their machine and cannot be selected.
- Forwarding a waiting push names its destination and prefills the task's forge branch or its last confirmed forward, kept separately for each machine, project, repository and task.
- A machine shows how each taken repository stands with central and requires a separate decision to give it back while any work is ahead, central has moved on, or its safety cannot be confirmed.
- Where a setting can come from a repository's own `porelo.yml`, the window names it beside `project.yml`: an image setting's source, what a project may reach and what one repository adds to it or takes away, the credentials a start is given, and Default on another machine.
- Adding, changing or removing a project's repository, changing its review policy and filling a project from a checkout no longer sign a change: Porelo changes no project file that exists, so the dialog shows the entry it says to write, the file it goes in, and a button to copy it, and a project admin commits it.
- The waits-on-you note under *Running* shows a question's time left, updates while it counts down, and says when time is up or the machine gives no deadline.
- Taking Porelo off a machine says what the machine says stays on it, such as the firewall and the command that takes it off, whole and copyable.
- *Work* keeps only the *List*/*Running* switch at its top: *New work* stands in the card's title row, and its search opens from a magnifier, as on the other pages. *Needs you* has no title or rule of its own. A row of work says its state in a few words, with the sentence when opened.
- Rows of a list stand on white in the light theme, under a paler head. The *Follow* switch is smaller, a terminal's text stands further from its edges, and only `✻ Finished` is green among an agent's star lines.
- *My projects* lists only the organization's projects the person holds a role in, and the side bar counts the same; *Default* and a project a start in a checkout copied stand under *All projects on your machines*.
- The page of every project on your machines is titled *Projects on my machines* beside an organization, and its back link says *My projects*.
- Preparing a host asks in plain words whether it has a forge of its own and whether it runs VMs in its jobs, says what each costs, and installs what was chosen; a CPU that cannot run VMs says so before anything is installed.
- Every page has an `i` beside its title that opens its explanation, which stands open only the first time the page is opened; *Organization*'s head is one line, with a warning in it where there is one.
- A terminal stays dark in the light theme, as in a console, and answers a program asking for its colours; the tab's head and the page around it follow the theme.
- An opened row in *Work* shows only the work's status and its way on: the block of the terminal's last lines is gone, as *Running* has them.
- Work starts in the *Default* project again. A start on this computer asks for no certificate, as the command line does, and on a host the person's agent certifies a task of no project with the first key it holds.
- A grey button says why in words, with no hover: a row's button on the line under its title, *Push approved main* and *Connect* in a row of *My projects*, *Start again* under it, *Join* and *New password* in the messages dialog.
- Work with no terminal open says so, rather than that its session ended: a machine says the same of one never opened. A row waiting on a person says that first. A terminal the machine refused keeps what it said, whatever a later look finds.
- What a machine can run is no longer kept from the look before: a check that fails says so, and a late answer from a machine left behind is dropped.
- A machine first gone to takes the page only when it lacks something, so a click on a row of its work opens the row. Asking what it can run stays one action away.
- The bottom line counts *Actions*: what was asked here, so that "0 running" does not read as a claim about running work.
- A start this computer would not certify says that no agent ran. Any other start that ended says its code, without naming an agent that may never have run.
- Creating a Porelo organization can ask first what that needs at the address, and says each need with what to do.
- A grey command on a list's head says why under the head, not only behind a hover. Creating a Porelo organization at an https address says, before it is filed, that no machine can follow it.
- The side bar and its pages say *My projects*, *My machines* and *Central forges*, and each number counts that page's rows. Creating a Porelo organization lists its forge under *Central forges*, asking for nothing.
- A project with no Git repository yet says so on its row under *Organization*, with *Create the project's Git repository* for its Project Admin and a row under *Needs you*, and it stands under *Projects* only once it exists. Whoever names themselves as Project Admin creates it in the same step. The window asks `porelo project create-repository` rather than `project open`.
- *Prepare a machine* checks the machine first, where the collection carried with it holds a check: *Check this machine* lists every finding at once with what was found, what was asked and what to do, and changes nothing there. *Prepare the machine* is offered only once it passes, a changed choice, address or key runs it again, and a check that gave no answer offers nothing. `porelo-host check` does the same on the command line.
- A machine waiting for its first token has a row under *Needs you* for its Machine Admin, leading to its page, in place of one saying it cannot be reached.
- A repository with no central address says so on its project's page, because a machine takes nothing from it, and its Project Admin can name one from its menu.
- The window says *Porelo organization* wherever a forge's organization could be meant too, and the help says what it is: it lives in a repository inside the GitHub organization, or your forge's. The navigation item stays *Organization*.
- A foldable list with nothing in it starts folded and folds when emptied, and opens with its first row, so a page shows what holds something; a fold you chose stays, and the actions on a list's head stay usable.
- The project every machine has is named *Default* everywhere, where the window said "without a project"; a project in the organization may not be named so.
- *Prepare the machine* offers only the listed machines of which you are a Machine Admin, names the command to compare a host key with, and asks for the key again before it starts: one changed since it was compared starts nothing. A refused key says what happened and offers to enter another.
- *Prepare a machine* says what it waits for beside its button, and a login that answers and exits non-zero shows its words and its code. A machine whose root is still closed names the command to run.
- *Connect* on a machine waiting for its first token names that step and leads to it, and the row and the machine's page say one thing. A connection the machine closes before login says to wait a minute.
- A repository added before a project has a machine is filed with its central address, so a machine takes it when it comes.
- *Work* is one list, *All work*, with a search over name, project and machine and a sort, starting by state; the machine and project filters and the groups are gone. A row unfolds to its repository, way of working, start, tokens used, commits at the gate and last lines, leads on from there, and decides nothing.
- *Work* > *Running* has a tab per running agent and is the one place terminals are: Ctrl+PgUp and Ctrl+PgDn go to the next agent, leaving a tab or the page leaves its session while the agent runs on, and coming back shows the same tab. An unattended agent shows its log there, marked with headings, errors and results, with a *Follow* switch.
- A running task whose terminal has ended says so in its tab and its row and offers *Open a new terminal*, or *Read its log* where none can be opened, in place of a black bar.
- Consoles of work follow the window's light or dark.
- *Needs you* stands its rows in cards, *Decide soon* and *Reviews* first, and counts every row, work at the gate too: its header and the rail's badge say one number.
- Work that ended with a failure, or left files that never reached the gate, is a row of *Needs you* until its log is opened or it is put away; a question's row also offers *See its terminal*.
- What came of an answered question goes under *Recently resolved* with its words and no longer counts in *Needs you*. A question that ran out with nobody answering counts until you say you have seen it, past a restart.
- *Put it on a machine…* follows the machine in one dialog: it connects, offers the token if the machine waits for one, and says when the project is carried or why not. The token this computer keeps goes to the machine after your word, on standard input, with no terminal, and a press that gives none says why beside the button.
- Work started from the window on a host starts: what the host asks to certify is checked here and signed by your agent on this computer, which never leaves it. A key missing from the agent is named by its fingerprint at the start. A certified task can be certified for another week from its menu, and says so within a day of its certificate's end.
- A machine's *Start work* names the project it carries and starts there, asks which among several, and says why beside the button when it cannot; a project the machine carries is taken at a person's first start.
- A project on a machine's page says it is being put on, and a project the machine refused or carries with a reason says why, in place of the host's bare word.
- A project or repository on a machine names that machine's own forge for its tasks, by the port on the machine's card.
- A project's page shows the review policy Porelo names for the project and for each of its repositories.
- A machine's row under *Organization* offers taking Porelo off to its admin on any computer, going by the organization's card,
  and says what is missing where it cannot. The dialog names the projects still on the machine and what is safe.
- A project and a repository of one name are refused here, with another name offered.
- A person the organization names as neither admin of a machine is told so instead of being offered taking it down, and a
  machine's refusal of their key reads as that.
- An answer that names the Organization Admins in any other form than a list cannot be said, and no longer reads as the owners' rule.
- *Make my card…* proposes public identity values and their sources, asks only unresolved questions, and offers *Sign* or manual entry.
- Cards due for renewal show a warning and *Renew my card* on the card and Organization pages, with the same operation kept for a retry.
- Opening a project asks whether you work alone; review can be required or made optional from its Project Admin's menu.
- Organization and Project Admins can preview a checkout's proposed settings and warnings, then sign it into a project.
- Organization creation and project opening have a missing forge token stored in the local vault
  by the forge's sign-in or at Porelo's own prompt, and offer vault opening first. Unknown forge SSH
  keys can be compared and trusted in the window. Machine preparation fetches a host key for explicit comparison and
  offers only the card's selected agent key over SSH, avoiding the server's authentication attempt limit.
- *Set up a machine…* follows the organization: an Organization Admin or a Machine Admin sees it, as does a person with no
  organization yet, and `--roles` is gone. The dialog no longer asks the collection, which the build knows.
- *Create another Porelo organization…* stands beside *Choose another Porelo organization…*, and says the first stays on its forge.
- Interface wording uses machines and named admin roles, and explains SSH connections in plain words.
- Project rows offer a direct connection to their machine and say where to work; the machines link includes all projects.
- Machine setup explains which forge token it needs, its one-time use, required repository rights, and that it is not kept.
- Clearer words: a command's refusal in a terminal, a file in the way at *Connect*, a wrong *SSH host key* paste, a busy
  port held by another window, why *Connect* stopped, a project on a host with no address, and no `--id` in a refusal. A
  refusal below the fold of the host dialog scrolls into view, and the lost-key plan offers only its own *Cancel*.
- A central forge off ssh port 22 is found in `known_hosts` under the name ssh writes for it, so its key reaches the host.
- The dialog asking for an organization's address says that an organization lives on a forge outside every host.
- The organization's pages show a mark while a change is being asked for; a refusal in a dialog goes once what it answered
  is changed; *the organization has moved on* says what to do next; and the list under *Projects* and a person's row say
  *developer*, as the project's own page does. A terminal no longer leaves Core's JSON answer on the screen after a
  backup key or a host's token went well.

- *Prepare a server…* is judged on the organization: who may is read from `porelo org --json` for that very host,
  again before anything happens, and a `stale` answer prepares nothing. `up` takes a machine file whose `organization`
  part holds the settings, the central forge's own keys from the person's `known_hosts` and a pin of every admin key,
  backup keys included; no forge key or a row with no key stops before a server is touched. A host's real address, port,
  key and services go on its card with `porelo org host change`, and an `up` that stops or a card refused leaves
  the server as it is and says so. It takes the key on the accepted card, not the login alone, and hands the pin of that
  moment to a setup taken up again; a forge key your `known_hosts` revokes, by wildcard too, stops it. A host admin
  whose card is not trusted yet stops it by name, until it is asked again. A first card with a new key says before it starts that the key must
  reach the forge first, and that the first run makes no card.

- `porelo-host up` of a server refuses without `--machine-file`, and places that file for root alone, checked by its
  digest, before the host is set up. A host that names no forge now completes; the service ports it reports are kept
  apart from the person's local forwards.

- A test instance takes the central token a terminal hands to a host from `PORELO_CENTRAL_TOKEN`, asking nothing.

- A host's page shows a host admin what the host's last fetch refused, in the host's words, to judge: it stays on what
  it took before, and that can be a removal or a commit nobody allowed.

### Removed

- The option *New machines run work as: …* is gone: *Add a machine…* asks for the login on the machine and names the account Porelo is set up for before it starts.
- Porelo rents no server any more: a server is rented outside of Porelo, and given by its address and SSH host key. *Return this rental…* is gone, and so are `porelo-host`'s `--scaleway-project`, `--project`, `--account`, `--zone`, `--offer`, `--rental-tag` and `--give-back-anyway`, its verb `find` and its `key set` and `key check`. A provider's key kept in the system's secret store by an earlier version is no longer used: remove it there. A server set up earlier as a rental is no longer listed.
- *Give it back anyway* and *Go on without a backup* are gone. Where Porelo cannot be taken off a machine safely, or taking it off failed, *Remove it from the lists only* takes the machine off your list and the organization's, runs nothing on it, and says that Porelo, the accounts and all work stay there; the window said before that Porelo was taken off.
- A project has no room of its own any more: *Messages and the project’s room*, *Open its project’s room*, the button on the project's page and the *Messages* dialog with its members and new passwords are gone, as is the note that work of one project on two machines cannot talk. *Needs you* says *Chat paused* once for each machine, where its vault is locked and work there has a conversation, and offers no removal of a project there any more.
- *Continue this work with a new prompt* is gone, as it made a new task instead of going on with the one chosen: write to the agent of a finished run and start it again. With it goes *Make the checkout anew*.
- Saved jobs are gone: *More options* no longer offers *Keep it to start again*, a project's page lists no *Saved jobs*, and neither the finder nor a menu runs one. Those an earlier version kept in the window's settings, their prompts included, are no longer read and leave the file the next time the window saves a setting.
- A building block no longer starts, stops or reports tasks through the window, reads no task's result, offers no sign-in, and runs no program or terminal on this computer of its own: the planner starts and follows its tasks through Porelo itself, and a block opens a task's page or terminal only on a press. `run` and `terminal` on this computer stay on Linux; on Windows a block's `run` and `terminal` wait for the WSL machine, which is not offered yet.
- *Push the approved main…* and *Take the central state…*, the terminal transfer through the secrets file and the host's old push program, are gone from the project menu and the organization's project rows: *Bring it to central…* on the project's page on its host replaces them.
- The interface's own organization checkout and its reads: the repository setting, the private checkout, the bundle
  and access contracts behind them, the host's former signed publication and its returned-host memory. The
  `--roles project-admin` role is gone: a project admin is whoever the organization says.

### Fixed

- *This machine*, saved at a socket that has since moved, is listed once at its socket now; it was listed twice and the side bar did not draw.
- Saving planning moves waits for the latest issue details when a save reply and watch update arrive together.

- Planning falls back to a live board after leaving a detail, keeps the last details after a failed refresh, and shows task-link refusal reasons and a watch retry in place.

- Planning details retain their source and board position, preserve successful reads when another part fails, and explain unavailable task links.

- Machine sections keep actions, vault reads, and overlays on their named machine when the current selection changes, release forgotten-machine observations, and safely cancel reads after a page closes.
- Machine navigation keeps connection and setup recovery actions, organization host management and card creation reachable, restores only valid saved places, and keeps tools and unread counts tied to the machine shown.
- *Take Porelo off this machine…* removes the machine from the organization's list once it is confirmed down, as its question says; where the organization refuses, the dialog says so and the row keeps *Remove the machine…*.
- *Set up a machine* is one dialog again, not a card floating in a larger empty frame.
- A machine's row stops saying it waits for a first token once the machine took the token, without *Refresh*.
- The fetch line on a gate review, for a machine reached through this window's own ssh config, carries that config (`GIT_SSH_COMMAND='ssh -F …'`), so it runs as shown in your own shell; a forward says the branch the machine confirmed, and its pull request where one was opened.
- The token a machine declares for the organization's repository is found again when Porelo answers its address as `host:path` without a user, as it now does.
- *Give it my token…* on a machine's page offers the token this machine's vault declares for the Porelo organization's forge, named by its declaration, and has Porelo hand it to the machine; the window never reads it. *Give another…* keeps the other ways. Needs a porelo with `org host refresh`.
- A project file naming each repository's forge as `central:` is read so, and one still naming `upstream:` as before.
- *Start work* restricts its choice to the machine's repositories however it is opened (from a project, a job or the command bar), never shows a repository it no longer offers, chooses the only one left, and says when the machine could not be asked.
- *Fetch now* tells the fetch's own answer, including a project that waits for a token; the page is busy while a token is given; the folded repositories not on a machine follow the ones that are, and only for a carried project.
- Forwarding or dropping a push no longer leaves an empty pane when other repositories of the project could not be read, and a repository named like a word of git's message groups with the others refused for the same reason.
- *Central forges* reads the machine's vault when it opens, so the forges the machine holds are listed before any machine page was visited.
- A refusal to put a project on a machine or take it off, asked from the project's page, stands on that page.
- A double click in a task terminal releases the button it pressed, so the next drag starts where it was pressed.
- Work started by hand opens on its new terminal without opening the one left meanwhile again, or showing it ended for a moment.
- *Start work* on an organization's machine offers only the repositories it has taken, saying under the choice why the others are not offered, such as that they name no central address; where the machine cannot be asked, it says so and offers every one.
- A carried project on a machine's page names the repositories on the machine first, and gathers the others into one line per reason with how many, opened on demand to name them, where it said the same long reason once per repository.
- A choice from a list of more than eight, such as *Start work*'s repository or the machine or person a project or a role goes to, opens a small dialog whose field narrows the list as one types, and Enter takes the only one left; a short list stays a drop-down.
- *Waiting at the gate* says that it reads, and how many repositories, while it does; the repositories it could not read stand one line per reason, opened on demand, in a box a few lines high that scrolls, so the pushes that wait and their forward stay on screen below it.
- Work started with the agent or a shell lands on its tab with a new terminal open in it, as *Open a new terminal* does, rather than saying no terminal is open where the start's own one ended with it.
- A terminal clearing the start of a line, as tmux does before an indented line, clears the cell under the cursor too, so no character of an earlier line stays before the indented text.
- A plain drag in a task's terminal goes to tmux whole, its press, each move and its release, so tmux selects past the screen's edge instead of being left a press with no release; Shift+drag still selects in the window.
- Under a terminal the window no longer offers a link that still holds a variable or a template, such as `$VERSION` or `${…}`, nor lists one only the task reaches; a login's terminal still offers its own.
- A machine's page lists its projects once, the machine's own and the organization's, each saying where it comes from, with *Managing this machine* after the list, where two lists of projects stood with the managing between them.
- A machine's page that offers no *Start work* says what stands in its way, and an organization's machine says "This window reaches its Porelo" where it said only "Connected", which read as the connection work starts through.
- On a machine's page, *Start work*, *Fetch now*, *Connect*, *Disconnect* and *Give it my token…* show from the press to the answer that they work, with a small ring and what they wait for, send nothing on a second press, and say their answer under the button pressed, where a refusal used to stand at the page's head out of sight.
- A project being put on a machine says "Putting it on <machine>…", and one taken off "Taking it off <machine>…", where it said "Adding…" and "Removing…".
- Every list section on every page folds and unfolds and stays as it was left, the repositories and members of a project page and the projects and Machine Admins of a machine's page among them.
- A machine this computer is preparing says so on the organization's page and its own page - its state, since when, its address - and offers its protocol rather than a second start; a preparation's row shows a small mark of its state, under *My machines* too.
- *Prepare a server* shows the line to run before setup in its own box, in a console font, with a copy button, and says it runs on the server under the provider's first login, not on this computer; the same for the line shown again when a run stopped on it.
- On Windows the organization pages, identity and key recovery, a forge's key check, forge tokens in the vault and certifying a task again run Porelo's command line in the WSL distribution that is this computer, through `wsl.exe`, with Windows paths named as the distribution reaches them; before, each said Porelo's command line could not be started.
- On Windows *This computer* is the WSL distribution `wsl.exe` marks as the default, reached through `wsl.exe`, instead of an entry naming a Linux socket that Windows cannot open; one added by hand before is taken as it, and with none found it says how to add one.
- The mouse wheel scrolls a task's terminal on Linux again: it reached tmux as Shift+wheel, which tmux binds to nothing.
- What *Certify it for another week* says, that it worked or why not, stays on the line rather than giving way to *Refreshed*.
- *Start work in default* offers every repository default holds, and *Start work on it* beside the first one opens the dialog with it chosen.
- A machine that refuses connections is tried again after 30 seconds, then longer up to five minutes, not every two seconds, which kept sshd refusing the address; a machine back by itself may take that long to reconnect, and *Connect* still tries at once.
- A machine's row under *Organization* offers taking Porelo off once, not twice.
- A checkout's draft is read as Core answers it: a value with no line no longer makes the whole draft unreadable, and its
  lists read as words, not JSON. Two keys to choose from are offered as a choice.
- Rail *Refresh* rereads the page shown; a machine's *Fetch now* says what it does and when the machine last answered.
- A machine's read-only project list keeps projects being taken off visible, with any reason the machine holds them.
- A project's page says it is reading its address, repositories, and members while it waits.
- List changes close onto provisional rows with persistent refusals and retry menus; other changes show progress, through the reads afterward.
- A machine row keeps its connection refusal during automatic retries; the first attempt says *Connecting…*.
- Rail entries return to their first page. *Work* in the rail shows all work; links from detail pages keep their scope.
- *Prepare a server…* opens its one dialog at the click, which says it is reading and shows a refusal in place. A
  preparation says what it is doing and that it can take minutes, keeps *Close* usable, and continues with its machine
  row after the dialog closes. A row with no step has no trailing separator.
- The start form offers *The machine chooses* so a picked agent can be cleared, and shows that choice when no agent
  was picked.
- The status line counts running and finished operations separately, keeping the failed count visible.
- *Close Porelo?* says that listed work keeps running on its machine, including the local machine, and mentions server
  preparations only when there are any.

- *Replace a lost key…* reads Core's real plan and no longer sends an option `identity revoke` does not have: both
  stopped every replacement. It no longer tells the person to have their card revoked first, which leaves nothing to
  replace.
- *Change my key* and *Add me* send the key chosen; they sent the first of the list whatever the field showed.
  *Change my key* no longer offers the key the card already has.
- An organization owner can now accept a person's new card, *Accept a new card…*, seeing the key it names first. No
  page offered `org person replace`, so no lost key could be replaced.
- *Add an organization owner* offers only people who are not one. The last owner and the last host admin are offered
  no removal that can only fail. Owners and host admins with a backup key say so.
- The organization's explanation stays closed while the window is open, and the rail's *Projects* counts what its page
  lists.

- Typing fast into a terminal no longer sends letters twice over: a key pressed before the engine took the last reset
  sent everything so far again. Dead keys, such as a German keyboard's backtick, still compose. It takes a patched copy
  of `xterm` in `packages/xterm`, whose `PATCHED.md` says what differs.

- *Refresh* in the rail reads the organization again; it only forgot what it kept, so a change made elsewhere stayed
  unseen until a write was refused. A person's or project's count reads the same everywhere, admins included.

- *Prepare a server…* keeps its fields where they are as the words about the name change, with room for a floating
  label, and its list of steps stays at its newest unless the person scrolled up.

- A host nobody has connected to yet reads *Not connected yet* under *Needs you* and *Machines*, not *Not answering*.
  A refused connection says that a host makes the account only after reading the organization. Putting a project on a
  host says how the token is given: connect, then the host's page offers it.

- A person who starts work without picking an agent gets the one the machine chooses, as the command line chooses it, and
  the form says which it is and why; Claude Code is no longer filled in first. The picker puts agents found signed in
  first and marks each, and an agent that cannot say never reads as signed out. A sign-in the machine found but the vault
  lacks is offered for copying in a terminal there. Nothing starts while the machine's answer about the choice is still out.

- *Needs you* finds a message held for a person even when the machine's stream of events has ended or says nothing: the
  list is asked for when the page opens and at each refresh, and a stream that ended is listened to again.

- Taking Porelo off a server shows its membership holders before confirmation and purges only their named accounts
  before the down play. A failed purge keeps the server; a refused play reads the holders again for a new
  confirmation. With an unreadable status nothing is purged, and the ordinary take-down stays.

- A server can be given by host name or IPv6 address, as a host card allows, and not only by IPv4: *Prepare a server…*
  takes it, its pinned host key says it is that machine, the card keeps the address given, and it reads back after a
  restart. A server with no IPv4 default route still cannot be prepared, and a host vault at an IPv6 address or on
  another port is not opened from here; the interface says so.

- A project followed on a card host offers *Push the approved main…* and *Take the central state…* in its menu again;
  each runs in a terminal where the person types the secrets file's master password, and the central forge token goes
  from the file to the host's own command without passing through the interface. Without a secrets file both say to
  choose one first.

- The central push and pull send the token as the bare line the host's `porelo-host-push` reads, instead of a
  `forge-central-token <encoded>` line it took for the token. The terminal no longer shows the interface's own
  markers.

- A GitHub token named for a test instance is read for GitHub alone, never handed to another forge. A local
  command that does not read its input is still ended at its limit; a copy to a host whose ssh holds its output open
  answers, and an ended copy is asked to stop before it is killed. A key check, a token read or a registry call ended
  at its limit says so instead of staying "Checking…". A second push or pull of the same project waits for the first;
  a machine setup ended at its limit says so among its lines.

- A local command the interface runs (Porelo's command line, KeePassXC's, git) that gives no answer within five
  minutes is ended and refused with a sentence naming it and what to check, instead of leaving the window waiting
  without end; so is a copy to a host over ssh after five minutes, and a command on a machine being set up after
  twenty.

- Adding a developer, or letting one back in, is confirmed when the host's sync answers the change's access commit
  without naming the person as added, because an earlier sync of the same commit took them in already, as long as it
  neither refused nor dropped them; Retry no longer stays with "The host did not confirm this project membership
  change".

- A host card's ssh master left by an earlier run of the interface for the same login, such as before a restart, is
  ended when the host is raised again, also while its configuration file is there, instead of refusing the host with
  "an endpoint already exists and was left alone". A master configured for another login, another instance's live
  tunnel, and one a tunnel of this run holds are still left alone.

- A person change waiting for a registry read that does not end stops after 90 seconds with words and frees the
  project, keeping its receipt for Retry, instead of holding "An earlier change for this project has not ended yet"
  for good.

- A project's person change and the developers dialog read the registry again themselves where its last read failed
  or none was accepted, instead of telling the person to refresh it; the dialog shows "Reading the registry…" or
  "Reading the project from Core…" with a progress bar while it reads, and *Read again* where a read failed.

- Adding, locking or removing a project's developer while the interface reads the registry again (every minute by
  default) waits for that read to end instead of being refused with "Refresh the verified registry before changing
  this project", and the person picked in the developers dialog is no longer cleared while the read runs.

- A project's ⋮ offers *Project settings: Developers…* again, where a project admin adds, locks, lets back in and
  removes developers. It had been taken off the menus in favour of the registry's person lists, which offer no such
  change yet, so *Add a developer* was reachable nowhere.

- A project whose access file names its homeserver as a socket on its host (`unix:/run/porelo-matrix/client.sock`,
  behind the host's gate) can be joined again instead of showing "its homeserver is not an https base URL this
  interface reaches". The interface reaches such a homeserver through the host card's fixed Matrix port, never by that
  address; a relative socket path or one with `..` is still refused.

- Retry on a filed project registration whose project moved on since no longer stays refused with "The pending
  project selection differs from the verified state". While Core still names the person, with that key, as a signing
  project admin on that host, the host gets the project and access as they are now, and the registration is recorded
  at those commits; the filed commits are never sent again, so a host already running newer ones is not put back.

- A host tunnel's ssh master left running after its configuration was removed is ended when the host is raised
  again, with the endpoints it left, instead of refusing the host for good with "an endpoint already exists". A
  master whose configuration is there is still left alone.

- A host whose tunnel port is busy names the program and pid holding it, such as a tunnel started by hand, and how
  to end it, instead of only that the port is busy.

- A project under *Projects you may join* that Core refused says Core's reason, such as an access file that names
  no project repository, instead of only that its access file cannot be read.

- *Register the project* says what it does while it runs: checking the project with Core, opening the connection
  to the host, registering there. Before, it said only that a change for the project was still running.
  Each step ends with words once it takes longer than three minutes, and *Close* always works; what a step
  finishes is kept.

- *Register the project* and the other project access reads verify against the keys this computer pins, which
  Core's follow names by fingerprint: each key is taken from the registry card that holds it. Before, every read
  failed with "Core verification is incomplete or unsupported".

- *Follow a project by its address* takes the project's signers from the registry: the keys of the project
  admins it names for that project, from cards it trusts. Before, following by address was never possible.

- *Register the project* writes the first access file into an access repository that holds no commit yet,
  instead of refusing it, and takes that first commit only when it has no parent. A failed first filing can be
  retried, and adding a person before the project is registered is refused in words.

- Workspace commits and merges are pushed only when signed by the chosen key.

- A developer joins a project at one click from Core's verified admission, shown as "in project P on host X".
  The join asks Core again, follows with Core's signers through the host's tunnel, and saves only what
  the host confirmed. An access repository that cannot be read names who may grant it.

- A project change whose server was given back before it was recorded is forgotten, so Retry ends
  cleanly instead of repeating "The server was given back".

- Existing-server preparation runs the checked collection over pinned, agent-only SSH as root,
  retains callback refusal words, and saves the dialog's public settings for retry and card publication.
  Teardown excludes disk identities, checks given-host pins, and isolates concurrent pins. Malformed
  stops refuse completion, given-host login refusals stop immediately, duplicate names preserve recovery,
  and copy and command errors retain their cause.

- Host administration retains confirmed card and applied-revision state when replacing stale changes,
  preserves returned-host deletion during publication retries, and migrates older delivery records.
  Preparation reads SSH-only host results on private networks, carries optional forge job limits and
  local forward choices, shows root bootstrap instructions for a separate terminal, and refuses root stops.

- Project registration resolves receipts before checking a stale Machine. All filed access actions use
  their exact Core-authorized revision for publication and delivery; permanent refusals retain their
  reason and offer Discard, while temporary failures retain Retry.

- Project access adapts Core's person-based verification and idempotent access commands,
  initializes first registration, and rereads stale access without automatically retrying an edit.

- Project change receipts resolve uncertain filing by request ID, retain exact signed revisions,
  and offer scoped discard when superseded. Registration pins pending requests to the approved state,
  delivers again after confirmation, and permits newer access or identity revisions. Refusals name
  project admins for developers and host admins for missing host admission.

- Project access rejects stale memberships, wrong-project reads and unapproved-key unlocks,
  clears obsolete unsigned requests, and pins registration through its final authorization read.
  Registration retries retain local host recording and avoid duplicate signed changes; picker and
  command availability follows registry and mutation state, with explicit permitted contacts.

- Host administration recovers unpublished ready cards, changed selections and lost intake staging,
  delivers verified newer registry state without rolling back host access, and refuses unassigned hosts,
  purged memberships and refused-card unlocks. Confirmed returns retain visible deletion recovery,
  disable stale admin actions and permit name reuse after deletion; publication status tracks the host card.
- Host-card retries leave trial-only masters unretained, waiting drops finish old-master teardown
  before later probes start, and card registration keeps its fixed ports until explicit drop.
  Queued replacements read the current machine list when they run.

- Shared host-card trial cleanup preserves concurrent watchers, waits for teardown before reconnecting,
  and releases unused imported cards' service port reservations.
- Central transfers disable terminal echo before spawning the child and through SSH, forward only
  marked public output, and record submission only when SSH is about to start. Cancellation and
  failed local checks remain retryable once the source ends; deadlines kill the owned child and
  drain buffered output before release. Pending sources block replay and reconciliation, including
  before a late submission notification. Transfers explicitly enforce pinned,
  noninteractive SSH. Stored central review commands retain current refusals, disposed review
  controllers cannot act, programming errors in reads propagate, and overlapping backup syncs
  preserve each result without changing the open listing's state.

- Explicit central transfers read the local secrets file only in the terminal and send the agreed
  encoded stdin line. Local refusals remain retryable, while lost results and Dart errors block
  replay until reconciliation. Early SSH pipe closure preserves host refusals, CRLF echoes are
  redacted, and joined-host refreshes require an explicit target kind. Central review commands
  recheck availability and notify menus when writes settle.

- Host-card tunnels reject aliases to the local signing agent and unsafe stored config paths, keep
  ownership and port reservations separate across hosts and trials, and complete shutdown after
  socket races or failed starts. Scoped IPv6 addresses retain their literal zone, and reached hosts
  keep daemon failures separate from key availability.
- Host account commands enforce the card pin even outside its SSH alias. Teardown keeps the provider's
  pinned endpoint and requested login.
- Provider terminals refuse unreachable accounts and use the desktop's OpenSSH.

- One-click SSH uses the host configuration without an empty identity.
- Supported provider sign-ins retain their terminal flow. Following can resolve verified project-admin
  signers after edits and discards stale answers; project take-off explains its pending registry support.

### Removed

- The registry's pages: its section on a forge's page with *Refresh*, *File my card*, *Choose another registry…* and
  *Create the registry…*, the admission rows on Projects and Machines, the persons on a machine's and a project's page,
  and *Take this project off the server*. The organization's, project's and host's pages do what they did; taking a
  project off its host is on the host's page.
- *Replacing another person's key in a list* (`owners.yml`, a host's or a project's access file) and the project scope of
  a backup key are gone with the commands behind them; so are `identity publish`, `identity status` and filing a card
  from *My key and card…*. A change whose answer was lost is asked again under the same ID.
- *Follow a project*, by hand and from *Needs you*, *Check it now*, and making a project from a repository on a machine:
  a project comes from the organization. *Stop following* is now *Remove this project*, offered only for a project
  registered on this machine alone; a project's forge is found by the address Porelo answers for it.

- *Register the project*, *Add a developer* and the *Project settings: Developers…* dialog with it: a project is
  added on the organization's page and a person on the project's page.
- A project's *Join*: a person who belongs to a project finds it ready on a connected host.
- Retired VPN and local trust installers, host-secret stops, copied laptop keys, project-key setup inputs,
  and the associated walks. Signed-state setup and joining require the served replacement adapters.

### Added

- A change of key left pending can be gone on with after a restart, where it is listed: *Try again* asks under its own
  ID and for the key Porelo names for it, and makes no second key; *Use another key…* starts again with a key of your
  agent or a new one, under a new ID. A change that has reached the organization says so in Porelo's words and offers
  neither again. A pending change with no key named offers no *Try again*, and says so. A
  pending rotation does not hold up replacing a lost key, which replaces it.

- Replacing a lost key shows your new card, with the plan's words, and offers to copy or save it. Nothing is filed
  and nothing here accepts it: you hand it to an organization owner outside Porelo. An answer with no card says so.

- *Store its token in this machine's vault…* on a forge's row or page, under *Forges*, opens a terminal on the selected
  machine for `porelo vault put git.token.<host>`, for opening a project and for Git transfers. The token is typed in
  that terminal and never in a form of the interface. It says why when the machine does not answer, or when the
  forge's address is no plain host name.

- *Replace a lost key…* stands in your own row under *People* on the Organization page, shows what it does first, and
  can use your backup key for a place you hold; *Make a backup key…* stands in your row under *Organization owners* and
  on a host's page for its admin. Each runs in a terminal, so its passphrase stays there.

- *Organization* in the rail: what the organization is and where it is kept, its people, projects, hosts and owners,
  each with the actions of the person's own roles in its row, and *Add me*, *Add a project* and *Add a host*.
- Saved settings from before the organization model are put aside as `frontend.json.dropped`, not migrated, and the
  interface says so once, in one sentence. Secrets in the system store and a person's secrets file are not touched.
- The organization's page says when what it shows is the last state read, and what the store warns of. *Add me* asks
  for the login, name and email of the card.
- A computer reading no organization offers *Choose the Porelo organization…*, *Create the Porelo organization…*, which fills an empty
  repository the person made on their forge, and *Make my card…*, which creating one needs. A host's service can be
  taken off its card by emptying its port.
- A connected host admin reads on the host's page what the host itself says: how far each project has come, why one
  is held, and "locked, account deleted on <day>", with no action beside it. When something waits for their central
  token, *Give it the token…* feeds it in a terminal; putting a project on asks the host to fetch at once.
- *Machines*, where this computer reads an organization, lists the hosts carrying one's projects with one *Connect* each;
  a host's page holds the projects it carries, its host admins, *Refresh* and one's own connection.
- *Projects* says when a person is locked in a project, and lists a project of this computer alone beside the
  organization's.
- *Projects*, where this computer reads an organization, lists a person's own projects with the host carrying each; a
  project's page holds its repositories and members, changed by its project admins and read by its members, and opens
  the project on its host, where work starts.

- Project registration and person management use verified registry admission, project-scoped card eligibility,
  and active admin signers. Signed access changes retain durable publication and delivery receipts across
  restarts; add, remove, lock and let-back-in require exact host revision and membership confirmation.
  The registry picker and project commands use injectable Core and host adapters until their contracts are served.
- Host administration has registry-backed app operations for trusted-person admission, host-scoped locking,
  readmission and separately confirmed account deletion. Checked SSH completion cards and confirmed provider
  returns retain publication recovery independently; registry delivery resumes the same signed revision and
  requires the intended host, revision and membership result before confirming it. Signing and host intake
  remain injectable until their implementations are available.
- App-level central push, pull, pull-request and review actions capture the person's selection,
  refuse duplicate or uncertain writes, and use explicit vault and forge adapter boundaries.
  Host-card commands use the owned SSH connection and redact echoed stdin credentials. Joined-host
  refresh and backup checks require a host-only forge adapter instead of reaching central upstream.

- The organisation's registry repository is kept as one credential-free address and fetched into a private
  checkout with the person's own Git access, never prompting. Core's registry read of it is the one source
  for persons, hosts, admins and projects; a refused fetch, an incomplete answer or a refused commit keeps
  the last accepted state and says why, and a refused card can never be picked for a change.
- Verified host cards can publish pinned public-only SSH configurations and share one supervised
  connection for fixed forge, Git-over-HTTP, Matrix and daemon forwards. Port conflicts are refused,
  agent forwarding is disabled, and host transport state is separate from daemon and vault readiness.

- Project admins can bring from a machine with no local host record using their copied host keys and
  assigned VPN address. The bring fetches the CA through pinned own-account SSH over the VPN, refuses
  a fingerprint mismatch before installing trust or recording the host, and shares VPN setup with joins.
  Bring and join share the lasting forge password terminal: after checking the VPN and CA, the person's
  pinned SSH connection feeds the password only on standard input to the host's own-account helper,
  before the bring publishes access or uploads setup. A refused password step stops the bring.

- Project admins can maintain developers and their public laptop keys in project settings. Changes preserve
  access-file comments, use the person's configured Git signing and credentials, and apply through the admin's
  host sync. GitHub access uses read-only collaborator invitations and revocation; host and forge answers stay
  separate, with partial failures available to retry.

- Developers can copy this laptop's host-specific public keys and join a project from its verified signed access
  file. The join uses its listed VPN address, checks the access file's CA SHA-256 before local setup, pins the host's
  SSH key, and uploads both bundles for an own-account join and secrets stop. Private keys stay in the system
  secret store, and a confirmed join retains the access commit for the next verification.

- Project admins can bring a followed project onto a prepared server through their own pinned SSH account,
  without host-admin setup. Private access settings preserve YAML comments, use the person's configured
  Git signing and credentials, and are pushed before both bundles are uploaded. Migration URLs are checked before
  upload. Matrix access uses the fixed room alias, the host-local admission token path, and this host's retained
  CA checked against its fingerprint, with no other Matrix keys. The bring makes the room and shows its final
  output. Public host values, an own account, and an identity file suffice without a watched machine; the
  supplied SSH key is pinned for this host before private access changes. Interrupted brings preserve clean
  checkouts, avoid repeated access pushes, and show existing-folder refusals. Host admins can take the project
  off through its recorded host, preserving local and remote refusals and clearing the association only after
  confirmation, with following left for a separate decision.

- The host's stop is fed by act: the host admin's root stop takes only the VPN key and the forge's certificate,
  a bring's or a join's runs in the person's own account with no `sudo`, and their setup files go into the
  person's own home on the host, theirs alone.

- The secrets file keeps a host's entries under `hosts/<host>/` and a project's under `projects/<project>/`;
  entries kept by an earlier version move there once, in the person's own terminal, and none is lost.

- Host VPNs keep separate network numbers, interfaces, names, and CA files, so several can stay up together.
  A network already held by another host is refused before sudo, naming both hosts. Older setup records migrate
  to host keys and retain support for taking down the original WireGuard interface.

- Startup roles select which commands the interface offers. Ordinary work is always available;
  `--roles host-admin,project-admin` also shows server administration and project placement.
  Unknown roles are refused before the window opens.

### Fixed

- Registry changes refuse missing selections and unpublished checkout work, publish only Core's filed
  commit, and retain publication failures. Registry reads apply Core's latest verified state beside a
  refused commit, preserve first-commit and malformed-card refusals, and name owners for hosts without
  admins. Git disables credential prompts and incomplete initial checkouts can be retried.
- Covered item pages and section-only navigation no longer supply registry actions. Finder choices
  open and select the captured item through its row navigation, preserve watched SSH settings, and
  wait for its page before acting. Registry identity compares machine name and socket path.
- Registry refusals use only contacts verified for the operation. The finder exposes registry actions
  on unwatched machines and unfollowed projects, including pages opened without an explicit admission.
  Choosing a registry action opens its captured item's page and runs it there with its own permissions.
- Project shortcuts and finder commands refuse stale item selections. Default project pages retain
  repository management, and prepared machines without registry state retain project placement commands.
  Forge repository menus retain repository removal and trusted-machine tools; renaming keeps the chosen
  authentication method.
- Registry menus hide operations outside the person's role and name the responsible contacts with their
  supplied email. Saved jobs have a collapsible filter and working finder menus; project rows show tunnel state.

- Project joins supply an explicit local Ansible inventory and disable its localhost warning while retaining
  real warnings and failures in the join log.
- VPN setup makes Firefox's policy folders readable under a private umask, repairs existing restricted
  folders, and refuses linked folders or folders another account owns before copying the CA. Existing
  CA copies must be regular files owned by root and readable by Firefox; only owned regular CA files
  enter the policy. VPN take-down preserves unmanaged policies without preparing Firefox folders.
- Pasted public host keys accept extra blanks and refusals identify the malformed field and its required form.
- Bring and join retries replace only their own completed setup uploads and preserve foreign files and links;
  foreign-upload cleanup checks the staging directory and its ancestors before removing it.
- New lasting forge passwords are confirmed, checked for the minimum length, and saved only after the host accepts
  them. A refused kept password can be replaced without losing the old entry before acceptance.
- Server setup installs the checked host collection for every account with root-only writes, checks its parent
  is a plain root-owned directory, and makes that parent readable by all. Own-account bring and join refuse
  every listed collection outside the host's installation, regardless of listing order.

- Own-account setup keeps each project's `machine.yml`, `project.bundle`, and `access.bundle` in its own
  `porelo-host/setup/<project>/` in the account's data folder. Its machine file names `access.bundle` relatively
  and the project bundle by its absolute path; root and combined setup retain their existing layout.
- Own-account setup refuses root logins, linked home directories, existing setup files, and upload data for the
  wrong act; failed uploads preserve setup material they did not create.
- Own-account uploads validate the home itself, copy to its absolute path, and reserve, recheck, install, and
  verify setup in one SSH session. Scripts run through the account's contracted Bash login shell, whose startup
  files and environment are trusted. The home reply refuses startup output before
  reservation; ambiguous later replies remove only empty reservations and preserve populated directories.
  An absent placement directory needs no cleanup.
- Own-account paths share one project-name check, and publishing refuses an invalid name before touching a bundle.
  Upload staging uses a reserved leading-hyphen name, so it cannot collide with any project's setup directory.
  Bundle homes and URLs must already be normalized absolute paths with a nonempty home prefix.
- Own-account stops require the complete pinned SSH option sequence built by the interface, with no duplicates.
- The secrets step shows readiness only while its opened file, server name, and vault-entry files still match and
  no key remains on the old drive. Legacy links and directories reach the migration refusal before any write.
  Late terminal answers cannot change settings or keys for edited inputs; selecting text preserves a refusal.
  Input identity uses names and paths without probing files; a file changed during opening produces a visible refusal.
- Project removal requires `shared/forge-central-token` before starting SSH. A missing entry refuses locally
  and names how to add it in KeePassXC; take-off has no verified repository list to exempt repository-less projects.
- Recovery actions in Machines use the desktop terminal opener for local VPN cleanup.
- Server-only preparation keeps project secrets and this account's homeserver private; migrated CAs refuse
  signing outside their permitted network, and forge password terminals hide input before starting SSH.
- Stored project-mode server identities remain usable, conflicting migrations preserve their records,
  and migrated machine references keep their host actions available.
- VPN cleanup removes persistent names and trust after reboot, recreated hosts replace their old addresses,
  and Firefox's managed trust policy follows the installed host certificates.
- Each host keeps its own forge and homeserver CA, constrained to its name and VPN network. Certificate setup
  accepts exactly two verified requests and sends both service certificates followed by that host's CA.
- A task's terminal says above its screen when the task was started, and its tile says *started HH:MM*, so what its
  agent still shows from before a stop and a start is not read as its state now.
- Shift+drag selects text in a task's terminal while tmux or the agent in it takes the mouse, without reaching the
  program, and the hint below the terminal says so; what a program copies itself (OSC 52, as tmux's copy mode sends
  it) reaches this computer's clipboard, while a request to read the clipboard is never answered.
- A link a task's program prints to an address only its container reaches (`host.containers.internal`, a loopback
  address, a name without a dot) is shown below its terminal as only reachable inside the task, not as a button to
  the browser.
- Install Tresorit for a work user shows its phase and how far it is: fetching and sending the installer in MB of
  their total, then checking its signature and installing it, and a failure names its phase; Running Porelo's setup
  script as root shows the script's last line.
- While a ready server's setup runs again, its row in Machines says Setting up again (or Needs you at a stop) with the
  protocol's step and time left and opens the protocol; taking it down, forgetting it, putting the project on a server
  and running the setup again are unavailable meanwhile, each saying why.
- Take this server down is a tile among the other tiles of a server's page, its label and mark in red, instead of a
  small text button below them; its confirmation is as before.
- The dialog Your homeserver for this server gives the one command that adds this computer's hosts line, in a box
  with a copy button, to run as it is in a terminal of your own; it adds the line only where it is missing.
- A refused passphrase in the vault's unlock terminal, or a mistyped master password of the secrets file, is asked
  again in the same terminal, three attempts at most, instead of ending it at the first refusal.
- Unlocking the vault of a server set up here asks the master password of the secrets file once, in its terminal, and feeds
  the vault passphrase its setup kept there to the server's `porelo vault unlock --passphrase-stdin`; nobody copies it
  by hand. Such a server's vault is no longer offered to be made here: its setup makes it, from the file.
- Putting a project on a server checks first that KeePassXC's command line is installed: without it the
  command says so with the line that installs it, the secrets step shows that line once with an error
  mark and a copy button, and its button says Make it now (try again) and looks again on each press.
- A server's row in Machines no longer lists why a greyed button cannot be pressed below its buttons; the button's
  tooltip says it.
- A server's protocol shows its current attempt, and earlier attempts are chosen in a list above it, one at a time,
  instead of stacked below a protocol that scrolls them away while it grows.
- Bringing a server's VPN up is refused before sudo, with how to start the interface outside it, where the
  interface runs confined by a snap (as under `flutter run` of the flutter snap), in which wg-quick cannot run. Where
  the VPN step fails, its line, with wg-quick's own last words, is kept in the server's protocol.
- A guided walk's panel, detached into its own window, starts that window once at a time, ends it with
  the interface, and stays beside the interface saying so when the window does not answer; its field
  to write in keeps four lines however long a step is (guided_walk 0.3.0).
- Start an agent for each repository no longer offers an agent a second time in the first seconds after
  its start, while the machine lists the task before it says its agent.
- Giving a server back takes down this computer's VPN on Linux before showing Done. Cancelling keeps
  a Take the VPN down action in Needs you until the tunnel is gone. Other platforms finish without
  opening a local VPN terminal or keeping a VPN cleanup action.
- Interrupted server setups keep their recorded steps and messages across restarts until the server
  is given back, with Go on for an interruption and Try again for a failed attempt.

- Each server offers one VPN action that follows the local tunnel state, and skips the sudo
  password prompt when the requested state already holds.
- Interrupted server setups appear in Needs you with Go on. Closing stops setup that has not reached the server,
  keeps later setup running, and finds it again when the interface reopens.
- Host setup and teardown hold one project lock across processes, refuse overlapping commands,
  and show lock contention separately from a host login stop.
- Navigation counts match their lists, including servers still being prepared, every open Needs you
  row, and work matching the selected filters.
- Bringing up the VPN leaves its tunnel unmanaged by NetworkManager, preventing desktop
  connection failure notifications when the tunnel is renewed or taken down.
- Server preparations survive restarting the interface with recovery actions in Machines.
- A server's menu offers Save the VPN connection… after closing its setup dialog or restarting
  the app, using public tunnel settings kept when the host becomes Ready. Saving again keeps the
  newly chosen path and preserves the setup collection's verification digest.
- On Windows, Save the VPN connection… accepts a plain absolute Windows path instead of refusing
  every one.
- Each Choose… in the server setup dialog starts in the folder of the file or folder chosen before it.

### Changed

- *Remove this project* is offered only for a project on this computer. Removing a member or revoking a card says when
  it takes effect on a host: within five minutes, or at once on its *Refresh*.

- *Push the approved main…* and *Take the central state…* are for a person whom `porelo project list` gives a role in
  the project and does not list as locked, read again when either is chosen. While the role cannot be read both stay
  listed as unavailable with the reason.

- Machines, Projects, Forges, repository lists, saved jobs, and work use rows with visible menus. Item pages
  have independent collapsible filters, retain registry/host/project identity, and show confirmed host state
  separately from pending registry changes. Each machine always has Without a project. Central forges default
  to SSH identity, and choosing a token explicitly opens its terminal boundary.

- Taking a project off a prepared server opens the admin's terminal and pipes the central forge token from the
  secrets file to the host to protect the repositories' central copies; a missing entry refuses before SSH starts.


- Server setup checks the project's verified commit against the public key for signing commits on
  The drive, before anything is changed: a key that did not sign it is refused with both keys'
  fingerprints, and named as the server login key when the two key fields look swapped. The field
  opens on a key in the SSH folder that the project's machine already trusts, and checks a key as soon as
  it is chosen or typed, with a check mark or an error icon beside it.
- Server setup fills in your public ssh key from the private key's own `.pub` whenever there is
  one, also over a key kept from an earlier run, and refuses a public key of another pair at once.
- Server setup installs porelo-host's collection 0.5.12, which brings up the host's forge and gives
  each agent its own forge account and token, the person a forge login of their own, and each
  account's gate its token, with every repository's main protected and merged by fast-forward
  only. The forge's runner takes four jobs at once and keeps a cache between runs. The host
  mounts no drive, takes its secrets at the stop on standard input from the secrets file, reads
  its setup files from `/etc/porelo-host/setup/`, and gets its forge's certificate from the
  person's lasting CA. During the move the host's tasks reach the project's room on this computer, and
  the person's forge login is made on every host with a forge.
  The host follows the organization: who may do what comes from there.
- Creating an organization on a forge whose token is not where `credentials.yml` says now names the
  entry, its address and where the token should come from, says what to do, and offers to take it
  from the vault instead. A forge on its own port says which address needs a token of its own.
- Server setup shows one protocol with earlier attempts grouped below it, copies its public text
  in one click, and keeps the view and buttons still while you read earlier entries.
- Needs you keeps explanations and further actions in expandable rows; Recently resolved stays
  expandable without a header action. Problem notices use neutral backgrounds, reserving red
  backgrounds for review warnings and decisions that can discard work.
- Server actions appear in a spaced tile grid with distinct icons; Take this server down stands
  alone at the bottom as a red button.
- Projects, Forges, Machines, and Needs you use compact rows with separate buttons for the main
  action and expanding details; clicking a row opens its detail view.

- Server setup finishes with a checked local VPN, removes its temporary private key file, and
  offers recovery when the tunnel stops answering.
- Host setup stops open a small dialog and use the retrying host script, keep cancelled or
  failed stops, and show the terminal command only under Details.
- Unattended starts show the agent's state, last output and silence, with Leave and a reviewed restart when messages wait.
- A locked-vault row names whose vault it is and the projects it holds up with their last use,
  offers unlocking first and stopping to follow each project through its preview.
- A project's room is joined from its page, with lower-case chat names and numbered steps for
  Element, which opens without credentials in its address.
- Project actions, including Its work, are equal raised tiles with a teal icon and title; their
  explanation or the reason they are unavailable shows in a tooltip.
- Server setup writes the followed project’s verified bundle into the tresor folder and fills the
  public SSH key from the chosen private key.
- Server setup shows each step once in words with its local start time, duration, and overdue
  progress while estimating the steps still ahead.
- Giving a server back always asks for confirmation, names what is lost and kept, and uses a destructive button.
- Forge tokens are entered only in terminal prompts, kept on this computer for the forge API and
  in each machine's vault for git over https; setting up and clearing repositories no longer manages deploy keys.
- Server setup continues after its wizard closes, appears in Machines with progress and time
  estimates, asks under Needs you at a stop, and adds the ready server automatically on success.

- Server setup includes its verified collection, so release builds no longer ask for a setup file;
  debug builds can try a test collection with an explicit SHA-256.
- Needs you names each row’s machine and offers recovery there; resolved rows and read messages
  stay readable with disabled actions for a configurable time, one hour by default.

- Putting a project on a server asks one step at a time, keeps answers when going back, and
  reviews them before the start; missing files and a public ssh key chosen as the private one are
  refused in their own step. The local folder appears beside its picker and suggests an editable
  tresor name. Preparation refusals name the input and step, and corrected answers can be retried.
  The host walk uses invented SSH keys kept inside its walk folder.

### Added

- Prepare a server under Machines without creating a project or project account. Its public connection values
  can be copied for project admins; its menu registers and removes projects and admits, locks, or purges admins
  using checked public keys.

- A ready server offers Run its setup again in its menu in Machines: `porelo-host up` runs with the arguments
  and files of its setup, as a new attempt in its protocol, a stop in it is completed from Needs you, and the server
  stays in Machines meanwhile. While a setup of the project runs or waits, the action says why it is unavailable.
- A server that asks for its token for this computer's homeserver gets it at its stop: this computer lets the
  server into the project's conversation and sends the token on standard input, without a master password.
- A server set up from here runs a forge of its own: its first inventory says `porelo_host_forge: true`.
- During the move, once a server's VPN is up, this computer's own homeserver is published on its VPN address
  under `matrix.porelo.internal`, so the server's tasks reach the project's room here; it is closed again when the
  server is given back. Where `/etc/hosts` lacks `127.0.0.1 matrix.porelo.internal`, the line is shown to be added
  once by hand.
- A server's stop takes what it needs from the person's `secrets.kdbx`: its vault passphrase, its VPN key and the
  files of its vault entries go to the server on standard input after one master password, typed in the terminal on
  this computer. A setup that stops for the central forge's token, or a vault entry, waits under Needs you, gives it
  from the file and goes on. Files chosen for vault entries are kept in the secrets file instead of on the drive,
  and only the entries a server's setup names are sent to it.
- A server's forge gets its certificate at the stop: signed on this computer by one lasting CA, made once into the
  secrets file, whose key never leaves it. Bringing the VPN up then trusts that CA on this computer (the system
  store and Firefox's policy) and names the forge in `/etc/hosts`, each once; taking it down takes the name out.
  From 90 days before that CA ends, the VPN's start and the stop say so, and how the next stop makes a new one.
- The machine wizard has an optional step *Your own drive*: Tresorit's client installed in the work user's own
  account, from an installer the machine checks against its own signature under a pinned CA before any of it runs,
  signed in by Tresorit's own login in a terminal, and one tresor synced into that user's home.
- A server's setup mounts no drive: *Put this project on a server…* asks for no Tresorit folder or tresor, and
  `porelo-host up` takes no `--tresor`. A host key a drive folder chosen before still holds moves into the
  secrets file.
- On Windows, *Put this project on a server…* is unavailable with its reason until the interface brings
  KeePassXC there: a server's keys are kept in the secrets file, which it opens only on Linux so far.
- A server's `machine.yml` and the project's bundle are written into the interface's own configuration folder and
  uploaded over the server's own ssh into a place only root writes, checked there by their digests; the drive gets
  neither.

- Putting a project on a server keeps the server's VPN key and vault passphrase in the person's own `secrets.kdbx`,
  which KeePassXC opens too: a step names the file or where a new one is made, and setup opens it in a terminal on
  this computer with one master password. The key no longer lies on the drive; a key already there moves into the
  file. Nothing of the file passes through the interface but the key's public half.

- A project's menu offers Start an agent for each repository: a wizard starts, one after another, an
  attended task for each repository whose `project.yml` names an agent, with that agent and the name
  the machine gives it. Repositories can be left out, an agent with nothing to sign in with is signed
  in first, a running agent is not started twice, a stopped one continues, and a refused start keeps
  its answer while the others start. It stays unavailable against a Porelo that does not say which
  agent a repository names.

- Removing a member from a project's Messages dialog confirms the account, refreshes the room's
  members, and offers Join again after removing this computer's account. Kept accounts and
  transport refusals show the daemon's explanation.

- Project rooms list their accounts and remember your name per machine and project, with New password when
  you are already a member; each account shows why Remove is unavailable.

- Servers offer VPN up and down in a terminal on this computer, with an optional cleanup of the
  saved private-key file after connecting, and a route into the project's room with Matrix client guidance.

- Servers can be taken down from Machines using the last saved setup answers. Removing a server
  from the list warns that it keeps running and billing, and host setup restores its last answers.

- Project pages offer grouped action tiles and a visible Start work here button on each repository;
  starting from a row keeps that repository selected until Change chooses another.

- Task starts show the machine's steps, what they wait on, and the cause when a dependency fails,
  with the detailed output kept below. Older machines keep their existing start feedback.

- Host setup can keep a local Tresorit folder per project and prepare the signed machine file,
  optional vault key files and the host's WireGuard key there without replacing differing files.
  The person's separate WireGuard key stays in the system secret store; only its public half goes
  to setup, resume and teardown. Completed setup shows tunnel settings and offers an explicit
  wg-quick export, restricted to the user on Linux and Windows, to bring up with the person's own WireGuard.

- A completed host setup offers to add `<project> server` to the machines, replacing a host of
  that name. A completed teardown names the host it actually gave back and removes only machines
  matching its account and address; finding no host keeps the list and says so. Tasks use the
  ordinary machine start flow, including agent sign-in in a terminal and its browser reply forward.
  Setup requires a collection that separates bring-up from task start. The final `up` done line
  names the host's address, account and daemon socket, using the account's UID read over SSH.

- Windows reaches an existing machine through Windows OpenSSH with the keys in its agent,
  relaying the daemon’s bytes and showing ssh’s refusal without waiting for a passphrase.

- `porelo-host`, beside the interface in the deb, the rpm, the ZIP and the MSIX: `porelo-host up` and
  `down` put a project on a server and take it off again, with the playbook running on the host
  itself, so this computer needs only ssh. It works on a
  machine named by `--given`, and reports the collection's stops. Drive and vault answers reach
  a second `up` on its standard input; unsupported needs are shown without an automatic retry. A `down` whose copy fails
  says that Porelo is still on the host. Each step is one JSON line.
  In the interface, a project's *Put this project on a server…* runs it, shows each step as it
  comes and asks at its drive and vault stop, sending the answers to its standard input only.
- A start whose repository's upstream cannot be read says why before anything is made: a key the
  host refused, a repository not found, a host that did not answer, or another cause, with the
  command that fixes it to copy. A refused key can be fixed in a terminal on the machine, and every
  cause can be asked about again. A start refused for it says the same, from the dialog and from a
  task started again, and a start that goes on from the mirror keeps Porelo's warning in its words.
- A machine whose ssh login is refused when it is connected again says why in words on the machines
  page, as when it is added, with the key ssh would log in with where the SSH config names one.
- A finished unattended run's tile ends with a line under its output: finished or stopped before its
  end, and whether its work waits at the gate to be reviewed, or what to read instead.
- `porelo-host` and `porelo-host.exe` on their own, without the interface, in the generic repository
  `porelo-dist-host` under their channel and version, with a `SHA256SUMS` beside them.

### Fixed

- Paths starting with `~` in host setup are understood, each path has a file picker, and the
  VPN file's button and hint explain plainly how to save and use the connection.

- Session, unlock and vault terminals accept Ctrl+Shift+V and Shift+Insert for paste, show the
  paste shortcut, and copy selected text as shown.

- Windows host setup refuses invalid key file names without URI errors and uses native paths
  consistently when preparing files and naming conflicts.

- Stops read survivor counts and lists of helper names, show known survivors by name, and say
  "not reported" for missing or invalid survivor data instead of implying a clean stop.

- Host files are written in private staging directories, protected before publication, and
  published without replacing an existing destination, including one introduced during writing.
  Setup refuses linked Tresorit folders, validates complete Ed25519 or RSA signing keys and
  Windows file names, escapes YAML controls, and shows secret-store transport failures as refusals.

- Host SSH uses one pinned trust policy before every other option, disabling system keys,
  key-producing commands and DNS key verification while retaining ProxyJump from SSH config.
  Managed host machines retain their private key path and use that policy for daemon tunnels,
  temporary connection and vault trials, terminals, login reply forwards and commands. Trust-file
  paths are quoted so a profile path with spaces stays one file. Only `porelo-host` can pin their
  host key; the interface refuses to trust another. Every terminal requires a machine.

- Host setup requires the project's tresor and passes it to up and its resume so the drive is
  synced. Host fields stay read-only after up starts, and resume and down keep its host arguments.
  Unknown needs, including an `agent-login:` need, are shown verbatim with no sign-in
  or resume action; an empty stop says the host has not said what it needs.

- Windows uses one OpenSSH installation for every command, refuses option-like hosts, and
  distinguishes SSH login failures from a missing daemon when trying a machine.

- On a GitHub of its own, every call is asked under its `/api/v3`, not at the instance's root.
- A forge that answers with a page that is not its API, with JSON of another shape, or breaks off its
  TLS or HTTP exchange is said as refusing, and a request it does not answer within thirty seconds
  ends; neither leaves a form busy any more.
- A hand-in whose file cannot be read ends as failed, saying why, instead of staying busy.
- A homeserver forward raised after the window closed its forwards is taken down, and one asked for
  twice at once is raised once.
- Setting Porelo up in WSL refuses a key file that holds another key besides Porelo's.
- On Windows, a WSL distribution no longer counts as this computer, so a silent one is shown under
  *Needs you*, and *Start Porelo* is not offered for it.
- On Windows, a forge workspace looks for the keys made for machines in the person's profile.
- `porelo/frontend.json` keeps the keys this version does not know when it is written, and a second
  machine of a name already read is dropped.
- A default repository's source and remote, a refresh's moved branches and a waiting push's bundle
  read past a value of another type, rather than failing the whole answer.
- Two questions for work a machine does not list yet no longer break the Work page.
- Asking whether a WSL distribution's daemon answers closes its connection whatever came of it, and a
  tile's console asks a session's screen one look at a time.
- The integration leg stops on a lease that names no user or socket, before it asks a machine.
- The words dialog, *Forget* and *Which branch* scroll on a short window, and the forge form shown
  alone offers no *Cancel* that did nothing.
- The guided walk's note on the terminal is in US English.

### Changed

- The host's stop opens a terminal on the host for the Tresorit login and vault passphrase;
  the dialog takes no secret.

- The MSIX is signed from the certificate store: its key is never a file in the build and its
  password never on a command line.
- Every colour of Porelo's look is named in the tokens, as every size is.
- The code is in the shared style: `dart format` at 120 columns, the YAML and the feature files at
  four spaces, and the scripts as `shfmt` writes them, each checked in the build; the build stands
  on `porelo-parent` `0.2.1` and its tools `0.5.1`, and no checkout keeps the job's token.

## [0.5.0] - 2026-10-17

### Added

- The Windows interface also comes as an MSIX, signed by `CN=porelo.ai` with a certificate of the
  project's own, beside the ZIP in Artifactory with the certificate's public half, in the same
  `SHA256SUMS` and under the same attestation. Installed, it writes the same `%APPDATA%\porelo\frontend.json`
  as the ZIP, which the IntelliJ plugin reads.
- `porelo_frontend --diagnose-terminal` shows and logs every key and wheel event the terminal widget
  receives, the bytes it would send, and what of them arrives in a WSL distribution, through pipes
  as the relay and through a pseudoconsole as the attach: for finding out what a system delivers.
- Every build of `main` makes the Windows interface as a ZIP, beside the Linux packages, with a
  `SHA256SUMS` and a build provenance attestation, and publishes all three into Artifactory, so a
  person can check both before unpacking it.
  The Build's jobs are named *Linux* and *Windows*; the trial on a `windows/` branch publishes
  nothing.
- A machine added is asked what it needs to run work the first time it is the one shown and
  answers, and what it says is shown at once: each check in the daemon's own words, green when it is fine, yellow when it is
  degraded or could not be established, red when it is missing, as `porelo doctor` colours them.
- On Windows, a WSL distribution is a machine. The interface lists the distributions with
  `wsl.exe`, never starting a stopped one, and reaches the chosen one's daemon through
  `wsl.exe -d <distribution> --exec porelo daemon connect`, the same Varlink over the relay's standard
  input and output, with no ssh and no open port. Terminals and commands run there through
  `wsl.exe --exec`. Before connecting it checks the Windows version, WSL, WSL2, a system Porelo
  supports, systemd, Porelo and its daemon, and says in words where it stops. Where Porelo is missing
  it offers to set it up: every line shown first, run as root only after a yes, the repository's key
  checked against the fingerprint the interface carries, the agents chosen with none chosen in
  advance, and each line kept in the operations record. Turning systemd on, which restarts the
  distribution, is asked on its own, and the answer is no until changed.
- A Windows build of the interface, the first part of reaching a Porelo in WSL from Windows. Its
  files are under the user's profile: the machine list at `%APPDATA%\porelo\frontend.json`, where the
  IntelliJ plugin reads it, and what it records under `%LOCALAPPDATA%`. A file is kept to its owner
  with `icacls` and opened as a double click opens it, with no shell reading its name. A task's
  terminal runs in a Windows pseudoconsole, and a second launch joins the first over a loopback
  port. Notifications are not raised on Windows yet, and that is said once. A workflow of its own
  builds and tests it on GitHub's Windows runner and publishes nothing.
- The machine list keeps a WSL distribution, `{"name", "kind": "wsl", "distribution"}`, and any
  entry of a kind this version does not know, every field of it, instead of dropping it on the next
  save. On Linux such a machine is shown as not reachable, with the reason in words. The connection
  to a daemon speaks over any byte stream, the first step to reaching a Porelo in WSL from Windows.

### Changed

- The project took its present name, and nothing kept under the former one is read: the interface is installed afresh.
  It installs as `porelo-frontend`, starts as `porelo_frontend`, speaks `org.fuin.porelo.Tasks1` to
  `porelod` over `$XDG_RUNTIME_DIR/porelo/`, keeps its settings in
  `$XDG_CONFIG_HOME/porelo/frontend.json` (`%APPDATA%\porelo\` on Windows) and comes from
  `porelo-dist-deb`, `porelo-dist-rpm` and `porelo-dist-windows`.
- The interface looks like Porelo's website: its near-black ground, cyan, magenta, lime and amber,
  its rounded surfaces with a fine border and pill-shaped buttons in the dark mode, and the same hues
  darkened on a pale ground in the light one, which stays beside it. Every text and mark reads at
  WCAG AA in both. The terminals take the same colours, and the website's logo is the application's
  icon on Linux and Windows.
- The interface is called *Porelo Control Tower* wherever a person reads its name: the window's
  title on Linux and Windows, the menu entry, the about dialog and the Windows package. Its binary
  and package keep the name `porelo-frontend`.
- The packages are proven to install on the systems Porelo supports, Ubuntu 26.04, Debian 13,
  Fedora 43 and Fedora 44, each image pinned by its digest, instead of Debian 12 and Fedora 40.
  The `.rpm` declares the oldest C library it needs, as the `.deb` does, and a build that would need
  more than Debian 13's glibc 2.41 is refused before anything is published, by Porelo's shared
  `check-linkage`.
- Every workflow run is titled with its workflow, its branch or tag and its commit's subject; the
  shared rules' workflow is called "Shared rules check" and the Artifactory probe "Artifactory probe
  test".
- The build takes `porelo-parent` `0.2.0` and with it the build tools' `0.5.0`, and its
  Maven build and tests read the project's `settings.xml` like every other Maven call, so the
  snapshots come from Central's snapshot repository.

### Fixed

- Setting Porelo up in a WSL distribution checks the package key against `porelo-packages`'
  fingerprint `BF27A2FA637F505CAFBE431768D19D175D904415`, the key the repository serves, and no
  longer stops before writing anything.
- Bringing work up to its source no longer says that an online task fetches its upstream itself:
  an online task has a gate now and is brought up like any other. A task with no gate at all, one
  started without a gate or an offline one, is told as that.
- A push forwarded onto a branch that already holds earlier work is refused in words: the branch,
  the commit it holds, that nothing was forwarded, and another branch to forward onto. A start
  refused because the task's earlier work still waits at the gate names that work, in words rather
  than as the machine's error.

## [0.4.1] - 2026-10-08

### Added

- A work tile says what the build of the work's last push did, as the machine reads it from the
  forge, in a line of its own under its head: "Build passed", "Build failed" or "Build running",
  each with a mark of its own shape and colour, and the commit, the jobs and the age under it. The
  work's detail lists every job and which of them left a log in the task.
- A file on this computer can be handed to running work from a tile's menu, sent in parts that go
  on where the machine stopped after a lost connection, and taken back; the work's detail lists
  what it holds, who handed each file in, and the record of every hand-in.
- A followed project's page has "Check it now": the machine fetches the project's repository and
  asks each repository's upstream at once, rather than at its next round, and the page says
  "checking…" and then what came back.
- A repository worked on without a project says where its work comes from and goes: from the
  checkout it was started in and back into it as `<former name>/<task>`, its remote left to the person, or
  from its remote and back there.
- A work's menu has "Bring it up to its source": what moved in its checkout or remote reaches the
  task without stopping it, and the status line says what moved and whether its agent was told.

### Changed

- Every push checks with the release tool that no page or source cites an issue, and that every page
  under `doc/` is in the site's navigation exactly once, and runs the tests that read a document;
  a push of documents alone runs only these and leases no machine.
- Every push checks with the release tool that each directory with a `pom.xml` has a `README.md`.
- A release refuses to build when anything Maven resolved for it is a snapshot - the parent, the
  tools or their plugin dependencies - and names what it found.
- The Maven build takes the project's parent POM as its parent, which gives it the JDK, the build tools' and
  the plugins' versions, and the `ci-tools` profile that puts the tools on the checks' classpath;
  the `hetzner` profile only rents and sweeps a machine.
- The Dart and Flutter packages are at the newest versions that resolve with Flutter 3.47.0,
  `cupertino_icons` at 2.0.

### Fixed

- Text copied out of a work's terminal keeps the spaces it shows, also where the program moved the
  cursor instead of writing them, as Claude Code does.

## [0.4.0] - 2026-10-05

Initial public version.
