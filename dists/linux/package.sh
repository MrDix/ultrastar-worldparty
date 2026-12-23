#!/usr/bin/env bash
# Builds the packages for Linux: an AppImage and an archive to unpack.
#
#   dists/build-deps.sh <prefix>
#   dists/linux/package.sh <prefix> [output folder]
#
# The packages run on every distribution with the glibc of the build system or
# a newer one. Tools needed besides a compiler: fpc, autoconf, patchelf,
# squashfs-tools, curl, and the headers of sqlite3 and X11.
set -euo pipefail

PREFIX=$(cd "$1" && pwd)
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUTPUT=$(mkdir -p "${2:-$ROOT/dists/output}" && cd "${2:-$ROOT/dists/output}" && pwd)
ARCH=$(uname -m)
VERSION=${VERSION:-$(cat "$ROOT/VERSION")}
NAME=WorldParty-linux-$ARCH-$VERSION
APPDIR=$OUTPUT/$NAME

# Runtime of the AppImage: https://github.com/AppImage/type2-runtime (MIT
# licence; its libraries are listed in appimage-runtime-licenses.txt)
RUNTIME_VERSION=20251108
RUNTIME_SHA256_x86_64=2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d
RUNTIME_SHA256_aarch64=00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444

# part of every desktop system or tied to its drivers, must not be packaged
SYSTEM_LIBS='^(ld-linux.*|linux-vdso|libc|libm|libdl|librt|libpthread|libstdc\+\+|libgcc_s|libGL|libGLX|libGLdispatch|libEGL|libOpenGL|libX.*|libxcb.*|libbsd|libmd|libz)\.so'

cd "$ROOT"
export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig LD_LIBRARY_PATH=$PREFIX/lib
./autogen.sh
LDFLAGS=-L$PREFIX/lib ./configure --prefix=/usr --with-libprojectM --with-webcam
# relative to the executable, so the packages work everywhere
make INSTALL_DATADIR=../share/WorldParty
REQUIRE_WEBCAM=1 make check

rm -rf "$APPDIR"
make DESTDIR="$APPDIR" INSTALL_PROGRAM="install -s" install
LIB=$APPDIR/usr/lib

copy_libs() {
  ldd "$1" | while read -r name _ file _; do
    [[ $name =~ $SYSTEM_LIBS || $name == /* ]] && continue
    [ -f "$file" ] || { echo "missing library: $name" >&2; exit 1; }
    [ -f "$LIB/$name" ] || install -m 755 "$file" "$LIB/$name"
  done
}
copy_libs "$APPDIR/usr/bin/WorldParty"
copy_libs "$LIB/ultrastar-worldparty/libworldparty-webcam.so"
for file in "$LIB"/*.so*; do
  patchelf --set-rpath '$ORIGIN' "$file"
  strip --strip-unneeded "$file"
done
strip --strip-unneeded "$LIB/ultrastar-worldparty/libworldparty-webcam.so"
patchelf --set-rpath '$ORIGIN/../lib' "$APPDIR/usr/bin/WorldParty"

DOC=$APPDIR/usr/share/doc/ultrastar-worldparty
"$ROOT/dists/copy-licenses.sh" "$PREFIX" "$DOC"
cp "$ROOT/dists/linux/appimage-runtime-licenses.txt" "$DOC/"

ln -s usr/share/applications/ultrastar-worldparty.desktop "$APPDIR/"
ln -s usr/share/icons/hicolor/256x256/apps/ultrastar-worldparty.png "$APPDIR/"
ln -s ultrastar-worldparty.png "$APPDIR/.DirIcon"
# also used to start the game from the unpacked archive
cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
exec "$(dirname "$(readlink -f "$0")")/usr/bin/WorldParty" "$@"
EOF
chmod +x "$APPDIR/AppRun"
ln -s AppRun "$APPDIR/WorldParty"

tar -C "$OUTPUT" --owner=0 --group=0 -czf "$OUTPUT/$NAME.tar.gz" "$NAME"

sha=RUNTIME_SHA256_$ARCH
runtime=$OUTPUT/runtime-$ARCH
curl -fsSL --retry 5 -o "$runtime" \
  "https://github.com/AppImage/type2-runtime/releases/download/$RUNTIME_VERSION/runtime-$ARCH"
echo "${!sha}  $runtime" | sha256sum -c -
rm -f "$OUTPUT/image.squashfs"
mksquashfs "$APPDIR" "$OUTPUT/image.squashfs" -root-owned -noappend -comp zstd -quiet -no-progress
cat "$runtime" "$OUTPUT/image.squashfs" > "$OUTPUT/$NAME.AppImage"
chmod +x "$OUTPUT/$NAME.AppImage"
rm -f "$runtime" "$OUTPUT/image.squashfs"
ls -l "$OUTPUT"
