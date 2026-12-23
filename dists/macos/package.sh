#!/usr/bin/env bash
# Builds the application bundle and the disk image for macOS.
#
#   dists/build-deps.sh <prefix>
#   dists/macos/package.sh <prefix> [output folder]
#
# The bundle runs on the processor type of the build system. Set SIGN_IDENTITY
# to sign it with a certificate, the default is an ad-hoc signature.
set -euo pipefail

PREFIX=$(cd "$1" && pwd)
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUTPUT=$(mkdir -p "${2:-$ROOT/dists/output}" && cd "${2:-$ROOT/dists/output}" && pwd)
ARCH=$(uname -m)
VERSION=${VERSION:-$(cat "$ROOT/VERSION")}
NAME=WorldParty-macos-$ARCH-$VERSION
APP=$OUTPUT/WorldParty.app
CONTENTS=$APP/Contents
export MACOSX_DEPLOYMENT_TARGET=${MACOSX_DEPLOYMENT_TARGET:-11.0}

cd "$ROOT"
export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig
./autogen.sh
LDFLAGS=-L$PREFIX/lib ./configure --with-libprojectM --with-webcam
make
REQUIRE_WEBCAM=1 make check

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Frameworks" "$CONTENTS/Resources"
make install-data install-plugins INSTALL_DATADIR="$CONTENTS/Resources"
cp icons/WorldParty.icns "$CONTENTS/Resources/"
sed -e "s/@VERSION@/$(cat VERSION)/" -e "s/@MINIMUM_SYSTEM@/$MACOSX_DEPLOYMENT_TARGET/" \
  src/macosx/Info.plist > "$CONTENTS/Info.plist"
plutil -lint "$CONTENTS/Info.plist"
install -m 755 game/WorldParty "$CONTENTS/MacOS/"
install -m 755 game/libworldparty-webcam.dylib "$CONTENTS/Frameworks/"

# Copies the libraries a file needs and makes it look for them in the bundle.
bundle_libs() {
  local lib name
  otool -L "$1" | awk 'NR > 1 { print $1 }' | while read -r lib; do
    case "$lib" in
      /usr/lib/*|/System/*) continue ;;
      @rpath/*) lib=$PREFIX/lib/${lib#@rpath/} ;;
    esac
    name=$(basename "$lib")
    [ "$name" = "$(basename "$1")" ] && continue
    [[ $lib == "$PREFIX"/* ]] || { echo "$1 needs $lib" >&2; exit 1; }
    install_name_tool -change "$lib" "@rpath/$name" "$1"
    if [ ! -f "$CONTENTS/Frameworks/$name" ]; then
      install -m 755 "$lib" "$CONTENTS/Frameworks/$name"
      install_name_tool -id "@rpath/$name" "$CONTENTS/Frameworks/$name"
      bundle_libs "$CONTENTS/Frameworks/$name"
    fi
  done
}
bundle_libs "$CONTENTS/MacOS/WorldParty"
bundle_libs "$CONTENTS/Frameworks/libworldparty-webcam.dylib"

"$ROOT/dists/copy-licenses.sh" "$PREFIX" "$CONTENTS/Resources/library-licenses"

# debug information for backtraces with line numbers, not part of the package
dsymutil -o "$OUTPUT/WorldParty.dSYM" "$ROOT/game/WorldParty" ||
  echo "no debug information" >&2

# the signature has to be the last change; processors by Apple need one
strip -x "$CONTENTS/MacOS/WorldParty" "$CONTENTS"/Frameworks/*.dylib
codesign --force --sign "${SIGN_IDENTITY:--}" "$CONTENTS"/Frameworks/*.dylib
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

rm -rf "$OUTPUT/dmg"; mkdir "$OUTPUT/dmg"
cp -R "$APP" "$OUTPUT/dmg/"
ln -s /Applications "$OUTPUT/dmg/Applications"
for try in 1 2 3; do
  # fails sometimes with "resource busy"
  hdiutil create -volname "UltraStar WorldParty" -srcfolder "$OUTPUT/dmg" -ov \
    -format UDZO "$OUTPUT/$NAME.dmg" && break
  [ $try != 3 ] || exit 1
  sleep 10
done
rm -rf "$OUTPUT/dmg"
ls -l "$OUTPUT"
