{*
    UltraStar WorldParty - Karaoke Game

	UltraStar WorldParty is the legal property of its developers,
	whose names	are too numerous to list here. Please refer to the
	COPYRIGHT file distributed with this source distribution.

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program. Check "LICENSE" file. If not, see
	<http://www.gnu.org/licenses/>.
 *}

unit USingFeedback;

{**
 * Sing feedback: records what the players tell about a chart while singing
 * and the detected pitch of every beat.
 *
 * - Marks: lines marked as wrong, with categories and a comment. They are
 *   kept in one file per song next to the song file
 *   (<song file name>.feedback.json), loaded when the song starts and
 *   rewritten whenever a mark is saved or removed.
 * - Pitch log: one file per run in the "feedback" folder next to the song
 *   file, written when the song ends.
 *
 * If the song folder is not writable, both go to the feedback folder in the
 * user data folder instead. Only pitch numbers are stored, never audio.
 *}

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  SysUtils,
  fpjson,
  UMusic,
  UPath,
  USong;

type
  TFeedbackCategory = (fcTiming, fcPitch, fcNotSung, fcOther);
  TFeedbackCategories = set of TFeedbackCategory;

  { A marked line as kept in the marks file of the song. }
  TFeedbackComment = record
    Part:       integer;    // chart part: 1 (P1, or no duet) or 2 (P2)
    LineIndex:  integer;    // 0-based index of the line within the part
    StartBeat:  integer;    // start of the first note of the line
    EndBeat:    integer;    // end of the last note of the line
    Text:       UTF8String; // lyrics of the line
    Categories: TFeedbackCategories;
    Comment:    UTF8String;
    Created:    UTF8String; // local time, ISO 8601
    Modified:   UTF8String;
  end;

  TFeedbackComments = array of TFeedbackComment;

  TFeedbackMarkAction = (fmaSaved, fmaRemoved);

  { A mark saved or removed during the current run (pitch log file). }
  TFeedbackMark = record
    Action:     TFeedbackMarkAction;
    Time:       real;    // song time in seconds when the key was pressed
    Beat:       integer; // beat when the key was pressed
    Track:      integer; // track (CP) of the marked line
    Part:       integer;
    LineIndex:  integer;
    StartBeat:  integer;
    EndBeat:    integer;
    Text:       UTF8String;
    Categories: TFeedbackCategories;
    Comment:    UTF8String;
  end;

  TFeedbackBeat = record
    Beat:      integer;
    Player:    byte;
    Track:     byte;
    ToneAbs:   smallint;  // detected absolute tone, -1 if no valid tone
    HasNote:   boolean;   // a chart note is active on this beat
    ChartTone: smallint;
    NoteType:  TNoteType;
    Hit:       boolean;
  end;

  TFeedbackPlayer = record
    Name:       UTF8String;
    Level:      integer; // difficulty that sets the tolerated tone range
    ToneRange:  integer; // tolerated distance in halftones (2 - Level)
    ForcedHits: boolean; // every compared note counts as hit (player level 3)
  end;

  TSingFeedback = class
    private
      fRecording:   boolean; // between StartSong and FinishSong
      fMarkLines:   boolean;
      fPitchLog:    boolean;
      fFromVocals:  boolean;
      fPartsSwapped: boolean; // duet: track 0 holds the second part of the chart
      fSong:        TSong;
      fChartDigest: UTF8String; // md5 of the bytes of the song file

      // marks file of the song
      fComments:       TFeedbackComments;
      fPreviousCharts: TJSONArray; // marks of older versions of the chart, kept as read
      fMarksCreated:   UTF8String;
      fRevision:       integer; // highest "revision" of the marks files, raised on every write
      fKnownRevision:  integer; // revision of the marks in memory (read or last written)
      fConflictFile:   IPath;   // newer marks written by another instance, read after a refused write
      fMarksFile:      IPath; // where the marks were loaded from or last written to
      fLineCounts:     array [0..1] of integer; // lines per track as loaded (medleys cut the lines)
      // changes of several lines written as one, see BeginChanges
      fBatchActive:    boolean;
      fBatchComments:  TFeedbackComments;
      fBatchMarkCount: integer;

      // pitch log of the current run
      fMarks:       array of TFeedbackMark;
      fBeats:       array of TFeedbackBeat;
      fBeatCount:   integer;
      fVoicedCount: integer; // number of logged beats with a valid tone
      fSeekCount:   integer; // jumps to another line (line seek)

      procedure ClearComments();
      procedure ClearMarkData();
      procedure LoadMarks();
      function ReadMarksFile(const FileName: IPath; out Revision: integer): boolean;
      function WriteMarksFile(): boolean;
      function WriteMarksFileLocked(): boolean;
      procedure AfterFailedWrite();
      function MarksJson(): UTF8String;
      function SongMarksFile(): IPath;
      function FallbackMarksFile(): IPath;
      function FindComment(Part, LineIndex: integer): integer;
      procedure AddRunMark(Action: TFeedbackMarkAction; Track, LineIndex, Beat: integer;
          Time: real; const Comment: TFeedbackComment);
      procedure WritePitchLog(const Players: array of TFeedbackPlayer);
    public
      constructor Create();
      destructor Destroy(); override;

      { Starts recording a new song, reads the settings and loads the marks
        of the song. PartsSwapped: the duet parts were swapped when the song
        was loaded. LineCounts: the number of lines of each track as read
        from the song file, before a medley cuts them. }
      procedure StartSong(Song: TSong; FromVocals, PartsSwapped: boolean;
          const LineCounts: array of integer);
      { Drops the pitch log of the current run (song restarted). Saved marks
        stay. }
      procedure Clear();
      { Counts a jump to another line; the recorded data is kept. }
      procedure NoteSeek();

      { Chart part (1 or 2) sung on the track. }
      function PartOfTrack(Track: integer): integer;
      { Number of lines of the track in the song file (a medley sings only
        part of them). }
      function LineCount(Track: integer): integer;
      { True if the line of the track is marked. }
      function IsLineMarked(Track, LineIndex: integer): boolean;
      { Categories and comment of a marked line; false if it is not marked. }
      function GetMark(Track, LineIndex: integer; out Categories: TFeedbackCategories;
          out Comment: UTF8String): boolean;
      { Marks a line (or changes its mark) and writes the marks file. Returns
        false if marking is switched off or the file could not be written. }
      function SaveMark(Track, LineIndex, Beat: integer; Time: real; const Line: TLine;
          Categories: TFeedbackCategories; const Comment: UTF8String): boolean;
      { Removes the mark of a line and writes the marks file. Returns false
        if the line was not marked or the file could not be written. }
      function RemoveMark(Track, LineIndex, Beat: integer; Time: real): boolean;
      { Collects the following SaveMark/RemoveMark calls (e.g. both lines of
        a duet) without writing; CommitChanges writes them as one file, or
        restores the state before BeginChanges if that fails, and
        CancelChanges restores it without writing. }
      procedure BeginChanges();
      function CommitChanges(): boolean;
      procedure CancelChanges();

      { Logs the detection of one beat of one player. Fragment is the chart
        note active on that beat or nil. }
      procedure LogBeat(Beat, Player, Track: integer; ToneValid: boolean;
          ToneAbs: integer; Fragment: PLineFragment; Hit: boolean);
      { Writes the pitch log of the current run (if anything was recorded)
        and stops recording. Safe to call more than once. }
      procedure FinishSong(Song: TSong; const Players: array of TFeedbackPlayer);

      function MarkLinesEnabled(): boolean;
      function PitchLogEnabled(): boolean;

      property Recording: boolean read fRecording;
  end;

const
  FEEDBACK_CATEGORY_NAMES: array [TFeedbackCategory] of UTF8String = (
    'timing', 'pitch', 'notSung', 'other');
  // the longest comment that can be typed, in characters
  FEEDBACK_MAX_COMMENT_LENGTH = 2000;

function SingFeedback(): TSingFeedback;

type
  TMarksLock = THandle;
  TMarksLockResult = (mlrLocked, mlrBusy, mlrUnavailable);

