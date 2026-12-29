#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${PORT:-3000}"
OUTPUT_DIR="$PROJECT_DIR/dist"
WEB_METADATA_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"

/usr/bin/time -p test -f "$PROJECT_DIR/public/index.html"
/usr/bin/time -p mkdir -p "$OUTPUT_DIR" "$WEB_METADATA_DIR"
# This project has no third-party dependencies; its static build is a copy of public/.
/usr/bin/time -p find "$OUTPUT_DIR" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
/usr/bin/time -p cp -a "$PROJECT_DIR/public/." "$OUTPUT_DIR/"
/usr/bin/time -p python3 - "$PROJECT_DIR" "$OUTPUT_DIR" "$WEB_METADATA_DIR/deployment-output.json" <<'PY'
import json
import pathlib
import sys

project, directory, output = map(pathlib.Path, sys.argv[1:])
output.write_text(json.dumps({
    "project": str(project.resolve()),
    "directory": str(directory.resolve()),
}, separators=(",", ":")) + "\n")
PY
/usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$OUTPUT_DIR"
