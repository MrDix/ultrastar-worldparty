#!/usr/bin/env python3
"""Checks that the Windows installer and uninstaller keep own player pictures.

    python tests/installer_test.py INSTALLER.exe

Installs the game, changes the registry and the start menu. That is why it only
runs on the CI runner. Needs the commit of check_old_avatars.py.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import time

from check_old_avatars import old_pictures

TIMEOUT = 120  # seconds for one run of the installer or uninstaller
REPLACED = "boy11.jpg"  # own picture with the name of an old one
DELETED = "deleted"  # subfolder for pictures that were deleted in the game
SAME_SIZE = "girl46.jpg"  # own picture with the name and the size of an old one
OWN = {"My picture.jpg": b"own picture", REPLACED: b"own picture with an old name",
       os.path.join(DELETED, REPLACED): b"own picture that was deleted in the game"}
README = "Readme.txt"
OLD_VERSION = "1.0"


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


def retry(action, *arguments):
    """Windows needs a moment until the file of a stopped program is free"""
    for _ in range(60):
        try:
            return action(*arguments)
        except PermissionError:
            time.sleep(0.5)
    raise Failed("%s is still locked" % arguments[0])


def stop(process, program):
    process.kill()
    process.wait(TIMEOUT)
    # every step on its own: after the first one the file has another name
    retry(os.rename, program, program + ".free")
    retry(os.rename, program + ".free", program)
    retry(open, program, "r+b").close()


def start_menu():
    folder = os.path.join(os.environ["ProgramData"], r"Microsoft\Windows\Start Menu\Programs")
    return sorted(os.listdir(folder))


class Registry:
    """the version that Windows shows in the list of the installed programs"""
    KEY = r"Software\Microsoft\Windows\CurrentVersion\Uninstall\UltraStar WorldParty"

    def open(self, access):
        import winreg
        return winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, self.KEY, 0, access | winreg.KEY_WOW64_32KEY)

    def read(self):
        import winreg
        try:
            with self.open(winreg.KEY_READ) as key:
                return winreg.QueryValueEx(key, "DisplayVersion")[0]
        except FileNotFoundError:
            return None

    def write(self, version):
        import winreg
        with self.open(winreg.KEY_SET_VALUE) as key:
            winreg.SetValueEx(key, "DisplayVersion", 0, winreg.REG_SZ, version)


def test(folder, install, uninstall, pictures, registry):
    avatars = os.path.join(folder, "avatars")
    program = os.path.join(folder, "WorldParty.exe")
    uninstaller = os.path.join(folder, "Uninstall.exe")

    def add(files):
        for name, data in files.items():
            os.makedirs(os.path.dirname(os.path.join(avatars, name)), exist_ok=True)
            with open(os.path.join(avatars, name), "wb") as file:
                file.write(data)

    def content():
        found = {}
        for path, _, names in os.walk(avatars):  # nothing if the folder is missing
            for name in names:
                with open(os.path.join(path, name), "rb") as file:
                    found[os.path.relpath(file.name, avatars)] = file.read()
        return found

    def state():
        found = {"registered": registry.read()}
        for path, _, names in os.walk(folder):
            for name in names:
                with open(os.path.join(path, name), "rb") as file:
                    found[os.path.join(path, name)] = hashlib.md5(file.read()).hexdigest()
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
    check("the game is registered", registry.read() is not None)
    with open(uninstaller, "rb") as file:
        new_uninstaller = file.read()
    network = os.path.join("resources", "cutout", "person.wpn")
    with open(os.path.join(os.path.dirname(__file__), "..", "game", network), "rb") as file:
        original = file.read()
    with open(os.path.join(folder, network), "rb") as file:
        check("the network for the photos is installed", file.read() == original)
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
        stop(process, program)
    install()
    with open(program, "rb") as file:
        check("the game is installed after it was closed", file.read() == game)
    found = content()
    found.pop(README, None)
    check("only the old pictures are removed", found == own, sorted(found))

    print("Install while the old uninstaller cannot be replaced")
    add(old)
    shutil.copy(os.environ["ComSpec"], uninstaller)  # waits for input
    registry.write(OLD_VERSION)
    before = state()
    process = subprocess.Popen([uninstaller], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
    try:
        time.sleep(2)
        check("a program with the name of the uninstaller is running", process.poll() is None)
        install(2)
        check("nothing was changed or registered", state() == before)
    finally:
        stop(process, uninstaller)
    with open(uninstaller, "rb"):  # the installer can write to it, but not replace it
        install(2)
        check("nothing was changed or registered", state() == before)
    install()
    check("the new version is registered", registry.read() not in (None, OLD_VERSION), registry.read())
    with open(uninstaller, "rb") as file:
        check("with the new uninstaller", file.read() == new_uninstaller)
    check("no temporary file is left", not os.path.exists(os.path.join(folder, "Uninstall.new.exe")))

    print("Uninstall with old and own pictures")
    add(old)
    uninstall()
    check("the game is not registered any more", registry.read() is None)
    check("the game is removed", not os.path.exists(program))
    found = content()
    check("only the old pictures and the readme are removed", found == own, sorted(found))

    print("Install twice and uninstall without own pictures")
    for name in own:
        os.remove(os.path.join(avatars, name))
    os.rmdir(os.path.join(avatars, DELETED))
    add(pictures)
    install()
    install()
    check("only the readme is there", list(content()) == [README])
    uninstall()
    check("the game is removed", not os.path.exists(program))
    check("the network for the photos is removed", not os.path.exists(os.path.join(folder, network)))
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
             old_pictures(), Registry())
        check("the start menu is as before", start_menu() == before, start_menu())
    except Failed as error:
        sys.exit("FAILED: %s" % error)


if __name__ == "__main__":
    main()
