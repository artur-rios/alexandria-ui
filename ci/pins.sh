# shellcheck shell=bash
# shellcheck disable=SC2034 # the variables are read by the scripts that source this file
# The versions this repository builds against, in one place. Sourced by the other scripts under ci/ and read by the
# two GitHub Actions workflows that remain (.github/workflows/ci.yml and release-windows.yml), so a Windows build
# and a Linux one cannot disagree about them. Not run on its own.
#
# FLUTTER_VERSION is pinned rather than "whatever stable is today", because pubspec.lock is committed and is the real
# pin: the Flutter SDK constrains its own pinned packages, so a newer SDK rewrites the lock during `flutter pub get`
# and the build then runs against dependencies nobody chose. It must match the SDK the committed lock was resolved
# with. Upgrading is a deliberate change to both, never a side effect of a fresh runner.
# FLUTTER_SHA256 comes from https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json; change
# it together with FLUTTER_VERSION (Renovate proposes the version only, so its pull request must carry the new
# checksum too, or ci/flutter-env.sh stops at the checksum).
#
# renovate: datasource=github-tags depName=flutter/flutter versioning=regex:^(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)$
FLUTTER_VERSION=3.50.4
FLUTTER_SHA256=42e2c5ae1fb14b1653570b17d5f7b30d11cc3fb412d03e695ef8150bb8abf468

# The core is a separate repository. Building it here rather than committing a binary keeps the shared library out of
# git history and makes a drift between the two repositories fail the build instead of going unnoticed.
#
# Pinned to a commit rather than tracking `main`, so that a core change lands here deliberately: re-vendoring the header
# and regenerating the bindings is part of moving CORE_REF, and a moving target would make the drift check pass against
# whatever the core happened to be that morning. The checks, the release build and both Windows workflows read this one
# value, so a release links against the commit the integration suite ran against (ci/analyze.sh refuses a value that is
# not a full commit id, because a tag or a branch could build twice and ship two different cores).
#
# The default address is GitHub's read-only mirror of alexandria-api; ALEXANDRIA_API_URL points the scripts at another
# copy (the Forgejo repository, a local clone).
#
# The 0.7 line of the core (alexandria-api#163, merged into its develop): authentication is gone. The seven
# `alexandria_auth_*` calls and the Windows owner check were removed, no call takes a `token` any more (the parameters
# that remain keep their order), result code 2 (`*_ERR_UNAUTHORIZED`) is retired in every family, and the
# `ALEXANDRIA_AUTH_*` settings are ignored. It added `alexandria_library_set_pinned`, `alexandria_library_set_favorite`,
# `alexandria_library_rename` and `alexandria_catalog_stats_json`, and a library's JSON now carries `pinned` and
# `favorite`. This application accepts `>=0.7.0 <0.8.0`. Until the release the pin is the develop merge commit; it moves
# to the `v0.7.0` merge commit before this application is released. The pin and the vendored header move together: the
# drift check in ci/integration.sh is exactly the guard against them moving apart.
CORE_REPOSITORY=artur-rios/alexandria-api
CORE_REF=51a25737895b74c2df1adda56c6c3edd793ac9a5

# The Rust toolchain that builds the core (the workflows used dtolnay/rust-toolchain@stable, which was 1.99.1). Jenkins
# installs it with rustup (RUSTUP_VERSION's rustup-init, checked against RUSTUP_SHA256) in ci/core.sh; the GitHub workflows
# that build the core (ci.yml's integration and sandboxed page engine jobs, release-windows.yml) read RUST_VERSION from here
# and install exactly it with dtolnay/rust-toolchain, so no build floats on `stable`.
#
# renovate: datasource=github-tags depName=rust-lang/rust
RUST_VERSION=1.101.0
# renovate: datasource=github-tags depName=rust-lang/rustup
RUSTUP_VERSION=1.29.4
RUSTUP_SHA256=dd881cd289f588cae10e098b675fe77e2dc66cba7246a2ef2381f33a0f363c13

# sccache, which ci/core.sh runs as Cargo's RUSTC_WRAPPER when yggdrasil gives the check a compiler cache (SCCACHE_DIR):
# the release's x86_64 musl build, checked against the SHA-256 the release publishes beside it.
SCCACHE_VERSION=0.23.0
SCCACHE_SHA256=14a7dbbc66390341a5107c442d01e2c79b384d9730eaa5e480c7fbb75133fecb # sccache-v0.23.0-x86_64-unknown-linux-musl.tar.gz

# The CEF distribution webview_cef's Linux build downloads (third_party/webview_cef/third/download.cmake, which checks
# its SHA-1). ci/cef.sh keeps it in yggdrasil's download cache when the check has one, checked against this SHA-256 (the
# one the CDN publishes beside the archive, as <archive>.sha256) every time before it is used. CEF_VERSION must be
# download.cmake's: ci/cef.sh stops when they differ, so a CEF bump changes both, and this checksum with them.
CEF_VERSION=149.0.4+g2f1bfd8+chromium-149.0.7827.156
CEF_SHA256=846550dd60e91cb923cb2363de45a1f3f7cd42243ed984cb51fb40592ca9124f # cef_binary_<CEF_VERSION>_linux64.tar.bz2
