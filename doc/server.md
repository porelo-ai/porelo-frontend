# A project on a server

`porelo-host`, installed beside the interface (`/usr/lib/porelo-frontend/porelo-host`, or
`porelo-host.exe` in the Windows folder), prepares a server that exists already and takes its setup
off again. The standalone `porelo-host` and `porelo-host.exe` binaries are also published in
Artifactory under `porelo-dist-host/<channel>/<version>/` with `SHA256SUMS`. The playbook runs on
the server itself, so this computer needs only ssh.

**Renting is refused for now.** `up` with `--scaleway-project` answers *Verified SSH-only preparation
requires the served Core and host setup contracts*; renting returns as planned for 0.9, sprint 5. Until
then a server is rented by hand at the provider and given by its address and host key, and releasing it
at the provider is the person's own step: on a given server `down` takes the setup off and gives nothing
back.

**For each server**, once the organization names it with you among its admins:

```sh
porelo-host up --host-name <name> --given <address> --host-key "<type> <base64>" \
    --machine-file <file>
```

The machine file holds the organization's part the server reads, and `up` refuses without it. It runs as
root through your ssh agent and receives no password, code or passphrase. `porelo-host down` with the
same name and server takes the setup off. If a step of it fails, it keeps what it holds, says what would
be lost, and names the ways out: `down` again, or `down --give-back-anyway`. Every step is one JSON line
on standard output.

**In the interface,** *Set up this machine…* under *Organization* does this for a Machine Admin of that very machine, as
a wizard of one question per page: the machine, the server's address once it answers SSH, its SSH host key fetched when
you ask and compared on the server, what it will run, root's login handed over in a terminal on the server until root
answers with your card key, and the check. It then writes the machine file, files the real address and ports on the
machine's card when `up` reports them, and its last page gives the machine your forge token, saying what each source
answered. Starting setup marks the machine as *In preparation*, showing the current step, start
times, durations and estimated time remaining; closing the interface keeps it across restarts with *Go on*.
*Take Porelo off this machine…*, or *Return this rental…* where a saved rental stands, confirms the consequences,
naming who still holds an account on the machine and deleting only the accounts you confirm, before running `down`
from the kept record.

**Your card** lasts 30 days. From seven days before its end, the card's section and *Organization* say so and offer
*Renew my card*, one click where your agent holds the key, also after it ended. An ended card shuts your key out of the
machines and ends your project memberships. Every machine takes a renewed card at its next follow, within five minutes.
