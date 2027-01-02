#!/usr/bin/env bash
# The simulated model of a walk: a small test program that answers the tasks' agent from fixed answers in place of a
# provider. Sourced by tool/walk_idea.sh, which says what a walk is; nothing here runs by itself.
#
# The program is porelo-simulated-model of porelo-adapters, in the version the profile simulated-model of pom.xml pins.
# It runs on this computer, and an ssh tunnel leads to it from a port of the VM's own 127.0.0.1, so the VM needs no Java.
# Porelo there takes it for the provider `anthropic`: the account gets a provider file with its address and its
# certificate among the authorities Porelo trusts, and the run's own vault holds an invented key for that address and no
# other provider's. The files are kept beside and put back on every ending, a kept run's too; a resume takes them again.
#
# The fixed answers are tool/simulated-model/<test>.answers.yml; a test without that file runs with a real model. The
# report holds them in model/: the program's results, one folder for each attempt, and requests.txt, the requests of the
# last attempt without anything that differs between two runs.
#
# It uses of its caller: here, vm, ssh_options, on_vm, test, report, run, name and work.
# shellcheck disable=SC2154 # the caller's, as just named

# The model the tasks are started with: one the provider anthropic serves, so that no start is refused for its name.
# shellcheck disable=SC2034 # read by the caller
readonly SIMULATED_TASK_MODEL=claude-haiku-5-5
readonly MODEL_MAIN=org.fuin.porelo.simulated.model.Main

# The port of the VM the tunnel listens on, chosen at the first start; a resume needs the same one again, since the
# provider file and the key name it.
model_port=''
model_pid='' model_tunnel='' model_watch='' model_results=''

# Whether the test has fixed answers.
has_answers() { [ -f "$here/tool/simulated-model/$1.answers.yml" ]; }

# What this computer needs for the program, checked before anything is touched: a Java with the web server module, openssl
# and the program itself, which Maven fetches where its class path is older than pom.xml.
model_checked() {
    local cp=$here/build/simulated-model-cp.txt tool
    model_java=${JAVA_HOME:+$JAVA_HOME/bin/}java
    for tool in openssl "$model_java"; do
        command -v "$tool" >/dev/null || {
            echo "walk: no $tool on this computer, which the simulated model needs" >&2
            return 1
        }
    done
    "$model_java" --list-modules 2>/dev/null | grep -q '^jdk\.httpserver@2[5-9]' || {
        echo "walk: $model_java is no Java 25 with the module jdk.httpserver, which the simulated model needs" >&2
        return 1
    }
    if [ ! -s "$cp" ] || [ "$here/pom.xml" -nt "$cp" ]; then
        mkdir -p "$here/build"
        (cd "$here" && ./mvnw -B -q -s settings.xml -Psimulated-model dependency:build-classpath \
            "-Dmdep.outputFile=$cp") </dev/null >&2 || {
            rm -f "$cp"
            echo "walk: the simulated model could not be fetched: ./mvnw -Psimulated-model dependency:build-classpath" >&2
            return 1
        }
    fi
}

