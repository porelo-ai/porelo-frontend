# A project on a server

In detail: [Preparing a server with porelo-host](porelo-host.md).

## Preparing a server

You want a server of your organization to run Porelo for your projects. You are a Machine Admin of that
server, and the organization names it with you among its admins. The server runs a fresh Ubuntu 26.04.

1. Choose *Add a machine…* in the title bar, or *Set up this machine…* under *Organization*.
2. **Where**: *A machine I reach over SSH*, with the server's address and the login you got with it.
3. **The machine**: compare its SSH host key with the one your provider names.
4. **Its use**: *It is a server for several people of an organization*, which of the organization's machines it is, and
   how many people work on it. The machine's memory is shared out by that number. To change it later, choose *Run its
   setup again…* in the machine's menu.
5. **What it gets**: the parts you want. An organization's server gets every agent; each project chooses among them.
6. **Its login**: from here on only your Machine Admin card logs in as root. Compare the server's own key, then let the
   app run the line, or run it yourself in the terminal it opens. This replaces the keys that were there.
7. **Check and start**: read what will happen, and start.
8. **Forge token**, once it is installed: the server needs your token once, to add its read keys. *Left out*, it can be
   given later on the machine's page.

The app writes the machine file and files the real address and ports on the machine's card. A server for yourself alone
is set up in the same way with *It is a server for my work with Porelo*, without an organization and without *Its login*.

While it runs, the machine shows as *In preparation*, with the current step, start times, durations and the time
still to go. If you close the app, *Go on* picks it up after the next start.

## Taking Porelo off a server

You want a server back without Porelo on it.

1. Choose *Take Porelo off…* on the machine's page.
2. Read what is lost for good, what goes and what stays. Where something is only on this machine, such as commits that
   wait for a release, settle that first: the dialog says how.
3. Choose whether the firewall and the SSH settings are undone too.
4. Choose *Take Porelo off*.

If the app's account there may not become root, it asks for the login you set the machine up with. A machine whose Porelo
is too old for this says so: update Porelo there first.

Where the machine does not answer or something still blocks it, *Remove it from the lists only* takes the machine off your list and the organization's. Porelo, the accounts and all work stay on the
machine.

## Renewing your card

You want your key to keep reaching the machines. Your card lasts 30 days.

- As its end comes near, seven days before unless your settings name another number, the card's section and *Organization* say so and offer *Renew my card*.
- Where your agent holds the key, renewing is one click, also after the card ended.
- Every machine takes a renewed card at its next follow, within five minutes.

An ended card shuts your key out of the machines and ends your project memberships.
