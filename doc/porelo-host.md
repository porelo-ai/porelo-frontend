# Preparing a server with porelo-host

How the server setup of Porelo Control Tower works underneath: the `porelo-host` command it runs. How to use it from the
app is on [A project on a server](server.md).

## Where it comes from

- Installed beside the app: `/usr/lib/porelo-frontend/porelo-host`, or `porelo-host.exe` in the Windows
  folder.
- Also published standalone, as `porelo-host` and `porelo-host.exe`, in Artifactory under
  `porelo-dist-host/<channel>/<version>/`, with `SHA256SUMS` for the Linux files and `SHA256SUMS.windows` for the
  `.exe`.

It prepares a server that exists already, and takes its setup off again. The playbook runs on the server itself,
so this computer needs only ssh, whether it runs Linux, Windows or macOS:

- **On Windows** it takes the OpenSSH client of Windows itself, from `System32\OpenSSH`, which reaches Windows' ssh
  agent, and never another `ssh` that stands earlier in `PATH`, such as Git's. It needs no WSL.
- **On macOS** it takes the one in `/usr/bin`.
- **No secret is kept there**: `porelo-host key forget`, which removes a forge's token an earlier version kept on Linux
  or Windows, says on a Mac that none is kept.

## The server is yours

- `porelo-host` rents no server. You rent or own one, and give it by its address and SSH host key.
- `down` takes Porelo off it. The machine stays yours, and ending its contract at a provider is your own step.

## Each server

Once the organization names the server with you among its admins:

```sh
porelo-host up --host-name <name> --given <address> --host-key "<type> <base64>" \
    --machine-file <file>
```

- **The machine file** holds the organization's part the server reads; `up` refuses without it.
- **`--people <n>`** is how many people the host is for, a whole number above 0. Without it the host works the number
  out itself: 4 GiB of memory for each person. `check` takes it too, `down` does not. To change it later, run `up`
  again with another number.
- **Root through your ssh agent**: it runs as root that way, and receives no password, code or passphrase.
- **`porelo-host down`**, with the same name and server, takes the setup off.
- **A failed step** of `down` says what failed and what would be lost, and that Porelo is still on the machine: run
  `down` again.
- **Output**: every step is one JSON line on standard output.

## What the app's wizard adds

*Add a machine…*, for a server of several people of an organization, runs `up` for a Machine Admin of that very machine:

- It compares the SSH host key it fetched on the server itself.
- It writes the machine file, and files the real address and ports on the machine's card when `up` reports them.
- It keeps an unfinished setup across restarts, for *Go on*.
- *Take Porelo off this machine* runs the machine's own setup script with `--take-off`, not `down`.
- *Remove it from the lists only*, offered where Porelo cannot be taken off, runs
  nothing on the machine: Porelo, the accounts and all work stay there.
- It offers to keep the server's identity once the server is set up, and brings a lost server back from it.

## A lost server

A server is known by its SSH host key, which its card names. A new server set up with the lost one's identity answers
with the same key: the card stays as it is, and nobody has to trust anything anew.

- **Keep it while the server stands.** The server's page offers it after the setup: *Keep it in KeePassXC…* writes the
  identity into your KeePassXC file as `porelo-host/<name>`, *Show the recovery code…* shows a code to write down by
  hand. The code is in the server's menu again at any time. The entry also holds the read keys of the repositories; the
  code does not, so a server brought back by it gets them anew once you give your forge token.
- **Bring it back.** Order a new server and open *Add a machine…*. Give its address, choose the
  organization's server and the lost machine, then *Bring back a server, from KeePassXC* or *by its recovery code*. A machine set up from this computer is listed again once its server
  no longer answers.
- **The earlier server must not come back**: two servers with one identity cannot be told apart.
- **Without the entry and without the paper**, choose *Set it up as a new server*. It gets a new host key, and its card
  names that one.
- **If the paper is lost or was seen by somebody**, the code is worth nothing once the server has another key: set it up
  anew as a new server, or give it a new ed25519 host key by hand as root and file that key in its card.
