#!/usr/bin/env bash
# Run a manual, non-destructive base locking curation.
#
# Usage:
#   scripts/curate-base-locks.sh [output-directory]
#
# Optional environment overrides:
#   BASE_SPEC=/path/to/base-2027.1.yaml  # input spec; defaults to the repo draft
#   WRANGLER_ROOT=/path/to/nb-wrangler # sibling checkout containing nb_wrangler/
#   NBW_MAMBA_CMD=micromamba           # mamba/micromamba/conda executable
#
# The input spec is never modified. A successful run writes a locked spec and
# curation.log below the output directory (default: specs/base/curation-output).
# Run once per platform; use BASE_SPEC to feed a previous result if desired.

set -euo pipefail

fail() {
    echo "error: $*" >&2
    exit 1
}

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
IMAGES_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)
WORKSPACE_ROOT=$(cd -- "$IMAGES_ROOT/.." && pwd)
WRANGLER_ROOT=${WRANGLER_ROOT:-"$WORKSPACE_ROOT/nb-wrangler"}
BASE_SPEC=${BASE_SPEC:-"$IMAGES_ROOT/specs/base/base-2027.1.yaml"}
OUTPUT_DIR=${1:-"$IMAGES_ROOT/specs/base/curation-output"}
SPEC_NAME=base-2027.1.yaml

[[ -f "$BASE_SPEC" ]] || fail "base spec not found: $BASE_SPEC"
[[ -d "$WRANGLER_ROOT/nb_wrangler" ]] || fail "nb-wrangler checkout not found: $WRANGLER_ROOT"
WRANGLER_ROOT=$(cd -- "$WRANGLER_ROOT" && pwd)
command -v python >/dev/null 2>&1 || fail "python is required"

if [[ -z ${NBW_MAMBA_CMD:-} ]]; then
    for candidate in micromamba mamba conda; do
        if command -v "$candidate" >/dev/null 2>&1; then
            NBW_MAMBA_CMD=$candidate
            break
        fi
    done
fi
[[ -n ${NBW_MAMBA_CMD:-} ]] || fail "set NBW_MAMBA_CMD to mamba, micromamba, or conda"

if [[ "$NBW_MAMBA_CMD" == */* && -x "$NBW_MAMBA_CMD" ]]; then
    NBW_MAMBA_CMD=$(cd -- "$(dirname -- "$NBW_MAMBA_CMD")" && pwd)/$(basename -- "$NBW_MAMBA_CMD")
fi
export NBW_MAMBA_CMD
export NBW_OVERRIDES_MODE=--prod

mkdir -p -- "$OUTPUT_DIR"
OUTPUT_DIR=$(cd -- "$OUTPUT_DIR" && pwd)
[[ ! -e "$OUTPUT_DIR/$SPEC_NAME" ]] || fail "refusing to overwrite $OUTPUT_DIR/$SPEC_NAME"

WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/nbw-base-curation.XXXXXX")
trap 'rm -rf -- "$WORK_DIR"' EXIT
cp -- "$BASE_SPEC" "$WORK_DIR/$SPEC_NAME"

export NBW_ROOT="$WORK_DIR/nbw-root"
export NBW_PANTRY="$WORK_DIR/pantry"
export NBW_MM="$WORK_DIR/mm"
export MAMBA_ROOT_PREFIX="$NBW_MM"
export NBW_CACHE="$WORK_DIR/cache"
export UV_CACHE_DIR="$NBW_CACHE/uv"
export PIP_CACHE_DIR="$NBW_CACHE/pip"
export NBW_REPOS_DIR=references
export PYTHONPATH="$WRANGLER_ROOT${PYTHONPATH:+:$PYTHONPATH}"
python -c 'import nb_wrangler.cli, ruamel.yaml, httpx' >/dev/null 2>&1 || \
    fail "install nb-wrangler's Python dependencies or set WRANGLER_ROOT to a configured checkout"

(
    cd -- "$WORK_DIR"
    python -m nb_wrangler --prod --curate --env-lock --packages-omit-spi \
        "$WORK_DIR/$SPEC_NAME"
) >"$OUTPUT_DIR/curation.log" 2>&1 || {
    fail "curation failed; see $OUTPUT_DIR/curation.log"
}

GENERATED="$NBW_ROOT/temps/$SPEC_NAME"
[[ -f "$GENERATED" ]] || fail "curation did not produce $GENERATED"

python - "$GENERATED" >>"$OUTPUT_DIR/curation.log" 2>&1 <<'PY' || {
import sys
from ruamel.yaml import YAML
from nb_wrangler import utils
from nb_wrangler.environment import EnvironmentManager
from nb_wrangler.wrangler import valid_lock_list

spec = YAML(typ="safe").load(open(sys.argv[1]))
out = spec.get("out") or {}
missing = [key for key in ("mamba_spec", "pip_compiler_output", "mamba_locks") if not out.get(key)]
if missing:
    raise SystemExit("missing compiled outputs: " + ", ".join(missing))
locks = out["mamba_locks"]
if not valid_lock_list(locks):
    raise SystemExit("invalid, duplicate, or non-URL mamba lock entries")
platform = utils.platform_subdir()
current = [entry for entry in locks if entry.get("platform") == platform]
if not platform or len(current) != 1:
    raise SystemExit(f"no unique lock for current platform {platform or 'unknown'}")
mamba_spec = out["mamba_spec"]
for entry in locks:
    if not EnvironmentManager.lock_covers_spec(entry, mamba_spec):
        raise SystemExit(f"lock does not cover compiled packages: {entry['platform']}")
expected_python = spec.get("image_spec_header", {}).get("python_version")
if not expected_python:
    raise SystemExit("base spec does not declare a Python version")
for entry in locks:
    if not EnvironmentManager.lock_matches_python_version(entry, expected_python):
        raise SystemExit(f"lock Python version mismatch: {entry['platform']}")
compiled = YAML(typ="safe").load(mamba_spec)
if compiled.get("name") != "base" or out.get("kernel_name") != "python3":
    raise SystemExit("compiled outputs do not retain the base/python3 identities")
print(f"verified compiled outputs and {platform} lock in {sys.argv[1]}")
PY
    fail "generated spec failed strict lock validation; see $OUTPUT_DIR/curation.log"
}

(
    cd -- "$WORK_DIR"
    python -m nb_wrangler --spec-validate "$GENERATED"
) >>"$OUTPUT_DIR/curation.log" 2>&1 || {
    fail "generated spec validation failed; see $OUTPUT_DIR/curation.log"
}
cp -- "$GENERATED" "$OUTPUT_DIR/$SPEC_NAME"

(
    cd -- "$WORK_DIR"
    python -m nb_wrangler --spec-validate "$OUTPUT_DIR/$SPEC_NAME"
) >>"$OUTPUT_DIR/curation.log" 2>&1 || {
    fail "copied spec validation failed; see $OUTPUT_DIR/curation.log"
}

echo "Locked spec: $OUTPUT_DIR/$SPEC_NAME"
echo "Curation log: $OUTPUT_DIR/curation.log"