{ Takes the lock that all game instances use before they read the
  revisions and write the marks of a song (in both folders): the file
  LockFile, opened exclusively with read access; on Windows it is deleted
  when it is closed if it can be (a lock file that cannot be deleted is
  held without).
  Waits up to MARKS_LOCK_TIMEOUT while another writer holds it (mlrBusy if
  it is still held then, or if the lock cannot be taken for another
  reason); mlrUnavailable if there is no lock file and none can be created
  (e.g. the folder is not writable). }
function AcquireMarksLock(const LockFile: IPath; out Lock: TMarksLock): TMarksLockResult;
procedure ReleaseMarksLock(Lock: TMarksLock);
{$IFNDEF MSWINDOWS}
function FlockErrorResult(Error: longint; ReadOnly: boolean): TMarksLockResult;
{$ENDIF}

{ End beat (exclusive) of the line: the latest end of its notes, which may
  overlap. -1 for a line without notes. }
function LineEndBeat(const Line: TLine): integer;

implementation

uses
  {$IFDEF MSWINDOWS}
  Windows,
  {$ELSE}
  BaseUnix,
  Unix,
  {$ENDIF}
  Classes,
  Math,
  jsonparser,
  MD5,
  UConfig,
  UIni,
  ULog,
  UPathUtils;

const
  FEEDBACK_SCHEMA = 2;
  INITIAL_BEAT_CAPACITY = 4096;
  MAX_NAME_LENGTH = 80;
  MARKS_FILE_SUFFIX = '.feedback.json';
  PITCH_LOG_FOLDER = 'feedback';
  {$IFDEF MSWINDOWS}
  MOVEFILE_WRITE_THROUGH_FLAG = $8; // not declared by the Windows unit of FPC 3.2
  {$ENDIF}

var
  singleton_SingFeedback: TSingFeedback = nil;

function SingFeedback(): TSingFeedback;
begin
  if singleton_SingFeedback = nil then
    singleton_SingFeedback := TSingFeedback.Create();

  Result := singleton_SingFeedback;
end;

function LineEndBeat(const Line: TLine): integer;
var
  Index: integer;
begin
  // -1 only for a line without notes; otherwise start from the first note, so lines at
  // negative beats keep their real end
  if (Line.HighNote < 0) then
  begin
    Result := -1;
    Exit;
  end;
  Result := Line.Note[0].Start + Line.Note[0].Length;
  for Index := 1 to Line.HighNote do
    if (Line.Note[Index].Start + Line.Note[Index].Length > Result) then
      Result := Line.Note[Index].Start + Line.Note[Index].Length;
end;

{ helpers }

function FormatSettingsJson(): TFormatSettings;
begin
  // locale independent numbers and ISO 8601 times
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
  Result.TimeSeparator := ':';
  Result.DateSeparator := '-';
end;

function IsoTime(Time: TDateTime): UTF8String;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Time, FormatSettingsJson());
end;

{ Escapes a UTF-8 string for JSON and adds the quotes. }
function JsonString(const Value: UTF8String): UTF8String;
var
  Index: integer;
  C: AnsiChar;
begin
  Result := '"';
  for Index := 1 to Length(Value) do
  begin
    C := Value[Index];
    case C of
      '"':  Result := Result + '\"';
      '\':  Result := Result + '\\';
      #8:   Result := Result + '\b';
      #9:   Result := Result + '\t';
      #10:  Result := Result + '\n';
      #12:  Result := Result + '\f';
      #13:  Result := Result + '\r';
      #0..#7, #11, #14..#31:
            Result := Result + '\u' + IntToHex(Ord(C), 4);
      else
        Result := Result + C;
    end;
  end;
  Result := Result + '"';
end;

function JsonBool(Value: boolean): UTF8String;
begin
  if (Value) then
    Result := 'true'
  else
    Result := 'false';
end;

function JsonCategories(Categories: TFeedbackCategories): UTF8String;
var
  Category: TFeedbackCategory;
begin
  Result := '[';
  for Category := Low(TFeedbackCategory) to High(TFeedbackCategory) do
    if (Category in Categories) then
    begin
      if (Length(Result) > 1) then
        Result := Result + ', ';
      Result := Result + JsonString(FEEDBACK_CATEGORY_NAMES[Category]);
    end;
  Result := Result + ']';
end;

function NoteTypeName(NoteType: TNoteType): UTF8String;
begin
  case NoteType of
    ntFreestyle: Result := 'freestyle';
    ntNormal:    Result := 'normal';
    ntGolden:    Result := 'golden';
    ntRap:       Result := 'rap';
    ntRapGolden: Result := 'rapgolden';
    else         Result := 'unknown';
  end;
end;

{ Keeps letters, digits, space, '-' and '_' of ASCII, so the name is valid
  on every file system regardless of the encoding. }
function SanitizeFileName(const Name: UTF8String): UTF8String;
var
  Index: integer;
  C: AnsiChar;
begin
  Result := '';
  for Index := 1 to Length(Name) do
  begin
    C := Name[Index];
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_'] then
      Result := Result + C
    else if (C = ' ') and (Length(Result) > 0) and (Result[Length(Result)] <> '_') then
      Result := Result + '_';
    if (Length(Result) >= MAX_NAME_LENGTH) then
      Break;
  end;
  if (Result = '') then
    Result := 'song';
end;

{ Reads a whole file, false if it cannot be read. }
function ReadWholeFile(const FileName: IPath; out Data: RawByteString): boolean;
var
  Stream: TBinaryFileStream;
begin
  Result := false;
  Data := '';
  try
    Stream := TBinaryFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(Data, Stream.Size);
      if (Length(Data) > 0) then
        Stream.ReadBuffer(Data[1], Length(Data));
      Result := true;
    finally
      Stream.Free;
    end;
  except
    on E: Exception do
      Data := '';
  end;
  // the files are UTF-8, no conversion when passed on as a string
  SetCodePage(Data, CP_UTF8, false);
end;

{ Moves Source to Target, replacing Target if it exists. }
function ReplaceFile(const Source, Target: IPath): boolean;
begin
  {$IFDEF MSWINDOWS}
  Result := MoveFileExW(PWideChar(Source.ToWide()), PWideChar(Target.ToWide()),
      MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH_FLAG);
  {$ELSE}
  // rename replaces the target on POSIX systems
  Result := Source.Rename(Target);
  {$ENDIF}
end;

{ Writes Data to a temporary file next to Target and moves it over Target,
  so no half written file is left behind. Returns false if the folder is
  not writable or anything else fails. }
function WriteFileSafely(const Target: IPath; const Data: RawByteString): boolean;
var
  TempName: IPath;
  Stream:   TBinaryFileStream;
begin
  Result := false;
  // a name of its own, so two writers never share the temporary file
  TempName := Target.GetPath().Append(Target.GetName().ToUTF8() + '.' + IntToStr(GetProcessID()) +
      '_' + IntToStr(GetTickCount64()) + '.tmp');
  try
    Stream := TBinaryFileStream.Create(TempName, fmCreate);
    try
      if (Length(Data) > 0) then
        Stream.WriteBuffer(Data[1], Length(Data));
    finally
      Stream.Free;
    end;
    Result := ReplaceFile(TempName, Target);
  except
    on E: Exception do
      Result := false;
  end;
  if (not Result) and TempName.Exists() then
    TempName.DeleteFile();
end;

{ TSingFeedback }

constructor TSingFeedback.Create();
begin
  inherited Create;
  fPreviousCharts := TJSONArray.Create();
  fMarksFile := PATH_NONE;
end;

destructor TSingFeedback.Destroy();
begin
  FreeAndNil(fPreviousCharts);
  inherited;
end;

procedure TSingFeedback.StartSong(Song: TSong; FromVocals, PartsSwapped: boolean;
    const LineCounts: array of integer);
var
  Data:  RawByteString;
  Track: integer;
