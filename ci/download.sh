# shellcheck shell=bash
# Downloads of files whose SHA-256 is pinned, through yggdrasil's download cache when the check has one. Sourced by
# ci/core.sh and ci/cef.sh, not run.
#
#     pinned_download <url> <sha256> <name> <destination>   a checked copy of <url> at <destination>
#     cached_download <url> <sha256> <name>                 the same, kept as $YGG_DOWNLOAD_CACHE/<name> (needs it set)
#
# YGG_DOWNLOAD_CACHE (yggdrasil's docs/setup.md, "Package caches") is a directory for what a check's script fetches by
# itself. Without it, pinned_download downloads and checks the file as the scripts always did. With it, the file is
# kept there under <name>, which says its version, downloaded only when it is missing, and checked against <sha256>
# every time before it is used: a cached file is trusted no more than a downloaded one. A cached copy that fails the
# check is downloaded again.

# _download <url> <file>: <url> to <file>, retried as the scripts did.
_download() {
  curl --fail --silent --show-error --location --retry 3 -o "$2" "$1"
}

# _checked <sha256> <file>: whether <file> has that SHA-256.
_checked() {
  echo "$1  $2" | sha256sum -c --status -
}

cached_download() {
  local url=$1 sha256=$2 name=$3
  local cached=$YGG_DOWNLOAD_CACHE/$name
  mkdir -p "$YGG_DOWNLOAD_CACHE" || return 1
  if [ -f "$cached" ] && _checked "$sha256" "$cached"; then
    echo "ci/download.sh: $name from the download cache"
    return 0
  fi
  if [ -e "$cached" ]; then
    echo "ci/download.sh: $name in the download cache does not have its pinned SHA-256: downloading it again" >&2
    rm -f "$cached"
  fi
  echo "ci/download.sh: downloading $name into the download cache"
  _download "$url" "$cached.part" || { rm -f "$cached.part"; return 1; }
  if ! _checked "$sha256" "$cached.part"; then
    echo "ci/download.sh: $url does not have the pinned SHA-256 $sha256" >&2
    rm -f "$cached.part"
    return 1
  fi
  mv "$cached.part" "$cached"
}

pinned_download() {
  local url=$1 sha256=$2 name=$3 destination=$4
  if [ -n "${YGG_DOWNLOAD_CACHE:-}" ]; then
    cached_download "$url" "$sha256" "$name" || return 1
    cp "$YGG_DOWNLOAD_CACHE/$name" "$destination" || return 1
  else
    _download "$url" "$destination" || return 1
  fi
  echo "$sha256  $destination" | sha256sum -c -
}
