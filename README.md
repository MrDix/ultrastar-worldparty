[![PayPal Donation](https://github.com/Daniel20Ultrastar-es/WorldParty-testing/blob/master/promo/Donate-Paypal.svg)](https://www.paypal.com/cgi-bin/webscr?item_name=Ultrastar+Espa%f1a+&cmd=_donations&currency_code=EUR&business=donaciones%40ultrastar-es.org)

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

## Installing and starting

The packages are built by the CI of this repository, as artifacts of the
workflow runs **Build** and **Linux and macOS**. Take them from the latest
successful run of the branch `alfa`. The runs of pull requests contain
proposed changes that nobody has checked yet.

| System | Package | Start |
|---|---|---|
| Windows 7 or later | installer or portable archive | start menu or `WorldParty.exe` |
| Linux with glibc 2.35 or later (2022), separate for `x86_64` and `aarch64` (64-bit ARM) | `WorldParty-linux-….AppImage` | `chmod +x` the file and start it, nothing has to be installed |
| | `WorldParty-linux-….tar.gz` | unpack it anywhere, start `WorldParty` in the folder |
| macOS 11 or later, separate for `arm64` (Apple processors) and `x86_64` (Intel) | `WorldParty-macos-….dmg` | drag the application to the folder Applications |

**Linux:** X11 and Wayland, PulseAudio, PipeWire, ALSA and JACK are
supported; `SDL_VIDEODRIVER` (`x11`, `wayland`) and `SDL_AUDIODRIVER`
(`pulseaudio`, `pipewire`, `alsa`, `jack`) choose one if the automatic
choice does not work. OpenGL drivers have to be installed, as on every
desktop. Unlike a snap, the packages do not run in a sandbox.

**macOS:** the application is not notarized, so the system refuses to open
it at first. Try to open it once, then choose *Open Anyway* in *System
Settings → Privacy & Security* (or run `xattr -dr com.apple.quarantine
/Applications/WorldParty.app`). The system asks for the permission to use
the microphone while the game starts, as it looks for the available
microphones; it can be changed later in *Privacy & Security → Microphone*.

### Where the files are

| | Windows | Linux | macOS |
|---|---|---|---|
| Settings, scores, screenshots, playlists | `%APPDATA%\WorldParty` | `~/.ultrastar-worldparty` | `~/Library/Application Support/UltraStar WorldParty` |
| Own pictures of the players | `avatars` in the folder above | `avatars` in the folder above | `avatars` in the folder above |
| Songs (more folders can be added) | `songs` in the folder above | `songs` in the folder above | `songs` in the folder above and `~/Music/UltraStar WorldParty` |
| Log files | next to the settings | `logs` in the folder above | `~/Library/Logs/UltraStar WorldParty` |

If the game is started from a folder with all its files that the user can
write to (portable use, or the `game` folder of the source code),
everything is in this folder instead.

To take over the settings and scores of an older folder, start the package
once, close the game and copy `config.ini`, `Ultrastar.db` and the folders
`playlists`, `covers`, `screenshots`, `avatars` and `feedback` (if present) from the old
folder to the one in the table. They replace the files there, so keep a copy
of that folder if it already holds scores, and keep the old folder until the
new version shows the scores. Do not copy the songs: leave them where they are
and add their folder in the settings. Marks in the folder `feedback` are found
only if the path of the song is exactly the same as before; marks next to a
song are always found. Song folders in `config.ini` have to exist on the new
system.

Nothing is copied or deleted automatically. From then on the two folders are
separate: scores, settings and marks in the folder `feedback` saved by the
new version are not seen by an old one, and the other way round, and they
cannot be merged.
So do not go back and forth between the two, and do not run them at the same
time.

There was no package for macOS before; if you built the game there yourself,
the old folder is `~/Library/Application Support/UltraStarDeluxe1.3`, which
another karaoke game may use, too.

### Players, colors and pictures

Every player has a color. The notes, the frame and the player logo have this
color while singing and in the scores, so everybody sees at once which line is
theirs. With colored microphones, use the same colors in the game:

1. In the options for microphones, assign every microphone to a player number.
2. In the profiles, select this player and choose the color of the microphone.
   Two players cannot have the same color.

A player can have an own picture instead of the logo: a photo of the webcam
(see below), or JPG and PNG files that you put into the folder `avatars` (see
the table above) before the start of the game. The pictures appear in the
profile, after the player logo, which is always the first choice:

- Left and right (or the mouse wheel, or a click) select the logo or a
  picture. The key R picks one of your pictures at random.
- Any size works. The game shows the square in the middle of the picture, with
  a frame in the color of the player while singing and in the scores.
- A picture that gets another name, or that is replaced by another one with the
  same name in the same folder, stays selected. A player whose picture is
  missing gets the logo, and the picture again when the file is back. Only the
  selection of another picture in the profile changes that (to keep the logo
  for good, select a picture and then the logo).
- "Delete picture", or the delete key on the picture, asks first and then moves
  the file into the folder `deleted` inside its folder `avatars`. All players
  who used the picture get the logo. The game never shows, overwrites or empties
  the folder `deleted`. To get a picture back, move it back to `avatars` and
  start the game again. To delete it for good, delete it there. A picture
  whose file was replaced in the meantime is not moved.
  On Linux and macOS some file systems, for example network folders, cannot
  move a file without the risk of replacing another one. There the game says
  that it cannot delete the picture, and you can move the file yourself.
- Do not use one `config.ini` for this and an older version by turns. The older
  one does not know the names and folders of the pictures and does not update
  them.
- Files that are damaged, larger than 64 MB or have more than 64 megapixels
  are skipped, see the log file.

Pictures in the folder `avatars` of the game, where older versions looked for
them, still work. The player pictures that came with older versions are not
shown any more, and the installer for Windows removes them. To update on Windows,
install the new version over the old one: the uninstaller of version 24.09 and
older removes the whole folder, own pictures included. The installer replaces
this uninstaller first. If that is not possible, it stops without changing
the old version.

"Take photo" in the profiles takes a picture with the webcam, after a
countdown of three seconds. The player gets it when you choose "Keep":

- The preview is like a mirror. The photo itself is not mirrored, it shows the
  player like the others see them.
- An outline shows where head and shoulders should be. After the photo, the
  game cuts out the person in the middle: the room and other people go away, and
  the color of the player is behind the person. This takes less than a second on
  a current computer. The picture always gets the current color, also if the
  player gets another microphone later.
- "Original" and "Cut-out" switch between the whole photo and the person. Only
  the one that you see is saved, there is no copy of the other one. If nobody is
  found, or if `resources/cutout/person.wpn` is missing or damaged, the game
  offers the whole photo.
- It works best with enough light and with nobody in front of the player.
  Without a person in the photo the game can also cut out an object.
- **No picture leaves the computer**, the person is cut out by the game itself
  without any service on the internet. The photo is only saved in your folder
  `avatars`, as `Webcam photo <date> <time>.png`, and only if you keep it. On
  Linux and macOS only you can read the file.
- The webcam is switched on when the dialog opens and off when it closes. If you
  cancel while it is still being switched on, the game switches it off as soon as
  its driver is ready. If the driver hangs then, the webcam can stay on until the
  driver answers or the game ends, without a message, because the dialog is
  already closed. If the webcam is already on when you close the dialog and its
  driver does not answer, it can also stay on. The game tells you, unless it
  has to show another error at this moment, for example that your settings
  cannot be saved.
- The first start of a webcam can take long, for example if a security program
  asks whether the game may use it. The dialog waits for it until you choose
  "Cancel".
- The game uses the webcam that is selected in its options, or the first one
  if the webcam is off there.
- A new photo does not replace an older one. Old photos stay until you delete
  them.
- If the webcam cannot be used, check whether another program uses it and
  whether the privacy settings of the system allow the game to use it. When
  macOS asks for the permission, allow it and choose "Try again".

Own PNG files with a transparent background get the color of the player behind
them, too.

In party mode, all singers have the logo in the color of their team, in a
tournament in the color of their side.

### Webcam

On Linux and macOS the menu offers the first two cameras. The environment
variable `WORLDPARTY_WEBCAM` selects another source, on Linux a device file
such as `/dev/video4`.

For tests of the photo dialog without a webcam, set `WORLDPARTY_TEST_CAMERA` to
`picture`, `empty`, `missing`, `busy`, `slow`, `stuck`, `blocked`, `unplugged` or
`frozen` (see `src/base/UPhotoCamera.pas`), or to the name of a JPG or PNG file
that is used as the picture of the camera.

## Building

**Windows:** Free Pascal 3.2.2 (i386), see `.github/workflows/build.yml`.

**Linux:** Free Pascal 3.2.2, FFmpeg 5 to 8, and the development files of
SDL2, SDL2_image, freetype, SQLite and Lua (5.1 to 5.4); optional: OpenCV 4
(webcam), projectM 2 (visualizations). On Debian 12 and 13, Ubuntu 24.04 and
26.04:

```sh
sudo apt install fpc g++ make autoconf automake pkg-config \
  libsdl2-dev libsdl2-image-dev libfreetype-dev libsqlite3-dev liblua5.4-dev \
  libavcodec-dev libavformat-dev libavutil-dev libswresample-dev libswscale-dev \
  libopencv-dev
./autogen.sh
./configure
make
make check            # unit tests
game/WorldParty       # start without installing
sudo make install     # or install it
```

For visualizations install `libprojectm-dev`, too, on Ubuntu. The packages of
Debian 12 and 13 contain projectM 3, which is not supported; the game works
without visualizations there.

**Packages for Linux and macOS:** `dists/build-deps.sh <folder>` downloads and
builds the libraries, `dists/linux/package.sh <folder>` or
`dists/macos/package.sh <folder>` builds the game, runs the unit tests and
creates the packages in `dists/output`. The tools that are needed are listed
in `.github/workflows/linux-macos.yml`.

**Tests:** besides `make check`, `tests/smoke_test.py <executable> <folder>`
plays a generated song in the real game (menu, song selection, singing with
video, jumping between lines, comment dialog, score) and checks the files
the game has written. With `--microphone` it sings into a simulated microphone
and checks the saved score. The executable must not be in a writable folder
with the game files (portable use), and the output folder must not exist yet.
`tests/make_test_song.py` only creates the song.

### Network for the photos

`game/resources/cutout/person.wpn` cuts out the person in a photo. It is a
published network (Apache 2.0, see the text files beside it) that
`dists/convert_cutout_network.py` converted, the script has the address and the
checksum of the original. `src/base/UNetwork.pas` calculates it without any
library. The unit tests compare the results with the ones of the original.

### Libraries in the packages for Linux and macOS

All are built from the official source releases without changes (projectM: a
small patch in `dists/patches`); versions, addresses and checksums are in
`dists/build-deps.sh`. The licence texts are part of the packages, on Linux in
`usr/share/doc/ultrastar-worldparty`, on macOS in
`Contents/Resources/library-licenses` of the application. The software is
based in part on the work of the Independent JPEG Group.

| Library | Licence |
|---|---|
| SDL2, SDL2_image | zlib (parts: BSD, MIT) |
| FFmpeg (decoders only, no GPL parts) | LGPL 2.1 or later |
| dav1d | BSD 2-clause |
| libwebp | BSD 3-clause |
| FreeType | FreeType License (parts: MIT) |
| Lua | MIT |
| OpenCV | Apache 2.0 (SoftFloat in it: BSD 3-clause) |
| libjpeg-turbo (part of OpenCV) | IJG and BSD 3-clause |
| projectM | LGPL 2.1 or later (parts: BSD, MIT) |
| SQLite (Linux: from the build system) | public domain |
| AppImage runtime (Linux) | MIT, contains libfuse (LGPL 2.1), squashfuse, zstd, zlib, mimalloc and musl |

The proprietary audio library of the Windows version is not used on Linux and
macOS; SDL and FFmpeg do its work there.

## Song directories

The game reads its settings from `config.ini`, see [Where the files
are](#where-the-files-are).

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
* The sing screen shows the number of the current line, see
  [Sing feedback](#sing-feedback).

## Sing feedback

Generated charts are not always right. While singing, the players can
report what they hear, and the game records it for the tool that made
the chart. Only pitch numbers are stored, never audio.

### Marking a line

Press **M** in the sing screen to mark the line that is being sung as
wrong. The song pauses and a dialog opens (it resumes when the dialog is
closed, unless it was paused before):

* **Categories**, any number of them: **F1** (or **Ctrl+1**) lyrics or
  syllables at the wrong time, **F2** (**Ctrl+2**) pitch or octave wrong,
  **F3** (**Ctrl+3**) notes where nothing is sung, **F4** (**Ctrl+4**)
  something else. They can also be clicked.
* **Comment**: everything that is typed goes into the comment, digits and
  umlauts included, up to 2000 characters. **Backspace** deletes the last
  character, **Shift+Enter** starts a new line, **Ctrl+V** pastes,
  **Page up**/**Page down** (or the mouse wheel) scroll a long comment.
* **Save** (**Enter**) saves the mark, also without category and comment
  (a plain "this line is wrong").
* **Cancel** (**Escape** or the right mouse button) closes the dialog
  without any change: a line that was not marked stays unmarked, e.g.
  when M was pressed for the wrong line right after a line change.
* **Remove mark** (**Ctrl+Delete**) is shown for a line that is already
  marked and removes its mark.
* **Tab** / **Shift+Tab** move the focus between the comment and the
  buttons, **Cursor left**/**right** between the buttons; **Enter**
  activates the focused button (the key help at the bottom shows what
  Enter does). The buttons can also be clicked.
* The key that opens or closes the dialog does nothing more until it is
  released: holding M does not type "m" into the comment, and holding
  Escape does not leave the song.

A line that is already marked opens with its categories and comment, so
they can be changed or extended.

Which line M marks: before the first note of a line, the line just sung,
as the key is usually pressed right after hearing it. In duets, the line
of the track that is singing (if both tracks sing, the dialog applies to
both lines; it shows the mark of the first one); if neither is singing,
the line that ended last. Marks also work in medley and party modes and
while the game is paused.

In developer mode (see above) the sing screen shows the number of the
current line in the top right corner, e.g. "Line 23 / 95" (in duets one
row per part, e.g. "P2  Line 10 / 48"), with "[marked]" and in orange if
the line has a mark. The number is 1-based and is the `lineNumber` of the
files below. The total is the number of lines in the song file, also in a
medley, which sings only some of them.

### Files

Everything is written next to the song file:

* **Marks**: one file per song, `<song file name>.feedback.json` (e.g.
  `Artist - Title.feedback.json` for `Artist - Title.txt`). It is read
  when the song starts and rewritten whenever a mark is saved or removed;
  when the last mark is removed, the file stays with an empty `marks`
  list (and its `previousCharts`) and a higher `revision`, so other game
  instances can tell that the marks were removed.
* **Pitch log**: one file per run in the folder `feedback` next to the
  song file, written when the song ends (also when it is left with
  Escape, when a medley moves on to the next song, or when the game is
  closed during the song). The file name is the time stamp followed by
  artist and title, e.g. `20261204_201500_Artist_-_Title.json`. Nothing
  is written if nobody sang and no line was marked.

Files are written to a temporary file next to the target first
(`<name>.<process id>_<tick count>.tmp`) and then moved over the target,
so no half written file is left behind. When the song folder cannot be
used, the files go to the `feedback` folder in the game's user data
folder (next to `screenshots`) instead. This is decided for each file on
its own:

* **Marks**: they go to the user data folder if the song folder is not
  writable (the temporary file cannot be created) or the marks file there
  cannot be replaced (e.g. it is read-only or locked). The file there is
  named `Artist_-_Title_<8 hex digits>.feedback.json`, where the hex digits
  are the start of the MD5 digest of the song file path, so songs with the
  same name in different folders do not share a file.
* **Pitch log**: it goes to the user data folder, with the same name, only
  if the `feedback` folder next to the song file cannot be created or
  written. So a locked marks file can send the marks to the user data
  folder while the pitch log is still written next to the song.

When a song starts, its marks are read from the song folder or the user
data folder. Only a valid marks file counts (`"kind": "marks"`, the
current `schema`, a `song` object and a `marks` array, which may be
empty). If both folders have one, the one with the higher `revision` is
read; with the same revision the later `modifiedUtc` time stamp when both
have it, else the later `modified` time stamp (then the later file time,
then the user data folder).
Whenever the marks are written to the song folder, the file in the user
data folder is removed; if it cannot be removed, its lower revision keeps
it from being read. A marks file that cannot be read
or is not valid is never overwritten: at each save, both copies are
checked again under the lock (see below); one that still cannot be read
is renamed to `....feedback.json.broken1` (2, 3, ...) before the marks
are written, and if renaming fails, the save is refused. A file that was
repaired in the meantime is simply read as a valid copy. If a mark
cannot be written anywhere, the game says so and the mark is not kept
(the dialog's change is undone; in duets the change of both lines is
written together or not at all).

All writers of the marks of a song (in both folders, also other game
instances) take one lock first: the file `marks_<MD5 of the song file
path>.lock` in the user data `feedback` folder, opened exclusively and,
on Windows, deleted when it is closed if it can be (a lock file that
cannot be deleted, e.g. left read-only, is held without being deleted,
so it never blocks saving). If that folder provably cannot hold the file
(it is missing and cannot be created, the media is write-protected, or
no file can be created in it, e.g. a portable game on read-only media),
the lock is `<song file name>.feedback.lock` next to the marks file in
the song folder instead; a save fails only if neither place works. A
lock file that exists but cannot be opened (held by another writer, or
kept open by another program while it is being deleted) is waited for
and does not send the lock to the song folder, so all writers use the
same lock.

Under the lock the game checks both copies again: a missing copy counts
as revision 0, an unreadable one is moved aside (if that fails, the save
is refused), and a valid one gives its revision. If a valid copy is
newer than the marks the game has in memory (another instance saved
meanwhile), the save is refused ("could not be saved"), the dialog's
change is undone and the newer marks are read, so the next save starts
from them; nothing is merged. If the lock cannot be had within about a
second, the save is refused the same way.

Restarting a song with R drops its pitch log so far; saved marks stay.
Jumping between lines with the cursor keys keeps the pitch log: lines
that are sung again add their beats again, with the same beat numbers.

### Format of the marks file

```json
{
  "schema": 2,
  "kind": "marks",
  "revision": 7,
  "game": "UltraStar WorldParty 24.09",
  "created": "2026-12-09T01:18:06",
  "modified": "2026-12-09T01:24:50.512",
  "modifiedUtc": "2026-12-09T00:24:50.512Z",
  "song": {
    "artist": "Artist", "title": "Title",
    "file": "D:\\Songs\\Artist - Title\\Artist - Title.txt",
    "chartDigest": "ca00b7f8d9fed41dd0dbe0fc9957ffd4",
    "md5": "3f54fb6dae6ef450d4c02322abd48209",
    "duet": false,
    "lineCounts": [100]
  },
  "categoryNames": ["timing", "pitch", "notSung", "other"],
  "marks": [
    {"part": 1, "lineNumber": 5, "line": 4, "startBeat": 596, "endBeat": 668,
     "text": "lyrics ~ of ~ the line ", "categories": ["pitch"],
     "comment": "first line\nsecond line", "created": "2026-12-09T01:20:44",
     "modified": "2026-12-09T01:24:50"}
  ],
  "previousCharts": [
    {"chartDigest": "cfbf7843f4eb8ef07934c1a0e66dfe09", "archived": "2026-12-09T01:24:42",
     "marks": [
       {"part": 1, "lineNumber": 5, "line": 4, "startBeat": 596, "endBeat": 668,
        "text": "lyrics ~ of ~ the line ", "categories": ["other"],
        "comment": "", "created": "2026-12-09T01:24:05",
        "modified": "2026-12-09T01:24:05"}
     ]}
  ]
}
```

* `revision`: counts up with every write: one more than the revision of
  the marks the game has in memory, so the copy written last is read even
  if the clock was set back in between (e.g. the file without marks that
  is left after the last mark was removed outranks an older copy).
* `created` / `modified`: local time (ISO 8601) of the file and, per
  mark, of the mark. The `modified` time of the file has milliseconds.
  `modifiedUtc` is the same moment in UTC (ISO 8601 with milliseconds and
  `Z`); it decides which copy is read when there are two, as it is not
  misordered by a daylight saving change or a clock step of the local
  time (`modified` is used for files without it).
* `song.chartDigest`: MD5 digest of the bytes of the song file when the
  marks were made. `song.md5` is the value the game uses for its scores
  (see the pitch log), `lineCounts` the number of lines of each part in
  the song file (also when the song was sung in a medley).
* `marks`: per marked line the chart `part` (1 for `P1` or a song that is
  no duet, 2 for `P2`; marks belong to the part, not to the track, so they
  stay right when the duet parts are swapped in the song menu),
  `lineNumber` (1-based, as shown in the sing screen) and `line` (0-based
  index of the line within the part), `startBeat` and `endBeat` (start of
  the first note, end of the last note, exclusive), the lyric `text` of
  the line, the `categories` (names from `categoryNames`: `timing` lyrics
  or syllables at the wrong time, `pitch` pitch or octave wrong, `notSung`
  notes where nothing is sung, `other`) and the `comment` (may be empty
  and may contain line breaks).
* `previousCharts`: marks that were made for another version of the song
  file. When a song starts and the digest of its file differs from
  `chartDigest`, the marks are not shown on the new lines: they are moved
  here with their `chartDigest` and the time they were `archived`, and
  the current chart starts without marks (the file is rewritten on the
  next save). If the song file is changed back to a version found here,
  its marks are taken back.

### Format of the pitch log

* `schema` (currently 2), `kind` (`pitchLog`), `game` (version),
  `created` (local time).
* `song`: `artist`, `title`, `file` (full path of the song file),
  `chartDigest` (as in the marks file), `md5`, `bpm` and `gap` as used by
  the game: a beat starts at `gap / 1000 + beat * 60 / bpm` seconds (`bpm`
  is four times the value in the song file), `duet`, and `trackParts`:
  the chart part (1 for `P1`, 2 for `P2`) sung on each track, e.g. `[2,
  1]` when the duet parts were swapped in the song menu (`[1]` for songs
  that are no duets). `md5` is the value the game uses for its scores: a
  digest of the body lines of the song file (notes, line breaks, part
  markers) as the parser read them, not of the whole file. It is not
  comparable to a digest of the file and not meant to identify a chart;
  `chartDigest` is.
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
* `markLines`, `marksFile` (path of the marks file of the song, `null` if
  there is none) and `marks`: what was done in the dialog during this
  run, in order: `action` (`saved` or `removed`), the song `time` in
  seconds and the `beat` when M was pressed, the `track` (0 or 1 in
  duets), `part`, `lineNumber`, `line`, `startBeat`, `endBeat`, `text`,
  `categories` and `comment` as in the marks file.
* `pitchLog` and `beats`: one array per beat and player with the fields
  named in `beatFields`: `[beat, player, track, toneAbs, chartTone,
  noteType, hit]`. `toneAbs` is the detected tone before it is moved to
  the octave of the note (MIDI note = `toneAbs + toneAbsMidiOffset`,
  i.e. + 36), `-1` if no tone was detected. `chartTone` and `noteType`
  (`normal`, `golden`, `freestyle`, `rap`, `rapgolden`) describe the
  chart note on that beat (MIDI note = `chartTone +
  chartToneMidiOffset`, i.e. + 48: tone 0 is C3), both `null` if there is
  none. The game itself does not fix the octave of a chart tone: it only
  compares the tone within the octave (the detected tone is moved to the
  octave of the note), and tone 0 is a C either way. The offset 48 follows
  the convention of the tool that generates the charts (MIDI note = tone +
  48); with it, a note sung at the pitch of the chart has `toneAbs + 36 =
  chartTone + 48`. The game also scores a pitch one or more octaves off as
  a hit (it only compares within the octave), so on beats with `hit` 1 the
  two MIDI notes can also differ by 12, 24, ...
  Some editors play tone 0 as MIDI 60 (C4); for charts made that way the
  offset is 60. `hit`
  is 1 if the beat was scored as hit on any note. If notes overlap, the
  first note that was hit is given, else the last note the tone was
  compared with; with no tone, the note the scoring would use, else a
  freestyle note. `beat` is the chart beat the
  detection was scored against (the game analyzes each beat a little
  later to make up for the microphone latency). Beats without a
  detected tone and without a chart note are left out.

### Switches

Both parts can be switched off in `config.ini`:

```ini
[Feedback]
MarkLines=On
PitchLog=On
```

With `MarkLines=Off`, M does nothing and no marks file is read or
written. With `PitchLog=Off`, no pitch log is written (the marks file is
still kept). With both off nothing is recorded or written.

## Support and contact
Visit our [official website](https://ultrastar-es.org) where you can find tutorials, songs, contests and more

also visit our [forum](https://ultrastar-es.org/foro) where you can ask any problem or doubt you get (we speak mainly in Spanish and English)

## Screenshots
![WorldParty logo](https://github.com/Daniel20Ultrastar-es/usdxworldparty/blob/master/promo/promocion1.gif)

![WorldParty logo](https://github.com/Daniel20Ultrastar-es/usdxworldparty/blob/master/promo/promocion2.gif)

![WorldParty logo](https://github.com/Daniel20Ultrastar-es/usdxworldparty/blob/master/promo/promocion3.gif)
