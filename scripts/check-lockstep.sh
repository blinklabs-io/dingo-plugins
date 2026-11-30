#!/usr/bin/env bash
# Checks that every plugin builds against the same dingo sdk release and
# prints that version.
#
# Before 1.0 a release of this repository is tagged in lockstep with dingo's
# sdk/ tags: tag vX.Y.Z publishes plugins built against sdk/vX.Y.Z. Given a
# tag, the check also requires every plugin to pin exactly that version.
#
#   check-lockstep.sh [vX.Y.Z]
set -euo pipefail

cd "$(dirname "$0")/.."

sdk_module=github.com/blinklabs-io/dingo/sdk
tag="${1:-}"
want=""
fail=0

for mod in plugins/*/go.mod; do
	name="$(basename "$(dirname "$mod")")"
	version="$(awk -v m="$sdk_module" '
		$1 == "require" && $2 == m { print $3; exit }
		$1 == m { print $2; exit }
	' "$mod")"
	if [[ -z "$version" ]]; then
		echo "$name: go.mod does not require $sdk_module" >&2
		fail=1
		continue
	fi
	# A pseudo-version or prerelease is not an sdk/ tag, so it cannot be the
	# release the plugin is published against.
	if [[ ! "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
		echo "$name: $sdk_module $version is not a release version" >&2
		fail=1
		continue
	fi
	if [[ -z "$want" ]]; then
		want="$version"
	elif [[ "$version" != "$want" ]]; then
		echo "$name: requires $sdk_module $version, other plugins require $want" >&2
		fail=1
	fi
done

if [[ -z "$want" && "$fail" -eq 0 ]]; then
	echo "no plugins found" >&2
	exit 1
fi
if [[ -n "$tag" && "$want" != "$tag" ]]; then
	echo "tag $tag does not match the sdk version the plugins require ($want)" >&2
	fail=1
fi
[[ "$fail" -eq 0 ]] || exit 1
echo "$want"
