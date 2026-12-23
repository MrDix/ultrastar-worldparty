#!/usr/bin/env python3
"""Creates a small synthetic karaoke song (generated tones, no recordings).

usage: make_test_song.py <output directory> [--name "Artist - Title"]
           [--wrong-case] [--no-video]

The "vocals" are harmonic tones at exactly the pitch and time of the notes, so
a run with the developer option VocalsInput (or with the vocals played into
the microphone input) has to reach nearly the full score. Needs Python 3 and,
for the compressed audio files and the video, the ffmpeg command line tool.
"""
import argparse
import array
import math
import os
import shutil
import subprocess
import sys
import wave

RATE = 44100
BPM = 300.0  # value of the #BPM tag, a beat of the notes is 60 / (4 * BPM)
GAP = 2000   # ms
BEAT = 60.0 / (BPM * 4)
# half tones above C4 (tone 0), one list per line
LINES = [
    [0, 2, 4, 5, 7],
    [7, 9, 11, 12],
    [12, 11, 9, 7, 5],
    [4, 2, 0],
]
SYLLABLES = ["la", " li", " lu", " le", " lo"]
NOTE_LENGTH = 16
NOTE_STEP = 18
LINE_GAP = 20


def notes():
    """yields (line, start beat, length, tone, syllable, golden)"""
    beat = 0
    for number, line in enumerate(LINES):
        for index, tone in enumerate(line):
            golden = number == 2 and index == 0
            yield number, beat, NOTE_LENGTH, tone, SYLLABLES[index], golden
            beat += NOTE_STEP
        beat += LINE_GAP


def synthesize(path, voice, backing, seconds):
    samples = array.array("h", bytes(2 * int(seconds * RATE)))
    if backing:
        # a quiet low drone, so the mix differs from the vocals
        for i in range(len(samples)):
            samples[i] = int(1500 * math.sin(2 * math.pi * 65.4 * i / RATE))
    if voice:
        for _, start, length, tone, _, _ in notes():
            freq = 440.0 * 2 ** ((60 + tone - 69) / 12.0)
            first = int((GAP / 1000.0 + start * BEAT) * RATE)
            count = int(length * BEAT * RATE)
            fade = int(0.01 * RATE)
            for i in range(count):
                phase = 2 * math.pi * freq * i / RATE
                value = (math.sin(phase) + 0.5 * math.sin(2 * phase) +
                         0.25 * math.sin(3 * phase)) / 1.75
                volume = min(1.0, i / fade, (count - i) / fade)
                old = samples[first + i]
                samples[first + i] = int(old + 18000 * volume * value)
    if sys.byteorder == "big":
        samples.byteswap()
    with wave.open(path, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(samples.tobytes())


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("directory")
    parser.add_argument("--name", default="Test Tones - Synthetic Scale")
    parser.add_argument("--wrong-case", action="store_true",
                        help="file names in the song file differ in case")
    parser.add_argument("--no-video", action="store_true")
    options = parser.parse_args()

    if shutil.which("ffmpeg") is None:
        sys.exit("ffmpeg not found")
    artist, title = options.name.split(" - ", 1)
    folder = os.path.join(options.directory, options.name)
    os.makedirs(folder, exist_ok=True)

    last = max(start + length for _, start, length, _, _, _ in notes())
    seconds = GAP / 1000.0 + last * BEAT + 3

    def target(suffix):
        return os.path.join(folder, options.name + suffix)

    for suffix, voice, backing in ((".mp3", True, True),
                                   (" [Vocals].ogg", True, False)):
        temp = target(".tmp.wav")
        synthesize(temp, voice, backing, seconds)
        # 48 kHz: the resampling of the decoder is tested, too
        ffmpeg("-i", temp, "-ac", "2", "-ar", "48000", target(suffix))
        os.remove(temp)
    if not options.no_video:
        ffmpeg("-f", "lavfi", "-i",
               "testsrc=size=640x360:rate=25:duration=%.2f" % seconds,
               "-pix_fmt", "yuv420p", "-c:v", "mpeg4", "-q:v", "4",
               target(".mp4"))
    ffmpeg("-f", "lavfi", "-i", "testsrc2=size=256x256:rate=1", "-frames:v",
           "1", target(" [CO].jpg"))

    def tag(suffix):
        name = options.name + suffix
        return "".join(c if c == "ß" else c.upper() for c in name) if options.wrong_case else name

    lines = ["#TITLE:" + title, "#ARTIST:" + artist, "#LANGUAGE:English",
             "#GENRE:Test", "#YEAR:2000", "#MP3:" + tag(".mp3"),
             "#VOCALS:" + tag(" [Vocals].ogg"), "#COVER:" + tag(" [CO].jpg")]
    if not options.no_video:
        lines.append("#VIDEO:" + tag(".mp4"))
    lines += ["#BPM:%g" % BPM, "#GAP:%d" % GAP]
    previous = 0
    last_end = 0
    for number, start, length, tone, syllable, golden in notes():
        if number != previous:
            lines.append("- %d" % (last_end + 4))
            previous = number
        lines.append("%s %d %d %d %s" % ("*" if golden else ":", start,
                                         length, tone, syllable))
        last_end = start + length
    lines.append("E")
    with open(target(".txt"), "w", encoding="utf-8", newline="\n") as out:
        out.write("\n".join(lines) + "\n")
    print(target(".txt"))


if __name__ == "__main__":
    main()
