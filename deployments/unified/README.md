# Unified image build skeleton

This directory is the target-owned home for the unified Dockerfile and its
build inputs. It is a transitional skeleton copied from the SPI unified
deployment, not a known-good standalone image build.

## Ownership

- `deployments/unified/`: Dockerfile, `.dockerignore`, `Makefile`,
  `requirements.apt`, and `requirements.mamba`.
- `assets/base/`: authoritative shared runtime scripts, configuration, and
  other runtime files.
- `specs/base/`: authoritative base wrangler specifications and their package
  inputs.

The SPI copies remain transitional inputs during the migration. They are not
independent sources of truth for the target build. The SPI
`docker-stacks-aux-1.sh` input is represented by the base spec's
`dockerfile_aux_sh` section and is intentionally not duplicated here.

## Current limitation

The copied Dockerfile still contains commented-out COPY instructions and the
bare `RUN source` command from the SPI skeleton. It must not be used as a
release baseline. Independent base/mission builds, image tests, and the
chain-aware build-input workflow remain follow-on work.
