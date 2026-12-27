#!/bin/sh
# Names a new version everywhere it appears. Usage: tools/set_version.sh 6
set -eu
case "${1:-}" in ''|*[!0-9]*) echo "Usage: $0 <whole number>" >&2; exit 1;; esac
cd "$(dirname "$0")/.."
sed -i "s|^config/name=.*|config/name=\"Bloxro v$1\"|; s|^config/version=.*|config/version=\"$1\"|" project.godot
sed -i "s|^version/code=.*|version/code=$1|; s|^version/name=.*|version/name=\"$1\"|" export_presets.cfg
