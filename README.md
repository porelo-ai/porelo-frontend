# porelo-frontend

<img src="doc/images/crazy-chicken.svg" width="350" alt="Crazy chicken - just hatched">

> **Crazy chicken - just hatched.** Interfaces, formats and even the purpose may change any day. Use it only to try ideas, never to build on.

**Porelo Control Tower**, the desktop app for [Porelo](https://github.com/porelo-ai/porelo), on Linux, on Windows and
on a Mac: it does what Porelo's command line does, without a terminal.

- **Every machine in one window**: this computer, machines reached over ssh, and on Windows a WSL
  distribution.
- **Agents in locked-down containers**, as Porelo runs them: no network except what a project declares,
  no credential the agent can read.
- **Nothing leaves without you**: you read what an agent changed and forward it or drop it.

**For example:** you add a server you rented, start Claude Code on one of your repositories there, and
watch it work in its terminal. When it is done, you read what it changed and forward it to your forge
or drop it. Nothing it did leaves the server before you say so.

![Porelo Control Tower in the dark mode: a person working by hand in a session with Claude Code on this machine](images/porelo-frontend.png)

**Documentation: [porelo-ai.github.io/frontend](https://porelo-ai.github.io/frontend/)**, the app's chapter of all of Porelo's documentation.

## Install

Each system has a page of its own, from nothing to the running app:

- [Linux](https://porelo-ai.github.io/frontend/linux/): Ubuntu, Debian, Fedora and RHEL 10
- [Windows](https://porelo-ai.github.io/frontend/windows/)
- [macOS](https://porelo-ai.github.io/frontend/macos/): a Mac with Apple silicon

## How it works

It is not a backend: it runs no task and decides nothing itself, and everything it does goes through
the daemon's socket. A Flutter desktop app; Maven only drives its build, and the one `pom.xml` has no
modules.

- [Building it and working on it](https://github.com/porelo-ai/porelo-frontend/blob/main/build.md)
- [Contributing](https://github.com/porelo-ai/porelo-frontend/blob/main/CONTRIBUTING.md): how a change is proposed, and what is particular here
- [The backend API](https://github.com/porelo-ai/porelo-frontend/blob/main/doc/Backend-API.md): how a client talks to Porelo
- [Decisions](https://github.com/porelo-ai/porelo-frontend/blob/main/doc/decisions.md): what holds, and what it costs
- [Requirements](https://github.com/porelo-ai/porelo-frontend/issues): what is still to do

## Licence

GNU General Public License, version 3 only (`GPL-3.0-only`), the same as the rest of Porelo. The
full text is in [`LICENSE`](https://github.com/porelo-ai/porelo-frontend/blob/main/LICENSE), and every package installs it beside the program.
