# Swift Coding Standard

Shared [SwiftFormat](https://github.com/nicklockwood/SwiftFormat) and
[SwiftLint](https://github.com/realm/SwiftLint) configuration with a small CLI. Private, distributed
as a GitHub Release tarball for macOS.

## Install

Add it to the project's `mise.toml`, next to the two tools it runs:

```toml
[tools]
"github:hosmelq/swift-coding-standard" = "1.0.2"
swiftformat = "0.64.8"
swiftlint = "0.65.1"

[tasks.check]
description = "Runs the static checks."
run = "swift-coding-standard check"

[tasks.fmt]
description = "Formats the Swift code."
run = "swift-coding-standard fmt"
```

## Commands

| Command | Action |
| --- | --- |
| `check [paths...]` | Checks formatting and lints, failing if either does |
| `fmt [paths...]` | Formats the code |
| `lint [paths...]` | Lints in strict mode |
| `config-dir` | Prints the bundled configuration directory |
| `version`, `--version` | Prints the version |
| `help`, `--help` | Prints the help |

Paths default to `.`. Run the CLI from the project root.

## Local overrides

Both files are optional and only need the settings that differ.

- `.swiftformat`: layered on top of the bundled file.
- `.swiftlint.yml`: merged on top of the bundled file, with the local values winning. Only the one in
  the current directory is read; nested ones are ignored.

```yaml
disabled_rules:
  - force_unwrapping
excluded:
  - Generated
```

SwiftLint resolves `excluded` relative to the config file, so `lint` and `check` render a temporary
copy in `$TMPDIR` with bundled exclusions resolved against the current directory (never writing into
the project tree, so read-only checkouts work too).

## Xcode and editors

`swift-coding-standard config-dir` prints where `.swiftformat` and `.swiftlint.yml` live. Prefer
calling the CLI in build phases: pointing SwiftLint straight at the bundled file makes its `excluded`
paths relative to that directory.

## CI

This repository is private, so mise needs a token that can read its releases. A workflow's own
`GITHUB_TOKEN` only reaches its repository. Create a fine-grained token with read-only **Contents**
access to `hosmelq/swift-coding-standard`, store it as a secret, and expose it to mise:

```yaml
- name: Install tools
  run: mise install
  env:
    MISE_GITHUB_TOKEN: ${{ secrets.SWIFT_CODING_STANDARD_TOKEN }}
```

Locally, mise uses `MISE_GITHUB_TOKEN`, `GITHUB_TOKEN`, or `github.credential_command = "gh auth token"` in `~/.config/mise/config.toml`.

## Development

```sh
mise install
mise run test     # in-repo CLI and packaged release
mise run package  # dist/swift-coding-standard-<version>.tar.gz
```

To release, update `VERSION` and push a matching `v<version>` tag.
