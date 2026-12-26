# The interface on Windows

How to install it on Windows is on the [first page](index.md#windows).

## What each build checks

- Each build runs on GitHub's Windows runner: its tests run there, the ZIP and the MSIX are built, and the MSIX
  is installed and started.
- A person's own Windows computer is not part of that check.

## This computer, with and without a Porelo

- The app works alone, without WSL: it sets up servers, watches and drives machines over ssh, and asks the
  `porelo-client` it carries for the organization and your identity. *This computer* then says that it has no Porelo
  and that work runs on the machines you add.
- With WSL work can run here too. *This computer* is then the WSL distribution with a Porelo in it, reached through
  `wsl.exe`: the default one, or else the first that has one. A stopped one is not looked into and counts as having one;
  the distributions of Docker Desktop, Podman and Rancher Desktop never do. The local vault is that distribution's.
- Setting up a server, giving it its token and taking Porelo off it need no WSL: `porelo-host` beside the app does it
  over Windows' own ssh and ssh agent. The forge's host key comes from the `known_hosts` of your Windows account.
- *Set it up in WSL…* on this computer's page puts a Porelo into a distribution.

## A distribution that is stopped

The window never starts a stopped WSL distribution. The machine's page and its *Health* then say *Stopped* and how to
start it, and it is reached again by itself once it runs.

## A terminal that takes no keys

You type or scroll in a task's terminal, and nothing happens.

1. Start the interface as `porelo_frontend.exe --diagnose-terminal`.
2. Type and scroll in the terminal. You see every key and wheel event it receives, the bytes it would send, and
   what of them arrives in the WSL distribution.
3. Find all of it written to `porelo-terminal-diagnose.txt` in `%TEMP%`.
