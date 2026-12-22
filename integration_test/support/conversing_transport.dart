import 'remote.dart';

/// The scheme of the transport [conversingTransport] puts into the test machine's account.
const conversingScheme = 'echat';

/// Puts a transport of the scenario's own into the test machine's account, and takes it away when the scenario ends.
///
/// Porelo starts a task into a conversation only on a transport that keeps conversations apart. The real one needs the
/// machine's homeserver, which an account alone cannot have, so this one answers Porelo's verbs and carries nothing: a
/// message is held for a person before any transport is asked to send it. One already there that is not a scenario's is
/// refused, never written over.
Future<void> conversingTransport() async {
  const folder = r'"${XDG_DATA_HOME:-$HOME/.local/share}/porelo/adapters"';
  const mark = "# The transport of porelo-frontend's integration scenarios.";
  removeAfterwards(
    remove: 'f=$folder/$conversingScheme; if grep -qxF "$mark" "\$f/adapter" 2>/dev/null; then rm -rf "\$f"; fi',
    leftOver: 'ls -1 $folder',
    names: <String>[conversingScheme],
  );
  await onTheTestMachine('''
set -eu
d=$folder/$conversingScheme; f="\$d/adapter"
if [ -e "\$f" ] && ! grep -qxF "$mark" "\$f"; then echo "\$f is no scenario's" >&2; exit 1; fi
mkdir -p -m 755 "\$d"
cat > "\$f" <<'ADAPTER'
#!/usr/bin/python3
$mark
import json, sys
scheme, key = "$conversingScheme", "PORELO_${conversingScheme.toUpperCase()}_KEY"
args = sys.argv[1:]
if args[:1] == ["--limits"]:
    args = args[2:]
verb = args[0] if args else ""
lifecycle = ["setup", "enroll", "retire", "clear"]
def option(name):
    return args[args.index(name) + 1] if name in args else ""
if verb == "describe":
    print(json.dumps({"adapter": scheme, "services": [{"name": "transport", "contract": "Transport", "version": "1.0",
        "functions": ["send", "poll"] + lifecycle, "credentialKinds": ["token"]}], "scheme": scheme, "poll": True,
        "confirms": "handover", "max_bytes": 1048576, "hosts": [], "attests": [], "secrets": "input",
        "credentials": [{"name": key, "as": "env"}], "conversations": True,
        "lifecycle": lifecycle, "takes": []}))
    sys.exit(0)
sys.stdin.read()
room = option("--project") + "+" + option("--conversation")
if verb == "setup":
    print(json.dumps({"secrets": {key: room + "/relay"}, "account": {key: "account"}, "conversation": room,
        "reaches": ["127.0.0.1"], "admitted": True}))
elif verb == "enroll":
    print(json.dumps({"secrets": {key: room + "/" + option("--task")}, "address": "@" + option("--task")}))
elif verb == "clear":
    print('{"removed": []}')
elif verb in ("retire", "poll"):
    print("{}")
else:
    sys.exit(75 if verb == "send" else 64)
ADAPTER
chmod 700 "\$f"
"\$f" describe >/dev/null
''');
}