begin
  Clear();
  ClearComments();
  fMarkLines := (Ini.FeedbackMarkLines = 1);
  fPitchLog := (Ini.FeedbackPitchLog = 1);
  fFromVocals := FromVocals;
  fPartsSwapped := PartsSwapped;
  fSong := Song;
  for Track := 0 to High(fLineCounts) do
    if (Track <= High(LineCounts)) then
      fLineCounts[Track] := LineCounts[Track]
    else
      fLineCounts[Track] := 0;
  fChartDigest := '';
  Data := '';
  // the digest tells the chart versions apart, see ReadMarksFile
  if (Song <> nil) and (fMarkLines or fPitchLog) and
     ReadWholeFile(Song.Path.Append(Song.FileName), Data) and (Length(Data) > 0) then
    fChartDigest := MD5Print(MD5Buffer(Data[1], Length(Data)));
  fRecording := true;
  if (fMarkLines) then
    LoadMarks();
end;

function TSingFeedback.MarkLinesEnabled(): boolean;
begin
  Result := fRecording and fMarkLines;
end;

function TSingFeedback.PitchLogEnabled(): boolean;
begin
  Result := fRecording and fPitchLog;
end;

procedure TSingFeedback.Clear();
begin
  SetLength(fMarks, 0);
  SetLength(fBeats, 0);
  fBeatCount := 0;
  fVoicedCount := 0;
  fSeekCount := 0;
end;

procedure TSingFeedback.ClearComments();
begin
  fBatchActive := false;
  fRevision := 0;
  fKnownRevision := 0;
  fConflictFile := PATH_NONE;
  ClearMarkData();
end;

procedure TSingFeedback.ClearMarkData();
begin
  SetLength(fComments, 0);
  fPreviousCharts.Clear();
  fMarksCreated := '';
  fMarksFile := PATH_NONE;
end;

procedure TSingFeedback.NoteSeek();
begin
  if (fRecording) then
    Inc(fSeekCount);
end;

function TSingFeedback.LineCount(Track: integer): integer;
begin
  Result := 0;
  if (Track >= 0) and (Track <= High(fLineCounts)) then
    Result := fLineCounts[Track];
  // not given: the lines as they are now
  if (Result <= 0) and (fSong <> nil) and (Track >= 0) and (Track <= High(fSong.Lines)) then
    Result := Length(fSong.Lines[Track].Line);
end;

function TSingFeedback.PartOfTrack(Track: integer): integer;
begin
  if (fSong = nil) or (not fSong.isDuet) then
    Result := 1
  else if (fPartsSwapped) then
    Result := 2 - Track
  else
    Result := Track + 1;
end;

{ The marks file next to the song file: the song file name with the
  extension replaced, e.g. "Artist - Title.feedback.json". }
function TSingFeedback.SongMarksFile(): IPath;
begin
  Result := fSong.Path.Append(fSong.FileName.SetExtension('').ToUTF8() + MARKS_FILE_SUFFIX);
end;

{ The marks file in the user data folder, used if the song folder is not
  writable: artist and title plus a short digest of the song file path, so
  songs with the same name in different folders do not share it. }
function TSingFeedback.FallbackMarksFile(): IPath;
var
  PathDigest: UTF8String;
begin
  if (FeedbackPath = nil) or FeedbackPath.IsUnset then
  begin
    Result := PATH_NONE;
    Exit;
  end;
  PathDigest := Copy(MD5Print(MD5String(fSong.Path.Append(fSong.FileName).ToUTF8())), 1, 8);
  Result := FeedbackPath.Append(SanitizeFileName(fSong.Artist + ' - ' + fSong.Title) +
      '_' + PathDigest + MARKS_FILE_SUFFIX);
end;

{ True if Root is a marks file of this format: "kind" "marks", the current
  "schema", a "song" object and a "marks" array (which may be empty). }
function IsMarksRoot(Root: TJSONData): boolean;
var
  Obj:  TJSONObject;
  Item: TJSONData;
begin
  Result := false;
  if (Root = nil) or (Root.JSONType <> jtObject) then
    Exit;
  Obj := TJSONObject(Root);
  Item := Obj.Find('kind');
  if (Item = nil) or (Item.JSONType <> jtString) or (Item.AsString <> 'marks') then
    Exit;
  Item := Obj.Find('schema');
  if (Item = nil) or (Item.JSONType <> jtNumber) or (Item.AsInteger <> FEEDBACK_SCHEMA) then
    Exit;
  Item := Obj.Find('song');
  if (Item = nil) or (Item.JSONType <> jtObject) then
    Exit;
  Item := Obj.Find('marks');
  if (Item = nil) or (Item.JSONType <> jtArray) then
    Exit;
  Result := true;
end;

{ True if the file is a valid marks file (see IsMarksRoot); Modified,
  ModifiedUtc and Revision are its "modified", "modifiedUtc" and
  "revision" ('' or 0 if missing). }
function PeekMarksFile(const FileName: IPath; out Modified, ModifiedUtc: UTF8String;
    out Revision: integer): boolean;
var
  Data: RawByteString;
  Root: TJSONData;
  Item: TJSONData;
begin
  Result := false;
  Modified := '';
  ModifiedUtc := '';
  Revision := 0;
  if not ReadWholeFile(FileName, Data) then
    Exit;
  try
    Root := GetJSON(Data);
    try
      Result := IsMarksRoot(Root);
      if (Result) then
      begin
        Item := TJSONObject(Root).Find('modified');
        if (Item <> nil) and (Item.JSONType = jtString) then
          Modified := Item.AsString;
        Item := TJSONObject(Root).Find('modifiedUtc');
        if (Item <> nil) and (Item.JSONType = jtString) then
          ModifiedUtc := Item.AsString;
        Item := TJSONObject(Root).Find('revision');
        if (Item <> nil) and (Item.JSONType = jtNumber) then
          Revision := Item.AsInteger;
      end;
    finally
      Root.Free;
    end;
  except
    on E: Exception do
      Result := false;
  end;
end;

procedure TSingFeedback.LoadMarks();
var
  Candidates: array [0..1] of IPath;
  Valid:      array [0..1] of boolean;
  Modified:   array [0..1] of UTF8String;
  ModifiedUtc: array [0..1] of UTF8String;
  Revisions:  array [0..1] of integer;
  Ages:       array [0..1] of TDateTime;
  Count:      integer;
  Index:      integer;
  Best:       integer;
  Attempt:    integer;
  LoadedRevision: integer;

  procedure AddCandidate(const FileName: IPath);
  begin
    if FileName.IsUnset or not FileName.IsFile() then
      Exit;
    Candidates[Count] := FileName;
    Valid[Count] := PeekMarksFile(FileName, Modified[Count], ModifiedUtc[Count], Revisions[Count]);
    // a write must outrank every copy, also one that is not read
    if Valid[Count] and (Revisions[Count] > fRevision) then
      fRevision := Revisions[Count];
    if not FileName.GetFileAge(Ages[Count]) then
      Ages[Count] := 0;
    Inc(Count);
  end;

  procedure AddBroken(Index: integer);
  begin
    // never overwritten: the next save checks it again and moves it aside
    // if it still cannot be read
    Log.LogWarn('Could not read the sing feedback marks in ' + Candidates[Index].ToNative, 'TSingFeedback.LoadMarks');
  end;

  { True if candidate A holds newer marks than B: the higher "revision",
    else the later "modifiedUtc" time stamp if both have one, else the later "modified" time stamp
    (local time), else the later file time, else the user data folder (it
    is only written when the song folder could not be). }
  function Newer(A, B: integer): boolean;
  begin
    if (Revisions[A] <> Revisions[B]) then
      Result := (Revisions[A] > Revisions[B])
    else if (ModifiedUtc[A] <> '') and (ModifiedUtc[B] <> '') and (ModifiedUtc[A] <> ModifiedUtc[B]) then
      Result := (ModifiedUtc[A] > ModifiedUtc[B])
    else if (Modified[A] <> Modified[B]) then
      Result := (Modified[A] > Modified[B])
    else if (Ages[A] <> Ages[B]) then
      Result := (Ages[A] > Ages[B])
    else
      Result := (A > B);
  end;

