#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# CFA--ffmpeg full validation (CFA4-DEV-RULES-BEFEJEZES-001 FINAL 1.1, 5. szakasz, D7).
# The pinned values come from the CFA4-editor packaging/ffmpeg-version.env (R5.11: the hash is
# pinned only there); this script checks that this repository's release and documents match it.
#
#   scripts/ci/validate-release.sh docs ENV_FILE              SOURCE.md and README.md hashes
#   scripts/ci/validate-release.sh archive ENV_FILE UBUNTU    one archive (UBUNTU: 24.04 or 26.04),
#                                                             on a host of the same Ubuntu release
# Needs: bash, curl, xz, sha256sum, tar; for "archive" also gh (GH_TOKEN), sudo and apt-get.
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
  if grep -vF -- "$ubuntu" <<<"$lines" | grep -q . || grep -qF -- "$other" <<<"$lines"; then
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
  local ubuntu="$1" version min repo tag key expected asset digest host prefix missing first
  [[ "$ubuntu" == 24.04 || "$ubuntu" == 26.04 ]] || die "unsupported Ubuntu release: $ubuntu"
  # shellcheck source=/dev/null
  host="$(. /etc/os-release && echo "${ID:-}:${VERSION_ID:-}")"
  [[ "$host" == "ubuntu:$ubuntu" ]] || die "this host is $host, the archive is for ubuntu:$ubuntu"

  version="$(env_value CFA4_FFMPEG_VERSION)"
  min="$(env_value CFA4_FFMPEG_MIN_VERSION)"
  repo="$(env_value CFA4_FFMPEG_PREBUILT_REPO)"
  tag="$(env_value CFA4_FFMPEG_PREBUILT_TAG)"
  key="CFA4_FFMPEG_PREBUILT_SHA256_UBUNTU_${ubuntu//./_}"
  expected="$(env_value "$key")"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || die "$key is not a SHA-256"
  [[ "$repo" == "${GITHUB_REPOSITORY:-ubuntuokos/CFA--ffmpeg}" ]] \
    || die "CFA4_FFMPEG_PREBUILT_REPO is $repo, not this repository"
  asset="cfa4-ffmpeg-${version}-ubuntu${ubuntu}-x86_64.tar.xz"
  prefix="/opt/cfa4/ffmpeg-${version}"

  # 1. The release asset's GitHub digest is the pinned hash.
  digest="$(gh api "repos/${repo}/releases/tags/${tag}" \
    --jq ".assets[] | select(.name == \"${asset}\") | .digest")"
  [[ "$digest" == "sha256:${expected}" ]] \
    || die "GitHub digest of ${asset} is '${digest:-missing}', expected sha256:${expected}"

  # 2. The downloaded archive and its .sha256 file give the same hash.
  tmp="$(mktemp -d)"
  trap cleanup EXIT
  for file in "$asset" "${asset}.sha256"; do
    curl --fail --location --show-error --silent --retry 5 --retry-all-errors --retry-delay 5 \
      --proto '=https' --tlsv1.2 "https://github.com/${repo}/releases/download/${tag}/${file}" \
      --output "${tmp}/${file}"
  done
  [[ "$(awk 'NR == 1 { print $1 }' "${tmp}/${asset}.sha256")" == "$expected" ]] \
    || die "${asset}.sha256 does not hold the pinned hash"
  (cd "$tmp" && sha256sum --check --strict "${asset}.sha256")
  printf '%s  %s\n' "$expected" "${tmp}/${asset}" | sha256sum --check --strict --quiet

  # 3. One top-level directory, ffmpeg-VERSION/, as fetch-ffmpeg.sh requires.
  # Literal comparison of the first path component (no regular expression: "." in the version).
  if ! tar -tJf "${tmp}/${asset}" | awk -F/ -v root="ffmpeg-${version}" '$1 != root { bad = 1 } END { exit bad }'; then
    die "unexpected paths in ${asset}"
  fi
  [[ ! -e "$prefix" ]] || die "$prefix already exists on this host"
  sudo mkdir -p /opt/cfa4
  installed_prefix="$prefix"
  sudo tar -xJf "${tmp}/${asset}" -C /opt/cfa4 --no-same-owner
  [[ -s "${prefix}/share/doc/ffmpeg/BUILDINFO" ]] || die "BUILDINFO is missing"
  [[ -s "${prefix}/share/doc/ffmpeg/HOST" ]] || die "HOST is missing"

  # 4. Install the Ubuntu packages the archive names, then the binaries must load and run.
  mapfile -t packages < <(awk '/^Ubuntu packages/ { list = 1; next } list && /^  [a-z0-9][a-z0-9.+-]*$/ { print $1 } list && !/^  / { list = 0 }' \
    "${prefix}/share/doc/ffmpeg/HOST")
  [[ "${#packages[@]}" -gt 0 ]] || die "HOST lists no Ubuntu packages"
  # Only the missing ones: an install of an already present package (libc6) would upgrade it.
  mapfile -t absent < <(for package in "${packages[@]}"; do
    dpkg-query -W -f='${Status}' "$package" 2>/dev/null | grep -q 'ok installed' || echo "$package"
  done)
  if [[ "${#absent[@]}" -gt 0 ]]; then
    echo "Installing: ${absent[*]}"
    sudo apt-get update -qq
    sudo apt-get install -y -qq --no-install-recommends "${absent[@]}"
  fi
  for tool in ffmpeg ffprobe; do
    missing="$(ldd "${prefix}/bin/${tool}" | awk '$2 == "=>" && $3 == "not" { print $1 }')"
    [[ -z "$missing" ]] || die "${tool}: libraries not found: ${missing//$'\n'/ }"
    first="$("${prefix}/bin/${tool}" -hide_banner -version | head -n 1)"
    echo "$first"
    [[ "$(awk '{ print $3 }' <<<"$first")" == "$version" ]] || die "${tool} is not version ${version}"
  done
  [[ "$(printf '%s\n%s\n' "$min" "$version" | sort -V | head -n 1)" == "$min" ]] \
    || die "version ${version} is older than CFA4_FFMPEG_MIN_VERSION ${min}"
  echo "${asset}: digest, .sha256 and pinned hash agree; FFmpeg ${version} runs on Ubuntu ${ubuntu}."
}

[[ $# -ge 2 ]] || die "usage: $0 docs ENV_FILE | archive ENV_FILE UBUNTU"
mode="$1"
ENV_FILE="$2"
[[ -s "$ENV_FILE" ]] || die "$ENV_FILE is missing or empty"
case "$mode" in
  docs) check_docs ;;
  archive) [[ $# -eq 3 ]] || die "usage: $0 archive ENV_FILE UBUNTU"; check_archive "$3" ;;
  *) die "unknown mode: $mode" ;;
esac
