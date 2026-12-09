#!/bin/sh
# Clones the filharmony repos and filosophy into the layout the README
# describes: the daemons next to this file, filosophy next to this directory.
# Usage: ./clone-all.sh [github-owner]   (default: dire-states)
set -eu
[ $# -le 1 ] || { echo "usage: $0 [github-owner]" >&2; exit 2; }
owner=${1:-dire-states}
here=$(cd "$(dirname "$0")" && pwd)
for r in common wdpost winpost sealer nisealer mcp web; do
	[ -d "$here/$r" ] || git clone "https://github.com/$owner/filharmony-$r.git" "$here/$r"
done
[ -d "$here/../filosophy" ] || git clone "https://github.com/$owner/filosophy.git" "$here/../filosophy"
mkdir -p "$here/run/params" "$here/run/parents" "$here/run/tokens"
chmod 700 "$here/run/tokens"
