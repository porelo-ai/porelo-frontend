# shellcheck shell=bash
# Sourced by the scripts of the nightly job against a Lima VM. macOS has no `timeout`, and a command that hangs would take
# the time in which the job says whose fault a failure is.

# Runs a command for so many seconds at most, then ends it with every process of its group; its status, or 124.
within() { # <seconds> <command>...
    perl -e '
        my $most = shift;
        defined(my $run = fork) or exit 126;
        if (!$run) { setpgrp(0, 0); exec @ARGV or exit 127 }
        setpgrp($run, $run);
        $SIG{ALRM} = sub { kill "KILL", -$run; kill "KILL", $run; waitpid $run, 0; exit 124 };
        alarm $most;
        waitpid $run, 0;
        exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
    ' "$@"
}

# Lima's own way into a VM, over no connection it holds already.
inside() { # <seconds> <the VM's folder> <the VM's name> <command for its shell>
    within "$1" ssh -F "$2/ssh.config" -o ControlMaster=no -o ControlPath=none -o BatchMode=yes \
        -o ConnectTimeout=15 "lima-$3" "$4" </dev/null
}

# Passes on what it reads, without what has the form of a secret.
masks() {
    perl -ne '
        if (/-----BEGIN [A-Z ]*PRIVATE KEY/) { $key = 1; print "[a private key, not kept]\n" }
        if ($key) { $key = 0 if /-----END [A-Z ]*PRIVATE KEY/; next }
        s{(://)[^/\s@]+@}{$1\[not kept]@}g;
        s{\b(authorization|bearer|basic|passw(?:or)?d|passphrase|token|secret|api[_-]?key)\b(["\x27]?\s*[:=]\s*|\s+(?=\S*\d))(["\x27]?)(?:(?:bearer|basic|token)\s+)?[^\s"\x27,;]+}{$1$2$3\[not kept]}gi;
        s{\b(bearer|basic)(\s+)[A-Za-z0-9+/_.=\-]{8,}}{$1$2\[not kept]}gi;
        s{\b(?:gh[a-z]_|github_pat_|glpat-|sk-|xox[a-z]-|AKIA|AGE-SECRET-KEY-|eyJ)[A-Za-z0-9_.\-]{8,}}{[not kept]}g;
        # A digest or an id is one case of hexadecimal digits; a long word of both cases and digits is neither.
        s{(?<![A-Za-z0-9+/_\-])(?=[A-Za-z0-9+_\-]*[a-z])(?=[A-Za-z0-9+_\-]*[A-Z])(?=[A-Za-z0-9+_\-]*\d)[A-Za-z0-9+_\-]{32,}={0,2}}{[not kept]}g;
        print;
    '
}
