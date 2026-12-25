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
for file in person.wpn License.txt Readme.txt; do
  cmp "game/resources/cutout/$file" "$data/resources/cutout/$file" || fail "resources/cutout/$file is installed"
done

mkdir "$data/covers/Own covers" "$data/avatars/deleted"
for file in "avatars/My picture.jpg" "avatars/deleted/My picture.jpg" "covers/My cover.jpg" \
            "covers/Common/My cover.jpg" "covers/Language/My cover.jpg" \
            "covers/Own covers/My cover.jpg"; do
  echo own >"$data/$file"
done
make uninstall DESTDIR="$dest" >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
for file in "avatars/My picture.jpg" "avatars/deleted/My picture.jpg" "covers/My cover.jpg" \
            "covers/Common/My cover.jpg" "covers/Language/My cover.jpg" \
            "covers/Own covers/My cover.jpg"; do
  [ "$(cat "$data/$file")" = own ] || fail "$file is kept"
done
[ "$(count_files)" = 6 ] || fail "all installed files are removed"
echo "ok       own pictures and covers are kept, all installed files are removed"

# 2. without own files
for file in "avatars/My picture.jpg" "avatars/deleted/My picture.jpg" "covers/My cover.jpg" \
            "covers/Common/My cover.jpg" "covers/Language/My cover.jpg" \
            "covers/Own covers/My cover.jpg"; do
  rm "$data/$file"
done
rmdir "$data/covers/Own covers" "$data/avatars/deleted"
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

# 4. a folder is replaced by a symbolic link at the last moment: this command is
# used instead of rm and does that before the first file in it is removed
mv "$data" "$dest.links" # what is left of 3.
make install DESTDIR="$dest" >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
cat >"$dest.rm" <<'EOF'
#!/bin/sh
case "$*" in
  *NoCover.jpg*)
    if [ ! -L "$DATA/covers/Common" ]; then
      mv "$DATA/covers/Common" "$DATA/moved"
      ln -s "$PERSONAL" "$DATA/covers/Common"
    fi;;
esac
exec rm -f "$@"
EOF
chmod +x "$dest.rm"
mkdir "$dest.personal"
echo own >"$dest.personal/NoCover.jpg"
DATA="$data" PERSONAL="$dest.personal" make uninstall DESTDIR="$dest" RM="$dest.rm" RM_REC="rm -rf" \
  >>"$dest.log" 2>&1 || { cat "$dest.log"; exit 1; }
[ -L "$data/covers/Common" ] || fail "the folder was replaced"
[ "$(cat "$dest.personal/NoCover.jpg")" = own ] || fail "a file behind a new symbolic link is kept"
echo "ok       nothing behind a link that appears during the removal is removed"
