# Image build layout and ownership

`nb-wrangler-images` is the target source of truth for image specifications,
runtime assets, Dockerfiles, build scripts, image tests, and release workflows.
The unified migration uses the following layout:

```text
specs/base/                 authoritative base wrangler specs
specs/<mission>/            authoritative mission wrangler specs
assets/base/                shared base runtime files
assets/<mission>/           mission-specific runtime files
assets/generic/             explicitly shared mission assets
deployments/unified/        shared unified Dockerfile and build files
deployments/<mission>/      mission Dockerfile and mission build context
tests/                      image-level tests and fixtures
.github/workflows/          build, test, publish, and retag workflows
```

The shared unified runtime skeleton belongs in `deployments/unified/`;
`requirements.apt` and `requirements.mamba` are build inputs there, while the
actual runtime files remain under `assets/base/`. Mission Dockerfiles and their
mission-specific build steps belong in `deployments/<mission>/`, not in the SPI
repository.

A mission image must select its base image by exact digest. The base spec is
provenance for regeneration and audit, not a substitute for that digest. Base
and mission package definitions and locks remain independent.

During the transition, SPI injection output and generated mission trees are
temporary material only. They must not become a second editable source of truth.
After parity and rollback validation, builds must not depend on floating SPI or
`docker-stacks` checkouts.

## Current migration status

`deployments/unified/` now contains the target-owned Dockerfile, Makefile,
Docker ignore file, and apt/mamba requirements. Within `nb-wrangler-images`,
shared runtime scripts and configuration remain only in `assets/base/`; the SPI
copies are transitional inputs, not independent target sources. The copied
Dockerfile is still an incomplete skeleton and must not be used for a release
build.

### Shared runtime reconciliation

`assets/base/` is the authoritative target location for the shared runtime
files. The following intentional differences from legacy SPI variants are
resolved in the target tree:

- The unified `apt-install` consumes package-list files, and the unified
  Dockerfile passes `/opt/environments/apt-packages.txt` to it. The older SPI
  common script's package-argument interface is not used by this build.
- `env-deactivate` preserves the caller's nounset setting while sourcing
  activation scripts.
- The base spec's `dockerfile_aux_sh` appends `bash.bashrc` to
  `/etc/bash.bashrc`, matching the unified setup.

Mission launchers and hooks remain in `assets/<mission>` or `assets/generic/`;
no duplicate mission runtime source was added to SPI.

## Manual base locking curation

`scripts/curate-base-locks.sh` runs the existing nb-wrangler curation and
`--env-lock` workflow in a temporary directory. From a clean checkout with
mamba and network access, run:

```bash
scripts/curate-base-locks.sh [output-directory]
```

The default output is `specs/base/curation-output/`; the input spec is never
modified. The script writes a locked spec and `curation.log`, validates the
result, and checks for compiled outputs and the current platform's lock. Use
`BASE_SPEC` to feed a previous result when accumulating locks from multiple
platforms, and `WRANGLER_ROOT` or `NBW_MAMBA_CMD` to override tool locations.
Generated output is review material, not an authoritative spec until it has
been inspected and merged deliberately.
