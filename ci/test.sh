#!/usr/bin/env bash
# The `test` check: the steps of ci.yml's `test` job on its Linux leg ("Unit and widget tests (linux)"). The Windows leg
# stays on GitHub Actions. yggdrasil.yml runs it in the pinned Ubuntu image from the repository's root, and keeps
# coverage/lcov.info as the build's artifact.
#
# Both platforms run this suite because of the goldens: the shell goldens hold text, and text is the one thing a
# renderer does differently on each operating system. A golden made on one and only ever checked on the other is a
# golden nobody is checking.
#
# It does the `analyze` check's work first (ci/analyze.sh: generated files in sync, analysis, layering rules, the
# webview_cef fork, the Linux installer), so a mistake there fails it within minutes, and `analyze` is redundant: the
# two set up the same Flutter SDK and packages.
#
# YGG_CPUS, when yggdrasil sets it, is the number of processors the check may use: the suites run at most that many test
# files at once. Unset, `flutter test` picks its own number as before.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "== The analyze check's work (ci/analyze.sh)"
bash ci/analyze.sh

# shellcheck source=ci/flutter-env.sh
. ci/flutter-env.sh

# window_manager and screen_retriever are bindings to nativeapi, whose C++ core is compiled by a build hook the first
# time `flutter test` runs: it needs a C++ compiler, pkg-config and the GTK, X11 and Xi headers.
ensure_packages clang g++ pkg-config libgtk-3-dev libx11-dev libxi-dev

flutter pub get

# IR-11: a key present in one language and absent from the other fails the build. The parity test in test/core/l10n is
# what enforces it, and it is part of the suite below: it ran a second time on its own before, a run of its own to compile
# and start for a test the full run repeats anyway, and a parity failure fails this check by name either way.
echo "== Test with coverage (localization parity included)"
bash ci/unit-suite.sh

# IR-02: proven against the fixture package, so what runs here is the plugin itself rather than a reimplementation of its
# logic. Linux only: it exercises the analyzer plugin, which has no platform-dependent behaviour to catch.
echo "== Layering rules against the fixtures"
flutter test analysis_test --timeout 5x ${YGG_CPUS:+--concurrency="$YGG_CPUS"}
