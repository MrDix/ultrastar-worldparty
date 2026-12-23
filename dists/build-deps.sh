#!/usr/bin/env bash
# Builds the libraries the packages for Linux and macOS are made with.
#
#   dists/build-deps.sh <prefix> [library...]
#
# Only official source releases are used. The libraries are reduced to what the
# game needs, so the packages stay small and run on many systems.
# Tools needed: C/C++ compiler, make, cmake, meson, ninja, nasm (x86), pkg-config.
set -euo pipefail

PREFIX=$(mkdir -p "$1" && cd "$1" && pwd); shift
PATCHES=$(cd "$(dirname "$0")" && pwd)/patches
WORK=$PREFIX/src
JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN)}
OS=$(uname -s)

export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig
export CMAKE_PREFIX_PATH=$PREFIX
export CFLAGS="-O2 -fPIC -I$PREFIX/include" CXXFLAGS="-O2 -fPIC -I$PREFIX/include"
export LDFLAGS="-L$PREFIX/lib"
if [ "$OS" = Darwin ]; then
  # the oldest version the packages run on
  export MACOSX_DEPLOYMENT_TARGET=${MACOSX_DEPLOYMENT_TARGET:-11.0}
  LIBEXT=dylib
else
  LIBEXT=so
fi

# fetch <file> <sha256> <url>: downloads and unpacks into the current directory
fetch() {
  mkdir -p "$WORK/dl"
  local file=$WORK/dl/$1
  [ -f "$file" ] || curl -fsSL --retry 5 --retry-delay 5 -o "$file" "$3"
  echo "$2  $file" | { command -v sha256sum >/dev/null && sha256sum -c - || shasum -a 256 -c -; }
  local dir=$WORK/${1%.tar.*}
  rm -rf "$dir"; mkdir -p "$dir"
  tar xf "$file" -C "$dir" --strip-components=1
  cd "$dir"
}

cmake_build() {
  cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_NAME_DIR="$PREFIX/lib" \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 "$@"
  cmake --build build -j "$JOBS"
  cmake --install build
}

# zlib licence
build_sdl2() {
  fetch SDL2-2.32.10.tar.gz 5f5993c530f084535c65a6879e9b26ad441169b3e25d789d83287040a9ca5165 \
    https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10.tar.gz
  # on Linux the libraries of the desktop and of the sound server are loaded at
  # runtime, whatever is there gets used
  cmake_build -DSDL_STATIC=OFF -DSDL_TEST=OFF -DSDL_RPATH=OFF
}

# BSD licence
build_libwebp() {
  fetch libwebp-1.6.0.tar.gz e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564 \
    https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.6.0.tar.gz
  cmake_build -DBUILD_SHARED_LIBS=OFF -DWEBP_BUILD_ANIM_UTILS=OFF -DWEBP_BUILD_CWEBP=OFF \
    -DWEBP_BUILD_DWEBP=OFF -DWEBP_BUILD_GIF2WEBP=OFF -DWEBP_BUILD_IMG2WEBP=OFF \
    -DWEBP_BUILD_VWEBP=OFF -DWEBP_BUILD_WEBPINFO=OFF -DWEBP_BUILD_WEBPMUX=OFF \
    -DWEBP_BUILD_EXTRAS=OFF
}

# zlib licence
build_sdl2_image() {
  fetch SDL2_image-2.8.8.tar.gz 2213b56fdaff2220d0e38c8e420cbe1a83c87374190cba8c70af2156097ce30a \
    https://github.com/libsdl-org/SDL_image/releases/download/release-2.8.8/SDL2_image-2.8.8.tar.gz
  # JPEG and PNG are read by the included stb_image
  cmake_build -DSDL2IMAGE_SAMPLES=OFF -DSDL2IMAGE_BACKEND_STB=ON -DSDL2IMAGE_BACKEND_IMAGEIO=OFF \
    -DSDL2IMAGE_DEPS_SHARED=OFF -DSDL2IMAGE_WEBP=ON -DSDL2IMAGE_TIF=OFF -DSDL2IMAGE_AVIF=OFF \
    -DSDL2IMAGE_JXL=OFF
}

# FreeType licence
build_freetype() {
  fetch freetype-2.13.3.tar.xz 0550350666d427c74daeb85d5ac7bb353acba5f76956395995311a9c6f063289 \
    https://download.savannah.gnu.org/releases/freetype/freetype-2.13.3.tar.xz
  cmake_build -DBUILD_SHARED_LIBS=ON -DFT_DISABLE_HARFBUZZ=ON -DFT_DISABLE_BROTLI=ON \
    -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_PNG=ON
}

