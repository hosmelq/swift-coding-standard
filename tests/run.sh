#!/usr/bin/env bash
# Runs the same scenarios against the in-repo CLI and the packaged release.
set -euo pipefail

root="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(cat "$root/VERSION")"
work="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/swift-coding-standard-tests.XXXXXX")" && pwd)"
trap 'rm -rf "$work"' EXIT

passed=0
failed=0
output=""
status=0

run() {
  status=0
  output="$("$@" 2>&1)" || status=$?
}

ok() {
  passed=$((passed + 1))
  printf '  ok    %s\n' "$1"
}

fail() {
  failed=$((failed + 1))
  printf '  FAIL  %s (exit %s)\n%s\n' "$1" "$status" "$output"
}

expect_success() { if [[ $status -eq 0 ]]; then ok "$1"; else fail "$1"; fi; }
expect_failure() { if [[ $status -ne 0 ]]; then ok "$1"; else fail "$1"; fi; }
expect_output() { if [[ "$output" == *"$2"* ]]; then ok "$1"; else fail "$1"; fi; }
refute_output() { if [[ "$output" != *"$2"* ]]; then ok "$1"; else fail "$1"; fi; }

# Creates an empty consumer project and moves into it.
project() {
  local dir="$work/$label/$1"
  mkdir -p "$dir"
  cd "$dir"
}

clean_file() {
  printf 'import Foundation\n\nlet greeting = "hello"\n' >"$1"
}

force_unwrap_file() {
  printf 'let number: Int? = 1\nlet forced = number!\n' >"$1"
}

