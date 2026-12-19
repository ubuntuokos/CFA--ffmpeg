#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# CFA--ffmpeg full validation (CFA4-DEV-RULES-BEFEJEZES-001 FINAL 1.3, 5. szakasz, 5e–5f, D7, D10).
# EDITOR is a checkout of ubuntuokos/CFA4-editor (at least packaging/ and scripts/dev/fetch-ffmpeg.sh).
# Its packaging/ffmpeg-version.env pins version and hashes (R5.11: the only place). What the
# editor's own scripts already check is NOT repeated here (5f): fetch-ffmpeg.sh downloads the
# archive, checks its hash, layout, files and version (and apv_vulkan for a Vulkan build);
# stage-ffmpeg.sh, which builds the .deb/tarball/AppImage/Flatpak, checks the licence (GPL-3, no
# nonfree, no x264/x265 in the base build), the licence files and that every library comes from
# an Ubuntu package. This script adds only what nothing else checks: the release's GitHub digest
# and .sha256 file against the pinned hash, the README/SOURCE.md hashes, and the HOST packages.
#
#   scripts/ci/validate-release.sh docs EDITOR              SOURCE.md and README.md hashes
#   scripts/ci/validate-release.sh archive EDITOR UBUNTU    one archive (UBUNTU: 24.04 or 26.04),
#                                                           on a host of the same Ubuntu release
# Needs: bash, curl, xz, tar, sha256sum; for "archive" also gh (GH_TOKEN), sudo, apt-get,
# dpkg-query, flock, readelf, patchelf (stage-ffmpeg.sh).
set -euo pipefail

die() { echo "::error::$*" >&2; exit 1; }

# Plain KEY=VALUE lines only; the file is parsed, never sourced.
env_value() {
  local key="$1" value
  value="$(awk -F= -v k="$key" '$1 == k { sub(/^[^=]*=/, ""); print; exit }' "$ENV_FILE")"
  [[ "$value" =~ ^[A-Za-z0-9._/-]+$ ]] || die "$key is missing or malformed in $ENV_FILE"
  printf '%s' "$value"
}

# Every README line with the hash names its own Ubuntu release and never the other one, and at
# least one such line exists (a swapped table row fails).
readme_row_has() {
  local ubuntu="$1" sha="$2" other="$3" lines
  lines="$(grep -F -- "$sha" README.md || true)"
  [[ -n "$lines" ]] || die "README.md: the Ubuntu ${ubuntu} SHA-256 is not ${sha}"
  # grep . >/dev/null reads all input (grep -q could stop early: SIGPIPE under pipefail).
  if grep -vF -- "$ubuntu" <<<"$lines" | grep . >/dev/null || grep -F -- "$other" <<<"$lines" >/dev/null; then
    die "README.md: the Ubuntu ${ubuntu} SHA-256 ${sha} stands in a line that is not the Ubuntu ${ubuntu} row"
  fi
}

check_docs() {
  local source_sha sha24 sha26 tag
  source_sha="$(env_value CFA4_FFMPEG_SOURCE_SHA256)"
  sha24="$(env_value CFA4_FFMPEG_PREBUILT_SHA256_UBUNTU_24_04)"
  sha26="$(env_value CFA4_FFMPEG_PREBUILT_SHA256_UBUNTU_26_04)"
  tag="$(env_value CFA4_FFMPEG_PREBUILT_TAG)"
  grep -qF "$source_sha" SOURCE.md || die "SOURCE.md: the source SHA-256 is not $source_sha"
  readme_row_has "24.04" "$sha24" "26.04"
  readme_row_has "26.04" "$sha26" "24.04"
  grep -qF "$tag" README.md || die "README.md does not name the release tag $tag"
  echo "SOURCE.md and README.md match $ENV_FILE (tag $tag)."
}

# Removes the download directory, and the installation only if this run created it.
tmp=""
installed_prefix=""
cleanup() {
  [[ -z "$tmp" ]] || rm -rf "$tmp"
  [[ -z "$installed_prefix" ]] || sudo rm -rf -- "$installed_prefix"
}

