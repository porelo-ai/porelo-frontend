# The interface on Windows

How to install it on Windows is on the [first page](index.md#windows); this page holds what is checked
there and what helps when something does not work.

**What each build checks.** Each build runs on GitHub's Windows runner: its tests run there, the ZIP and
the MSIX are built, and the MSIX is installed and started. A person's own Windows computer is not part of
that check. There, *This computer* is the WSL distribution the window reaches through `wsl.exe`, and
Porelo's command line, which the window asks for the organization, the identity and the vault, runs in
that distribution.

If typing or scrolling in a task's terminal does not work, `porelo_frontend.exe --diagnose-terminal`
shows every key and wheel event the terminal receives, the bytes it would send, and what of them
arrives in a WSL distribution, and writes it all to `porelo-terminal-diagnose.txt` in `%TEMP%`.
