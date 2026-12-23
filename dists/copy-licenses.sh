#!/usr/bin/env bash
# Copies the licences of the libraries that dists/build-deps.sh has built.
#
#   dists/copy-licenses.sh <prefix> <target folder>
set -euo pipefail

mkdir -p "$2"
cp "$(dirname "$0")/build-deps.sh" "$2/sources-of-the-libraries.sh"
for dir in "$1"/src/*/; do
  name=$(basename "$dir")
  for file in "$dir"{LICENSE,LICENCE,COPYING,COPYRIGHT}* "$dir"src/COPYING "$dir"docs/FTL.TXT "$dir"doc/readme.html; do
    if [ -f "$file" ]; then
      cp "$file" "$2/$name-$(basename "$file")"
    fi
  done
done
ls "$2"