begin
  if (fSong = nil) then
    Exit;

  // the marks are in the song folder or, if it was not writable, in the
  // user data folder (index 1 when both exist)
  Count := 0;
  for Index := 0 to 1 do
  begin
    Candidates[Index] := PATH_NONE;
    Valid[Index] := false;
    Modified[Index] := '';
    ModifiedUtc[Index] := '';
    Revisions[Index] := 0;
    Ages[Index] := 0;
  end;
  AddCandidate(SongMarksFile());
  AddCandidate(FallbackMarksFile());

  for Index := 0 to Count - 1 do
    if (not Valid[Index]) then
      AddBroken(Index);

  for Attempt := 1 to Count do
  begin
    Best := -1;
    for Index := 0 to Count - 1 do
      if Valid[Index] and ((Best < 0) or Newer(Index, Best)) then
        Best := Index;
    if (Best < 0) then
      Exit;
    if ReadMarksFile(Candidates[Best], LoadedRevision) then
    begin
      fMarksFile := Candidates[Best];
      // the revision of the marks in memory: of the contents just read, and
      // at least that of the other copy seen in this pass
      fKnownRevision := LoadedRevision;
      for Index := 0 to Count - 1 do
        if (Index <> Best) and Valid[Index] and (Revisions[Index] > fKnownRevision) then
          fKnownRevision := Revisions[Index];
      if (fKnownRevision > fRevision) then
        fRevision := fKnownRevision;
      Log.LogStatus('Sing feedback marks read from ' + Candidates[Best].ToNative, 'TSingFeedback.LoadMarks');
      Exit;
    end;
    ClearMarkData();
    Valid[Best] := false;
    AddBroken(Best);
  end;
end;

function CategoriesFromJson(Data: TJSONData): TFeedbackCategories;
var
  Index:    integer;
  Category: TFeedbackCategory;
begin
  Result := [];
  if (Data = nil) or (Data.JSONType <> jtArray) then
    Exit;
  for Index := 0 to Data.Count - 1 do
    if (Data.Items[Index].JSONType = jtString) then
      for Category := Low(TFeedbackCategory) to High(TFeedbackCategory) do
        if (Data.Items[Index].AsString = FEEDBACK_CATEGORY_NAMES[Category]) then
          Include(Result, Category);
end;

{ Reads the marks of the file into memory; Revision is the "revision" of
  the same file contents (0 if missing). }
function TSingFeedback.ReadMarksFile(const FileName: IPath; out Revision: integer): boolean;
var
  Data:       RawByteString;
  Root:       TJSONData;
  RootObject: TJSONObject;
  Song:       TJSONObject;
  Marks:      TJSONArray;
  Mark:       TJSONObject;
  Previous:   TJSONArray;
  OwnedMarks: TJSONArray; // marks taken back from an older chart
  Archived:   TJSONObject;
  FileDigest: UTF8String;
  Index:      integer;
  Count:      integer;

  function StrOf(Obj: TJSONObject; const Name: UTF8String): UTF8String;
  var
    Item: TJSONData;
  begin
    Item := Obj.Find(Name);
    if (Item <> nil) and (Item.JSONType = jtString) then
      Result := Item.AsString
    else
      Result := '';
  end;

  function IntOf(Obj: TJSONObject; const Name: UTF8String; Default: integer): integer;
  var
    Item: TJSONData;
  begin
    Item := Obj.Find(Name);
    if (Item <> nil) and (Item.JSONType = jtNumber) then
      Result := Item.AsInteger
    else
      Result := Default;
  end;

  function ArrayOf(Obj: TJSONObject; const Name: UTF8String): TJSONArray;
  var
    Item: TJSONData;
  begin
    Item := Obj.Find(Name);
    if (Item <> nil) and (Item.JSONType = jtArray) then
      Result := TJSONArray(Item)
    else
      Result := nil;
  end;

begin
  Result := false;
  Revision := 0;
  OwnedMarks := nil;
  Root := nil;
  if not ReadWholeFile(FileName, Data) then
    Exit;
  try
    Root := GetJSON(Data);
  except
    on E: Exception do
      Exit;
  end;
  try
    if not IsMarksRoot(Root) then
      Exit;
    RootObject := TJSONObject(Root);
    Revision := IntOf(RootObject, 'revision', 0);

    FileDigest := '';
    if (RootObject.Find('song') <> nil) and (RootObject.Find('song').JSONType = jtObject) then
    begin
      Song := TJSONObject(RootObject.Find('song'));
      FileDigest := StrOf(Song, 'chartDigest');
    end;
    fMarksCreated := StrOf(RootObject, 'created');

    // marks of older charts are kept as they are
    Previous := ArrayOf(RootObject, 'previousCharts');
    if (Previous <> nil) then
      for Index := 0 to Previous.Count - 1 do
        fPreviousCharts.Add(Previous.Items[Index].Clone());

    Marks := ArrayOf(RootObject, 'marks');
    if (FileDigest <> fChartDigest) then
    begin
      // the chart was changed since the marks were made: keep them for the
      // old chart, unless the current chart is an older one that comes back
      if (Marks <> nil) and (Marks.Count > 0) then
      begin
        Archived := TJSONObject.Create();
        Archived.Add('chartDigest', FileDigest);
        Archived.Add('archived', IsoTime(Now()));
        Archived.Add('marks', Marks.Clone());
        fPreviousCharts.Add(Archived);
      end;
      Marks := nil;
      for Index := 0 to fPreviousCharts.Count - 1 do
        if (fPreviousCharts.Items[Index].JSONType = jtObject) and
           (StrOf(TJSONObject(fPreviousCharts.Items[Index]), 'chartDigest') = fChartDigest) then
        begin
          Marks := ArrayOf(TJSONObject(fPreviousCharts.Items[Index]), 'marks');
          if (Marks <> nil) then
          begin
            OwnedMarks := TJSONArray(Marks.Clone());
            Marks := OwnedMarks;
          end;
          fPreviousCharts.Delete(Index);
          Break;
        end;
    end;

    if (Marks <> nil) then
    begin
      Count := 0;
      SetLength(fComments, Marks.Count);
      for Index := 0 to Marks.Count - 1 do
      begin
        if (Marks.Items[Index].JSONType <> jtObject) then
          Continue;
        Mark := TJSONObject(Marks.Items[Index]);
        fComments[Count].Part := IntOf(Mark, 'part', 1);
        fComments[Count].LineIndex := IntOf(Mark, 'line', -1);
        if (fComments[Count].LineIndex < 0) then
          Continue;
        fComments[Count].StartBeat := IntOf(Mark, 'startBeat', 0);
        fComments[Count].EndBeat := IntOf(Mark, 'endBeat', 0);
        fComments[Count].Text := StrOf(Mark, 'text');
        fComments[Count].Categories := CategoriesFromJson(Mark.Find('categories'));
        fComments[Count].Comment := StrOf(Mark, 'comment');
        fComments[Count].Created := StrOf(Mark, 'created');
        fComments[Count].Modified := StrOf(Mark, 'modified');
        Inc(Count);
      end;
      SetLength(fComments, Count);
    end;
    Result := true;
  finally
    OwnedMarks.Free;
    Root.Free;
  end;
end;

function TSingFeedback.MarksJson(): UTF8String;
var
  Index:  integer;
  Track:  integer;
  Counts: array [1..2] of integer;
  Entry:  UTF8String;