scenarios() {
  local cli="$1"

  project clean
  clean_file Clean.swift
  run "$cli" check
  expect_success "clean file passes check"

  project format
  printf 'import UIKit\nimport Foundation\n\nstruct Box {\n    let size = 1;\n}\n' >Messy.swift
  run "$cli" check
  expect_failure "unformatted file fails check"
  expect_output "check reports the indentation" "(indent)"
  expect_output "check also runs lint after a format failure" "Done linting"
  run "$cli" fmt
  expect_success "fmt succeeds"
  run "$cli" check
  expect_success "formatted file passes check"

  project lint
  force_unwrap_file Unwrap.swift
  run "$cli" check
  expect_failure "opt-in violation fails check"
  run "$cli" lint Unwrap.swift
  expect_failure "opt-in violation fails lint"
  expect_output "lint names the rule" "(force_unwrapping)"

  project swiftformat-override
  printf 'struct Box {\n    let size = 1\n}\n' >Box.swift
  run "$cli" check
  expect_failure "4-space indent fails without an override"
  printf -- '--indent 4\n' >.swiftformat
  run "$cli" check
  expect_success "local .swiftformat overrides the indent"
  printf 'struct Box {\n    let size = 1;\n}\n' >Box.swift
  run "$cli" check
  expect_failure "bundled .swiftformat rules still apply under an override"
  expect_output "bundled semicolon rule reported" "(semicolons)"

  project swiftlint-override
  printf 'let number: Int? = 1\nlet forced = number!\nlet values = [1]\nlet none = values.count == 0\n' >Rules.swift
  run "$cli" lint
  expect_output "both rules trigger without an override (1)" "(force_unwrapping)"
  expect_output "both rules trigger without an override (2)" "(empty_count)"
  printf 'disabled_rules:\n  - force_unwrapping\n' >.swiftlint.yml
  run "$cli" lint
  expect_failure "lint still fails with a partial override"
  refute_output "local .swiftlint.yml disables a bundled rule" "(force_unwrapping)"
  expect_output "other bundled opt-in rules still trigger" "(empty_count)"

  project excluded
  mkdir -p build DerivedData .build SubPkg/.build A/B/.build Generated Sources
  clean_file Sources/Clean.swift
  force_unwrap_file build/Unwrap.swift
  force_unwrap_file DerivedData/Unwrap.swift
  force_unwrap_file .build/Unwrap.swift
  force_unwrap_file SubPkg/.build/Unwrap.swift
  force_unwrap_file A/B/.build/Unwrap.swift
  run "$cli" lint
  expect_success "bundled excluded paths apply to the project"
  force_unwrap_file Generated/Unwrap.swift
  printf 'excluded:\n  - Generated\n' >.swiftlint.yml
  local isolated_tmp="$work/$label/tmp-clean"
  mkdir -p "$isolated_tmp"
  run env TMPDIR="$isolated_tmp" "$cli" lint
  expect_success "local excluded paths add to the bundled ones"
  run find "$isolated_tmp" -name '.swift-coding-standard.*'
  if [[ -z "$output" ]]; then ok "temporary config is removed from TMPDIR"; else fail "temporary config is removed from TMPDIR"; fi

  project readonly
  clean_file Clean.swift
  mkdir -p DerivedData
  force_unwrap_file DerivedData/Ignored.swift
  chmod 0555 .
  run "$cli" check
  chmod 0755 .
  expect_success "check succeeds in a read-only project directory"

  project flags
  clean_file Clean.swift
  run "$cli" check --version
  expect_failure "check rejects flag arguments like --version"
  run "$cli" check --fix
  expect_failure "check rejects flag arguments like --fix"
  run "$cli" fmt --lint
  expect_failure "fmt rejects flag arguments"
  run "$cli" lint --fix
  expect_failure "lint rejects flag arguments"

  project "with spaces"
  clean_file "My File.swift"
  mkdir -p DerivedData
  force_unwrap_file "DerivedData/Bad File.swift"
  run "$cli" check
  expect_success "check handles spaces in project and file paths"

  project "shop's app"
  clean_file "App.swift"
  mkdir -p DerivedData
  force_unwrap_file "DerivedData/Bad.swift"
  run "$cli" check
  expect_success "check handles apostrophe in project path"

  project symlink-target
  clean_file "Clean.swift"
  mkdir -p DerivedData .build
  force_unwrap_file "DerivedData/Bad.swift"
  force_unwrap_file ".build/Bad.swift"
  ln -s "$work/$label/symlink-target" "$work/$label/symlink-entry"
  cd "$work/$label/symlink-entry"
  run "$cli" lint
  expect_success "lint preserves exclusions when entered through a symlink"

  project concurrent
  clean_file "Clean.swift"
  local conc_tmp="$work/$label/tmp-concurrent"
  mkdir -p "$conc_tmp"
  local pids=() c_fail=0
  for _ in 1 2 3 4; do
    env TMPDIR="$conc_tmp" "$cli" lint >/dev/null 2>&1 &
    pids+=($!)
  done
  for pid in "${pids[@]}"; do
    wait "$pid" || c_fail=1
  done
  if [[ $c_fail -eq 0 ]]; then ok "4 concurrent lint runs succeed"; else status=1; output="concurrent lint failed"; fail "4 concurrent lint runs succeed"; fi
  run find "$conc_tmp" -name '.swift-coding-standard.*'
  if [[ -z "$output" ]]; then ok "concurrent runs leave no temporary configs"; else fail "concurrent runs leave no temporary configs"; fi

  project info
  run "$cli" config-dir
  if [[ -f "$output/.swiftformat" && -f "$output/.swiftlint.yml" ]]; then
    ok "config-dir holds both configs"
  else
    fail "config-dir holds both configs"
  fi
  run "$cli" --version
  if [[ "$output" == "$version" ]]; then ok "--version prints $version"; else fail "--version"; fi
  run "$cli" help
  expect_success "help succeeds"
  run "$cli" nope
  expect_failure "unknown command fails"
  run env PATH=/usr/bin:/bin "$cli" check
  expect_output "missing tool is reported" "swiftformat is not on PATH"

  ln -s "$cli" first-link
  ln -s first-link second-link
  run ./second-link config-dir
  expect_output "symlinked CLI finds its configs" "$(dirname "$(dirname "$cli")")"
}

label="repo"
echo "In-repo CLI"
scenarios "$root/bin/swift-coding-standard"

label="release"
echo "Packaged release $version"
"$root/scripts/package-release.sh" "$version" >/dev/null
mkdir "$work/extracted"
tar -xzf "$root/dist/swift-coding-standard-$version.tar.gz" -C "$work/extracted"
scenarios "$work/extracted/swift-coding-standard-$version/bin/swift-coding-standard"

printf '\n%s passed, %s failed\n' "$passed" "$failed"
[[ $failed -eq 0 ]]
