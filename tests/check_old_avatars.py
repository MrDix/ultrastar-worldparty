#!/usr/bin/env python3
"""Checks the lists of the player pictures that older versions of the game had.

The installer removes these files by name and size, the game ignores them by
MD5. Both lists have to be equal to the pictures in the last commit that
contained them. Needs this commit:

    git fetch --depth 1 origin COMMIT
"""
import hashlib
import os
import re
import subprocess
import sys

COMMIT = "eded4ced3667a8774762a1f565a29f04ad94cf08"
FOLDER = "game/avatars/"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def git(*arguments):
    return subprocess.run(("git",) + arguments, cwd=ROOT, check=True,
                          stdout=subprocess.PIPE).stdout


def read(name):
    with open(os.path.join(ROOT, name), encoding="utf-8-sig") as file:
        return file.read()


def old_pictures():
    names = git("ls-tree", "--name-only", COMMIT, FOLDER).decode().split("\n")
    return {name[len(FOLDER):]: git("cat-file", "blob", COMMIT + ":" + name)
            for name in names if name.endswith(".jpg")}


def main():
    pictures = old_pictures()
    sizes = {name: len(data) for name, data in pictures.items()}
    digests = sorted(hashlib.md5(data).hexdigest() for data in pictures.values())

    script = read("installer/settings/old_avatars.nsh")
    entries = re.findall(r'insertmacro RemoveOldAvatar "([^"]*)" (\d+)', script)
    unit = read("src/base/UAvatarFiles.pas")
    known = re.search(r"OLD_AVATARS:[^=]*=\s*\(([^)]*)\)", unit).group(1)
    installers = script + "".join(read("installer/settings/files_main_%sinstall.nsh" % part)
                                  for part in ("", "un"))

    checks = (
        ("the commit has 56 pictures", len(pictures) == 56),
        ("the installer has their names and sizes",
         len(entries) == 56 and {name: int(size) for name, size in entries} == sizes),
        ("the game has their MD5", sorted(re.findall(r"'(\w+)'", known)) == digests),
        ("the installer never removes the whole folder",
         not re.search(r"(?i)rmdir\s+/r[^\n]*avatars|delete[^\n]*avatars[^\n]*\*", installers)),
    )
    for name, passed in checks:
        print("ok      " if passed else "FAILED  ", name)
    return not all(passed for _, passed in checks)


if __name__ == "__main__":
    sys.exit(main())
