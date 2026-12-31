# Porelo Control Tower on Windows

You have a Windows computer and want to see an agent work, on this computer or on a machine you reach over ssh.

Have an administrator's name and password at hand. Your own account may be a standard one.

This page takes you there in this order:

1. [Get Porelo Control Tower](#1-get-the-app).
2. [Open it](#2-open-it).
3. [Let work run on this computer](#3-let-work-run-on-this-computer), if you want that.

## 1. Get the app

1. Open *PowerShell*: press the Windows key, type `PowerShell` and press Enter. Do not run it as administrator.
2. Copy this line, paste it there and press Enter:

```powershell
irm https://porelo-ai.github.io/install-windows.ps1 | iex
```

It downloads the newest version into a folder of its own in *Downloads*, and checks the file and the project's
certificate. Then it asks once for an administrator, so that Windows trusts that certificate, and installs the app into
the Start menu.

You can [read the script](https://porelo-ai.github.io/install-windows.ps1) first, or
[install the app by hand](#install-by-hand-instead), also without any administrator.

## 2. Open it

Open *Porelo Control Tower* in the Start menu.

To get a newer version, run the line of step 1 again.

## 3. Let work run on this computer

You can skip this part if you only want to watch and drive other machines over ssh.

Porelo runs on Linux, and on Windows that is WSL.

1. If you have no WSL distribution yet, install one in PowerShell:

    ```powershell
    wsl --install -d Ubuntu-26.04
    ```

2. In the app's side bar, under *My machines*, open this computer's page and press *Set it up in WSL…*. The wizard *Add a
   machine* opens; *Add a machine…* in the title bar leads there too, with *This computer*.
3. **The WSL distribution.** Leave the name `Porelo` or type another one, and choose the distribution. If systemd is off
   in it, press *Turn systemd on and restart it*.
4. **What it gets.** Choose at least one agent, such as *Claude Code*.
5. **Check and start.** Read what will run, and start.
6. **Install.** At the end a terminal asks for a new passphrase, twice. Nothing shows while you type it. Keep it in your
   password manager, then press *Open the machine*.

The setup script the app carries checks the key of Porelo's package repository against the fingerprint written in it. That
fingerprint is only as trustworthy as the file the app came in, which is why that file is checked first.

Now go on with the [first steps](index.md#first-steps).

### Porelo is set up in another account of the distribution

A WSL distribution can have several accounts. The app uses the one WSL starts with. If Porelo is installed in the
distribution, but not set up in that account, the app says so on the page of *this computer*, and in *Add a machine…*
once you choose the distribution, and names both.

- **You set it up in another account:** press *Use another account…*, choose the account and press *Yes, use this
  account*. The app does the rest. The distribution keeps running, and WSL goes on starting with the same account.
- **You want a new one:** press *Set up a new one…*. It starts empty, and the other one stays as it is. Porelo is never
  set up for `root`. If WSL starts with that account and the app finds no other one in the distribution, or cannot read
  its accounts, *Add a machine…* says what to do first.
- **The app refuses your other account, since Porelo was never set up in it:** make that account the default. Name it
  under `[user]` in the distribution's `/etc/wsl.conf`, as `default=<account>`, restart the distribution with
  `wsl --terminate <distribution>` and `wsl -d <distribution> --exec true`, then press *Check again* in *Add a
  machine…*. Porelo can then be set up in it.

## Git, when you choose an organization

The app reads your Porelo organization with Git, which Windows does not have by itself. Install
[Git for Windows](https://gitforwindows.org) before you choose your organization.

## Install by hand instead

1. Open the [snapshots](https://fuinorg.jfrog.io/artifactory/porelo-dist-windows/snapshots/), the builds of the newest
   state, and in them the folder with the highest number.
2. Choose one of two ways, and click its files, so that they lie in your *Downloads* folder. If an older download of
   Porelo still lies there, delete its files first.
    - **ZIP**, unpacked into a folder: the file ending in `.zip` and `SHA256SUMS`. It needs no administrator, so it suits
      a computer you may not install on.
    - **MSIX**, installed into the Start menu: the file ending in `.msix`, `porelo-msix.cer` and `SHA256SUMS`. It needs an
      administrator once.
3. In PowerShell, show the checksums that were published:

    ```powershell
    cd ~\Downloads; Get-Content .\SHA256SUMS
    ```

4. Show the checksum of your file. For the MSIX, write `.msix` in place of `.zip`:

    ```powershell
    (Get-FileHash .\porelo-frontend-*-windows-x64.zip -Algorithm SHA256).Hash.ToLower()
    ```

    It must be the same as the one in front of your file's name in `SHA256SUMS`. If it is not, do not open the file.
    Delete it and download it again.

Both ways use the same list of machines, so you can change from one to the other later.

### The ZIP

1. Unpack the whole ZIP into a folder of its own.
2. Start `porelo_frontend.exe` in that folder.

The ZIP is not signed. A newer version is unpacked into a new folder beside the old one, or over it.

### The MSIX

The MSIX is signed with a certificate of the project's own. Windows installs it only once that certificate is trusted on
the computer.

1. Check that the certificate is the project's:

    ```powershell
    (Get-PfxCertificate .\porelo-msix.cer).Thumbprint
    ```

    It must print `8BD1F34465EDC9B11A162B39C6644231851DEE24`. The certificate is valid until 2029-10-11.

2. Check its file too:

    ```powershell
    (Get-FileHash .\porelo-msix.cer -Algorithm SHA256).Hash.ToLower()
    ```

    It must print `6641c3c28749e532120ff7b76da057cab1987e984d13b1624504376bbb93498b`.

3. Trust it, once per computer. Open *PowerShell* with *Run as administrator*, go to the folder with your download, and
   run:

    ```powershell
    Import-Certificate -FilePath .\porelo-msix.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople
    ```

4. Install the app, in your own PowerShell again:

    ```powershell
    Add-AppxPackage (Get-Item .\porelo-frontend-*-windows-x64.msix).FullName
    ```

5. Open *Porelo Control Tower* in the Start menu.

A newer version is installed over the old one with step 4 alone.

### Extra: be sure that our build made the file

The checksum shows that the file is the one that lies in the download folder. This check also proves that the build of
Porelo's public source code on GitHub made it, and nobody put another file there.

It needs GitHub's command line, [`gh`](https://cli.github.com), no login at GitHub, and the file ending in
`.sigstore.json` from the same folder. For the MSIX:

```powershell
gh attestation verify (Get-Item .\porelo-frontend-*-windows-x64.msix).FullName --repo porelo-ai/porelo-frontend --bundle (Get-Item .\porelo-frontend-*-windows-x64.sigstore.json).FullName
```

For the ZIP, write `.zip` in place of `.msix`. When all is well it prints `✓ Verification succeeded!`.

## What each build checks

- Each build runs on GitHub's Windows runner: its tests run there, the ZIP and the MSIX are built, and the MSIX
  is installed and started.
- A person's own Windows computer is not part of that check.

## This computer, with and without a Porelo

- The app works alone, without WSL: it sets up servers, watches and drives machines over ssh, and asks the
  `porelo-client` it carries for the organization and your identity. *This computer* then says that it has no Porelo
  and that work runs on the machines you add.
- With WSL work can run here too. *This computer* is then the WSL distribution with a Porelo in it, reached through
  `wsl.exe`: the default one, or else the first that has one. A stopped one is not looked into and counts as having one,
  but not once a running one was found whose Porelo is not set up in the account WSL starts with. The distributions of
  Docker Desktop, Podman and Rancher Desktop never do. The local vault is that distribution's.
- Setting up a server, giving it its token and taking Porelo off it need no WSL: `porelo-host` beside the app does it
  over Windows' own ssh and ssh agent. The forge's host key comes from the `known_hosts` of your Windows account.
- *Set it up in WSL…* on this computer's page puts a Porelo into a distribution.

## A distribution that is stopped

After a restart of Windows, open this computer's page and press *Start the distribution*.
The app connects once it runs; if the page says *The vault is shut*, press *Open the vault*.
You can also start it in PowerShell with `wsl.exe -d <distribution> --exec true`, replacing `<distribution>` with its
name.

Press *Stop the distribution…* on that page to stop it. The dialog names the tasks that end; everything else running
in that distribution ends too. Its files and settings stay. The app starts or stops it only when you press the button.

All WSL 2 distributions share one virtual machine and its memory. With the usual settings, the memory comes free
about a minute after the last running distribution ends. A different idle timeout can change that wait.

## See a task's screen

You want to watch what a task shows on its screen, or click in it yourself.

1. Install TigerVNC once:

   ```powershell
   winget install --id TigerVNC.TigerVNC -e
   ```

2. In *Work*, open the menu of the task's row and press *View*. The screen opens in a window of its own.
3. Close that window, or press *Close the view* in the task's row. The task goes on working.

You see the task's own working state there, which nobody has reviewed yet. TigerVNC is not part of Porelo, and it reads
what that unreviewed work sends it. So keep it up to date with `winget upgrade --id TigerVNC.TigerVNC -e`.

In detail: [the view of a task's screen](design.md#the-view-of-a-tasks-screen).

## A terminal that takes no keys

You type or scroll in a task's terminal, and nothing happens.

1. Start the app as `porelo_frontend.exe --diagnose-terminal`.
2. Type and scroll in the terminal. You see every key and wheel event it receives, the bytes it would send, and
   what of them arrives in the WSL distribution.
3. Find all of it written to `porelo-terminal-diagnose.txt` in `%TEMP%`.
