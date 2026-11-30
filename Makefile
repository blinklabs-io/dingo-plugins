# Every target runs for each plugin under plugins/, or only for the plugins
# named in PLUGINS, e.g. `make test PLUGINS=template`. Each plugin is its own
# module and is built with GOWORK=off, so a local go.work cannot hide a
# dependency the published module lacks.

PLUGINS ?= $(shell scripts/plugins.sh)
export GOWORK := off

.PHONY: all check lockstep modules lint test conformance build clean

all: check lint test build

check: lockstep modules

# Every plugin pins the same dingo sdk release.
lockstep:
	@scripts/check-lockstep.sh >/dev/null

modules:
	@set -e; for p in $(PLUGINS); do scripts/check-module.sh $$p; done

lint:
	@set -e; for p in $(PLUGINS); do (cd plugins/$$p && golangci-lint run ./...); done

test:
	@set -e; for p in $(PLUGINS); do (cd plugins/$$p && go test -race -count=1 ./...); done

conformance:
	@set -e; for p in $(PLUGINS); do (cd plugins/$$p && go test -count=1 -run '^TestConformance' -v ./...); done

# Builds every platform the plugin's manifest declares into dist/<plugin>/.
build:
	@set -e; for p in $(PLUGINS); do \
		for platform in $$(jq -r '.platforms[]' plugins/$$p/manifest.json); do \
			os=$${platform%/*}; arch=$${platform#*/}; \
			echo "dist/$$p/$$os-$$arch/dingo-plugin-$$p"; \
			(cd plugins/$$p && CGO_ENABLED=0 GOOS=$$os GOARCH=$$arch go build -trimpath \
				-o ../../dist/$$p/$$os-$$arch/dingo-plugin-$$p .); \
		done; \
	done

clean:
	rm -rf dist
