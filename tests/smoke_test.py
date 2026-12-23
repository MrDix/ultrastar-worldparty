#!/usr/bin/env python3
"""Plays a synthetic song in the real game and checks what the game wrote.

usage: smoke_test.py <executable> <output folder> [--visualization]
           [--songs FOLDER]

For Linux and macOS. Needs a display (a virtual one is enough) and a C
compiler, no sound card. The song is created with make_test_song.py, which
needs the ffmpeg command line tool, or taken from the given folder. The game
runs with an empty home folder, so an existing configuration is not touched.
The screenshots and log files stay in the output folder.
"""
import argparse
import glob
import json
import os
import shutil
import subprocess
import sys

TESTS = os.path.dirname(os.path.abspath(__file__))
MAC = sys.platform == "darwin"
CONFIG = """[General]
Players=1
Language=English

[Graphics]
FullScreen=Off
Resolution=1280x720
Visualization=%s

[Advanced]
AskBeforeExit=Off

[Developer]
DeveloperMode=On
VocalsInput=On
"""
SHOT = "%d:PrintScreen 1500:Return "
# select the first song, sing it, jump between lines, open the dialog for
# comments, save a comment and sing to the end
KEYS = (SHOT % 12000 + "1500:Return 2500:Return " + SHOT % 9000 +
        "500:Right 1500:Left 1500:Left 1000:M 800:F2 500:T 200:E 200:S 200:T "
        "500:PrintScreen 1500:Return 1000:Return " + SHOT % 36000 +
        "1000:QUIT")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("executable")
    parser.add_argument("output")
    parser.add_argument("--visualization", action="store_true")
    parser.add_argument("--songs", help="folder with a finished test song")
    options = parser.parse_args()
    executable = os.path.abspath(options.executable)
    output = os.path.abspath(options.output)
    shutil.rmtree(output, ignore_errors=True)
    home = os.path.join(output, "Höme Földer")
    if MAC:
        data = os.path.join(home, "Library/Application Support/UltraStar WorldParty")
        logs = os.path.join(home, "Library/Logs/UltraStar WorldParty")
    else:
        data = os.path.join(home, ".ultrastar-worldparty")
        logs = os.path.join(data, "logs")
    songs = os.path.join(data, "songs")
    if options.songs:
        shutil.copytree(options.songs, songs)
    else:
        subprocess.run([sys.executable, os.path.join(TESTS, "make_test_song.py"),
                        songs, "--name", "Käräoke - Tëst Söng", "--wrong-case"],
                       check=True)
    name = os.listdir(songs)[0]
    with open(os.path.join(data, "config.ini"), "w") as config:
        config.write(CONFIG % ("On" if options.visualization else "Off"))

    library = os.path.join(output, "autokeys.dylib" if MAC else "autokeys.so")
    subprocess.run(["cc", "-shared", "-fPIC", "-o", library,
                    os.path.join(TESTS, "autokeys.c"), "-lpthread", "-ldl"],
                   check=True)
    env = dict(os.environ, HOME=home, AUTOKEYS=KEYS)
    env["DYLD_INSERT_LIBRARIES" if MAC else "LD_PRELOAD"] = library
    with open(os.path.join(output, "output.txt"), "w") as log:
        try:
            code = subprocess.run([executable], env=env, stdout=log,
                                  stderr=subprocess.STDOUT, cwd="/",
                                  timeout=240).returncode
        except subprocess.TimeoutExpired:
            code = "timeout"

    failed = 0

    def check(what, okay):
        nonlocal failed
        print("%-7s %s" % ("ok" if okay else "FAILED", what))
        failed += not okay

    check("exit code 0 (%s)" % code, code == 0)
    shots = sorted(glob.glob(os.path.join(data, "screenshots", "*")))
    for number, shot in enumerate(shots):
        shutil.copy(shot, os.path.join(output, "screenshot%d%s" %
                                       (number + 1, os.path.splitext(shot)[1])))
    check("4 screenshots (%d)" % len(shots), len(shots) == 4)
    check("score database", bool(glob.glob(os.path.join(data, "*.db"))))
    check("log files", bool(glob.glob(os.path.join(logs, "*.log"))))
    folder = os.path.join(songs, name)
    try:
        with open(os.path.join(folder, name + ".feedback.json"),
                  encoding="utf-8") as file:
            marks = json.load(file)["marks"]
        check("comment saved", len(marks) == 1 and
              marks[0]["comment"] == "test")
    except (OSError, KeyError) as error:
        check("comment saved: %r" % error, False)
    pitch_logs = glob.glob(os.path.join(folder, "feedback", "*.json"))
    check("pitch log", len(pitch_logs) == 1)
    if pitch_logs:
        with open(pitch_logs[0], encoding="utf-8") as file:
            pitch_log = json.load(file)
        beats = pitch_log["beats"]
        hits = sum(beat[6] for beat in beats)
        check("%d of %d beats hit" % (hits, len(beats)),
              len(beats) > 200 and hits >= 0.97 * len(beats))
        check("line jumps counted (%s)" % pitch_log["lineSeeks"],
              pitch_log["lineSeeks"] == 3)
    for file in glob.glob(os.path.join(logs, "*.log")):
        shutil.copy(file, output)
    if failed:
        with open(os.path.join(output, "output.txt"), errors="replace") as log:
            print(log.read()[-6000:])
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
