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

## Renting is refused for now

- `up` with `--scaleway-project` answers *Verified SSH-only preparation requires the served Core and host setup
  contracts*. Renting returns as planned for 0.9, sprint 5.
- Until then, a server is rented by hand at the provider, and given by its address and host key.
- Releasing it at the provider is the person's own step: on a given server, `down` takes the setup off and gives
  nothing back.

## Each server

Once the organization names the server with you among its admins:

```sh
porelo-host up --host-name <name> --given <address> --host-key "<type> <base64>" \
    --machine-file <file>
```

- **The machine file** holds the organization's part the server reads; `up` refuses without it.
- **Root through your ssh agent**: it runs as root that way, and receives no password, code or passphrase.
- **`porelo-host down`**, with the same name and server, takes the setup off.
- **A failed step** keeps what it holds, says what would be lost, and names the ways out: `down` again,
  or `down --give-back-anyway`.
- **Output**: every step is one JSON line on standard output.

## What the interface's wizard adds

*Set up this machine…* runs `up` for a Machine Admin of that very machine:

- It compares the SSH host key it fetched on the server itself.
- It writes the machine file, and files the real address and ports on the machine's card when `up` reports them.
- It keeps an unfinished setup across restarts, for *Go on*.
- *Take Porelo off this machine…* and *Return this rental…* run `down` from the kept record.
