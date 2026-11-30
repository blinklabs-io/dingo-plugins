#!/usr/bin/env bash
# Checks one plugin module against the repository's layout rules:
#
#   - the module path is github.com/blinklabs-io/dingo-plugins/plugins/<name>;
#   - from dingo it imports only the sdk module, and requires no other dingo
#     module, so it provably builds without the node;
#   - it replaces no dingo module, so CI builds the published sdk tag;
#   - go.mod and go.sum are tidy;
#   - manifest.json names the plugin, its sdk version and its platforms;
#   - it has at least one TestConformance test for `make conformance`.
#
#   check-module.sh <name>
set -euo pipefail

name="${1:?usage: $0 <plugin>}"
root="$(cd "$(dirname "$0")/.." && pwd)"
dir="$root/plugins/$name"
[[ -f "$dir/go.mod" ]] || { echo "$name: no plugins/$name/go.mod" >&2; exit 1; }
cd "$dir"
export GOWORK=off

sdk_module=github.com/blinklabs-io/dingo/sdk
fail=0
err() {
	echo "$name: $*" >&2
	fail=1
}

modpath="$(go mod edit -json | jq -r .Module.Path)"
[[ "$modpath" == "github.com/blinklabs-io/dingo-plugins/plugins/$name" ]] ||
	err "module path is $modpath"

replaced="$(go mod edit -json | jq -r '.Replace[]?.Old.Path | select(startswith("github.com/blinklabs-io/dingo"))')"
[[ -z "$replaced" ]] || err "replaces $(echo "$replaced" | paste -sd, -)"

# The go output is captured before it is filtered: in a pipeline, the
# `|| true` that tolerates grep finding nothing would also hide a failed go
# command, and an empty result would pass the check.

# Every module in the build graph, so an indirect dependency on the node is
# caught too.
if modules="$(go list -m -f '{{.Path}}' all)"; then
	other="$(grep -E '^github\.com/blinklabs-io/dingo(/|$)' <<<"$modules" |
		grep -v -x -F "$sdk_module" || true)"
	[[ -z "$other" ]] || err "depends on dingo modules other than the sdk: $(echo "$other" | paste -sd, -)"
else
	err "go list -m all failed; the module boundary is unchecked"
fi

if packages="$(go list -deps -test -f '{{.ImportPath}}' ./...)"; then
	imports="$(grep -E '^github\.com/blinklabs-io/dingo(/|$)' <<<"$packages" |
		grep -v -E "^${sdk_module//./\\.}(/|$)" || true)"
	[[ -z "$imports" ]] || err "imports dingo packages outside the sdk: $(echo "$imports" | paste -sd, -)"
else
	err "go list -deps failed; the import boundary is unchecked"
fi

go mod tidy -diff >/dev/null || err "go.mod or go.sum is not tidy; run go mod tidy"

sdk_version="$(go list -m -f '{{.Version}}' "$sdk_module")"
manifest="$dir/manifest.json"
if [[ ! -f "$manifest" ]]; then
	err "no manifest.json"
else
	jq -e --arg n "$name" '.name == $n' "$manifest" >/dev/null ||
		err "manifest.json name is not $name"
	jq -e --arg v "$sdk_version" '.sdk_version == $v' "$manifest" >/dev/null ||
		err "manifest.json sdk_version does not match go.mod ($sdk_version)"
	jq -e '(.platforms | type == "array" and length > 0)
		and all(.platforms[]; test("^[a-z0-9]+/[a-z0-9]+$"))' "$manifest" >/dev/null ||
		err "manifest.json platforms must be a non-empty list of os/arch"
fi

if tests="$(go test -list '^TestConformance' ./...)"; then
	grep -q '^TestConformance' <<<"$tests" || err "has no TestConformance test"
else
	err "go test -list failed; conformance tests are unchecked"
fi

exit "$fail"
