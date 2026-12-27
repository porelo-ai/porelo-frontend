# Porelo Control Tower on Windows

You have a Windows computer and want to see an agent work, on this computer or on a machine you reach over ssh.

This page takes you there in this order:

1. [Install Git](#1-install-git).
2. [Download Porelo Control Tower](#2-download-the-app) and [check it](#3-check-the-download).
3. [Install or unpack it](#4-install-or-unpack-the-app).
4. [Let work run on this computer](#5-let-work-run-on-this-computer), if you want that.

## 1. Install Git

The app reads your organization with Git, which Windows does not have by itself. Install
[Git for Windows](https://gitforwindows.org).

## 2. Download the app

1. Open the [releases](https://fuinorg.jfrog.io/artifactory/porelo-dist-windows/releases/), or, for the newest
   state, the [snapshots](https://fuinorg.jfrog.io/artifactory/porelo-dist-windows/snapshots/).
2. Open the folder with the highest number.
3. Choose one of two ways, and click its files, so that they lie in your *Downloads* folder:
    - **Installed as an app (MSIX)**, in the Start menu: the file ending in `.msix`, `porelo-msix.cer` and `SHA256SUMS`.
      You need to be an administrator once.
    - **Unpacked into a folder (ZIP)**: the file ending in `.zip` and `SHA256SUMS`. You need no administrator, so it
      suits a computer you may not install on.

If an older download of Porelo still lies there, delete its files first. Both ways use the same list of machines, so you
can change from one to the other later.

## 3. Check the download

Open *PowerShell* from the Start menu, and show the checksums that were published:

```powershell
cd ~\Downloads; Get-Content .\SHA256SUMS
```

Then show the checksum of your file. For the MSIX:

```powershell
(Get-FileHash .\porelo-frontend-*-windows-x64.msix -Algorithm SHA256).Hash.ToLower()
```

For the ZIP:

```powershell
(Get-FileHash .\porelo-frontend-*-windows-x64.zip -Algorithm SHA256).Hash.ToLower()
```

It must be the same as the one in front of your file's name in `SHA256SUMS`. If it is not, do not open the file.
Delete it and download it again.

## 4. Install or unpack the app

### Installed as an app (MSIX)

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

### Unpacked into a folder (ZIP)

1. Unpack the whole ZIP into a folder of its own.
2. Start `porelo_frontend.exe` in that folder.

The ZIP is not signed. A newer version is unpacked into a new folder beside the old one, or over it.

## 5. Let work run on this computer

You can skip this part if you only want to watch and drive other machines over ssh.

Porelo runs on Linux, and on Windows that is WSL.

1. If you have no WSL distribution yet, install one in PowerShell:

    ```powershell
    wsl --install -d Ubuntu-26.04
    ```

2. In the app's side bar, under *My machines*, open this computer's page and press *Set it up in WSL…*.
   Type a name under *What to call it*, such as `My PC`, and press *Next*.
3. Choose the distribution and press *Check it*.
4. Choose at least one agent, such as *Claude Code*. The app shows every command before it runs it. Press *Yes,
   run these lines*.
5. Once the checks are done, press *Watch it*.

The app checks the key of Porelo's package repository against the fingerprint it carries. That fingerprint is only as
trustworthy as the file the app came in, which is why the check above comes first.

Now go on with the [first steps](index.md#first-steps).

## Extra: be sure that our build made the file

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
  `wsl.exe`: the default one, or else the first that has one. A stopped one is not looked into and counts as having one;
  the distributions of Docker Desktop, Podman and Rancher Desktop never do. The local vault is that distribution's.
- Setting up a server, giving it its token and taking Porelo off it need no WSL: `porelo-host` beside the app does it
  over Windows' own ssh and ssh agent. The forge's host key comes from the `known_hosts` of your Windows account.
- *Set it up in WSL…* on this computer's page puts a Porelo into a distribution.

## A distribution that is stopped

The app never starts a stopped WSL distribution. The machine's page and its *Health* then say *Stopped* and how to
start it, and it is reached again by itself once it runs.

## A terminal that takes no keys

You type or scroll in a task's terminal, and nothing happens.

1. Start the app as `porelo_frontend.exe --diagnose-terminal`.
2. Type and scroll in the terminal. You see every key and wheel event it receives, the bytes it would send, and
   what of them arrives in the WSL distribution.
3. Find all of it written to `porelo-terminal-diagnose.txt` in `%TEMP%`.