# Starts the program and its tunnel. Each attempt has a folder of its own, since the program takes up no results.
start_the_model() {
    local folder=$report/model attempt=1 address local_port
    (umask 077 && mkdir -p "$folder")
    # Kept with a kept run: the VM trusts this very certificate.
    [ -s "$folder/cert.pem" ] && [ -s "$folder/key.pem" ] ||
        openssl req -x509 -newkey rsa:2048 -nodes -days 3 -subj /CN=simulated-model -addext subjectAltName=IP:127.0.0.1 \
            -keyout "$folder/key.pem" -out "$folder/cert.pem" 2>"$work/openssl" || {
        cat "$work/openssl" >&2
        return 1
    }
    while [ -e "$folder/results-$attempt" ]; do attempt=$((attempt + 1)); done
    model_results=$folder/results-$attempt
    "$model_java" -cp "$(cat "$here/build/simulated-model-cp.txt")" "$MODEL_MAIN" \
        --answers "$here/tool/simulated-model/$test.answers.yml" --certificate "$folder/cert.pem" --key "$folder/key.pem" \
        --results "$model_results" --port 0 </dev/null >"$folder/program-$attempt.log" 2>&1 &
    model_pid=$!
    for _ in $(seq 150); do
        [ ! -s "$model_results/address" ] || break
        kill -0 "$model_pid" 2>/dev/null || break
        sleep 0.2
    done
    address=$(cat "$model_results/address" 2>/dev/null) || address=''
    local_port=${address##*:}
    [[ $local_port =~ ^[0-9]+$ ]] || {
        echo "walk: the simulated model does not start:" >&2
        cat "$folder/program-$attempt.log" >&2
        return 1
    }
    env -u SSH_AUTH_SOCK SSH_ASKPASS_REQUIRE=never ssh -x -N "${ssh_options[@]}" -o ExitOnForwardFailure=yes \
        -o ServerAliveInterval=15 -o ServerAliveCountMax=8 -R "127.0.0.1:${model_port:-0}:127.0.0.1:$local_port" "$vm" \
        </dev/null >"$folder/tunnel-$attempt.log" 2>&1 &
    model_tunnel=$!
    for _ in $(seq 150); do
        [ -z "$model_port" ] || break
        kill -0 "$model_tunnel" 2>/dev/null || break
        model_port=$(sed -n 's/^Allocated port \([0-9][0-9]*\) for remote forward.*/\1/p' "$folder/tunnel-$attempt.log" | head -1)
        sleep 0.2
    done
    # The handshake alone, with the certificate the tasks' requests will meet: a request would be one without an answer.
    # shellcheck disable=SC2015 # either failing ends the start
    [ -n "$model_port" ] && on_vm "python3 -I -c '
import socket, ssl, sys, time
trust = ssl.create_default_context(cadata=sys.stdin.read())
for left in range(30, -1, -1):
    try:
        with socket.create_connection((\"127.0.0.1\", $model_port), 5) as plain, trust.wrap_socket(plain, server_hostname=\"127.0.0.1\"):
            break
    except OSError as refused:
        if not left:
            sys.exit(f\"walk: 127.0.0.1:$model_port on the VM: {refused}\")
        time.sleep(0.5)'" <"$folder/cert.pem" || {
        echo "walk: no tunnel leads from $vm to the simulated model:" >&2
        cat "$folder/tunnel-$attempt.log" >&2
        return 1
    }
    kill -0 "$model_tunnel" 2>/dev/null || {
        echo "walk: the tunnel from $vm to the simulated model ended:" >&2
        cat "$folder/tunnel-$attempt.log" >&2
        return 1
    }
    echo "walk: the simulated model answers at https://127.0.0.1:$model_port on $vm, from $test.answers.yml"
}

# Takes and puts back the run's files of the account on the VM. What it keeps lies in one folder, made whole under another
# name first and moved into place, so a half kept file is never put back; its owner is the run, so a second walk neither
# keeps the first one's files as the person's nor puts them back under it.
model_files() {
    on_vm "python3 -I -c \"\$(cat <<'PY'
$(cat "$here/tool/simulated_model_files.py")
PY
)\" $1 '$name' '${model_port:-0}'"
}

# The account's own files for the provider and the authorities, kept, and the run's in their place. Where the answers
# refuse a key, the stub agent's provider too, as the step that starts the stub declares it.
take_the_model_files() {
    {
        cat "$report/model/cert.pem"
        if grep -q '^refused:' "$here/tool/simulated-model/$test.answers.yml"; then
            printf '\nprovider-a\n'
            sed -n "/<<'YAML'\$/,/^YAML\$/p" "$here/integration_test/step/the_test_machine_has_porelos_stub_agent.dart" | sed '1d;$d'
        fi
    } | model_files take
}
# shellcheck disable=SC2329 # run by the caller's cleanup
put_back_the_model_files() { model_files back </dev/null; }

# Ends the window's part as soon as nothing it waits for can come any more: a request without an answer, after which the
# program refuses every other, or the program or its tunnel gone.
watch_the_model() {
    (
        while :; do
            reason=''
            if [ -e "$model_results/missing.json" ]; then
                reason='a request without an answer'
            elif ! kill -0 "$model_pid" 2>/dev/null; then
                reason='the simulated model ended'
            elif ! kill -0 "$model_tunnel" 2>/dev/null; then
                reason='the tunnel to the simulated model ended'
            fi
            [ -z "$reason" ] || break
            sleep 1
        done
        printf '%s\n' "$reason" >"$model_results/stopped.txt"
        echo "walk: $reason; the window's part is ended" >&2
        for _ in $(seq 5); do
            on_vm "if [ -f ~/$run/pid ]; then kill -TERM -- -\$(cat ~/$run/pid) 2>/dev/null || true; fi" </dev/null && break
            sleep 2
        done
    ) &
    model_watch=$!
}

end_the_watch() {
    [ -z "$model_watch" ] || kill "$model_watch" 2>/dev/null || true
    model_watch=''
}

# What the requests in the results folder $1 say of the answers of the test $2, as a sorted list in the file $3 and in
# words: false where a request had no answer, where the watch ended the window, or where an answer was not asked for
# within $4 seconds, so that the agent did not come to its end. A program that serves another test too has its requests
# left out of the list. With $5 above 1, the step a run begins at, only the conversations it held are judged.
judge_the_model() {
    python3 -I - "$1" "$here/tool/simulated-model/$2.answers.yml" "$3" "$4" "${5:-1}" <<'EOF'
import json, os, re, sys, time
results, answers, listed, wait, first_step = sys.argv[1:]
def read():
    with open(os.path.join(results, "requests.jsonl"), encoding="utf-8") as lines:
        return [json.loads(line) for line in lines if line.endswith("\n")]
# The names of a conversation's answers, as the files of answers of this folder are written: a list's entry at two
# spaces, an answer's at six.
expected, conversation, part = [], None, None
for line in open(answers, encoding="utf-8"):
    if top := re.match(r"([a-z]+):", line):
        part = top[1]
    elif part == "conversations" and (entry := re.match(r"  - name: (.+?)\s*$", line)):
        conversation = entry[1]
    elif part == "conversations" and (entry := re.match(r"      - name: (.+?)\s*$", line)):
        expected.append((conversation, entry[1]))
    elif part == "refused" and (entry := re.match(r"  - name: (.+?)\s*$", line)):
        expected.append((None, entry[1]))
if not expected:
    sys.exit(f"walk: no answer could be read in {answers}")
def unused(requests):
    asked = {(each["conversation"], each["answer"]) for each in requests}
    held = {conversation for conversation, _ in asked}
    return [each for each in expected if each not in asked and (first_step == "1" or each[0] in held)]
stopped = os.path.join(results, "stopped.txt")
missing = os.path.join(results, "missing.json")
# The agent's last words may come after the window saw what it waited for.
until = time.monotonic() + int(wait)
while unused(read()) and not os.path.exists(missing) and not os.path.exists(stopped) and time.monotonic() < until:
    time.sleep(1)
ours = {conversation for conversation, _ in expected} | {None}
requests = [each for each in read() if each["conversation"] in ours]
with open(listed, "w", encoding="utf-8") as out:
    for each in sorted(requests, key=lambda r: (r["conversation"] or "-", r["number"] or 0, r["answer"] or "")):
        out.write(f"{each['conversation'] or '-'} {each['number'] or 0}: {each['answer'] or 'no answer'}\n")
said = []
if os.path.exists(missing):
    said.append(json.load(open(missing, encoding="utf-8"))["message"])
elif os.path.exists(stopped):
    said.append(open(stopped, encoding="utf-8").read().strip())
elif any(each["answer"] is None for each in requests):
    said.append("a request had no answer")
said += [f"never asked for: {answer}{f' of {conversation}' if conversation else ''}" for conversation, answer in unused(requests)]
for each in said:
    print(f"walk: the simulated model: {each}")
if not said:
    given = len({(each["conversation"], each["answer"]) for each in requests})
    print(f"walk: the simulated model gave {given} of its {len(expected)} answers, to {len(requests)} requests")
sys.exit(1 if said else 0)
EOF
}

# The program, its tunnel and the watch end with the script, a kept run's too: a resume starts them again.
# shellcheck disable=SC2329 # run by the caller's cleanup
stop_the_model() {
    end_the_watch
    local each
    for each in "$model_tunnel" "$model_pid"; do
        [ -z "$each" ] || kill "$each" 2>/dev/null || true
    done
    model_tunnel='' model_pid=''
}

# What the tasks' logs under the folder $1, one folder each with vault.log and resolver.log, say of the providers they
# reached: false where there is no task, where a log is missing, where a task's broker sent its requests to another
# address than one on 127.0.0.1, or where a name of a provider was given to a task. The providers' names are the ones of
# the files in the folder $2.
judge_the_tasks_logs() {
    python3 -I - "$1" "$2" <<'EOF'
import pathlib, re, sys

tasks, providers = map(pathlib.Path, sys.argv[1:])
hosts = set()
for file in providers.glob("*.yaml"):
    hosts |= {host.lower() for host in re.findall(r"https://([A-Za-z0-9.-]+)", file.read_text())}
hosts.discard("127.0.0.1")
wrong = [] if hosts else [f"no provider's address is known from {providers}"]
folders = sorted(each for each in tasks.glob("*") if each.is_dir())
if not folders:
    wrong.append("no task's logs were read")
for folder in folders:
    missing = [name for name in ("vault.log", "resolver.log") if not (folder / name).is_file()]
    if missing:
        wrong.append(f"{folder.name} has no {' and no '.join(missing)}")
        continue
    sent = re.findall(r"^upstream +(\S+)", (folder / "vault.log").read_text(errors="replace"), re.M)
    if not sent:
        wrong.append(f"{folder.name}: vault.log names no upstream")
    wrong += [f"{folder.name}: its requests went to {each}" for each in sent if not each.startswith("https://127.0.0.1:")]
    for line in (folder / "resolver.log").read_text(errors="replace").splitlines():
        words = [word.lower().rstrip(".") for word in line.split()]
        if words and words[-1] != "refused":
            wrong += [f"{folder.name}: it was given the address of {word}" for word in words if word in hosts]
if wrong:
    sys.exit("walk: the tasks' logs: " + "; ".join(sorted(set(wrong))))
print(f"walk: the logs of {len(folders)} task(s) name no provider but the simulated model")
EOF
}
