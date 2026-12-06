[![PayPal Donation](https://github.com/Daniel20Ultrastar-es/WorldParty-testing/blob/master/promo/Donate-Paypal.svg)](https://www.paypal.com/cgi-bin/webscr?item_name=Ultrastar+Espa%f1a+&cmd=_donations&currency_code=EUR&business=donaciones%40ultrastar-es.org)
[![ultrastar-worldparty](https://snapcraft.io/ultrastar-worldparty/badge.svg)](https://snapcraft.io/ultrastar-worldparty)
[![ultrastar-worldparty](https://snapcraft.io/ultrastar-worldparty/trending.svg?name=0)](https://snapcraft.io/ultrastar-worldparty)

# UltraStar WorldParty


![WorldParty logo](https://github.com/Daniel20Ultrastar-es/usdxworldparty/blob/master/promo/Worldparty%20logo.png)

UltraStar WorldParty is a free and open source karaoke game.  It allows
up to six players to sing along with music using microphones in order to
score points, depending on the pitch of the voice and the rhythm of
singing.

UltraStar WorldParty is a fork of the original UltraStar Deluxe 1.1
We added new features such as new selection song, avatars, themes,
skins, font, improved camera and mouse support, thousands of new options
come with this new version. Check it out!

-----------------
Official Website:  https://ultrastar-es.org
-----------------

## Documentation
Visit our [Wiki](https://github.com/ultrastares/ultrastar-worldparty/wiki) to get help about how to compile the game, see changelog, etc..

## Song directories

The game reads its settings from `config.ini`. When installed with the
installer, the file lives in the per-user application data folder
(`%APPDATA%\WorldParty` on Windows); when the game folder itself is
writable (portable use), it sits next to the executable instead.

Song folders are configured in the `[Directories]` section:

```ini
[Directories]
SongDir1=D:\Karaoke\Library
DynamicSongDir1=D:\Karaoke\Incoming
DisabledSongDir=D:\Karaoke\Trash
```

* `SongDir1`..`SongDirN` — static song libraries ("standard" folders).
  They are scanned once at startup. Any number of entries can be added.
* `DynamicSongDir1`..`DynamicSongDirN` — directories whose content
  changes at runtime, for example a folder that other tools drop new
  songs into while the game is running.
* `DisabledSongDir` — the trash folder used by the "disable song"
  feature in the song menu: the song's folder is moved there and the
  song disappears from the library without deleting any files. Move it
  back manually to re-enable it. The folder must be on the same drive
  as the song directories and must not lie inside one of them.

### Managing song folders in the game

**Options → Song folders** lists all song folders, including the
built-in ones that are always scanned (such as `songs` next to the
configuration):

* **Add standard folder** / **Add dynamic folder** open a folder browser
  that works with keyboard, mouse and controller. It lists the drives
  and subfolders; **Ctrl+V** pastes a path, which also allows network
  shares like `\\server\share`.
* **Enter** on the type of a folder switches between standard and
  dynamic, **Enter** on the path picks another folder, and the delete
  button (or the **Del** key) removes the folder from the list. The songs
  on disk are never touched.
* Folders that contain each other, or the trash folder, are rejected,
  because their songs would be loaded twice.

Leaving the screen saves the changes to `config.ini` and rescans the
songs: only the dynamic folders when nothing else changed, otherwise
everything. If a scan is still running, the rescan follows automatically
once it has finished and the main menu is shown.

### Rescanning at runtime

* **F5** (in the main menu or the song screen) rescans **only the
  dynamic song directories** — new songs appear, removed ones vanish,
  and the static libraries are not touched, no matter how large they
  are. The song menu entry "Search for new songs" does the same.
* **Shift+F5** rescans everything, including the static libraries.
* The song menu also offers a source filter (all / standard / dynamic
  songs) to limit the shown songs to one kind of directory.

## Jumping between lines while singing

**Cursor left** and **cursor right** jump to the previous or next line of
the lyrics, both while singing and while the song is paused (**P** or
**Space**):

A line starts with its first sung note; in duets the lines of both parts
count.

* **Right** jumps to the start of the next line that has not started yet
  (also from the intro to the first line).
* **Left** jumps back to the start of the current line, the last one
  that has started; within the first second of a line (for example when
  pressed again right after a jump) it goes to the line before. Before
  the first line it does nothing.
* A jump never goes before the start of the song (`#START`); if that
  leaves nothing to jump, the key does nothing.

This is meant for practicing a part of a song. Once a jump was made, the
score is not saved in the highscores and cannot be uploaded; lines that
are sung again count again, so the shown score is only a rough guide.
Restarting the song with **R** makes it count normally again. The keys
do nothing in party modes and medleys.

## Developer mode

Some options are meant for checking songs rather than for playing and
are only shown when the developer mode is switched on in `config.ini`:

```ini
[Developer]
DeveloperMode=On
VocalsInput=Off
```

* `VocalsInput` — shown as **Vocals track** in **Options → Microphones**.
  When it is on, songs with a `#VOCALS:` tag (an audio file that holds
  only the vocals, e.g. from a vocal separation tool) are scored from
  that file instead of the microphones: the pitch detection analyzes the
  vocals at the time of every beat, so the score shows how well the
  notes match the original singing. Songs without the tag still use the
  microphones.

## Sing feedback

Generated charts are not always right. While singing, the players can
report what they hear, and the game records it for the tool that made
the chart. Only pitch numbers are stored, never audio.

* Press **M** in the sing screen to mark the line that is being sung as
  wrong ("this line is not right"). A short message confirms the mark.
  Before the first note of a line, the line just sung is marked instead,
  as the key is usually pressed right after hearing it. Pressing M again
  for the same line adds nothing. In duets, the line of the track that is
  singing is marked (both lines if both tracks sing); if neither is
  singing, the line that ended last. Marks also work in medley and party
  modes and while the game is paused.
* While singing, the game logs the detected pitch of every player on
  every beat, together with the note of the chart on that beat.

When a song ends (also when it is left with Escape, when a medley
moves on to the next song, or when the game is closed during the song),
one file per song is written to the `feedback` folder in the game's
user data folder (next to `screenshots`). Nothing is written if nobody
sang and no line was marked. Restarting a song with R drops what was
recorded for it. Jumping between lines with the cursor keys keeps it:
lines that are sung again add their beats again, with the same beat
numbers, and a line is still marked only once. The file name is the time stamp followed by artist and
title, e.g. `20261204_201500_Artist_-_Title.json`; it is written to a
temporary `.json.tmp` file first and renamed when complete. Its fields:

* `schema` (currently 1), `game` (version), `created` (local time).
* `song`: `artist`, `title`, `file` (full path of the song file), `md5`,
  `bpm` and `gap` as used by the game: a beat starts at `gap / 1000 +
  beat * 60 / bpm` seconds (`bpm` is four times the value in the song
  file), `duet`, and `trackParts`: the chart part (1 for `P1`, 2 for
  `P2`) sung on each track, e.g. `[2, 1]` when the duet parts were
  swapped in the song menu (`[1]` for songs that are no duets).
  `md5` is the value the game uses for its scores: on Windows a digest
  of the body lines of the song file (notes, line breaks, part markers)
  as the parser read them, not of the whole file, `unknown` on other systems. It is not
  comparable to a digest of the file and not meant to identify a chart.
* `source`: `microphone`, or `vocals` when the developer option
  `VocalsInput` analyzed the song's `#VOCALS` track instead.
* `lineSeeks`: the number of jumps between lines; when it is not 0,
  `beats` can hold the same beat more than once.
* `players`: per player `index`, `name`, `level` (the difficulty that
  sets the tolerated tone range: the player's level in normal mode, the
  game difficulty in party and medley modes; 0 easy, 1 medium, 2 hard,
  3 training), `toneRange` (the tolerated distance in halftones,
  `2 - level`) and `forcedHits` (true for a player with level 3
  (training), whose every compared note counts as hit in every mode, so
  `hit` says nothing about the pitch).
* `markLines` and `marks`: per mark the song `time` in seconds, the
  `beat` when the key was pressed, the `track` (0 or 1 in duets),
  the `line` index, `startBeat` and `endBeat` of the line's notes and
  the line's lyric `text`.
* `pitchLog` and `beats`: one array per beat and player with the fields
  named in `beatFields`: `[beat, player, track, toneAbs, chartTone,
  noteType, hit]`. `toneAbs` is the detected tone before it is moved to
  the octave of the note (MIDI note = `toneAbs + toneAbsMidiOffset`,
  i.e. + 36), `-1` if no tone was detected. `chartTone` and `noteType`
  (`normal`, `golden`, `freestyle`, `rap`, `rapgolden`) describe the
  chart note on that beat (MIDI note = `chartTone +
  chartToneMidiOffset`, i.e. + 60), both `null` if there is none. `hit`
  is 1 if the beat was scored as hit on any note. If notes overlap, the
  first note that was hit is given, else the last note the tone was
  compared with; with no tone, the note the scoring would use, else a
  freestyle note. `beat` is the chart beat the
  detection was scored against (the game analyzes each beat a little
  later to make up for the microphone latency). Beats without a
  detected tone and without a chart note are left out.

Both parts can be switched off in `config.ini`; with both off nothing is
recorded or written:

```ini
[Feedback]
MarkLines=On
PitchLog=On
```

## Support and contact
Visit our [official website](https://ultrastar-es.org) where you can find tutorials, songs, contests and more

also visit our [forum](https://ultrastar-es.org/foro) where you can ask any problem or doubt you get (we speak mainly in Spanish and English)

## Screenshots
![WorldParty logo](https://github.com/Daniel20Ultrastar-es/usdxworldparty/blob/master/promo/promocion1.gif)

![WorldParty logo](https://github.com/Daniel20Ultrastar-es/usdxworldparty/blob/master/promo/promocion2.gif)

![WorldParty logo](https://github.com/Daniel20Ultrastar-es/usdxworldparty/blob/master/promo/promocion3.gif)
