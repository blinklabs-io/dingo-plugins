#!/usr/bin/env bash
# Builds and pushes a plugin as an OCI artifact. Run by the release workflow;
# needs go, jq, GNU tar and oras, logged in to the registry.
#
# A plugin is published as an image index whose entries are one artifact
# manifest per platform. Each platform manifest has the plugin artifact type
# and a single layer: a tar.gz of the binary and its manifest.json.
#
#   publish.sh platform <plugin> <os> <arch> <version> <out-dir>
#       Builds and pushes one platform manifest, tagged <version>-<os>-<arch>,
#       and writes its index descriptor to <out-dir>/<os>-<arch>.json.
#   publish.sh index <plugin> <version> <descriptor-dir>
#       Pushes the index of the descriptors in <descriptor-dir>, tagged
#       <version>, and prints its digest.
#
# REGISTRY (default ghcr.io/blinklabs-io) sets where the artifacts go, and
# REVISION and SOURCE_URL the revision and source annotations.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
registry="${REGISTRY:-ghcr.io/blinklabs-io}"
source_url="${SOURCE_URL:-https://github.com/blinklabs-io/dingo-plugins}"
revision="${REVISION:-$(git -C "$root" rev-parse HEAD)}"

artifact_type=application/vnd.blinklabs.dingo.plugin.v0
layer_type=application/vnd.blinklabs.dingo.plugin.layer.v0.tar+gzip
index_type=application/vnd.oci.image.index.v1+json

repo() { echo "$registry/dingo-plugin-$1"; }

check_version() {
	[[ "$1" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
		echo "version $1 is not vX.Y.Z" >&2
		exit 2
	}
}

platform() {
	local plugin="$1" os="$2" arch="$3" version="$4" out="$5"
	check_version "$version"
	local dir="$root/plugins/$plugin"
	jq -e --arg p "$os/$arch" '.platforms | index($p)' "$dir/manifest.json" >/dev/null || {
		echo "$plugin does not declare platform $os/$arch" >&2
		exit 2
	}
	local sdk_version
	sdk_version="$(jq -r .sdk_version "$dir/manifest.json")"

	local work
	work="$(mktemp -d)"
	trap 'rm -rf "$work"' RETURN
	mkdir -p "$work/layer" "$out"

	(
		cd "$dir"
		GOWORK=off CGO_ENABLED=0 GOOS="$os" GOARCH="$arch" go build \
			-trimpath -buildvcs=false \
			-ldflags "-s -w -X main.version=$version" \
			-o "$work/layer/dingo-plugin-$plugin" .
	)
	jq --arg v "$version" '.version = $v' "$dir/manifest.json" >"$work/layer/manifest.json"

	# Fixed order, owners and times, and no gzip timestamp, so the same build
	# produces the same layer digest.
	tar -C "$work/layer" --sort=name --mtime=@0 --owner=0 --group=0 \
		--numeric-owner -cf - "dingo-plugin-$plugin" manifest.json |
		gzip -n -9 >"$work/plugin.tar.gz"

	local ref pushed
	ref="$(repo "$plugin"):$version-$os-$arch"
	pushed="$(
		cd "$work"
		oras push "$ref" \
			--artifact-type "$artifact_type" \
			--annotation "org.opencontainers.image.source=$source_url" \
			--annotation "org.opencontainers.image.revision=$revision" \
			--annotation "org.opencontainers.image.version=$version" \
			--annotation "org.opencontainers.image.title=dingo-plugin-$plugin" \
			--annotation "io.blinklabs.dingo.plugin.sdk-version=$sdk_version" \
			--format json \
			"plugin.tar.gz:$layer_type"
	)"
	echo "$pushed" | jq -c --arg os "$os" --arg arch "$arch" '{
		mediaType, digest, size, artifactType,
		platform: {os: $os, architecture: $arch}
	}' >"$out/$os-$arch.json"
	echo "$pushed" | jq -r .digest
}

index() {
	local plugin="$1" version="$2" descs="$3"
	check_version "$version"
	local dir="$root/plugins/$plugin"
	local want have
	want="$(jq -r '.platforms | sort | .[]' "$dir/manifest.json")"
	have="$(jq -rs 'map(.platform.os + "/" + .platform.architecture) | sort | .[]' "$descs"/*.json)"
	[[ "$want" == "$have" ]] || {
		printf 'descriptors cover\n%s\nbut %s declares\n%s\n' "$have" "$plugin" "$want" >&2
		exit 1
	}

	local work
	work="$(mktemp -d)"
	trap 'rm -rf "$work"' RETURN
	jq -s \
		--arg at "$artifact_type" \
		--arg src "$source_url" \
		--arg rev "$revision" \
		--arg v "$version" \
		--arg sdk "$(jq -r .sdk_version "$dir/manifest.json")" \
		--arg title "dingo-plugin-$plugin" '{
		schemaVersion: 2,
		mediaType: "application/vnd.oci.image.index.v1+json",
		artifactType: $at,
		manifests: sort_by(.platform.os, .platform.architecture),
		annotations: {
			"org.opencontainers.image.source": $src,
			"org.opencontainers.image.revision": $rev,
			"org.opencontainers.image.version": $v,
			"org.opencontainers.image.title": $title,
			"io.blinklabs.dingo.plugin.sdk-version": $sdk
		}
	}' "$descs"/*.json >"$work/index.json"

	oras manifest push "$(repo "$plugin"):$version" "$work/index.json" \
		--media-type "$index_type" --descriptor | jq -r .digest
}

case "${1:-}" in
platform)
	shift
	[[ $# -eq 5 ]] || { echo "usage: $0 platform <plugin> <os> <arch> <version> <out-dir>" >&2; exit 2; }
	platform "$@"
	;;
index)
	shift
	[[ $# -eq 3 ]] || { echo "usage: $0 index <plugin> <version> <descriptor-dir>" >&2; exit 2; }
	index "$@"
	;;
*)
	echo "usage: $0 platform|index ..." >&2
	exit 2
	;;
esac
