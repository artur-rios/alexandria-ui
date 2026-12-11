# shellcheck shell=bash
# The CEF distribution webview_cef's Linux build needs, from yggdrasil's download cache. Sourced by ci/integration.sh,
# not run.
#
#     cef_from_download_cache
#
# The plugin's CMake (third_party/webview_cef/third/download.cmake) downloads CEF into third/cef the first time a build
# configures, about 650 MB, checked against its SHA-1, and leaves it be while third/cef/version.txt names the archive.
# Without YGG_DOWNLOAD_CACHE this does nothing else, and the build downloads it as it always did. With it (yggdrasil's
# docs/setup.md, "Package caches"), the archive is kept there (ci/download.sh), checked against ci/pins.sh's
# CEF_SHA256, and unpacked into third/cef by download.cmake's own prepare_prebuilt_files, served from the cache instead
# of the CDN: it checks the SHA-1 again, applies the same fix-up and writes the same version.txt, so the build finds
# CEF in place. Needs ci/pins.sh sourced first, and cmake.

# shellcheck source=ci/download.sh
. ci/download.sh

cef_from_download_cache() {
  local plugin=$PWD/third_party/webview_cef
  local downloads
  downloads=$(sed -n 's/^set(CEF_VERSION "\(.*\)")$/\1/p' "$plugin/third/download.cmake")
  if [ "$downloads" != "$CEF_VERSION" ]; then
    echo "ci/pins.sh: CEF_VERSION is $CEF_VERSION, but third_party/webview_cef/third/download.cmake downloads" \
      "'$downloads'. Change CEF_VERSION and CEF_SHA256 with it." >&2
    return 1
  fi
  [ -n "${YGG_DOWNLOAD_CACHE:-}" ] || return 0

  local archive=cef_binary_${CEF_VERSION}_linux64.tar.bz2
  # The CDN's path has each '+' percent-encoded.
  cached_download "https://cef-builds.spotifycdn.com/${archive//+/%2B}" "$CEF_SHA256" "$archive" || return 1

  local work
  work=$(mktemp -d)
  cat > "$work/prepare.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
include("$plugin/third/download.cmake")
set(cef_prebuilt_path "file://$YGG_DOWNLOAD_CACHE/$archive")
prepare_prebuilt_files("$plugin/third/cef")
EOF
  # download.cmake works in the current directory (its prebuilt.zip), so in a directory of its own.
  (cd "$work" && cmake -P prepare.cmake) || { rm -rf "$work"; return 1; }
  rm -rf "$work"
}
