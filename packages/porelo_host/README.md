# porelo_host

The interface's host lifecycle and private bundle utilities, implemented in pure Dart for Linux and Windows.
`HostRun` sets up a server the person gives by its address and SSH host key, over ssh as root, and takes Porelo off
it again. It rents no server and gives none back. A teardown whose down play did not finish never says that Porelo
is off.

`HostFiles` creates bundles only from commits signed by the verified project-admin signer set. `HostFileWriter`
stages complete files privately, protects them with Linux permissions or current-user Windows ACLs, and refuses
a conflicting destination. The upload boundary checks file names, digests and ownership without following links.
No helper generates person or laptop keys, installs local trust, or prompts for host secrets.

`porelo-host give-token` asks for a forge's token in the terminal it runs in, typed, from a variable or from a KeePassXC
file, and hands it to the host over ssh on standard input alone.

`porelo-host keep-identity` keeps a running server's identity in a KeePassXC file, `show-code` shows its ed25519 host key
as 13 groups to be written down, and `bring-identity` puts the identity of a lost server, from either, on the new one
that `up` then sets up as it. All three compare the key with the one the server's card names, and say no word of the
server's own errors.

The package build still carries the collection identified by `lib/src/collection.dart` beside `porelo-host`.
`porelo-host --collection-info` exposes that identity for packaging. The final Core and host setup adapters and
a real interoperability check are required before signed-state setup can be used from the shipped command.
