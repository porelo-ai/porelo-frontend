# Porelo Control Tower on Linux

You have a computer with Ubuntu 26.04, Debian 13, Fedora 43, Fedora 44 or RHEL 10 and want to see an agent work on it.

This page takes you there in this order:

1. [Install Porelo Control Tower](#1-install-the-app) from Porelo's package repository.
2. [Let work run on this computer](#2-let-work-run-on-this-computer).
3. [Open the app](#3-open-the-app).

## 1. Install the app

The commands ask for your password, since they install packages. They name two sources of Porelo's packages:

- **Releases**: the finished versions.
- **Snapshots**: the builds of the newest state.

Your system takes the newer version of the two.

The commands fetch Porelo's key and store it only if its fingerprint is the right one. Otherwise they say so, and you
should stop there.

### Ubuntu and Debian

```bash
sudo apt install -y ca-certificates curl gnupg
curl -fsSL https://fuinorg.jfrog.io/artifactory/api/security/keypair/porelo-packages/public -o /tmp/porelo.asc \
  && [ "$(gpg --show-keys --with-colons /tmp/porelo.asc | grep '^fpr:')" = 'fpr:::::::::BF27A2FA637F505CAFBE431768D19D175D904415:' ] \
  && sudo gpg --yes --dearmor -o /usr/share/keyrings/porelo.gpg < /tmp/porelo.asc \
  || echo "The key was not fetched or is not Porelo's, so none was stored." >&2
sudo tee /etc/apt/sources.list.d/porelo.list <<'EOF'
deb [signed-by=/usr/share/keyrings/porelo.gpg] https://fuinorg.jfrog.io/artifactory/porelo-dist-deb releases main
deb [signed-by=/usr/share/keyrings/porelo.gpg] https://fuinorg.jfrog.io/artifactory/porelo-dist-deb snapshots main
EOF
sudo apt update
sudo apt install porelo-frontend
```

### Fedora and RHEL 10

```bash
sudo dnf install -y curl gnupg2
curl -fsSL https://fuinorg.jfrog.io/artifactory/api/security/keypair/porelo-packages/public -o /tmp/porelo.asc \
  && [ "$(gpg --show-keys --with-colons /tmp/porelo.asc | grep '^fpr:')" = 'fpr:::::::::BF27A2FA637F505CAFBE431768D19D175D904415:' ] \
  && [ "$(grep -o 'BEGIN PGP' /tmp/porelo.asc | wc -l)" = 1 ] \
  && sudo install -m 644 /tmp/porelo.asc /etc/pki/rpm-gpg/RPM-GPG-KEY-porelo \
  || echo "The key was not fetched or is not Porelo's, so none was stored." >&2
sudo tee /etc/yum.repos.d/porelo.repo <<'EOF'
[porelo]
name=Porelo
baseurl=https://fuinorg.jfrog.io/artifactory/porelo-dist-rpm/releases
enabled=1
gpgcheck=0
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-porelo

[porelo-snapshots]
name=Porelo snapshots
baseurl=https://fuinorg.jfrog.io/artifactory/porelo-dist-rpm/snapshots
enabled=1
gpgcheck=0
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-porelo
EOF
sudo dnf install porelo-frontend
```

`dnf` shows the key's fingerprint and asks whether to import it, once for each source. Answer yes only if it is
`BF27A2FA637F505CAFBE431768D19D175D904415`.

## 2. Let work run on this computer

You can skip this part if you only want to watch and drive other machines over ssh.

1. Open *Porelo Control Tower* among your applications and press *Add a machine…* in the title bar.
2. **Where**: choose *This computer*.
3. **What it gets**: choose at least one agent, such as *Claude Code*.
4. **Check and start**: read what will run, and start. The computer asks for your password. Its SSH settings, its
   firewall and its name stay as they are.
5. At the end a terminal asks twice for a passphrase. It opens Porelo's vault, where your sign-ins are kept. Nobody can
   read it back to you, so keep it in your password manager.

[Porelo's own first steps](https://porelo-ai.github.io/core/getting-started/) name the other agents and what to do when
a check fails.

## 3. Open the app

Open *Porelo Control Tower* among your applications if it is not open yet, and go on with the [first steps](index.md#first-steps).

A newer version comes with your system's updates.

## See a task's screen

You want to watch what a task shows on its screen, or click in it yourself.

1. Install TigerVNC once:

   ```bash
   sudo apt install tigervnc-viewer   # Ubuntu and Debian
   sudo dnf install tigervnc          # Fedora
   ```

   RHEL 10 has no package of it. There *View* works only if you install TigerVNC's `vncviewer` another way.

2. In *Work*, open the menu of the task's row and press *View*. The screen opens in a window of its own.
3. Close that window, or press *Close the view* in the task's row. The task goes on working.

You see the task's own working state there, which nobody has reviewed yet. TigerVNC is not part of Porelo, and it reads
what that unreviewed work sends it. So keep it up to date: it comes with your system's updates.

In detail: [Design](design.md).
