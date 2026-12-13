#!/usr/bin/env bash
# Prints the notes of one version: its section of CHANGELOG.md, or the commits since the previous
# version when nobody wrote a section.
# Usage: bash tools/release_notes.sh v1.0.0
set -euo pipefail

tag="$1"
version="${tag#v}"

notes="$(awk -v heading="## [$version]" '
	index($0, "## [") == 1 { is_inside = (index($0, heading) == 1); next }
	is_inside { print }
' CHANGELOG.md)"

if [[ -n "${notes//[[:space:]]/}" ]]; then
	printf '%s\n' "$notes" | sed '/./,$!d'
	exit 0
fi

previous="$(git describe --tags --abbrev=0 --match 'v[0-9]*' "$tag^" 2> /dev/null || true)"
echo "### Mudanças"
echo
git log --no-merges --format='- %s' "${previous:+$previous..}$tag"