begin
  Result := '{' + LineEnding;
  Result := Result + '  "schema": ' + IntToStr(FEEDBACK_SCHEMA) + ',' + LineEnding;
  Result := Result + '  "kind": "marks",' + LineEnding;
  // counts up with every write and decides between two copies first, so a
  // newer file wins even if the clock went back (WriteMarksFile checked
  // under the lock that no copy is newer than the marks in memory)
  Inc(fRevision);
  Result := Result + '  "revision": ' + IntToStr(fRevision) + ',' + LineEnding;
  Result := Result + '  "game": ' + JsonString(USWPVersionStr()) + ',' + LineEnding;
  if (fMarksCreated = '') then
    fMarksCreated := IsoTime(Now());
  Result := Result + '  "created": ' + JsonString(fMarksCreated) + ',' + LineEnding;
  // with milliseconds: it decides which of two copies is read; the UTC
  // stamp first, it is not misordered by a daylight saving change
  Result := Result + '  "modified": ' + JsonString(FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz', Now(),
      FormatSettingsJson())) + ',' + LineEnding;
  Result := Result + '  "modifiedUtc": ' + JsonString(FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz"Z"',
      Now() + GetLocalTimeOffset() / MinsPerDay, FormatSettingsJson())) + ',' + LineEnding;
  Result := Result + '  "song": {' + LineEnding;
  Result := Result + '    "artist": ' + JsonString(fSong.Artist) + ',' + LineEnding;
  Result := Result + '    "title": ' + JsonString(fSong.Title) + ',' + LineEnding;
  Result := Result + '    "file": ' + JsonString(fSong.Path.Append(fSong.FileName).ToUTF8()) + ',' + LineEnding;
  Result := Result + '    "chartDigest": ' + JsonString(fChartDigest) + ',' + LineEnding;
  Result := Result + '    "md5": ' + JsonString(fSong.MD5) + ',' + LineEnding;
  Result := Result + '    "duet": ' + JsonBool(fSong.isDuet) + ',' + LineEnding;
  // number of lines of each chart part
  Counts[1] := 0;
  Counts[2] := 0;
  for Track := 0 to High(fSong.Lines) do
    if (Track <= 1) and ((Track = 0) or fSong.isDuet) then
      Counts[PartOfTrack(Track)] := LineCount(Track);
  if (fSong.isDuet) then
    Result := Result + '    "lineCounts": [' + IntToStr(Counts[1]) + ', ' + IntToStr(Counts[2]) + ']' + LineEnding
  else
    Result := Result + '    "lineCounts": [' + IntToStr(Counts[1]) + ']' + LineEnding;
  Result := Result + '  },' + LineEnding;
  Result := Result + '  "categoryNames": ' + JsonCategories([Low(TFeedbackCategory)..High(TFeedbackCategory)]) + ',' + LineEnding;

  Result := Result + '  "marks": [';
  for Index := 0 to High(fComments) do
  begin
    if (Index > 0) then
      Result := Result + ',';
    with fComments[Index] do
      Result := Result + LineEnding + '    {"part": ' + IntToStr(Part) +
          ', "lineNumber": ' + IntToStr(LineIndex + 1) +
          ', "line": ' + IntToStr(LineIndex) +
          ', "startBeat": ' + IntToStr(StartBeat) +
          ', "endBeat": ' + IntToStr(EndBeat) +
          ', "text": ' + JsonString(Text) +
          ', "categories": ' + JsonCategories(Categories) +
          ', "comment": ' + JsonString(Comment) +
          ', "created": ' + JsonString(Created) +
          ', "modified": ' + JsonString(Modified) + '}';
  end;
  Result := Result + LineEnding + '  ],' + LineEnding;

  Result := Result + '  "previousCharts": [';
  for Index := 0 to fPreviousCharts.Count - 1 do
  begin
    if (Index > 0) then
      Result := Result + ',';
    Entry := fPreviousCharts.Items[Index].AsJSON;
    Result := Result + LineEnding + '    ' + Entry;
  end;
  Result := Result + LineEnding + '  ]' + LineEnding;
  Result := Result + '}' + LineEnding;
end;

{ Renames an unreadable marks file to <name>.brokenN. True if it was moved
  or is gone. }
function MoveAside(const FileName: IPath): boolean;
var
  Aside:  IPath;
  Suffix: integer;
begin
  Result := true;
  if not FileName.Exists() then
    Exit;
  Suffix := 1;
  repeat
    Aside := FileName.GetPath().Append(FileName.GetName().ToUTF8() + '.broken' + IntToStr(Suffix));
    Inc(Suffix);
  until not Aside.Exists();
  Result := FileName.Rename(Aside);
  if (Result) then
    Log.LogWarn('Unreadable sing feedback marks moved to ' + Aside.ToNative, 'TSingFeedback.WriteMarksFile')
  else
    Log.LogWarn('Unreadable sing feedback marks in ' + FileName.ToNative + ' could not be moved aside',
        'TSingFeedback.WriteMarksFile');
end;

const
  MARKS_LOCK_TIMEOUT = 1000; // milliseconds to wait for another writer
  MARKS_LOCK_RETRY = 50;

{$IFDEF MSWINDOWS}
{ True if a file can be created in the folder (a probe file of its own
  name, deleted again at once). }
function FolderWritable(const Folder: IPath): boolean;
var
  Probe:  IPath;
  Handle: THandle;
begin
  Probe := Folder.Append('marks_probe_' + IntToStr(GetProcessID()) + '_' + IntToStr(GetTickCount64()) + '.tmp');
  Handle := CreateFileW(PWideChar(Probe.ToWide()), GENERIC_WRITE, 0, nil, CREATE_NEW,
      FILE_ATTRIBUTE_NORMAL or FILE_FLAG_DELETE_ON_CLOSE, 0);
  Result := (Handle <> INVALID_HANDLE_VALUE);
  if (Result) then
    CloseHandle(Handle);
end;
{$ENDIF}

{$IFNDEF MSWINDOWS}
{ What a failed flock() means. The marks are saved without a lock only where
  no writer can have one: the file system does not know locks. A file opened
  read-only is different, e.g. a network file system refuses to lock it
  (EBADF), but another writer with more rights might hold the lock. }
function FlockErrorResult(Error: longint; ReadOnly: boolean): TMarksLockResult;
begin
  if (not ReadOnly) and
     ((Error = ESysENOLCK) or (Error = ESysENOSYS) or (Error = ESysEOPNOTSUPP) or
      {$IFDEF DARWIN}(Error = 45 {ENOTSUP}) or{$ENDIF} (Error = ESysEINVAL)) then
    Result := mlrLocked
  else
    Result := mlrBusy;
end;

{ True if the error of open() proves that no lock file can be used there.
  Other errors (e.g. too many open files) may be gone the next time, then two
  writers would take locks in different places. }
function IsLockPlaceUnusable(Error: longint): boolean;
begin
  Result := (Error = ESysENOENT) or (Error = ESysENOTDIR) or (Error = ESysEACCES) or
            (Error = ESysEPERM) or (Error = ESysEROFS) or (Error = ESysENAMETOOLONG) or
            (Error = ESysELOOP);
end;
{$ENDIF}

function AcquireMarksLock(const LockFile: IPath; out Lock: TMarksLock): TMarksLockResult;
var
  Waited: integer;
  {$IFDEF MSWINDOWS}
  Error:       DWORD;
  SecondError: DWORD;
  {$ELSE}
  FileName: RawByteString;
  ReadOnly: boolean;
  Error:    longint;
  Info:     TStat;
  {$ENDIF}
