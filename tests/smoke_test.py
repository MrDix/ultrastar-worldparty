#!/usr/bin/env python3
"""Plays a synthetic song in the real game and checks what the game wrote.

usage: smoke_test.py <executable> <output folder> [--visualization]
           [--microphone] [--songs FOLDER] [--debugger SYMBOLS]

The game sings the vocals track of the song, jumps between lines and saves a
comment. With --microphone it hears a tone from a simulated microphone and
sings without jumps. Only then the score is saved, so the score database is
checked in this run.

With --debugger the game runs in LLDB, which shows where it crashes. Nothing is
checked then. SYMBOLS is a file with debug information or an empty string.

For Linux and macOS. Needs a display (a virtual one is enough) and a C
compiler, no sound card. The song is created with make_test_song.py, which
needs the ffmpeg command line tool, or taken from the given folder. The game
runs with an empty home folder, so an existing configuration is not touched.
The screenshots and log files stay in the output folder, which must not exist
before the test.
"""
import argparse
import array
import glob
import json
import math
import os
import shutil
import sqlite3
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
VocalsInput=%s

[Record]
DeviceName[1]=System audio capture device
Input[1]=0
Latency[1]=-1
Channel1[1]=1
Channel2[1]=0
"""
SHOT = "%d:PrintScreen 1500:Return "
# select the first song, sing it, jump between lines, open the dialog for
# comments, save a comment and sing to the end
KEYS = (SHOT % 12000 + "1500:Return 2500:Return " + SHOT % 9000 +
        "500:Right 1500:Left 1500:Left 1000:M 800:F2 500:T 200:E 200:S 200:T "
        "500:PrintScreen 1500:Return 1000:Return " + SHOT % 36000 +
        "1000:QUIT")
# select the first song, sing it without jumps, show the best scores
KEYS_MICROPHONE = (SHOT % 12000 + "1500:Return 2500:Return " + SHOT % 9000 +
                   SHOT % 27000 + "1500:Return " + SHOT % 3000 + "1000:QUIT")


def write_tone(path):
    """what the microphone hears: the tone of the first note (C4), 16 bit
    stereo with 44100 Hz"""
    second = array.array("h")
    for i in range(44100):
        # 262 Hz: whole periods, so the seconds can be joined
        value = int(16000 * math.sin(2 * math.pi * 262 * i / 44100))
        second.extend((value, value))
    with open(path, "wb") as file:
        for _ in range(120):
            second.tofile(file)


def debugger(executable, symbols, env):
    """command that runs the game in the debugger. The variables are only set
    for the game, the debugger does not need the empty home folder."""
    changed = " ".join('%s="%s"' % item for item in env.items()
                       if os.environ.get(item[0]) != item[1])
    command = ["lldb", "--batch",
               "-O", "settings set interpreter.stop-command-source-on-error false"]
    if symbols:
        command += ["-o", 'target symbols add "%s"' % os.path.abspath(symbols)]
    command += ["-o", "settings set target.env-vars " + changed, "-o", "run"]
    for line in ("thread info", "thread backtrace all", "register read --all",
                 "disassemble --pc --count 8", "image list"):
        command += ["-k", line]
    return command + ["-k", "quit 1", "--", executable]


def saved_scores(data, name):
    """scores of the song in the database"""
    connection = sqlite3.connect(os.path.join(data, "Ultrastar.db"))
    try:
        rows = connection.execute(
            "SELECT Artist, Title, Score FROM us_scores JOIN us_songs"
            " ON us_scores.SongID = us_songs.ID").fetchall()
        # the game stores the texts with a zero byte at the end
        return [score for artist, title, score in rows if name ==
                artist.rstrip("\0") + " - " + title.rstrip("\0")]
    finally:
        connection.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("executable")
    parser.add_argument("output")
    parser.add_argument("--visualization", action="store_true")
    parser.add_argument("--microphone", action="store_true")
    parser.add_argument("--songs", help="folder with a finished test song")
    parser.add_argument("--debugger", metavar="SYMBOLS")
    options = parser.parse_args()
    # the game looks for its files beside the path it was started with
    executable = os.path.realpath(options.executable)
    output = os.path.abspath(options.output)
    folder = os.path.dirname(executable)
    if os.path.isdir(os.path.join(folder, "languages")) and os.access(folder, os.W_OK):
        sys.exit("The game would run in portable mode and use the settings and "
                 "scores in " + folder + ", as this folder is writable. Use a "
                 "package, or make the folder read-only (chmod -R a-w) and do "
                 "not run the test as root.")
    if options.songs:
        if not os.path.isdir(options.songs):
            sys.exit(options.songs + " is not a folder.")
        # compared as folders, not as names: volumes can ignore the case
        parent = os.path.realpath(output)
        while True:
            if os.path.exists(parent) and os.path.samefile(parent, options.songs):
                sys.exit("The output folder must not be in the folder of the song.")
            if parent == os.path.dirname(parent):
                break
            parent = os.path.dirname(parent)
    # nothing is ever deleted there, also not the output of an earlier test
    try:
        os.makedirs(output)
    except FileExistsError:
        sys.exit(output + " exists. Use a new folder.")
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
        config.write(CONFIG % ("On" if options.visualization else "Off",
                               "Off" if options.microphone else "On"))

    library = os.path.join(output, "autokeys.dylib" if MAC else "autokeys.so")
    subprocess.run(["cc", "-shared", "-fPIC", "-o", library,
                    os.path.join(TESTS, "autokeys.c"), "-lpthread", "-ldl"],
                   check=True)
    env = dict(os.environ, HOME=home,
               AUTOKEYS=KEYS_MICROPHONE if options.microphone else KEYS)
    if options.microphone:
        # audio driver of SDL that reads and writes files
        tone = os.path.join(output, "microphone.raw")
        write_tone(tone)
        env.update(SDL_AUDIODRIVER="disk", SDL_DISKAUDIOFILEIN=tone,
                   SDL_DISKAUDIOFILE=os.path.join(output, "speaker.raw"))
    env["DYLD_INSERT_LIBRARIES" if MAC else "LD_PRELOAD"] = library
    if MAC:
        # load addresses, to find the function for an address in an error
        env.update(DYLD_PRINT_SEGMENTS="1",
                   DYLD_PRINT_TO_FILE=os.path.join(output, "libraries.txt"))
    if options.debugger is not None:
        try:
            return subprocess.run(debugger(executable, options.debugger, env),
                                  cwd="/", timeout=240).returncode
        except subprocess.TimeoutExpired:
            return "timeout"
    with open(os.path.join(output, "output.txt"), "w") as log:
        try:
            code = subprocess.run([executable], env=env, stdout=log,
                                  stderr=subprocess.STDOUT, cwd="/",
                                  timeout=240).returncode
        except subprocess.TimeoutExpired:
            code = "timeout"
    for file in glob.glob(os.path.join(output, "*.raw")):
        os.remove(file)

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
    try:
        scores = saved_scores(data, name)
        if options.microphone:
            check("score saved %s" % scores, len(scores) == 1 and
                  0 < scores[0] <= 10000)
        else:
            check("score with jumps not saved %s" % scores, not scores)
    except sqlite3.Error as error:
        check("score database: %r" % error, False)
    check("log files", bool(glob.glob(os.path.join(logs, "*.log"))))
    folder = os.path.join(songs, name)
    if not options.microphone:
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
              len(beats) > 200 and
              hits >= (0.1 if options.microphone else 0.97) * len(beats))
        check("line jumps counted (%s)" % pitch_log["lineSeeks"],
              pitch_log["lineSeeks"] == (0 if options.microphone else 3))
    for file in glob.glob(os.path.join(logs, "*.log")):
        shutil.copy(file, output)
    if failed:
        for file in [os.path.join(output, "output.txt")] + sorted(
                glob.glob(os.path.join(output, "*.log"))):
            print("--- end of " + os.path.basename(file))
            with open(file, errors="replace") as log:
                print(log.read()[-6000:])
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
