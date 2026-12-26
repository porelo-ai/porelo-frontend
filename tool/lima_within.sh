# shellcheck shell=bash
# Sourced by the scripts of the Build's job against a Lima VM. macOS has no `timeout`, and a command that hangs would take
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
