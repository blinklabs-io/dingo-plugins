# dingo-plugins

First-party plugins for [Dingo](https://github.com/blinklabs-io/dingo).

Each plugin is its own Go module under `plugins/<name>/` and imports nothing
from Dingo except the plugin SDK module, `github.com/blinklabs-io/dingo/sdk`.
CI enforces this, so every plugin provably builds without the node.

## Layout

```
plugins/<name>/
  go.mod          module github.com/blinklabs-io/dingo-plugins/plugins/<name>
  manifest.json   name, sdk version, capabilities, permissions, config schema, platforms
  main.go         the plugin binary, dingo-plugin-<name>
  ...             the role implementation and its tests
scripts/          discovery, module checks and OCI publishing
```

`plugins/template` is the starting point for a new plugin: copy it, rename the
directory, the module path and `name` in `manifest.json`, and replace the
`mempool` package with the role the plugin provides.

`manifest.json` is provisional: its fields follow the planned plugin manifest,
and the file will change to match the sdk once the sdk defines it.

## Rules every plugin follows

- From Dingo it requires and imports only `github.com/blinklabs-io/dingo/sdk`,
  with no `replace` for any Dingo module.
- Every plugin pins the same sdk release, a `vX.Y.Z` that matches a Dingo
  `sdk/vX.Y.Z` tag, and `manifest.json` names the same version.
- It has at least one `TestConformance` test. The sdk ships no conformance
  suites yet; once it does, a plugin's `TestConformance` runs the suite for the
  role it provides.
- `manifest.json` lists every platform the plugin is released for, as
  `os/arch`.

## Development

Requires Go, `jq` and `golangci-lint`.

```sh
make check        # sdk lockstep and module boundary for every plugin
make lint
make test         # go test -race
make conformance  # the TestConformance tests only
make build        # every declared platform, into dist/<plugin>/<os>-<arch>/
```

Limit any target to some plugins with `PLUGINS="template"`. Every target runs
with `GOWORK=off`, so a local `go.work` cannot hide a missing dependency.

## Releases

Before 1.0, releases are tagged in lockstep with Dingo's sdk: tag `vX.Y.Z`
releases every plugin built against `sdk/vX.Y.Z`. To release:

1. Bump `github.com/blinklabs-io/dingo/sdk` to the new version in every
   plugin's `go.mod`, and `sdk_version` in every `manifest.json`.
2. Merge, then tag `vX.Y.Z` on `main`.

The release workflow refuses a tag that does not match the version every
plugin pins, or for which Dingo has no `sdk/` tag. It reruns CI on the tagged
commit, then publishes each plugin to
`ghcr.io/blinklabs-io/dingo-plugin-<name>:vX.Y.Z`.

### Artifact format

A release of a plugin is an OCI image index with artifact type
`application/vnd.blinklabs.dingo.plugin.v0`. It holds one manifest per
platform, each tagged `vX.Y.Z-<os>-<arch>` and carrying a single layer of type
`application/vnd.blinklabs.dingo.plugin.layer.v0.tar+gzip`: a tarball of the
`dingo-plugin-<name>` binary and its `manifest.json`, with `version` set to the
release.

The index and every platform manifest carry a Sigstore build provenance
attestation, made with the release workflow's GitHub identity and stored in the
registry beside the artifact. Verify one with:

```sh
gh attestation verify oci://ghcr.io/blinklabs-io/dingo-plugin-template:v0.1.0 \
  --repo blinklabs-io/dingo-plugins
```

Pull the artifact for one platform with ORAS:

```sh
oras pull --platform linux/amd64 ghcr.io/blinklabs-io/dingo-plugin-template:v0.1.0
```
