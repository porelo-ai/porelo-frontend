# Porelo Control Tower on a Mac

You have a Mac with Apple silicon and want to see an agent work on it. There is no app for a Mac with an Intel
processor.

This page takes you there in this order:

1. [Install Lima](#1-install-lima), which runs the Linux that Porelo works in.
2. [Download Porelo Control Tower](#2-download-the-app) and [check it](#3-check-the-download).
3. [Install it](#4-install-the-app) and [open it](#5-open-it-the-first-time) past macOS's refusal.
4. [Let the app set Porelo up](#6-set-porelo-up) on this Mac.

You need an administrator's name and password for this Mac at hand.

## 1. Install Lima

Porelo runs on Linux. On a Mac the app sets it up in a small Linux machine, a VM, and
[Lima](https://lima-vm.io) runs that VM. Lima is installed with [Homebrew](https://brew.sh).

1. Open *Terminal*: press Command and the space bar, type `Terminal` and press Return.
2. Copy the install command from [brew.sh](https://brew.sh), paste it into the terminal and press Return. It also
   installs Apple's command line tools where they are missing, Git among them, which the app needs.
3. At its end Homebrew prints *Next steps*. Copy the commands it names there, and run them.
4. Install Lima:

```bash
brew install lima
```

To see that it is there:

```bash
limactl --version
```

It prints a line such as `limactl version 2.3.1`.

You can skip this part if you only want to watch and drive other machines over ssh. The app then needs Git alone, which
`xcode-select --install` installs.

## 2. Download the app

There is no release for the Mac yet, so the app comes from the snapshots, the builds of the newest state.

1. Open the [snapshots](https://fuinorg.jfrog.io/artifactory/porelo-dist-macos/snapshots/).
2. Open the folder with the highest number.
3. Click each of the three files in it, so that all three lie in your *Downloads* folder:
    - the one ending in `.dmg`: the app
    - `SHA256SUMS`: the checksum to check it with
    - the one ending in `.sigstore.json`: the proof of where it was built

If an older download of Porelo still lies there, delete its three files first.

## 3. Check the download

The app is not signed with an Apple Developer ID, so macOS cannot tell you who made it. Check that the file arrived as
it was published. In the terminal:

```bash
cd ~/Downloads && shasum -a 256 -c SHA256SUMS
```

When all is well it prints the file's name and `OK`:

```text
porelo-frontend-0.5.1~snapshot.583-macos-arm64.dmg: OK
```

If it says `FAILED`, do not open the file. Delete all three and download them again.

## 4. Install the app

1. Open the `.dmg` file in *Downloads* with a double click.
2. Drag *Porelo Control Tower* into *Applications*.

## 5. Open it the first time

macOS refuses to open the app at first, because it is not signed with an Apple Developer ID.

1. Open *Porelo Control Tower* in *Applications*. macOS refuses. Close its message, and leave the app where it is.
2. Open the Apple menu, *System Settings…*, and click *Privacy & Security* in the sidebar.
3. Scroll down to *Security* and click *Open Anyway* beside the line that names the app. The button is there for about
   an hour after you tried to open the app.
4. Confirm that you want to open it, and enter the name and password of an administrator.

From then on the app opens like any other. A newer version is dragged over the old one and is allowed the same way once.

## 6. Set Porelo up

The app shows every command before it runs it, and runs none without your yes.

1. In the side bar, under *My machines*, open *this computer*. The page says *This computer has no Porelo*.
2. Press *Set it up in a Lima VM…*. Type a name under *What to call it*, such as `My Mac`, and press *Next*.
3. Leave the memory proposed for the VM, half of what your Mac has, or type another number. Press *Yes, run these
   lines*. The app downloads Ubuntu and starts the VM, which it names `porelo`.
4. Choose at least one agent, such as *Claude Code*, and press *Yes, run these lines* again.
5. A terminal asks for a new passphrase, twice. Nothing shows while you type it. It opens Porelo's vault, where your
   sign-ins are kept. Nobody can read it back to you, so keep it in your password manager. Then press *Done*.
6. Press *Watch it*. *Whether a task's network is shut off* may still say *not known yet*: Porelo tells that once the
   first work was prepared.

The VM sees no folder of your Mac.

**After a restart of your Mac** the VM is stopped, and the app does not start it by itself. Start it in the terminal:

```bash
limactl start porelo
```

Now go on with the [first steps](index.md#first-steps): your machine is there already.

## KeePassXC, when you need it

You do not need it to work on this Mac as above. You need [KeePassXC](https://keepassxc.org/download/#mac), a password
manager, when you

- join or make a Porelo organization: your card there names one SSH key, and KeePassXC keeps it
- prepare a server and want to keep its identity, so that you can bring it back once it is lost
- give a server its forge token from your password file instead of typing it

To set it up:

1. Download it from [keepassxc.org](https://keepassxc.org/download/#mac) for Apple silicon.
2. Drag *KeePassXC* into *Applications*. Porelo looks for it only there.
3. Open it and make a database, the file your passwords and keys lie in. Porelo asks you for this file.
4. In KeePassXC's settings, under *SSH Agent*, turn on *Enable SSH Agent integration*.
5. Lock the database and unlock it again, since the setting counts from the next time it is opened.

## Extra: be sure that our build made the file

The checksum shows that the file is the one that lies in the download folder. This check also proves that the build of
Porelo's public source code on GitHub made it, and nobody put another file there.

It needs GitHub's command line, `gh`, and no login at GitHub:

```bash
brew install gh
```

```bash
cd ~/Downloads && gh attestation verify porelo-frontend-*-macos-arm64.dmg --repo porelo-ai/porelo-frontend --bundle porelo-frontend-*-macos-arm64.sigstore.json
```

When all is well it prints `✓ Verification succeeded!`.

In detail: [Design, macOS](design.md#macos).
