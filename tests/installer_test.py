#!/usr/bin/env python3
"""Checks that the Windows installer and uninstaller keep own player pictures.

    python tests/installer_test.py INSTALLER.exe

Installs the game, changes the registry and the start menu. That is why it only
runs on the CI runner. Needs the commit of check_old_avatars.py.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import time

from check_old_avatars import old_pictures

TIMEOUT = 120  # seconds for one run of the installer or uninstaller
REPLACED = "boy11.jpg"  # own picture with the name of an old one
SAME_SIZE = "girl46.jpg"  # own picture with the name and the size of an old one
OWN = {"My picture.jpg": b"own picture", REPLACED: b"own picture with an old name"}
README = "Readme.txt"


class Failed(Exception):
    pass


def check(name, passed, details=""):
    print("ok      " if passed else "FAILED  ", name, flush=True)
    if not passed:
        raise Failed("%s %s" % (name, details))


def run(command, expected=0):
    """command is a string: NSIS needs the folder unquoted at the end"""
    print("run     ", command, flush=True)
    process = subprocess.Popen(command)
    try:
        code = process.wait(TIMEOUT)
    except subprocess.TimeoutExpired:
        # the list has the titles of the windows
        subprocess.run(["tasklist", "/v", "/fi", "PID eq %d" % process.pid], timeout=60)
        process.kill()
        raise Failed("not finished after %d seconds, does a window wait for input?" % TIMEOUT)
    check("exit code %d" % expected, code == expected, code)


def start_menu():
    folder = os.path.join(os.environ["ProgramData"], r"Microsoft\Windows\Start Menu\Programs")
    return sorted(os.listdir(folder))


def test(folder, install, uninstall, pictures):
    avatars = os.path.join(folder, "avatars")
    program = os.path.join(folder, "WorldParty.exe")

    def add(files):
        os.makedirs(avatars, exist_ok=True)
        for name, data in files.items():
            with open(os.path.join(avatars, name), "wb") as file:
                file.write(data)

    def content():
        found = {}
        for name in os.listdir(avatars) if os.path.isdir(avatars) else ():
            with open(os.path.join(avatars, name), "rb") as file:
                found[name] = file.read()
        return found

    own = dict(OWN)
    own[SAME_SIZE] = pictures[SAME_SIZE][:-1] + bytes([pictures[SAME_SIZE][-1] ^ 1])
    check("an own picture has the name but not the size of an old one",
          REPLACED in pictures and len(pictures[REPLACED]) != len(own[REPLACED]))
    check("an own picture has the name and the size of an old one",
          len(pictures[SAME_SIZE]) == len(own[SAME_SIZE]) and pictures[SAME_SIZE] != own[SAME_SIZE])
    old = {name: data for name, data in pictures.items() if name not in own}

    print("Install over old and own pictures")
    add(old)
    add(own)
    install()
    check("the game is installed", os.path.isfile(program))
    found = content()
    check("the readme is installed", found.pop(README, None) is not None)
    check("only the old pictures are removed", found == own, sorted(found))

    print("Install while the game is running")
    add(old)
    with open(program, "rb") as file:
        game = file.read()
    shutil.copy(os.environ["ComSpec"], program)  # waits for input
    before = content()
    process = subprocess.Popen([program], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
    try:
        time.sleep(2)
        check("a program with the name of the game is running", process.poll() is None)
        install(2)
        check("nothing was changed", content() == before)
    finally:
        process.kill()
        process.wait(TIMEOUT)
    install()
    with open(program, "rb") as file:
        check("the game is installed after it was closed", file.read() == game)
    found = content()
    found.pop(README, None)
    check("only the old pictures are removed", found == own, sorted(found))

    print("Uninstall with old and own pictures")
    add(old)
    uninstall()
    check("the game is removed", not os.path.exists(program))
    found = content()
    check("only the old pictures and the readme are removed", found == own, sorted(found))

    print("Install twice and uninstall without own pictures")
    for name in own:
        os.remove(os.path.join(avatars, name))
    add(pictures)
    install()
    install()
    check("only the readme is there", list(content()) == [README])
    uninstall()
    check("the game is removed", not os.path.exists(program))
    check("the empty folder is removed", not os.path.exists(avatars))


def main():
    if os.name != "nt" or os.environ.get("GITHUB_ACTIONS") != "true" \
            or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        sys.exit("This test installs the game. It only runs on the Windows runner of the CI.")
    installer = os.path.abspath(sys.argv[1])
    folder = os.path.join(tempfile.mkdtemp(dir=os.environ["RUNNER_TEMP"]), "WorldParty")
    before = start_menu()
    try:
        test(folder,
             lambda expected=0: run('"%s" /S /D=%s' % (installer, folder), expected),
             # with _?= the uninstaller does not start a copy of itself, which
             # nobody could wait for. It cannot delete its own file then.
             lambda: run('"%s" /S _?=%s' % (os.path.join(folder, "Uninstall.exe"), folder)),
             old_pictures())
        check("the start menu is as before", start_menu() == before, start_menu())
    except Failed as error:
        sys.exit("FAILED: %s" % error)


if __name__ == "__main__":
    main()
