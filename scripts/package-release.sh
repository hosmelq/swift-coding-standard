#!/usr/bin/env bash
set -euo pipefail

[[ $# -eq 1 ]] || { echo "Usage: scripts/package-release.sh <version>" >&2; exit 64; }

version="$1"
root="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$version" != "$(cat "$root/VERSION")" ]]; then
  echo "Version $version does not match VERSION ($(cat "$root/VERSION"))." >&2
  exit 1
fi

name="swift-coding-standard-$version"
dist="$root/dist"
mkdir -p "$dist"
staging="$(mktemp -d "${TMPDIR:-/tmp}/swift-coding-standard.XXXXXX")"
trap 'rm -rf "$staging"' EXIT

share="$staging/$name/share/swift-coding-standard"
mkdir -p "$staging/$name/bin" "$share"
install -m 0755 "$root/bin/swift-coding-standard" "$staging/$name/bin/"
install -m 0644 "$root/config/.swiftformat" "$root/config/.swiftlint.yml" "$root/VERSION" "$share/"

COPYFILE_DISABLE=1 tar -czf "$dist/$name.tar.gz" -C "$staging" "$name"
echo "$dist/$name.tar.gz"
