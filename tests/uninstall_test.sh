#!/bin/sh
# Checks that "make uninstall" keeps the files that users have added.
#
#   tests/uninstall_test.sh NEW-FOLDER
#
# Needs a configured and built source tree. Installs into the new folder.
set -eu

mkdir "$1"
dest=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."

count_files() {
  find "$dest" -type f | wc -l | tr -d ' '
}

fail() {
  echo "FAILED   $1"
  find "$dest" | head -n 50
  exit 1
}

# 1. with own files
make install DESTDIR="$dest" >"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
data=$(dirname "$(find "$dest" -type d -name avatars)")
[ -f "$data/avatars/Readme.txt" ] || fail "avatars are installed"
[ -f "$data/covers/Common/NoCover.jpg" ] || fail "covers are installed"

mkdir "$data/covers/Own covers"
for file in "avatars/My picture.jpg" "covers/My cover.jpg" \
            "covers/Common/My cover.jpg" "covers/Own covers/My cover.jpg"; do
  echo own >"$data/$file"
done
make uninstall DESTDIR="$dest" >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
for file in "avatars/My picture.jpg" "covers/My cover.jpg" \
            "covers/Common/My cover.jpg" "covers/Own covers/My cover.jpg"; do
  [ "$(cat "$data/$file")" = own ] || fail "$file is kept"
done
[ "$(count_files)" = 4 ] || fail "all installed files are removed"
echo "ok       own pictures and covers are kept, all installed files are removed"

# 2. without own files
for file in "avatars/My picture.jpg" "covers/My cover.jpg" \
            "covers/Common/My cover.jpg" "covers/Own covers/My cover.jpg"; do
  rm "$data/$file"
done
rmdir "$data/covers/Own covers"
make install DESTDIR="$dest" >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
make uninstall DESTDIR="$dest" >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
[ "$(count_files)" = 0 ] || fail "all files are removed"
[ ! -e "$data" ] || fail "the folder of the game is removed"
echo "ok       without own files the folder of the game is removed"

# 3. with folders that were replaced by symbolic links to a folder elsewhere
make install DESTDIR="$dest" >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
other="$dest.other"
mkdir "$other"
mv "$data/covers/Common" "$other/Common"
mv "$data/avatars" "$other/avatars"
ln -s "$other/Common" "$data/covers/Common"
ln -s "$other/avatars" "$data/avatars"
before=$(find "$other" -type f | sort)
make uninstall DESTDIR="$dest" >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
[ -n "$before" ] && [ "$(find "$other" -type f | sort)" = "$before" ] || fail "files behind symbolic links are kept"
[ "$(count_files)" = 0 ] || fail "all files are removed"
echo "ok       nothing behind a symbolic link is removed"
