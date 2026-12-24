# Preparing a server with porelo-host

How the interface's server setup works underneath: the `porelo-host` command it runs. How to use it from the
interface is on [A project on a server](server.md).

## Where it comes from

- Installed beside the interface: `/usr/lib/porelo-frontend/porelo-host`, or `porelo-host.exe` in the Windows
  folder.
- Also published standalone, as `porelo-host` and `porelo-host.exe`, in Artifactory under
  `porelo-dist-host/<channel>/<version>/`, with `SHA256SUMS` for the Linux files and `SHA256SUMS.windows` for the
  `.exe`.

It prepares a server that exists already, and takes its setup off again. The playbook runs on the server itself,
so this computer needs only ssh.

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

## What the interface's wizard adds

*Set up this machine…* runs `up` for a Machine Admin of that very machine:

- It compares the SSH host key it fetched on the server itself.
- It writes the machine file, and files the real address and ports on the machine's card when `up` reports them.
- It keeps an unfinished setup across restarts, for *Go on*.
- *Take Porelo off this machine…* runs `down` from the kept record.
- *Remove it from the lists only*, offered where Porelo cannot be taken off safely or taking it off failed, runs
  nothing on the machine: Porelo, the accounts and all work stay there.
