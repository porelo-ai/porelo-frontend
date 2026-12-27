# shellcheck shell=bash
# Artifactory over curl, for the jobs that publish: sourced, never run. No client is downloaded where the token is.
#
# Needs ART_BASE (the address with /artifactory); JF_ACCESS_TOKEN for art_put alone. The token reaches curl as its
# config on standard input: never a command line, never a file. Every call runs under pinned_retry. What an answer says
# is the caller's to judge: a 2xx, 3xx or 4xx ends the call, and only a 5xx or no answer is tried again.

# shellcheck source=../.github/actions/porelo-fetch/pinned.sh
. "${BASH_SOURCE[0]%/*}/../.github/actions/porelo-fetch/pinned.sh" || return 1

# art_attempt <code file> <body file> <curl arguments>...: one attempt. The header is printed anew in each, since a
# standard input is spent after the first.
art_attempt() {
    local code_file=$1 body=$2 code status=0
    shift 2
    # Ended as a stall by the same numbers as a pinned download; https alone.
    local limits=(--proto '=https' --proto-redir '=https' --connect-timeout 30 --speed-limit 1024 --speed-time 60)
    if [ -n "${art_with_token:-}" ]; then
        code=$(printf 'header = "Authorization: Bearer %s"\n' "$JF_ACCESS_TOKEN" |
            curl -sS "${limits[@]}" -o "$body" -w '%{http_code}' -K - "$@") || status=$?
    else
        code=$(curl -sSL "${limits[@]}" -o "$body" -w '%{http_code}' "$@") || status=$?
    fi
    printf '%s\n' "$code" >"$code_file"
    case $status:$code in
    0:[234]??) return 0 ;;
    esac
    echo "Artifactory answered HTTP ${code:-000} (curl exit $status)" >&2
    return 1
}

# art_call <body file> <curl arguments>...: the call, its status in art_code; a failure when no answer came.
art_call() {
    local code_file status=0
    code_file=$(mktemp)
    # A statement of its own, never a condition: pinned_retry asks for that of a function.
    set +e
    pinned_retry --attempt "${ART_ATTEMPT:-600}" "Artifactory" art_attempt "$code_file" "$@"
    status=$?
    set -e
    art_code=$(cat "$code_file")
    rm -f -- "$code_file"
    return "$status"
}

# art_put <file> <path>: uploads the file, and nothing but a file; both checksums go with it, so Artifactory refuses
# other bytes.
art_put() {
    local answer
    [ -n "${JF_ACCESS_TOKEN:+set}" ] || {
        echo "::error::secrets.JF_ACCESS_TOKEN is not set" >&2
        return 1
    }
    # curl sends a folder as an empty file of its name.
    [ -f "$1" ] || {
        echo "::error::$1 is no file" >&2
        return 1
    }
    answer=$(mktemp)
    local art_with_token=1
    art_call "$answer" -T "$1" \
        -H "X-Checksum-Sha1: $(sha1sum "$1" | cut -d' ' -f1)" \
        -H "X-Checksum-Sha256: $(sha256sum "$1" | cut -d' ' -f1)" \
        "$ART_BASE/$2" || {
        rm -f -- "$answer"
        return 1
    }
    case $art_code in
    2??) rm -f -- "$answer" ;;
    *)
        echo "::error::the upload of $2 was answered HTTP $art_code: $(head -c 2000 "$answer")" >&2
        rm -f -- "$answer"
        return 1
        ;;
    esac
}

# art_get <path> <file>: reads a file without a token into <file>; the status is in art_code. A failure when no answer
# came.
art_get() {
    art_call "$2" "$ART_BASE/$1"
}

# art_there <path>: 0 when a HEAD without a token is answered 200, 1 on a 404; any other answer ends the script.
art_there() {
    art_call /dev/null -I "$ART_BASE/$1" || exit 1
    case $art_code in
    200) return 0 ;;
    404) return 1 ;;
    *)
        echo "::error::Artifactory answered HTTP $art_code for $1" >&2
        exit 1
        ;;
    esac
}