check_archive() {
  local ubuntu="$1" version repo tag key expected asset digest host prefix listed listed_name lock_fd
  [[ "$ubuntu" == 24.04 || "$ubuntu" == 26.04 ]] || die "unsupported Ubuntu release: $ubuntu"
  # shellcheck source=/dev/null
  host="$(. /etc/os-release && echo "${ID:-}:${VERSION_ID:-}")"
  [[ "$host" == "ubuntu:$ubuntu" ]] || die "this host is $host, the archive is for ubuntu:$ubuntu"

  version="$(env_value CFA4_FFMPEG_VERSION)"
  repo="$(env_value CFA4_FFMPEG_PREBUILT_REPO)"
  tag="$(env_value CFA4_FFMPEG_PREBUILT_TAG)"
  key="CFA4_FFMPEG_PREBUILT_SHA256_UBUNTU_${ubuntu//./_}"
  expected="$(env_value "$key")"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || die "$key is not a SHA-256"
  [[ "$repo" == "${GITHUB_REPOSITORY:-ubuntuokos/CFA--ffmpeg}" ]] \
    || die "CFA4_FFMPEG_PREBUILT_REPO is $repo, not this repository"
  asset="cfa4-ffmpeg-${version}-ubuntu${ubuntu}-x86_64.tar.xz"
  prefix="/opt/cfa4/ffmpeg-${version}"
  # One archive check per host at a time: the lock is held until exit, so the EXIT trap (which
  # removes only the prefix this run installed) finishes before another run can check the prefix.
  exec {lock_fd}>/tmp/cfa4-validate-release.lock  # fixed path: TMPDIR may differ per run
  flock -n "$lock_fd" || die "another validate-release.sh archive run is active on this host"
  [[ ! -e "$prefix" ]] || die "$prefix already exists on this host"

  # 1. The release asset's GitHub digest and its .sha256 file are the pinned hash.
  digest="$(gh api "repos/${repo}/releases/tags/${tag}" \
    --jq ".assets[] | select(.name == \"${asset}\") | .digest")"
  [[ "$digest" == "sha256:${expected}" ]] \
    || die "GitHub digest of ${asset} is '${digest:-missing}', expected sha256:${expected}"
  tmp="$(mktemp -d)"
  trap cleanup EXIT
  curl --fail --location --show-error --silent --retry 5 --retry-all-errors --retry-delay 5 \
    --proto '=https' --tlsv1.2 "https://github.com/${repo}/releases/download/${tag}/${asset}.sha256" \
    --output "${tmp}/${asset}.sha256"
  read -r listed listed_name < "${tmp}/${asset}.sha256" || die "${asset}.sha256 is empty"
  [[ "$listed" == "$expected" && "$listed_name" == "$asset" ]] \
    || die "${asset}.sha256 says '${listed} ${listed_name}', expected '${expected} ${asset}'"

  # 2. The Ubuntu packages the archive names in HOST must be installable, and must be present
  #    before the editor's installer runs the binaries. HOST is read from a hash-checked copy.
  curl --fail --location --show-error --silent --retry 5 --retry-all-errors --retry-delay 5 \
    --proto '=https' --tlsv1.2 "https://github.com/${repo}/releases/download/${tag}/${asset}" \
    --output "${tmp}/${asset}"
  [[ "$(sha256sum "${tmp}/${asset}" | awk '{print $1}')" == "$expected" ]] \
    || die "${asset} does not match the pinned hash"
  mapfile -t packages < <(tar -xJOf "${tmp}/${asset}" "ffmpeg-${version}/share/doc/ffmpeg/HOST" \
    | awk '/^Ubuntu packages/ { list = 1; next } list && /^  [a-z0-9][a-z0-9.+-]*$/ { print $1 } list && !/^  / { list = 0 }')
  [[ "${#packages[@]}" -gt 0 ]] || die "HOST lists no Ubuntu packages"
  # Only the missing ones: an install of an already present package (libc6) would upgrade it.
  # binutils (readelf) and patchelf are what stage-ffmpeg.sh needs.
  mapfile -t absent < <(for package in "${packages[@]}" binutils patchelf; do
    dpkg-query -W -f='${Status}' "$package" 2>/dev/null | grep -q 'ok installed' || echo "$package"
  done)
  if [[ "${#absent[@]}" -gt 0 ]]; then
    echo "Installing: ${absent[*]}"
    sudo apt-get update -qq
    sudo apt-get install -y -qq --no-install-recommends "${absent[@]}"
  fi
  rm -f -- "${tmp}/${asset}"

  # 3. Download, hash, layout, files, version: the editor's own installer (not repeated here).
  installed_prefix="$prefix"
  "$EDITOR/scripts/dev/fetch-ffmpeg.sh" || die "fetch-ffmpeg.sh (CFA4-editor) refused ${asset}"
  # fetch-ffmpeg.sh runs only ffmpeg; the release contract (README) also ships a working ffprobe.
  [[ -x "${prefix}/bin/ffprobe" ]] || die "${asset} has no bin/ffprobe"
  local probe_version
  probe_version="$("${prefix}/bin/ffprobe" -version 2>/dev/null | awk 'NR==1 {print $3}')" \
    || die "bin/ffprobe in ${asset} does not run"
  [[ "$probe_version" == "$version" ]] \
    || die "bin/ffprobe in ${asset} reports version '${probe_version}', expected ${version}"

  # 4. Licence, licence files, no patent-restricted library, every dependency from an Ubuntu
  #    package: the editor's packaging step (stage-ffmpeg.sh), run as for a bundle.
  "$EDITOR/packaging/linux/stage-ffmpeg.sh" --build "$prefix" --dest "${tmp}/stage" --bundle \
    --depends-out "${tmp}/depends.txt" || die "stage-ffmpeg.sh (CFA4-editor) refused ${asset}"
  echo "Package Depends: $(tr '\n' ' ' < "${tmp}/depends.txt")"
  echo "${asset}: digest and .sha256 match the pinned hash; fetch-ffmpeg.sh and stage-ffmpeg.sh accept it on Ubuntu ${ubuntu}."
}

[[ $# -ge 2 ]] || die "usage: $0 docs EDITOR | archive EDITOR UBUNTU"
mode="$1"
EDITOR="$(cd "$2" && pwd)" || die "$2 is not a directory"
ENV_FILE="$EDITOR/packaging/ffmpeg-version.env"
[[ -s "$ENV_FILE" ]] || die "$ENV_FILE is missing or empty"
case "$mode" in
  docs) check_docs ;;
  archive)
    [[ $# -eq 3 ]] || die "usage: $0 archive EDITOR UBUNTU"
    [[ -x "$EDITOR/scripts/dev/fetch-ffmpeg.sh" && -x "$EDITOR/packaging/linux/stage-ffmpeg.sh" ]] \
      || die "$EDITOR lacks scripts/dev/fetch-ffmpeg.sh or packaging/linux/stage-ffmpeg.sh"
    check_archive "$3"
    ;;
  *) die "unknown mode: $mode" ;;
esac
