# Porelo Control Tower on a Mac

You have a Mac with Apple silicon and want to see an agent work on it. There is no app for a Mac with an Intel
processor.

Have an administrator's name and password at hand: this Mac asks for them a few times. Your own account may be a
standard one.

This page goes in this order:

1. [Get Porelo Control Tower](#1-get-the-app).
2. [Open it](#2-open-it).
3. [Install Lima](#3-install-lima), which runs the Linux that Porelo works in.
4. [Let the app set Porelo up](#4-set-porelo-up) on this Mac.

## 1. Get the app

1. Open *Terminal*: press Command and the space bar, type `Terminal` and press Return.
2. Copy this line, paste it there and press Return:

```bash
curl -fsSL https://porelo-ai.github.io/install-mac.sh | bash
```

It downloads the newest version into a folder of its own in *Downloads* and checks that the file arrived as it was
published. Then it opens the disk image, a window with the app in it.

Drag *Porelo Control Tower* from that window into *Applications* before you open it. It would start from the window too,
but it is gone from there once the disk image is ejected.

You can [read the script](https://porelo-ai.github.io/install-mac.sh) first, or
[download the app through the browser](#download-through-the-browser-instead).

## 2. Open it

Open *Porelo Control Tower* in *Applications*.

Should macOS refuse to open it, [this is the way past it](#if-macos-refuses-to-open-the-app).

To get a newer version, run the line of step 1 again and drag the app over the old one.

## 3. Install Lima

**You only want to watch and drive other machines over ssh?** Then you are done here: go on with
[Adding a machine](index.md#adding-a-machine).

**You want work to run on this Mac?** Porelo runs on Linux. On a Mac the app sets it up in a small Linux machine, a VM,
and [Lima](https://lima-vm.io) runs that VM. Lima is installed with [Homebrew](https://brew.sh), which needs macOS 15 or
newer. The app can stay open.

See first whether Lima is there already, for example from another person who uses this Mac:

```bash
/opt/homebrew/bin/limactl --version
```

If it prints a version, go on with [step 4](#4-set-porelo-up). If it says `no such file or directory`:

1. Download [Homebrew.pkg](https://github.com/Homebrew/brew/releases/latest/download/Homebrew.pkg).
2. Open it in *Downloads* with a double click, follow the installer, and enter the administrator's name and password
   when it asks.
3. Open a new terminal window, so that it knows Homebrew, and install Lima:

```bash
brew install lima
```

To see that it is there:

```bash
limactl --version
```

It prints a line such as `limactl version 2.3.2`.

## 4. Set Porelo up

The app runs nothing before you press a button, and shows the commands behind it on *Show*.

1. In the side bar, under *My machines*, open *this computer*. The page says *This computer has no Porelo*.
2. Press *Set it up in a Lima VM…*. The wizard *Add a machine* opens on its page for the VM; *Add a machine…* in the title
   bar leads there too, with *This Mac*.
3. **The VM.** Leave the name `Porelo` or type another one. Leave the memory proposed, half of what your Mac has, or
   type another number; [this table](#how-much-memory-the-vm-needs) helps you choose. A VM that Lima has already can be
   used instead.
4. **What it gets.** Choose at least one agent, such as *Claude Code*.
5. **Check and start.** Read what will happen, and start. The app downloads Ubuntu, makes the VM, which Lima calls
   `porelo`, and installs Porelo in it. This can take a few minutes. *Run the lines myself* shows them for a terminal
   instead.
6. **Install.** At the end a terminal asks for a new passphrase, twice. Nothing shows while you type it. It opens
   Porelo's vault, where your sign-ins are kept. Nobody can read it back to you, so keep it in your password manager.
   Then press *Open the machine*. *Whether a task's network is shut off* may still say *not known yet*: Porelo tells
   that once the first work was prepared.

If you leave the wizard after the VM was made, the VM stays. Open the wizard again, and it goes on from there.

The VM sees no folder of your Mac.

**After a restart of your Mac**, open this computer's page in the app and press *Start the VM*.
The app connects once it runs; if the page says *The vault is shut*, press *Open the vault*.
You can also start it in Terminal with `limactl start porelo`.

To free its memory, press *Stop the VM…* on that page. The dialog names the tasks that end and the memory that comes
free. The VM, its files and its settings stay.

Now go on with the [first steps](index.md#first-steps): your machine is there already.

### Porelo is set up in another account of the VM

A VM can have several accounts. The app uses the one Lima signs in with. If Porelo is installed in the VM, but not set
up in that account, the app says so on the page of *this computer* and names both.

- **You set it up in another account:** press *Use another account…*, choose the account and press *Yes, use this
  account*. The app does the rest. The VM keeps running.
- **You want a new one:** press *Set up a new one…*. It starts empty, and the other one stays as it is.

### How much memory the VM needs

It depends on how many agents work at the same time. The table counts agents that each run a Maven build, with IntelliJ
open on the Mac beside them.

| Your Mac | Memory for the VM | Agents at the same time | How we know |
|---|---|---|---|
| 16 GB | 6 GiB | 1 | measured |
| 16 GB, without IntelliJ | 8 GiB | 2 | measured |
| 32 GB | 18 GiB | 4 | extrapolated |
| 64 GB | 44 GiB | 8 | extrapolated |

An agent with a Maven build takes about 3.7 GB. A large project can need more.

The VM gives memory it has used back to your Mac only when it stops, so count its whole size as taken.

## Git, when you choose an organization

The app reads your Porelo organization with Git. On a Mac it comes with Apple's command line tools. Install them before
you choose your organization:

```bash
xcode-select --install
```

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

## See a task's screen

You want to watch what a task shows on its screen, or click in it yourself.

1. Install TigerVNC once:

   ```bash
   brew install --cask tigervnc
   ```

2. In *Work*, open the menu of the task's row and press *View*. The screen opens in a window of its own.
3. Close that window, or press *Close the view* in the task's row. The task goes on working.

You see the task's own working state there, which nobody has reviewed yet. TigerVNC is not part of Porelo, and it reads
what that unreviewed work sends it. So keep it up to date with `brew upgrade --cask tigervnc`.

In detail: [the view of a task's screen](design.md#the-view-of-a-tasks-screen).

## Download through the browser instead

There is no release for the Mac yet, so the app comes from the snapshots, the builds of the newest state.

1. Open the [snapshots](https://fuinorg.jfrog.io/artifactory/porelo-dist-macos/snapshots/), and in them the folder with
   the highest number.
2. Click each of the three files in it, so that all three lie in your *Downloads* folder. If an older download of Porelo
   still lies there, delete its three files first.
3. Check in the terminal that the app arrived as it was published:

```bash
cd ~/Downloads && shasum -a 256 -c SHA256SUMS
```

When all is well it prints the file's name and `OK`. If it says `FAILED`, do not open the file. Delete all three and
download them again.

Then open the file ending in `.dmg` with a double click, drag *Porelo Control Tower* into *Applications*, and open it
there.

### If macOS refuses to open the app

macOS may refuse the first start of an app that came through the browser, because this one is not signed with an Apple
Developer ID.

1. Close its message, and leave the app where it is.
2. Open the Apple menu, *System Settings…*, and click *Privacy & Security* in the sidebar.
3. Scroll down to *Security* and click *Open Anyway* beside the line that names the app. The button is there for about
   an hour after you tried to open the app.
4. Confirm that you want to open it, and enter the administrator's name and password.

From then on the app opens like any other, and you go on with [step 3](#3-install-lima). A newer version may be refused
once more.

### Extra: be sure that our build made the file

The checksum shows that the file is the one that lies in the download folder. This check also proves that the build of
Porelo's public source code on GitHub made it, and nobody put another file there.

It needs GitHub's command line, `gh`, and no login at GitHub. With Homebrew, from the step for Lima, you install it so:

```bash
brew install gh
```

```bash
cd ~/Downloads && gh attestation verify porelo-frontend-*-macos-arm64.dmg --repo porelo-ai/porelo-frontend --bundle porelo-frontend-*-macos-arm64.sigstore.json
```

When all is well it prints `✓ Verification succeeded!`.

In detail: [Design, macOS](design.md#macos).
