"""Puts the simulated model's files into an account of a test VM, and the account's own back.

Usage: simulated_model_files.py take|back RUN PORT, with the program's certificate on standard input for take.
After a line `provider-a` there, the declaration of the stub agent's provider follows, where the run needs that one too.
Sent to the VM by tool/simulated_model.sh, which says what the files are for.
"""
import os
import re
import shutil
import sys

what, run, port = sys.argv[1:4]
home = os.path.expanduser("~")
config = os.environ.get("XDG_CONFIG_HOME") or home + "/.config"
data = os.environ.get("XDG_DATA_HOME") or home + "/.local/share"
state = os.environ.get("XDG_STATE_HOME") or home + "/.local/state"
folder = state + "/porelo-frontend/simulated-model"
packaged = "/usr/share/porelo/providers/anthropic.yaml"
files = {
    "ca-certificates.pem": config + "/porelo/ca-certificates.pem",
    "anthropic.yaml": data + "/porelo/providers/anthropic.yaml",
    "provider-a.yaml": data + "/porelo/providers/provider-a.yaml",
}


def read(path):
    try:
        with open(path, "rb") as file:
            return file.read()
    except FileNotFoundError:
        return None


def write(path, content, mode):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    part = f"{path}.{run}.part"
    try:
        with open(os.open(part, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode), "wb") as file:
            file.write(content)
            file.flush()
            os.fsync(file.fileno())
        os.chmod(part, mode)
        os.replace(part, path)
    except BaseException:
        os.unlink(part)
        raise


def mode_of(path):
    return os.stat(path).st_mode & 0o777


def owner():
    return (read(folder + "/owner") or b"").decode().strip()


def to_the_model(name, provider):
    provider, found = re.subn(rb"(?m)^upstream:.*$", f"upstream: https://127.0.0.1:{port}".encode(), provider)
    if found != 1:
        sys.exit(f"walk: the provider file {name} names {found} upstreams instead of one")
    return provider


def take():
    if os.path.lexists(folder):
        if owner() == run:
            return  # They still stand as this run put them there.
        sys.exit(f"walk: the account still has the simulated model's files of {owner() or 'another run'}; take that run "
                 f"away first with tool/walk_idea.sh clean. What the account had is kept in {folder}")
    provider = read(files["anthropic.yaml"]) or read(packaged)
    if provider is None:
        sys.exit("walk: no provider anthropic of porelo here: install the package porelo-providers")
    certificate, _, stub = sys.stdin.buffer.read().partition(b"\nprovider-a\n")
    trusted = read(files["ca-certificates.pem"])
    ours = {
        "ca-certificates.pem": (trusted + b"\n" if trusted else b"") + certificate,
        "anthropic.yaml": to_the_model("anthropic", provider),
    }
    if stub:
        ours["provider-a.yaml"] = to_the_model("provider-a", stub)
    for name in ours:
        if os.path.islink(files[name]):
            sys.exit(f"walk: {files[name]} is a link, which a walk does not replace")
    made = f"{folder}.{run}"
    shutil.rmtree(made, ignore_errors=True)
    os.makedirs(made, mode=0o700)
    write(made + "/owner", run.encode(), 0o600)
    for name in ours:
        kept = read(files[name])
        if kept is not None:
            write(f"{made}/{name}.kept", kept, mode_of(files[name]))
        write(f"{made}/{name}.ours", ours[name], 0o600)
    os.rename(made, folder)
    for name in ours:
        write(files[name], ours[name], 0o600)


def back():
    shutil.rmtree(f"{folder}.{run}", ignore_errors=True)
    for path in files.values():
        if os.path.lexists(f"{path}.{run}.part"):
            os.unlink(f"{path}.{run}.part")
    if not os.path.lexists(folder) or owner() != run:
        return
    changed = []
    for name, path in files.items():
        if not os.path.exists(f"{folder}/{name}.ours"):
            continue
        kept, now = read(f"{folder}/{name}.kept"), read(path)
        if now == kept:
            continue
        if now != read(f"{folder}/{name}.ours"):
            changed.append(path)
        elif kept is None:
            os.unlink(path)
        else:
            write(path, kept, mode_of(f"{folder}/{name}.kept"))
    if changed:
        sys.exit(f"walk: changed during the run and left as they are: {', '.join(changed)}; as before the run: {folder}")
    shutil.rmtree(folder)


{"take": take, "back": back}[what]()
