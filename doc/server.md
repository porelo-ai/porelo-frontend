# A project on a server

In detail: [Preparing a server with porelo-host](porelo-host.md).

## Preparing a server

You want a server of your organization to run Porelo for your projects. You are a Machine Admin of that
server, and the organization names it with you among its admins.

1. In Porelo Control Tower, under *Organization*, choose *Set up this machine…*. A wizard asks one question per page.
2. Name the machine, then give the server's address once it answers SSH.
3. Have its SSH host key fetched, and compare it with the one on the server.
4. Read what it will run.
5. Hand root's login over in the terminal the wizard opens on the server, until root answers with your
   card key.
6. Let it check the server.

*More settings*, among what it will run, takes the number of people the host is for. Leave it empty and the host works
it out: 4 GiB of memory for each person. To change it later, choose *Run its setup again…* in the machine's menu and
give the new number there.

The wizard then writes the machine file and files the real address and ports on the machine's card. Its last
page gives the machine your forge token and says what each source answered.

While it runs, the machine shows as *In preparation*, with the current step, start times, durations and the time
still to go. If you close the app, *Go on* picks it up after the next start.

## Taking Porelo off a server

You want a server back without Porelo on it.

1. Choose *Take Porelo off this machine…*.
2. Read the consequences: who still holds an account on the machine.
3. Confirm the accounts to delete. Only those you confirm go.

It then takes the setup off, from the kept record.

Where work has not reached the central forge, the machine does not answer or taking it off failed, *Remove it from
the lists only* takes the machine off your list and the organization's. Porelo, the accounts and all work stay on the
machine.

## Renewing your card

You want your key to keep reaching the machines. Your card lasts 30 days.

- As its end comes near, seven days before unless your settings name another number, the card's section and *Organization* say so and offer *Renew my card*.
- Where your agent holds the key, renewing is one click, also after the card ended.
- Every machine takes a renewed card at its next follow, within five minutes.

An ended card shuts your key out of the machines and ends your project memberships.
