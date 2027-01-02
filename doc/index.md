# Porelo Control Tower

Porelo Control Tower is the desktop app for Porelo, on Linux, on Windows and on a Mac: it does what Porelo's command
line does, without a terminal.

- **Every machine in one window**: this computer, machines reached over ssh, and on Windows a WSL
  distribution.
- **Agents in locked-down containers**, as Porelo runs them: no network except what a project declares,
  no credential the agent can read.
- **Nothing leaves without you**: you read what an agent changed and forward it or drop it.
- **What needs you, in one list**: *Needs you* gathers everything a person has to answer, on every
  machine, the most urgent first.

**For example:** you add a server you rented under *Add a machine…*, start Claude Code on one of
your repositories there with *New work*, and watch it work in its terminal. When it is done, you read
what it changed, the most far-reaching change first, and forward it to your forge or drop it. Nothing
it did leaves the server before you say so.

## Install

Each system has a page of its own, from nothing to the running app:

- [Linux](linux.md): Ubuntu, Debian, Fedora and RHEL 10, from Porelo's package repository.
- [Windows](windows.md): as an installed app, or unpacked into a folder.
- [macOS](macos.md): for a Mac with Apple silicon.

## First steps

You want an agent to work on one of your repositories, and to see what it did.

1. **Start it**: open *Porelo Control Tower*. It shows this computer's Porelo, if one is set up, and every machine you
   added before.
2. **Have a machine**: work runs on this computer or on another one once Porelo is set up there. Press *Add a machine…* in the
   title bar for either, as the next section shows.
3. **Connect your forge**: press *Connect a forge…* under *Central forges* and choose GitHub or Forgejo. Where the
   machine lacks the package for it, press *Install*. Then sign in, or type a token in a terminal; the machine keeps
   it in its vault. From then on you pick a repository from a list in *New work* instead of typing its address.
4. **Start work** with *New work* on *Work*: pick a machine and a repository. Pick no agent, and the
   machine chooses one; the form says which and why. The first time, the agent asks you to sign in, and
   the machine keeps that sign-in in its vault. On a checkout you can pick a pull request open from its branch
   instead, and an agent reviews it.
5. **Review what the agent did**: what it changed, the most far-reaching change first, and what it was
   asked. Approve it, and it goes where the review says: into your checkout, which you
   then push yourself, or to the forge. Or drop it.

### Adding a machine

You want work to run on one more machine, or on this computer. *Add a machine…* asks one thing on each page, and every
page can be gone back to until the installation starts:

1. **Where**: this computer, or *A machine I reach over SSH*, such as a server you just rented, by its address and your
   login there. On a Mac and on Windows, this computer means a small Linux inside it, chosen on the next page.
2. **The machine**: compare the SSH host key with the one your provider names. The app then looks at the machine and
   changes nothing. If Porelo runs there already, it is added as it is, and you are done.
3. **Its use**, only for a machine over SSH: somebody works on it too, it is a server for your work with Porelo, or a
   server for several people of an organization. This decides what is changed besides installing Porelo.
4. **What it gets**: the agents, at least one, and the parts you want.
5. **Check and start**: every answer once more, and what will run. Nothing was changed until here.
6. **Install**: the steps with their state, then a passphrase for the vault that keeps your sign-ins there.

If you leave while it installs, it goes on, and the machine's row in *My machines* opens it again. A setup you left
before is offered on the first page. Leave the login you gave as it is: the app keeps it for later steps that need root,
such as taking Porelo off.

The first time a machine answers, you see what it says about itself, as `porelo doctor` does on a
terminal: each check green, yellow or red, with what to do. Nothing is repaired from here, and the
machine is added either way.

### Choosing a server to rent

You want to rent a server and do not know which. Press *Which server do I need?* on *My machines* and say how many
people, agents, builds and VMs it is for, and what you build. The page shows at once the CPUs, memory and disk to look
for, the kind of server, and why.

### Working in a project

You want work to run with settings of its own. Under *Organizations*, open *Projects* and start
it in a project of your organization: a repository holding a `project.yml`. You change those settings in that repository.
Without a project, work runs in the *Default* project, with the machine's own settings.

### Seeing what needs you

You want to know what waits for you. *Needs you* lists everything a person has to answer, on every
machine, the most urgent first.

### Preparing a server

You want a server of your organization to run Porelo: [A project on a server](server.md) shows how.

In detail: [Design](design.md).

### Recording the window

You want to show the window in a video or a talk without giving away your servers. *Hide addresses* under *Options* covers
the addresses of your servers and every SSH key and fingerprint with plain blocks, and leaves them out of the desktop's
notifications. What you copy stays the real text. The length stays visible, and while you type an address so does the
place of its dots: paste it instead.

The built-in terminals are not covered, nor are pictures, other programs, a machine's name, or an address the window does
not know, such as the number behind a server's name. Look through a recording before you give it away.

## How it works

A Flutter desktop app that runs no task and decides nothing itself. Everything it shows and does goes
through the Porelo daemon's socket on each machine: directly on this computer, through a
forwarded socket for a machine reached over ssh, and through `wsl.exe` on Windows. Planning comes from
porelo-planner, whose board the app shows. Preparing a server is `porelo-host`'s, which comes with
the app.

- [A project on a server](server.md): preparing a server with `porelo-host`, and your card.
- [Design](design.md): what the app is made of, and why.
- [Decisions](https://github.com/porelo-ai/porelo-frontend/blob/main/doc/decisions.md): what holds, and what it costs.
- [Backend API](Backend-API.md): how a client talks to Porelo's daemon.
- [What the contract does not yet cover](Contract-Gaps.md): what the daemon has no method or field
  for yet.
