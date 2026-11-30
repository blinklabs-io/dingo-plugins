#!/usr/bin/env bash
# Lists the plugins in this repository: every directory under plugins/ that
# holds a go.mod.
#
#   plugins.sh            one name per line
#   plugins.sh --json     a JSON array of names
#   plugins.sh --matrix   a JSON array of {plugin, os, arch}, one per platform
#                         the plugin's manifest.json declares
set -euo pipefail

cd "$(dirname "$0")/.."

names=()
for mod in plugins/*/go.mod; do
	[[ -e "$mod" ]] || continue
	names+=("$(basename "$(dirname "$mod")")")
done

case "${1:-}" in
"")
	printf '%s\n' "${names[@]}"
	;;
--json)
	printf '%s\n' "${names[@]}" | jq -R . | jq -cs .
	;;
--matrix)
	for name in "${names[@]}"; do
		jq -c --arg plugin "$name" \
			'.platforms[] | split("/") | {plugin: $plugin, os: .[0], arch: .[1]}' \
			"plugins/$name/manifest.json"
	done | jq -cs .
	;;
*)
	echo "usage: $0 [--json|--matrix]" >&2
	exit 2
	;;
esac
