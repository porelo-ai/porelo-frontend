# Porelo interface

The desktop interface for Porelo, on Linux, on Windows and on a Mac: it does what Porelo's command line does,
without a terminal.

- **Every machine in one window**: this computer, machines reached over ssh, and on Windows a WSL
  distribution.
- **Agents in locked-down containers**, as Porelo runs them: no network except what a project declares,
  no credential the agent can read.
- **Nothing leaves without you**: you read what an agent changed and forward it or drop it.
- **What needs you, in one list**: *Needs you* gathers everything a person has to answer, on every
  machine, the most urgent first.

**For example:** you add a server you rented under *Watch another machine…*, start Claude Code on one of
your repositories there with *New work*, and watch it work in its terminal. When it is done, you read
what it changed, the most far-reaching change first, and forward it to your forge or drop it. Nothing
it did leaves the server before you say so.

## Install

From the same package repository as Porelo itself, on the systems Porelo supports: Ubuntu 26.04,
Debian 13, Fedora 43 and Fedora 44.

Debian and Ubuntu:

```bash
curl -fsSL https://fuinorg.jfrog.io/artifactory/api/security/keypair/porelo-packages/public \
  | sudo tee /usr/share/keyrings/porelo.asc > /dev/null
echo "deb [signed-by=/usr/share/keyrings/porelo.asc] https://fuinorg.jfrog.io/artifactory/porelo-dist-deb releases main" \
  | sudo tee /etc/apt/sources.list.d/porelo.list
sudo apt update && sudo apt install porelo-frontend
```

Fedora:

```bash
sudo tee /etc/yum.repos.d/porelo.repo > /dev/null <<'REPO'
[porelo]
name=Porelo
baseurl=https://fuinorg.jfrog.io/artifactory/porelo-dist-rpm/releases
enabled=1
gpgcheck=0
REPO
sudo dnf install porelo-frontend
```

Artifactory signs the repository's index, not each package, so there is no package signature to
check. Porelo itself is recommended, not required: the interface is as useful for machines reached
over ssh.

### Windows

