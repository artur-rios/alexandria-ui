# shellcheck shell=bash
# Builds the Alexandria core (alexandria-api's alexandria-ffi library) at the commit ci/pins.sh pins. Sourced by
# ci/integration.sh and ci/release-build.sh, not run. It replaces the workflows' second checkout, dtolnay/rust-toolchain,
# Swatinem/rust-cache and the apt-get of ffmpeg's development libraries.
#
#     build_core            clones the core into $CORE_DIR (default: core) and builds it
#
# Afterwards the library is $CORE_DIR/target/release/libalexandria_ffi.so and the generated header is
# $CORE_DIR/crates/alexandria-ffi/src/header.h. ALEXANDRIA_API_URL overrides where the core is cloned from (default:
# GitHub's read-only mirror). CARGO_HOME and RUSTUP_HOME (default: under $HOME) can be kept between runs to skip the
# toolchain download.
#
# yggdrasil's package cache for Rust (its docs/setup.md, "Package caches"), each used only when the check is given it,
# so that elsewhere (your own machine, the release agent) nothing changes:
#   YGG_RUSTUP_CACHE    becomes RUSTUP_HOME: the pinned toolchain is installed once, not in every check.
#   YGG_DOWNLOAD_CACHE  keeps rustup-init and sccache's release, each checked against its pinned SHA-256 (ci/download.sh).
#   YGG_CARGO_CACHE     $CARGO_HOME/registry and git become links into it: the crates Cargo downloads are kept.
#   SCCACHE_DIR         sccache (pinned in ci/pins.sh) becomes Cargo's RUSTC_WRAPPER, keeping the dependencies' compiled
#                       crates there (CARGO_INCREMENTAL=0: sccache can't cache an incremental build). Its server stops
#                       when the script exits, writing what it still holds and its statistics to the log.
# rust_cache is mosaic-ui's (its ci/lib/rust.sh), with sccache's download going through ci/download.sh.
#
# Needs ci/pins.sh and ci/apt-packages.sh sourced first.

# shellcheck source=ci/download.sh
. ci/download.sh

rust_cache() {
  if [ -n "${YGG_CARGO_CACHE:-}" ]; then
    local part
    mkdir -p "$CARGO_HOME"
    for part in registry git; do
      mkdir -p "$YGG_CARGO_CACHE/$part"
      if [ ! -L "$CARGO_HOME/$part" ]; then
        rm -rf "${CARGO_HOME:?}/$part"
        ln -s "$YGG_CARGO_CACHE/$part" "$CARGO_HOME/$part"
      fi
    done
  fi
  if [ -n "${SCCACHE_DIR:-}" ]; then
    local sccache_home release=sccache-v$SCCACHE_VERSION-x86_64-unknown-linux-musl
    sccache_home=$(mktemp -d)
    pinned_download "https://github.com/mozilla/sccache/releases/download/v$SCCACHE_VERSION/$release.tar.gz" \
      "$SCCACHE_SHA256" "$release.tar.gz" "$sccache_home/sccache.tar.gz"
    tar -xzf "$sccache_home/sccache.tar.gz" -C "$sccache_home" --strip-components=1 "$release/sccache"
    RUSTC_WRAPPER=$sccache_home/sccache
    CARGO_INCREMENTAL=0
    SCCACHE_IDLE_TIMEOUT=0
    export RUSTC_WRAPPER CARGO_INCREMENTAL SCCACHE_IDLE_TIMEOUT
    trap '"$RUSTC_WRAPPER" --stop-server >&2 || true' EXIT
  fi
}

build_core() {
  local core_dir=${CORE_DIR:-core}
  local url=${ALEXANDRIA_API_URL:-https://github.com/${CORE_REPOSITORY}.git}

  # ffmpeg-next's ffmpeg-sys-next needs the ffmpeg C development libraries at build time (and clang for bindgen).
  ensure_packages ca-certificates curl git build-essential pkg-config clang \
    libavformat-dev libavcodec-dev libavutil-dev libavfilter-dev libavdevice-dev libswscale-dev libswresample-dev

  export CARGO_HOME=${CARGO_HOME:-$HOME/.cargo}
  export RUSTUP_HOME=${YGG_RUSTUP_CACHE:-${RUSTUP_HOME:-$HOME/.rustup}}
  export PATH="$CARGO_HOME/bin:$PATH"
  if ! command -v rustc >/dev/null 2>&1 || ! rustc --version | grep -q "^rustc $RUST_VERSION "; then
    local work
    work=$(mktemp -d)
    echo "ci/core.sh: installing Rust $RUST_VERSION"
    pinned_download "https://static.rust-lang.org/rustup/archive/${RUSTUP_VERSION}/x86_64-unknown-linux-gnu/rustup-init" \
      "$RUSTUP_SHA256" "rustup-init-${RUSTUP_VERSION}-x86_64-unknown-linux-gnu" "$work/rustup-init"
    chmod +x "$work/rustup-init"
    "$work/rustup-init" -y --no-modify-path --profile minimal --default-toolchain "$RUST_VERSION"
    rm -rf "$work"
  fi

  # A commit is fetched by its id: it is not necessarily the tip of any branch.
  rm -rf "$core_dir"
  git init --quiet "$core_dir"
  git -C "$core_dir" remote add origin "$url"
  git -C "$core_dir" fetch --quiet --depth 1 origin "$CORE_REF"
  git -C "$core_dir" -c advice.detachedHead=false checkout --quiet FETCH_HEAD

  rust_cache
  (cd "$core_dir" && cargo build --release -p alexandria-ffi)
}