begin
  Lock := TMarksLock(-1);
  Waited := 0;
  repeat
    {$IFDEF MSWINDOWS}
    // read access is enough: the share mode 0 keeps every other writer out
    Lock := CreateFileW(PWideChar(LockFile.ToWide()), GENERIC_READ, 0, nil,
        OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL or FILE_FLAG_DELETE_ON_CLOSE, 0);
    if (Lock <> INVALID_HANDLE_VALUE) then
    begin
      Result := mlrLocked;
      Exit;
    end;
    Error := GetLastError();
    if (Error = ERROR_ACCESS_DENIED) then
    begin
      // a lock file that cannot be deleted (left read-only, or on read-only
      // media) is held without deleting it, so it never blocks for good
      Lock := CreateFileW(PWideChar(LockFile.ToWide()), GENERIC_READ, 0, nil,
          OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
      if (Lock <> INVALID_HANDLE_VALUE) then
      begin
        Result := mlrLocked;
        Exit;
      end;
      // no lock file there: the first error (access denied) stands, so the
      // writability probe below decides
      SecondError := GetLastError();
      if (SecondError <> ERROR_FILE_NOT_FOUND) then
        Error := SecondError;
    end;
    // the place counts as unusable only if that is proven: a missing
    // folder, write-protected media, or access denied in a folder where no
    // file can be created; anything else (e.g. a lock file another writer
    // holds, or one a scanner keeps open while it is being deleted) is
    // waited for, so two writers never take locks in different places
    if (Error = ERROR_PATH_NOT_FOUND) or (Error = ERROR_WRITE_PROTECT) or
       ((Error = ERROR_ACCESS_DENIED) and not FolderWritable(LockFile.GetPath())) then
    begin
      Result := mlrUnavailable;
      Exit;
    end;
    {$ELSE}
    // the file stays: removing it could let two writers lock two files
    FileName := LockFile.ToNative();
    Lock := fpOpen(FileName, O_RDWR or O_CREAT, $1B6 {octal 666});
    // a lock file that is read-only (e.g. it belongs to another user, or the
    // media is write-protected) can be locked as well on most file systems
    ReadOnly := (Lock = TMarksLock(-1)) and (fpGetErrno() <> ESysEINTR);
    if (ReadOnly) then
      Lock := fpOpen(FileName, O_RDONLY);
    if (Lock <> TMarksLock(-1)) then
    begin
      if (fpFlock(Lock, LOCK_EX or LOCK_NB) = 0) then
        Result := mlrLocked
      else
        Result := FlockErrorResult(fpGetErrno(), ReadOnly);
      if (Result = mlrLocked) then
        Exit;
      fpClose(Lock);
      Lock := TMarksLock(-1);
    end
    else
    begin
      Error := fpGetErrno();
      // a lock file that is there but may not be opened belongs to another
      // writer: a lock in another place would not keep that one out
      if IsLockPlaceUnusable(Error) and
         not (((Error = ESysEACCES) or (Error = ESysEPERM)) and (fpStat(FileName, Info) = 0)) then
      begin
        Result := mlrUnavailable;
        Exit;
      end;
    end;
    {$ENDIF}
    Result := mlrBusy;
    if (Waited >= MARKS_LOCK_TIMEOUT) then
      Exit;
    Sleep(MARKS_LOCK_RETRY);
    Inc(Waited, MARKS_LOCK_RETRY);
  until false;
end;

procedure ReleaseMarksLock(Lock: TMarksLock);
begin
  {$IFDEF MSWINDOWS}
  CloseHandle(Lock);
  {$ELSE}
  FileClose(Lock);
  {$ENDIF}
end;

{ Checks a marks file under the writer lock: missing gives revision 0, a
  valid file its revision; an unreadable file is renamed to .brokenN.
  False if it is unreadable and cannot be moved aside. }
function ClassifyCopy(const FileName: IPath; out Revision: integer): boolean;
var
  Modified, ModifiedUtc: UTF8String;
begin
  Result := true;
  Revision := 0;
  if FileName.IsUnset or not FileName.Exists() then
    Exit;
  if PeekMarksFile(FileName, Modified, ModifiedUtc, Revision) then
    Exit;
  Revision := 0;
  Log.LogWarn('Could not read the sing feedback marks in ' + FileName.ToNative, 'TSingFeedback.WriteMarksFile');
  Result := MoveAside(FileName);
  if (not Result) then
    Log.LogWarn('Sing feedback marks not saved, as the unreadable file could not be moved aside: ' +
        FileName.ToNative, 'TSingFeedback.WriteMarksFile');
end;

{ Writes the marks under the lock of the song (see AcquireMarksLock). The
  revisions of both copies are read again under the lock: if a copy is
  newer than the marks in memory, another game instance wrote it since,
  and the write is refused (false); its marks are read after the caller
  undid its change (AfterFailedWrite), nothing is merged. }
function TSingFeedback.WriteMarksFile(): boolean;
var
  LockFile:  IPath;
  Lock:      TMarksLock;
  LockState: TMarksLockResult;
  SongRev:   integer;
  FallRev:   integer;
begin
  Result := false;
  if (fSong = nil) then
    Exit;
  // the lock in the user data folder; where that folder cannot hold it
  // (e.g. read-only media), next to the marks file in the song folder
  LockState := mlrUnavailable;
  if (FeedbackPath <> nil) and FeedbackPath.IsSet and
     (FeedbackPath.IsDirectory or FeedbackPath.CreateDirectory(true)) then
  begin
    LockFile := FeedbackPath.Append('marks_' +
        MD5Print(MD5String(fSong.Path.Append(fSong.FileName).ToUTF8())) + '.lock');
    LockState := AcquireMarksLock(LockFile, Lock);
  end;
  if (LockState = mlrUnavailable) then
  begin
    LockFile := fSong.Path.Append(fSong.FileName.SetExtension('').ToUTF8() + '.feedback.lock');
    LockState := AcquireMarksLock(LockFile, Lock);
  end;
  if (LockState <> mlrLocked) then
  begin
    Log.LogWarn('Sing feedback marks not saved, no lock: ' + LockFile.ToNative, 'TSingFeedback.WriteMarksFile');
    Exit;
  end;
  try
    // both copies as they are now: missing (revision 0), valid (its
    // revision) or unreadable (moved aside now; if that fails, the save is
    // refused, as the file must neither be written over nor count as
    // revision 0)
    if not ClassifyCopy(SongMarksFile(), SongRev) or not ClassifyCopy(FallbackMarksFile(), FallRev) then
      Exit;
    if (Max(SongRev, FallRev) > fKnownRevision) then
    begin
      if (SongRev >= FallRev) then
        fConflictFile := SongMarksFile()
      else
        fConflictFile := FallbackMarksFile();
      Log.LogWarn('Sing feedback marks were changed by another instance, not saved; they are read again: ' +
          fConflictFile.ToNative, 'TSingFeedback.WriteMarksFile');
      Exit;
    end;
    // one more than the marks in memory, which are the newest (see above)
    fRevision := fKnownRevision;
    Result := WriteMarksFileLocked();
    if (Result) then
      fKnownRevision := fRevision;
  finally
    ReleaseMarksLock(Lock);
  end;
end;

{ Called after a refused or failed write, once the change was undone: if
  another instance wrote newer marks, they are read now, so the next save
  starts from them. }
procedure TSingFeedback.AfterFailedWrite();
var
  FileName:     IPath;
  Revision:     integer;
  OldComments:  TFeedbackComments;
  OldPrevious:  TJSONArray;
  OldCreated:   UTF8String;
  OldMarksFile: IPath;
begin
  if fConflictFile.IsUnset then
    Exit;
  FileName := fConflictFile;
  fConflictFile := PATH_NONE;
  // kept in case the newer file cannot be read after all
  OldComments := Copy(fComments);
  OldPrevious := TJSONArray(fPreviousCharts.Clone());
  OldCreated := fMarksCreated;
  OldMarksFile := fMarksFile;
  try
    ClearMarkData();
    if ReadMarksFile(FileName, Revision) then
    begin
      // marks and revision from the same file contents
      fMarksFile := FileName;
      fKnownRevision := Revision;
      if (fKnownRevision > fRevision) then
        fRevision := fKnownRevision;
    end
    else
    begin
      // the marks and their revision stay as they were
      ClearMarkData();
      fComments := OldComments;
      fPreviousCharts.Free;
      fPreviousCharts := OldPrevious;
      OldPrevious := nil;
      fMarksCreated := OldCreated;
      fMarksFile := OldMarksFile;
    end;
  finally
    OldPrevious.Free;
  end;
end;

function TSingFeedback.WriteMarksFileLocked(): boolean;
var
  Data:            UTF8String;
  SongFile:        IPath;
  Fallback:        IPath;
  Target:          IPath;

  function WriteFallback(): boolean;
  begin
    Result := false;
    if Fallback.IsUnset then
      Exit;
    if (FeedbackPath.IsDirectory or FeedbackPath.CreateDirectory(true)) then
      Result := WriteFileSafely(Fallback, Data);
    if (Result) then
      Target := Fallback;
  end;

begin
  Result := false;
  if (fSong = nil) then
    Exit;
  SongFile := SongMarksFile();
  Fallback := FallbackMarksFile();
  Data := MarksJson();

  // unreadable copies were moved aside by WriteMarksFile, so what is
  // there now is a valid older copy or nothing
  // also without marks the file is written (not deleted): its revision
  // tells other game instances that the marks were removed
  Target := PATH_NONE;
  // the song folder first; writing the temporary file shows whether it is
  // writable, replacing the old file whether that one is
  if WriteFileSafely(SongFile, Data) then
  begin
    Result := true;
    Target := SongFile;
    // an older copy in the user data folder is not needed any more; if it
    // cannot be deleted, its lower revision keeps it from being read
    if Fallback.IsSet and Fallback.IsFile() then
      Fallback.DeleteFile();
  end
  else
    Result := WriteFallback();

  if (Result) then
  begin
    fMarksFile := Target;
    Log.LogStatus('Sing feedback marks written to ' + Target.ToNative, 'TSingFeedback.WriteMarksFile');
  end
  else
    Log.LogWarn('Could not write the sing feedback marks of ' + fSong.Path.Append(fSong.FileName).ToNative,
        'TSingFeedback.WriteMarksFile');
end;

function TSingFeedback.FindComment(Part, LineIndex: integer): integer;
var
  Index: integer;
begin
  for Index := 0 to High(fComments) do
    if (fComments[Index].Part = Part) and (fComments[Index].LineIndex = LineIndex) then
    begin
      Result := Index;
      Exit;
    end;
  Result := -1;
end;

function TSingFeedback.IsLineMarked(Track, LineIndex: integer): boolean;
begin
  Result := MarkLinesEnabled and (FindComment(PartOfTrack(Track), LineIndex) >= 0);
end;

function TSingFeedback.GetMark(Track, LineIndex: integer; out Categories: TFeedbackCategories;
    out Comment: UTF8String): boolean;
var
  Index: integer;
begin
  Categories := [];
  Comment := '';
  Index := -1;
  if (MarkLinesEnabled) then
    Index := FindComment(PartOfTrack(Track), LineIndex);
  Result := (Index >= 0);
  if (Result) then
  begin
    Categories := fComments[Index].Categories;
    Comment := fComments[Index].Comment;
  end;
end;

procedure TSingFeedback.AddRunMark(Action: TFeedbackMarkAction; Track, LineIndex, Beat: integer;
    Time: real; const Comment: TFeedbackComment);
var
  Index: integer;
begin
  Index := Length(fMarks);
  SetLength(fMarks, Index + 1);
  fMarks[Index].Action := Action;
  fMarks[Index].Time := Time;
  fMarks[Index].Beat := Beat;
  fMarks[Index].Track := Track;
  fMarks[Index].Part := Comment.Part;
  fMarks[Index].LineIndex := LineIndex;
  fMarks[Index].StartBeat := Comment.StartBeat;
  fMarks[Index].EndBeat := Comment.EndBeat;
  fMarks[Index].Text := Comment.Text;
  fMarks[Index].Categories := Comment.Categories;
  fMarks[Index].Comment := Comment.Comment;
end;

function TSingFeedback.SaveMark(Track, LineIndex, Beat: integer; Time: real; const Line: TLine;
    Categories: TFeedbackCategories; const Comment: UTF8String): boolean;
var
  Index:        integer;
  Part:         integer;
  Stamp:        UTF8String;
  OldComments:  TFeedbackComments;
  OldMarkCount: integer;
begin
  Result := false;
  if (not MarkLinesEnabled) or (Line.HighNote < 0) then
    Exit;
  // kept to undo the change if it cannot be written
  OldComments := Copy(fComments);
  OldMarkCount := Length(fMarks);

  Part := PartOfTrack(Track);
  Stamp := IsoTime(Now());
  Index := FindComment(Part, LineIndex);
  if (Index < 0) then
  begin
    Index := Length(fComments);
    SetLength(fComments, Index + 1);
    fComments[Index].Part := Part;
    fComments[Index].LineIndex := LineIndex;
    fComments[Index].Created := Stamp;
  end;
  fComments[Index].StartBeat := Line.Note[0].Start;
  fComments[Index].EndBeat := LineEndBeat(Line);
  fComments[Index].Text := Line.Lyric;
  fComments[Index].Categories := Categories;
  fComments[Index].Comment := Comment;
  fComments[Index].Modified := Stamp;

  AddRunMark(fmaSaved, Track, LineIndex, Beat, Time, fComments[Index]);
  // collected changes are written by CommitChanges
  if (fBatchActive) then
  begin
    Result := true;
    Exit;
  end;
  Result := WriteMarksFile();
  // what is not in the file is not shown either
  if (not Result) then
  begin
    fComments := OldComments;
    SetLength(fMarks, OldMarkCount);
    AfterFailedWrite();
  end;
end;

function TSingFeedback.RemoveMark(Track, LineIndex, Beat: integer; Time: real): boolean;
var
  Index:        integer;
  Last:         integer;
  OldComments:  TFeedbackComments;
  OldMarkCount: integer;
begin
  Result := false;
  if (not MarkLinesEnabled) then
    Exit;
  Index := FindComment(PartOfTrack(Track), LineIndex);
  if (Index < 0) then
    Exit;
  OldComments := Copy(fComments);
  OldMarkCount := Length(fMarks);

  AddRunMark(fmaRemoved, Track, LineIndex, Beat, Time, fComments[Index]);
  Last := High(fComments);
  while (Index < Last) do
  begin
    fComments[Index] := fComments[Index + 1];
    Inc(Index);
  end;
  SetLength(fComments, Last);
  if (fBatchActive) then
  begin
    Result := true;
    Exit;
  end;
  Result := WriteMarksFile();
  if (not Result) then
  begin
    fComments := OldComments;
    SetLength(fMarks, OldMarkCount);
    AfterFailedWrite();
  end;
end;

procedure TSingFeedback.BeginChanges();
begin
  fBatchComments := Copy(fComments);
  fBatchMarkCount := Length(fMarks);
  fBatchActive := true;
end;

function TSingFeedback.CommitChanges(): boolean;
begin
  Result := false;
  if (not fBatchActive) then
    Exit;
  fBatchActive := false;
  Result := WriteMarksFile();
  // what is not in the file is not shown either
  if (not Result) then
  begin
    fComments := fBatchComments;
    SetLength(fMarks, fBatchMarkCount);
    AfterFailedWrite();
  end;
  SetLength(fBatchComments, 0);
end;

procedure TSingFeedback.CancelChanges();
begin
  if (not fBatchActive) then
    Exit;
  fBatchActive := false;
  fComments := fBatchComments;
  SetLength(fMarks, fBatchMarkCount);
  SetLength(fBatchComments, 0);
end;

procedure TSingFeedback.LogBeat(Beat, Player, Track: integer; ToneValid: boolean;
    ToneAbs: integer; Fragment: PLineFragment; Hit: boolean);
var
  Entry: ^TFeedbackBeat;
begin
  // beats without a tone and without a chart note carry no information
  if (not PitchLogEnabled) or ((not ToneValid) and (Fragment = nil)) then
    Exit;

  if (fBeatCount >= Length(fBeats)) then
  begin
    if (Length(fBeats) = 0) then
      SetLength(fBeats, INITIAL_BEAT_CAPACITY)
    else
      SetLength(fBeats, Length(fBeats) * 2);
  end;

  Entry := @fBeats[fBeatCount];
  Entry.Beat := Beat;
  Entry.Player := Player;
  Entry.Track := Track;
  if (ToneValid) then
    Entry.ToneAbs := ToneAbs
  else
    Entry.ToneAbs := -1;
  Entry.HasNote := (Fragment <> nil);
  if (Entry.HasNote) then
  begin
    Entry.ChartTone := Fragment.Tone;
    Entry.NoteType := Fragment.NoteType;
  end
  else
  begin
    Entry.ChartTone := 0;
    Entry.NoteType := ntNormal;
  end;
  Entry.Hit := Hit and Entry.HasNote;
  Inc(fBeatCount);
  if (ToneValid) then
    Inc(fVoicedCount);
end;

procedure TSingFeedback.FinishSong(Song: TSong; const Players: array of TFeedbackPlayer);
begin
  try
    // the marks are already saved; the pitch log only if something was sung or marked
    if fRecording and fPitchLog and (Song <> nil) and (Song = fSong) and
       ((Length(fMarks) > 0) or (fVoicedCount > 0)) then
      WritePitchLog(Players);
  except
    on E: Exception do
      Log.LogWarn('Could not write the sing feedback: ' + E.Message, 'TSingFeedback.FinishSong');
  end;
  // written once per song, a second call finds nothing to write
  Clear();
  ClearComments();
  fSong := nil;
  fRecording := false;
end;

procedure TSingFeedback.WritePitchLog(const Players: array of TFeedbackPlayer);
var
  Buffer:     TMemoryStream;
  Data:       RawByteString;
  Folder:     IPath;
  FileName:   IPath;
  BaseName:   UTF8String;
  FS:         TFormatSettings;
  Index:      integer;
  Attempt:    integer;
  Suffix:     integer;
  Created:    TDateTime;
  Written:    boolean;

  procedure Put(const Text: UTF8String);
  begin
    if (Length(Text) > 0) then
      Buffer.WriteBuffer(Text[1], Length(Text));
  end;

  function Num(Value: real; Digits: integer): UTF8String;
  begin
    Result := FloatToStrF(Value, ffFixed, 15, Digits, FS);
  end;

begin
  FS := FormatSettingsJson();
  Created := Now();
  BaseName := FormatDateTime('yyyymmdd"_"hhnnss', Created, FS) + '_' +
      SanitizeFileName(fSong.Artist + ' - ' + fSong.Title);

  Buffer := TMemoryStream.Create();
  try
    Put('{' + LineEnding);
    Put('  "schema": ' + IntToStr(FEEDBACK_SCHEMA) + ',' + LineEnding);
    Put('  "kind": "pitchLog",' + LineEnding);
    Put('  "game": ' + JsonString(USWPVersionStr()) + ',' + LineEnding);
    Put('  "created": ' + JsonString(IsoTime(Created)) + ',' + LineEnding);
    Put('  "song": {' + LineEnding);
    Put('    "artist": ' + JsonString(fSong.Artist) + ',' + LineEnding);
    Put('    "title": ' + JsonString(fSong.Title) + ',' + LineEnding);
    Put('    "file": ' + JsonString(fSong.Path.Append(fSong.FileName).ToUTF8()) + ',' + LineEnding);
    Put('    "chartDigest": ' + JsonString(fChartDigest) + ',' + LineEnding);
    Put('    "md5": ' + JsonString(fSong.MD5) + ',' + LineEnding);
    Put('    "bpm": ' + Num(fSong.BPM, 4) + ',' + LineEnding);
    Put('    "gap": ' + Num(fSong.GAP, 2) + ',' + LineEnding);
    Put('    "duet": ' + JsonBool(fSong.isDuet) + ',' + LineEnding);
    // chart part (P1/P2) sung on each track
    if (not fSong.isDuet) then
      Put('    "trackParts": [1]' + LineEnding)
    else if (fPartsSwapped) then
      Put('    "trackParts": [2, 1]' + LineEnding)
    else
      Put('    "trackParts": [1, 2]' + LineEnding);
    Put('  },' + LineEnding);
    if (fFromVocals) then
      Put('  "source": "vocals",' + LineEnding)
    else
      Put('  "source": "microphone",' + LineEnding);
    // after a jump between lines, beats can be logged more than once
    Put('  "lineSeeks": ' + IntToStr(fSeekCount) + ',' + LineEnding);

    Put('  "players": [');
    for Index := 0 to High(Players) do
    begin
      if (Index > 0) then
        Put(',');
      Put(LineEnding + '    {"index": ' + IntToStr(Index) +
          ', "name": ' + JsonString(Players[Index].Name) +
          ', "level": ' + IntToStr(Players[Index].Level) +
          ', "toneRange": ' + IntToStr(Players[Index].ToneRange) +
          ', "forcedHits": ' + JsonBool(Players[Index].ForcedHits) + '}');
    end;
    Put(LineEnding + '  ],' + LineEnding);

    Put('  "markLines": ' + JsonBool(fMarkLines) + ',' + LineEnding);
    if (fMarksFile.IsSet) then
      Put('  "marksFile": ' + JsonString(fMarksFile.ToUTF8()) + ',' + LineEnding)
    else
      Put('  "marksFile": null,' + LineEnding);
    Put('  "marks": [');
    for Index := 0 to High(fMarks) do
    begin
      if (Index > 0) then
        Put(',');
      with fMarks[Index] do
      begin
        if (Action = fmaSaved) then
          Put(LineEnding + '    {"action": "saved"')
        else
          Put(LineEnding + '    {"action": "removed"');
        Put(', "time": ' + Num(Time, 3) +
            ', "beat": ' + IntToStr(Beat) +
            ', "track": ' + IntToStr(Track) +
            ', "part": ' + IntToStr(Part) +
            ', "lineNumber": ' + IntToStr(LineIndex + 1) +
            ', "line": ' + IntToStr(LineIndex) +
            ', "startBeat": ' + IntToStr(StartBeat) +
            ', "endBeat": ' + IntToStr(EndBeat) +
            ', "text": ' + JsonString(Text) +
            ', "categories": ' + JsonCategories(Categories) +
            ', "comment": ' + JsonString(Comment) + '}');
      end;
    end;
    Put(LineEnding + '  ],' + LineEnding);

    Put('  "pitchLog": ' + JsonBool(fPitchLog) + ',' + LineEnding);
    Put('  "toneAbsMidiOffset": 36,' + LineEnding);
    // the chart tool's convention: tone 0 = C3 = MIDI 48, which puts the
    // chart on the scale of the detected tones; the game itself only
    // compares the tone within the octave
    Put('  "chartToneMidiOffset": 48,' + LineEnding);
    Put('  "beatFields": ["beat", "player", "track", "toneAbs", "chartTone", "noteType", "hit"],' + LineEnding);
    Put('  "beats": [');
    for Index := 0 to fBeatCount - 1 do
    begin
      if (Index > 0) then
        Put(',');
      with fBeats[Index] do
      begin
        Put(LineEnding + '    [' + IntToStr(Beat) + ',' + IntToStr(Player) + ',' +
            IntToStr(Track) + ',' + IntToStr(ToneAbs) + ',');
        if (HasNote) then
          Put(IntToStr(ChartTone) + ',"' + NoteTypeName(NoteType) + '",')
        else
          Put('null,null,');
        if (Hit) then
          Put('1]')
        else
          Put('0]');
      end;
    end;
    Put(LineEnding + '  ]' + LineEnding);
    Put('}' + LineEnding);

    SetLength(Data, Buffer.Size);
    if (Buffer.Size > 0) then
      Move(Buffer.Memory^, Data[1], Buffer.Size);
  finally
    Buffer.Free;
  end;

  // the "feedback" folder next to the song file first, the one in the
  // user data folder if the song folder is not writable
  Written := false;
  for Attempt := 0 to 1 do
  begin
    if (Attempt = 0) then
      Folder := fSong.Path.Append(PITCH_LOG_FOLDER)
    else
      Folder := FeedbackPath;
    if (Folder = nil) or Folder.IsUnset then
      Continue;
    if (not Folder.IsDirectory) and (not Folder.CreateDirectory(true)) then
      Continue;

    FileName := Folder.Append(BaseName + '.json');
    Suffix := 1;
    while FileName.Exists do
    begin
      Inc(Suffix);
      FileName := Folder.Append(BaseName + '_' + IntToStr(Suffix) + '.json');
    end;
    if WriteFileSafely(FileName, Data) then
    begin
      Written := true;
      Break;
    end;
  end;

  if (Written) then
    Log.LogStatus('Sing feedback written to ' + FileName.ToNative, 'TSingFeedback.WritePitchLog')
  else
    Log.LogWarn('Could not write the sing feedback of ' + fSong.Path.Append(fSong.FileName).ToNative,
        'TSingFeedback.WritePitchLog');
end;

initialization

finalization
  FreeAndNil(singleton_SingFeedback);

end.