# MIT licence
build_lua() {
  fetch lua-5.4.8.tar.gz 4f18ddae154e793e46eeab727c59ef1c0c0c2b744e7b94219710d76f530629ae \
    https://www.lua.org/ftp/lua-5.4.8.tar.gz
  # there is no shared library in the original makefile
  local flags name sources
  sources=$(cd src && ls ./*.c | grep -v -e '/lua\.c' -e '/luac\.c')
  if [ "$OS" = Darwin ]; then
    name=liblua5.4.dylib
    flags="-DLUA_USE_MACOSX -dynamiclib -install_name $PREFIX/lib/$name"
  else
    name=liblua5.4.so.0
    flags="-DLUA_USE_LINUX -shared -Wl,-soname,$name"
  fi
  # shellcheck disable=SC2086
  (cd src && ${CC:-cc} $CFLAGS -DLUA_COMPAT_5_3 $flags $sources -o "$PREFIX/lib/$name" -lm -ldl)
  [ -e "$PREFIX/lib/liblua5.4.$LIBEXT" ] || ln -s "$name" "$PREFIX/lib/liblua5.4.$LIBEXT"
  cp src/lua.h src/luaconf.h src/lualib.h src/lauxlib.h src/lua.hpp "$PREFIX/include"
  cat > "$PREFIX/lib/pkgconfig/lua5.4.pc" <<EOF
prefix=$PREFIX
Name: Lua
Description: Lua
Version: 5.4.8
Libs: -L\${prefix}/lib -llua5.4
Cflags: -I\${prefix}/include
EOF
}

# BSD licence
build_dav1d() {
  fetch dav1d-1.5.1.tar.xz 401813f1f89fa8fd4295805aa5284d9aed9bc7fc1fdbe554af4292f64cbabe21 \
    https://downloads.videolan.org/pub/videolan/dav1d/1.5.1/dav1d-1.5.1.tar.xz
  meson setup build --prefix "$PREFIX" --libdir lib --buildtype release \
    --default-library static -Denable_tools=false -Denable_tests=false
  ninja -C build -j "$JOBS" install
}

# LGPL 2.1 or later (no GPL parts are enabled)
build_ffmpeg() {
  fetch ffmpeg-7.1.1.tar.xz 733984395e0dbbe5c046abda2dc49a5544e7e0e1e2366bba849222ae9e3a03b1 \
    https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz
  # decoders and demuxers only
  ./configure --prefix="$PREFIX" --install-name-dir="$PREFIX/lib" \
    --extra-cflags="$CFLAGS" --extra-ldflags="$LDFLAGS" --pkg-config-flags=--static \
    --disable-static --enable-shared --disable-autodetect --enable-zlib --enable-libdav1d \
    --disable-programs --disable-doc --disable-debug --disable-network --disable-avdevice \
    --disable-avfilter --disable-postproc --disable-encoders --disable-muxers --disable-indevs \
    --disable-outdevs --disable-protocols --enable-protocol=file
  make -j "$JOBS"
  make install
}

# Apache 2.0 licence; linked into the webcam library of the game
build_opencv() {
  fetch opencv-4.12.0.tar.gz 44c106d5bb47efec04e531fd93008b3fcd1d27138985c5baf4eafac0e1ec9e9d \
    https://github.com/opencv/opencv/archive/refs/tags/4.12.0.tar.gz
  cmake_build -DBUILD_LIST=core,imgproc,imgcodecs,videoio -DBUILD_SHARED_LIBS=OFF \
    -DOPENCV_GENERATE_PKGCONFIG=ON -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_opencv_apps=OFF \
    -DBUILD_EXAMPLES=OFF -DBUILD_JAVA=OFF -DBUILD_opencv_python3=OFF -DBUILD_ZLIB=OFF \
    -DWITH_FFMPEG=OFF -DWITH_GSTREAMER=OFF -DWITH_1394=OFF -DWITH_IPP=OFF -DWITH_ITT=OFF \
    -DWITH_OPENCL=OFF -DWITH_LAPACK=OFF -DWITH_EIGEN=OFF -DWITH_PROTOBUF=OFF -DWITH_FLATBUFFERS=OFF \
    -DWITH_ADE=OFF -DWITH_QUIRC=OFF -DWITH_TIFF=OFF -DWITH_WEBP=OFF -DWITH_OPENJPEG=OFF \
    -DWITH_JASPER=OFF -DWITH_PNG=OFF -DWITH_OPENEXR=OFF -DWITH_AVIF=OFF -DWITH_JPEG=ON \
    -DBUILD_JPEG=ON -DWITH_CAROTENE=OFF -DWITH_KLEIDICV=OFF -DWITH_OBSENSOR=OFF
  if [ "$OS" = Darwin ]; then
    # the file lists zlib in a form the linker does not know and just one of
    # the frameworks
    local file=$PREFIX/lib/pkgconfig/opencv4.pc frameworks= name
    for name in Foundation AppKit AVFoundation CoreMedia CoreVideo CoreImage CoreGraphics \
        QuartzCore Accelerate; do
      frameworks="$frameworks -Wl,-framework,$name"
    done
    sed -e 's/-llibz\.tbd/-lz/g' -e "/^Libs:/s/\$/$frameworks/" "$file" > "$file.new"
    mv "$file.new" "$file"
  fi
}

# LGPL 2.1 or later
build_projectm() {
  fetch projectM-2.2.1.tar.gz 9bbb33c5ba048537e97ea5ba2bd9fef76972c881597599a272b0194ec1d5f2a3 \
    https://github.com/projectM-visualizer/projectm/releases/download/v2.2.1/projectM-2.2.1.tar.gz
  local patch
  for patch in "$PATCHES"/projectM-2.2.1*.patch; do patch -p1 < "$patch"; done
  autoreconf -fi
  ./configure --prefix="$PREFIX" --disable-static --disable-sdl --disable-qt
  make -C src/libprojectM -j "$JOBS"
  make -C src/libprojectM install
  make -C src install-nobase_includeHEADERS
}

all="sdl2 libwebp sdl2_image freetype lua dav1d ffmpeg opencv projectm"
mkdir -p "$PREFIX/lib/pkgconfig" "$PREFIX/include"
for library in ${*:-$all}; do
  echo "=== $library"
  # not "(...) || ...", this would switch off "set -e" inside: a wrong checksum
  # or a failed step has to stop the script
  set +e
  (set -e; "build_$library") > "$WORK-$library.log" 2>&1
  result=$?
  set -e
  [ $result = 0 ] || { tail -60 "$WORK-$library.log"; exit 1; }
  rm -f "$WORK-$library.log"
done