The interface works on Windows by itself: it sets up servers and drives the machines you reach over ssh. With WSL work
can run on your computer too: *This computer* is then a WSL distribution of yours with a Porelo in it, reached through
`wsl.exe` with no ssh and no open port, the default one or else the first that has one. The app comes two ways, from the same Artifactory as the packages, one folder per
version, `<version>/`: the [releases](https://fuinorg.jfrog.io/artifactory/porelo-dist-windows/releases/),
and each night's build of `main` among the
[snapshots](https://fuinorg.jfrog.io/artifactory/porelo-dist-windows/snapshots/). Each folder holds both,
with one `SHA256SUMS` over them and the build's attestation,
`porelo-frontend-<version>-windows-x64.sigstore.json`. Both read and write the same machine list,
`%APPDATA%\porelo\frontend.json`, so either can be used, and the other taken up later. How it is
checked on Windows, and what helps when its terminal does not take keys, is on
[its own page](windows.md). Your organization is read with Git, which Windows does not have by itself: install
[Git for Windows](https://gitforwindows.org) first.

#### Portable (ZIP)

`porelo-frontend-<version>-windows-x64.zip`, unpacked whole into a folder of its own and started there
as `porelo_frontend.exe`, with nothing installed and no administrator needed: for a computer you may
not install on. The ZIP is not signed. Check it before unpacking, twice:

```powershell
# The checksum, against the SHA256SUMS beside it:
(Get-FileHash .\porelo-frontend-<version>-windows-x64.zip -Algorithm SHA256).Hash.ToLower()
Get-Content .\SHA256SUMS

# That this repository's workflow built it, with the attestation from beside it:
gh attestation verify .\porelo-frontend-<version>-windows-x64.zip --repo porelo-ai/porelo-frontend `
  --bundle .\porelo-frontend-<version>-windows-x64.sigstore.json
```

A newer version is a new folder: unpack it beside the old one, or over it.

#### Installation (MSIX)

`porelo-frontend-<version>-windows-x64.msix`, installed as an app, in the Start menu as "Porelo
Control Tower", and updated by installing a newer one over it. It is signed by `CN=porelo.ai` with a
certificate of the project's own, whose public half lies beside it as `porelo-msix.cer`. Windows
installs the MSIX only once that certificate is trusted on the machine: once, as an administrator.
Before trusting it, check that it is the project's: its thumbprint is
`8BD1F34465EDC9B11A162B39C6644231851DEE24`, valid until 2029-10-11, and the file's SHA-256 is
`6641c3c28749e532120ff7b76da057cab1987e984d13b1624504376bbb93498b`. Check the MSIX against
`SHA256SUMS` and the attestation as the ZIP above, then:

```powershell
# The certificate, before trusting it:
(Get-PfxCertificate .\porelo-msix.cer).Thumbprint
(Get-FileHash .\porelo-msix.cer -Algorithm SHA256).Hash.ToLower()

# Once per machine, as an administrator:
Import-Certificate -FilePath .\porelo-msix.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople

# Each version:
Add-AppxPackage .\porelo-frontend-<version>-windows-x64.msix
```

#### Either way

When a WSL distribution has no Porelo yet, the interface offers to set it up there, every line shown
before it runs, and checks the repository's key against the fingerprint it carries. That fingerprint
is only as trustworthy as the ZIP or the MSIX it came in, which is why the checks above come first.

### macOS

For a Mac with Apple silicon; there is none for an Intel processor. On a Mac the interface sets up servers and drives the
machines you reach over ssh, with no Porelo on the Mac itself. Your organization is read with Git, which comes with
Apple's command line tools: `xcode-select --install` installs them. The interface comes as a disk image,
`porelo-frontend-<version>-macos-arm64.dmg`, one folder per version, `<version>/`: the
[releases](https://fuinorg.jfrog.io/artifactory/porelo-dist-macos/releases/), and each build of `main` among the
[snapshots](https://fuinorg.jfrog.io/artifactory/porelo-dist-macos/snapshots/). Beside it lie its `SHA256SUMS` and the
build's attestation.

It is not signed with an Apple Developer ID, so macOS cannot tell you who made it. Check that yourself before you open
it, twice, in the folder with the three files. The second check needs GitHub's command line, `gh`; put the version you
downloaded in place of `<version>`:

```bash
# The checksum, against the SHA256SUMS beside it:
shasum -a 256 -c SHA256SUMS

# That this repository's workflow built it, with the attestation from beside it:
gh attestation verify 'porelo-frontend-<version>-macos-arm64.dmg' --repo porelo-ai/porelo-frontend \
  --bundle 'porelo-frontend-<version>-macos-arm64.sigstore.json'
```

Then open the disk image and drag *Porelo Control Tower* into *Applications*. The first time, macOS refuses to open it:

1. Open *Porelo Control Tower* once and close the refusal.
2. Open *System Settings*, *Privacy & Security*, and press *Open Anyway* beside the line that names the app.
3. Open the app again and confirm.

macOS asks for an administrator's name and password for this first start, also when your own account is not an
administrator's.

A newer version is dragged over the old one and is allowed the same way once.

## First steps

You want an agent to work on one of your repositories, and to see what it did.

1. **Start it**: open *Porelo Control Tower* among your applications. It shows this computer's Porelo, if
   one is installed, and every machine you added before.
2. **Add a machine** with *Watch another machine…* in the title bar, as the next section shows.
3. **Add your forge** under *Central forges*: sign in at the forge, or type a token, in a terminal on the machine, which
   keeps it in its vault. Then you pick a repository instead of typing it. The machine's *Credentials* page shows all it
   signs in with, in its vault and outside it.
4. **Start work** with *New work* on *Work*: pick a machine and a repository. Pick no agent, and the
   machine chooses one; the form says which and why. The first time, the agent asks you to sign in, and
   the machine keeps that sign-in in its vault.
5. **Review what the agent did**: what it changed, the most far-reaching change first, and what it was
   asked. Forward it to the repository's origin, or drop it.

### Adding a machine

You want the interface to watch one more machine. *Watch another machine…* offers three kinds:

- **One whose socket is forwarded already.**
- **One reached over ssh**: the interface raises the forward itself.
- **A new machine just rented**: a wizard prepares it end to end. It shows every command before it runs
  it, and uses root only for setting up. Its optional step *Your own drive* installs Tresorit's client
  in the work user's own account, after checking the installer's own signature, and syncs one tresor of
  yours into that user's home.

The first time a machine answers, you see what it says about itself, as `porelo doctor` does on a
terminal: each check green, yellow or red, with what to do. Nothing is repaired from here, and the
machine is added either way.

### Working in a project

You want work to run with settings of its own. Under *My projects*, start it in a project of your
organization: a repository holding a `project.yml`. You change those settings in that repository.
Without a project, work runs in the *Default* project, with the machine's own settings.

### Seeing what needs you

You want to know what waits for you. *Needs you* lists everything a person has to answer, on every
machine, the most urgent first.

### Preparing a server

You want a server of your organization to run Porelo: [A project on a server](server.md) shows how.

In detail: [Design](design.md).

## How it works

A Flutter desktop app that runs no task and decides nothing itself. Everything it shows and does goes
through the Porelo daemon's socket on each machine: directly on this computer, through a
forwarded socket for a machine reached over ssh, and through `wsl.exe` on Windows. Planning comes from
porelo-planner, whose board the interface shows. Preparing a server is `porelo-host`'s, which comes with
the interface.

- [A project on a server](server.md): preparing a server with `porelo-host`, and your card.
- [The interface on Windows](windows.md): how it is checked there, and diagnosing its terminal.
- [Design](design.md): what the interface is made of, and why.
- [Decisions](https://github.com/porelo-ai/porelo-frontend/blob/main/doc/decisions.md): what holds, and what it costs.
- [Backend API](Backend-API.md): how a client talks to Porelo's daemon.
- [What the contract does not yet cover](Contract-Gaps.md): what the daemon has no method or field
  for yet.
