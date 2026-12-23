# hook-exec

[![Latest Release](https://img.shields.io/github/v/release/SemRels/hook-exec?label=version&color=blue)](https://github.com/SemRels/hook-exec/releases/latest)
[![CI](https://github.com/SemRels/hook-exec/actions/workflows/ci.yml/badge.svg)](https://github.com/SemRels/hook-exec/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/SemRels/hook-exec)](LICENSE)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/SemRels/hook-exec/badge)](https://scorecard.dev/viewer/?uri=github.com/SemRels/hook-exec)
[![REUSE status](https://api.reuse.software/badge/github.com/SemRels/hook-exec)](https://api.reuse.software/info/github.com/SemRels/hook-exec)

Runs a user-controlled shell command in any external-plugin phase supported by
semrel: `condition`, `generator`, `pre-tag`, or `release`.

This plugin is distributed as the standalone Go binary
`semrel-plugin-hook-exec`. semrel starts the binary and talks to it over the
semrel gRPC plugin protocol (see [Protocol](#protocol)); it runs as a hooks
plugin and semrel calls `HooksPlugin.OnSuccess` in whichever phase the plugin
is configured for. Install the binary in `~/.semrel/plugins/` or anywhere on
your `$PATH`.

## Installation

```sh
semrel plugin install @semrel/hook-exec
```

This installs the binary from the registry and records its checksums in
`.semrel.lock`. See the [plugin documentation] for configuration, prerequisites,
and dry-run behavior.

### Binary

```bash
go install github.com/SemRels/hook-exec/cmd/plugin@latest
```

### Docker

Pre-built, multi-platform images (linux/amd64, linux/arm64) are published to the
GitHub Container Registry on every release:

```bash
docker pull ghcr.io/semrels/hook-exec:latest
```

Images are signed with [cosign](https://github.com/sigstore/cosign) and include
a full SBOM attestation. Verify the signature:

```bash
cosign verify ghcr.io/semrels/hook-exec:latest \
  --certificate-identity-regexp 'https://github.com/SemRels/hook-exec/.github/workflows/container.yml.*' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```


## Configuration

Use an explicit phase and `cmd`:

```yaml
plugins:
  - uses: "@semrel/hook-exec"
    phase: pre-tag
    args:
      cmd: ./scripts/build.sh
      timeout: 10m
      env: |
        BUILD_MODE: release
```

Release context is already available to the child process through environment
variables, so prefer this form:

```sh
./scripts/build.sh "$SEMREL_VERSION"
```

instead of inserting values into the shell command.

## Options

Every option can be set as an entry under `args` in `.semrel.yaml`. You can
also set the environment variable shown in the table in the environment of the
semrel process (for example as a CI secret) instead of using `args`; `args`
take precedence over the environment variable.

| Argument | Environment variable | Required | Description | Default |
| --- | --- | --- | --- | --- |
| `cmd` | `SEMREL_PLUGIN_CMD` | Optional | Command for the configured semrel phase. Required unless a lifecycle-keyed command is set. | None |
| `verifyConditionsCmd` | `SEMREL_PLUGIN_VERIFY_CONDITIONS_CMD` | Optional | Lifecycle command for the `condition` phase. | None |
| `generateNotesCmd` | `SEMREL_PLUGIN_GENERATE_NOTES_CMD` | Optional | Lifecycle command for the `generator` phase. | None |
| `verifyReleaseCmd` | `SEMREL_PLUGIN_VERIFY_RELEASE_CMD` | Optional | Lifecycle command for the `pre-tag` phase, runs before `prepareCmd`. | None |
| `prepareCmd` | `SEMREL_PLUGIN_PREPARE_CMD` | Optional | Lifecycle command for the `pre-tag` phase. | None |
| `publishCmd` | `SEMREL_PLUGIN_PUBLISH_CMD` | Optional | Lifecycle command for the `release` phase, runs before `successCmd`. | None |
| `successCmd` | `SEMREL_PLUGIN_SUCCESS_CMD` | Optional | Lifecycle command for the `release` phase. | None |
| `phase` | `SEMREL_PLUGIN_PHASE` | Optional | Explicit phase for lifecycle-keyed commands (`condition`, `generator`, `pre-tag`, `release`). Falls back to `SEMREL_PHASE`. | Inferred if only one phase group is configured |
| `shell` | `SEMREL_PLUGIN_SHELL` | Optional | Shell executable. | `sh`, or `cmd` on Windows |
| `cwd` | `SEMREL_PLUGIN_CWD` | Optional | Working directory of the child process. | Current directory |
| `env` | `SEMREL_PLUGIN_ENV` | Optional | YAML or JSON string map merged into the child environment. | None |
| `timeout` | `SEMREL_PLUGIN_TIMEOUT` | Optional | Go duration such as `30s` or `10m`. Must be greater than zero. | 5m |
| `runInDryRun` | `SEMREL_PLUGIN_RUN_IN_DRY_RUN` | Optional | Execute even when `SEMREL_DRY_RUN=true`. | false |

`analyzeCommitsCmd` and `failCmd` are rejected with an explicit error, because
semrel has no external `analyzer` phase and does not invoke plugins after a
failed pipeline.

The plugin invokes POSIX shells with `-c`, PowerShell with
`-NoLogo -NoProfile -NonInteractive -Command`, and `cmd.exe` with `/D /S /C`.
Non-zero exit codes and timeouts fail the plugin. On Unix, timeout cancellation
terminates the shell process group so descendants do not continue running.

`env` must be a string because every `args` value is a string:

```yaml
args:
  env: |
    FOO: bar
    API_MODE: release
```

## Lifecycle-keyed commands

For compatibility with `@semantic-release/exec` terminology, the following keys
can be used instead of `cmd`:

| Argument | semrel phase | Behavior |
| --- | --- | --- |
| `verifyConditionsCmd` | `condition` | Gate the release |
| `generateNotesCmd` | `generator` | Stdout becomes `SEMREL_CHANGELOG`; diagnostics belong on stderr |
| `verifyReleaseCmd` | `pre-tag` | Runs before `prepareCmd` |
| `prepareCmd` | `pre-tag` | Prepare build or generated files |
| `publishCmd` | `release` | Runs before `successCmd` |
| `successCmd` | `release` | Post-publish success action |

Set `phase` when the configuration contains commands for more than one phase. If
exactly one phase group is present, hook-exec infers it.

## Output contract

- The command's stdout is returned to semrel as the plugin output. In the
  generator phase semrel uses it as the release notes and passes it to later
  plugins as the changelog; in all other phases semrel shows it to the user.
- The command's stderr and plugin diagnostics stream to the user via stderr.

## Release context and templates

semrel sends the release context with every gRPC call. hook-exec exports it to
the child as `SEMREL_*` environment variables, the same ones the legacy plugin
protocol provided: `SEMREL_VERSION`, `SEMREL_NEXT_VERSION`,
`SEMREL_CURRENT_VERSION`, `SEMREL_TAG_NAME`, `SEMREL_BUMP`, `SEMREL_TAG_PREFIX`,
`SEMREL_BRANCH`, `SEMREL_CHANGELOG`, `SEMREL_DRY_RUN`, `SEMREL_PHASE`,
`SEMREL_COMMITS`, `SEMREL_COMMIT_HASHES`, `SEMREL_CONTRIBUTORS`,
`SEMREL_REPOSITORY_URL`, `SEMREL_PACKAGE_NAME`, and `SEMREL_PACKAGE_PATH` (when
set). Every plugin setting from `args` is exported as `SEMREL_PLUGIN_<KEY>`.
The child otherwise inherits the environment of the semrel process, except
the plugin handshake cookie `SEMREL_PLUGIN`.

Commands also support standalone `${nextRelease.version}`,
`${lastRelease.version}`, `${gitTag}`, `${tag}`, `${channel}`, `${branch}`, and
`${date}` placeholders. hook-exec shell-quotes inserted values. Do not wrap a
placeholder in additional quotes; use the corresponding `SEMREL_*` environment
variable whenever possible.

## Dry run

When semrel runs in dry-run mode, commands are skipped by default. The preview reports
their phase but redacts their contents, which may contain secrets. Set
`runInDryRun: "true"` only for commands that are known to be read-only; those
commands are actually executed and may produce output or side effects.

## Security model

hook-exec intentionally executes trusted repository configuration with the
permissions of the semrel process. Review command changes like CI workflow
changes.

- Never concatenate commit messages, changelog content, contributor data, or
  branch names into a command.
- Consume release context through quoted environment variables in a script.
- Do not place secrets directly in `.semrel.yaml`; provide them through the CI
  environment.
- Use a minimal shell and working directory, and set a finite timeout.

## Local development

```bash
task test
task build
```

Call the plugin through semrel to try a command without a full release:

```sh
semrel plugin call ./bin/plugin --phase pre-tag --version 1.4.0 \
  --arg cmd='echo "building $SEMREL_VERSION"'
```

Add `--dry-run` to see the redacted preview instead of running the command.

## Protocol

This plugin speaks only the semrel gRPC plugin protocol
([ADR-001](https://github.com/SemRels/semrel/blob/main/docs/adr/ADR-001-grpc-plugin-transport.md),
hashicorp/go-plugin) and requires a semrel core with gRPC plugin support
([SemRels/semrel#432](https://github.com/SemRels/semrel/pull/432)). The legacy
env/stdout/exit-code protocol is no longer supported. Running the binary
directly prints a hint and exits with code 2; `plugin --version` prints the
plugin version.

## License

Apache-2.0

[plugin documentation]: https://www.semrel.io/plugins/hooks/hook-exec/
