#!/usr/bin/env bash
# Copies the licences of the libraries that dists/build-deps.sh has built.
#
#   dists/copy-licenses.sh <prefix> <target folder>
set -euo pipefail

ROOT=$(cd "$(dirname "$0")" && pwd)
SRC=$1/src
mkdir -p "$2/patches"
TARGET=$(cd "$2" && pwd)

# how the libraries were built, with the changes
cp "$ROOT/build-deps.sh" "$TARGET/sources-of-the-libraries.sh"
cp "$ROOT"/patches/* "$TARGET/patches/"

for dir in "$SRC"/*/; do
  name=$(basename "$dir")
  for file in "$dir"{LICENSE,LICENCE,COPYING,COPYRIGHT,PATENTS}* "$dir"src/COPYING "$dir"docs/FTL.TXT "$dir"doc/readme.html; do
    if [ -f "$file" ]; then
      cp "$file" "$TARGET/$name-$(basename "$file")"
    fi
  done
done

# Code of others inside the libraries. A missing file is an error: the list has
# to be checked when a library is updated.

# part <library> <file> <new name>: a file with a licence
part() {
  cp "$SRC/$1"-[0-9]*/"$2" "$TARGET/$1-$3"
}
# notice <library> <file>: the comment at the start of a source file
notice() {
  awk '/^#/ { exit } { print } /\*\// { exit }' "$SRC/$1"-[0-9]*/"$2" \
    > "$TARGET/$1-$(basename "$2").txt"
  grep -qi copyright "$TARGET/$1-$(basename "$2").txt"
}
part SDL2 src/hidapi/LICENSE-bsd.txt hidapi-LICENSE.txt
part SDL2 src/video/yuv2rgb/LICENSE yuv2rgb-LICENSE.txt
notice SDL2 src/events/imKStoUCS.c
notice SDL2 src/video/x11/edid-parse.c
part freetype src/bdf/README bdf-README.txt
part freetype src/pcf/README pcf-README.txt
notice projectM src/libprojectM/glew.h
notice projectM src/libprojectM/ConfigFile.h
notice projectM src/libprojectM/omptl/omptl
# installed by OpenCV for the parts that are in use (libjpeg-turbo, SoftFloat)
cp "$1"/share/licenses/opencv4/* "$TARGET/"
for file in libjpeg-turbo-LICENSE.md libjpeg-turbo-README.ijg SoftFloat-COPYING.txt; do
  [ -f "$TARGET/$file" ]
done
ls "$TARGET"
