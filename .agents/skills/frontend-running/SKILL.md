---
name: frontend-running
description: porelo-frontend: running the interface. Use when starting or debugging the frontend.
---

# frontend-running

### Running it

    dart tool/mock_daemon.dart                  # prints a socket and a situation to choose
    PORELO_SOCKET=<that socket> flutter run -d linux
    dart run build_runner build && dart format test/features integration_test   # after editing a feature
    dart tool/analyze.dart                      # stays at "No issues found"
    flutter test --exclude-tags 'repo || tool || live'   # the app's tests
    flutter test --tags repo test/repo          # the repository's own checks, alone for a change to documents
    flutter test --tags tool test/tool          # the build's and the packaging's scripts
    tool/e2e.sh                                 # the integration leg, against PORELO_E2E_HOST
    tool/rehearse_window.sh check --vm …        # a move rehearsed in the window, in a VM, against a rented host
    tool/walk_idea.sh check --vm …              # a real idea walked to Finished in the window, in a VM, against its porelo
    tool/walk_each_machine.sh run …             # each of three test machines planning its own projects, the window on one
    flutter build linux --release && tool/package.sh

- **`dart tool/analyze.dart`, never `flutter analyze`**, which rewrites `analysis_options.yaml` with an exclude
  block that silences findings.
- **Dart is formatted with plain `dart format lib test integration_test tool`**, by the repository's own
  settings: never with `-l`, and never `packages/` (`packages/xterm` is not kept formatted). After
  `build_runner`, `dart format test/features integration_test` comes before the generated tests are compared.
- **A new worktree runs `bash tool/pub_get.sh`, which gets the app's, `packages/porelo_host`'s and
  `packages/porelo_mock`'s packages, before its first `dart format` or `dart analyze`**: without resolved
  packages the include of `analysis_options.yaml` fails, `dart format` rewraps about 1100 files at 80 columns
  and analyze reports thousands of errors.
- **A development window beside a planner run from source needs nothing set**: the window's planning block starts
  no planner, uses whichever answers at the address file, and finds the one from source again once it writes its
  address after a restart.
- **The mock daemon is started with a deadline** (`timeout 20 dart tool/mock_daemon.dart`): it reads
  keys, a closed standard input is no key, and it runs on otherwise.
- **The Linux desktop toolchain is `clang`, `cmake`, `ninja`, `pkg-config`, `libgtk-3-dev` and
  `libsecret-1-dev`**; `flutter doctor -v` says what is missing.
- **Before a commit, its message passes the Build's check**: `java -cp "$(cat build/jdk-cp.txt)"
  org.fuin.porelo.release.Main check-commits origin/main..HEAD`, with `build/jdk-cp.txt` from a current Maven build.
- **A whole suite runs with `TMPDIR` on a disk with room**: its `dart_test.*` folders and logs grow large, and a
  `/tmp` held in memory fills.
- **Skills it uses:** `dart-add-unit-test`, `dart-build-cli-app`, `dart-collect-coverage`,
  `dart-generate-test-mocks`, `dart-resolve-package-conflicts`, `dart-run-static-analysis`,
  `dart-use-path-package`, `dart-use-pattern-matching`, `dart-use-primary-constructors`,
  `dart-write-documentation`, `flutter-add-integration-test`, `flutter-add-widget-test`,
  `flutter-apply-architecture-best-practices`, `flutter-build-responsive-layout`,
  `flutter-fix-layout-issues`, `flutter-implement-json-serialization`.
