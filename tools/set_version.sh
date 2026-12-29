#!/bin/sh
# Names a new version everywhere it appears, and lists the game's files for the
# updater. Run it last, after adding or removing files.
# Usage: tools/set_version.sh 6
set -eu
case "${1:-}" in ''|*[!0-9]*) echo "Usage: $0 <whole number>" >&2; exit 1;; esac
cd "$(dirname "$0")/.."
sed -i "s|^config/name=.*|config/name=\"Bloxro v$1\"|; s|^config/version=.*|config/version=\"$1\"|" project.godot
sed -i "s|^version/code=.*|version/code=$1|; s|^version/name=.*|version/name=\"$1\"|" export_presets.cfg
{
	find scripts scenes tests tools -type f ! -name '*.uid' ! -name '*.import' ! -name '.*'
	printf '%s\n' project.godot export_presets.cfg README.md files.txt
} | LC_ALL=C sort > files.txt.new
mv files.txt.new files.txt
