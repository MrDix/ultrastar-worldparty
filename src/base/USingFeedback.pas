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
 * (lines marked as wrong) and the detected pitch of every beat, and writes
 * both into one JSON file per song in the feedback folder. Only pitch
 * numbers are stored, never audio.
 *}

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  SysUtils,
  UMusic,
  USong;

type
  TFeedbackMark = record
    Time:      real;    // song time in seconds when the key was pressed
    Beat:      integer; // beat when the key was pressed
    Track:     integer; // track (CP) of the marked line
    LineIndex: integer;
    StartBeat: integer; // start of the first note of the line
    EndBeat:   integer; // end of the last note of the line
    Text:      UTF8String;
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
      fMarks:       array of TFeedbackMark;
      fBeats:       array of TFeedbackBeat;
      fBeatCount:   integer;
      fVoicedCount: integer; // number of logged beats with a valid tone
      fSeekCount:   integer; // jumps to another line (line seek)

      procedure WriteFile(Song: TSong; const Players: array of TFeedbackPlayer);
    public
      { Starts recording a new song, reads the settings. PartsSwapped: the
        duet parts were swapped when the song was loaded. }
      procedure StartSong(FromVocals, PartsSwapped: boolean);
      { Drops everything recorded for the current song (song restarted). }
      procedure Clear();
      { Counts a jump to another line; the recorded data is kept. }
      procedure NoteSeek();
      { Marks a line as wrong. Returns false if the line is already marked or
        marking is switched off. }
      function MarkLine(Track, LineIndex, Beat: integer; Time: real; const Line: TLine): boolean;
      { Logs the detection of one beat of one player. Fragment is the chart
        note active on that beat or nil. }
      procedure LogBeat(Beat, Player, Track: integer; ToneValid: boolean;
          ToneAbs: integer; Fragment: PLineFragment; Hit: boolean);
      { Writes the file of the current song (if anything was recorded) and
        stops recording. Safe to call more than once. }
      procedure FinishSong(Song: TSong; const Players: array of TFeedbackPlayer);

      function MarkLinesEnabled(): boolean;
      function PitchLogEnabled(): boolean;

      property Recording: boolean read fRecording;
  end;

function SingFeedback(): TSingFeedback;

{ End beat (exclusive) of the line: the latest end of its notes, which may
  overlap. -1 for a line without notes. }
function LineEndBeat(const Line: TLine): integer;

implementation

uses
  Classes,
  UConfig,
  UIni,
  ULog,
  UPath,
  UPathUtils;

const
  FEEDBACK_SCHEMA = 1;
  INITIAL_BEAT_CAPACITY = 4096;
  MAX_NAME_LENGTH = 80;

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

{ TSingFeedback }

procedure TSingFeedback.StartSong(FromVocals, PartsSwapped: boolean);
begin
  Clear();
  fMarkLines := (Ini.FeedbackMarkLines = 1);
  fPitchLog := (Ini.FeedbackPitchLog = 1);
  fFromVocals := FromVocals;
  fPartsSwapped := PartsSwapped;
  fRecording := true;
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

procedure TSingFeedback.NoteSeek();
begin
  if (fRecording) then
    Inc(fSeekCount);
end;

function TSingFeedback.MarkLine(Track, LineIndex, Beat: integer; Time: real; const Line: TLine): boolean;
var
  Index: integer;
begin
  Result := false;
  if (not MarkLinesEnabled) or (Line.HighNote < 0) then
    Exit;

  for Index := 0 to High(fMarks) do
    if (fMarks[Index].Track = Track) and (fMarks[Index].LineIndex = LineIndex) then
      Exit;

  Index := Length(fMarks);
  SetLength(fMarks, Index + 1);
  fMarks[Index].Time := Time;
  fMarks[Index].Beat := Beat;
  fMarks[Index].Track := Track;
  fMarks[Index].LineIndex := LineIndex;
  fMarks[Index].StartBeat := Line.Note[0].Start;
  fMarks[Index].EndBeat := LineEndBeat(Line);
  fMarks[Index].Text := Line.Lyric;
  Result := true;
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
    // nothing sung and no line marked: no file
    if fRecording and (Song <> nil) and ((Length(fMarks) > 0) or (fVoicedCount > 0)) then
      WriteFile(Song, Players);
  except
    on E: Exception do
      Log.LogWarn('Could not write the sing feedback: ' + E.Message, 'TSingFeedback.FinishSong');
  end;
  // written once per song, a second call finds nothing to write
  Clear();
  fRecording := false;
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

procedure TSingFeedback.WriteFile(Song: TSong; const Players: array of TFeedbackPlayer);
var
  Buffer:     TMemoryStream;
  FileStream: TBinaryFileStream;
  TempName:   IPath;
  FileName:   IPath;
  BaseName:   UTF8String;
  FS:         TFormatSettings;
  Index:      integer;
  Suffix:     integer;
  Created:    TDateTime;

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
  if (FeedbackPath = nil) or FeedbackPath.IsUnset then
    Exit;
  if (not FeedbackPath.IsDirectory) and (not FeedbackPath.CreateDirectory(true)) then
  begin
    Log.LogWarn('Feedback directory "' + FeedbackPath.ToNative + '" not available', 'TSingFeedback.WriteFile');
    Exit;
  end;

  // locale independent numbers and ISO 8601 times
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.TimeSeparator := ':';
  FS.DateSeparator := '-';
  Created := Now();

  BaseName := FormatDateTime('yyyymmdd"_"hhnnss', Created, FS) + '_' +
      SanitizeFileName(Song.Artist + ' - ' + Song.Title);
  FileName := FeedbackPath.Append(BaseName + '.json');
  Suffix := 1;
  while FileName.Exists do
  begin
    Inc(Suffix);
    FileName := FeedbackPath.Append(BaseName + '_' + IntToStr(Suffix) + '.json');
  end;

  Buffer := TMemoryStream.Create();
  try
    Put('{' + LineEnding);
    Put('  "schema": ' + IntToStr(FEEDBACK_SCHEMA) + ',' + LineEnding);
    Put('  "game": ' + JsonString(USWPVersionStr()) + ',' + LineEnding);
    Put('  "created": ' + JsonString(FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Created, FS)) + ',' + LineEnding);
    Put('  "song": {' + LineEnding);
    Put('    "artist": ' + JsonString(Song.Artist) + ',' + LineEnding);
    Put('    "title": ' + JsonString(Song.Title) + ',' + LineEnding);
    Put('    "file": ' + JsonString(Song.Path.Append(Song.FileName).ToUTF8()) + ',' + LineEnding);
    Put('    "md5": ' + JsonString(Song.MD5) + ',' + LineEnding);
    Put('    "bpm": ' + Num(Song.BPM, 4) + ',' + LineEnding);
    Put('    "gap": ' + Num(Song.GAP, 2) + ',' + LineEnding);
    Put('    "duet": ' + JsonBool(Song.isDuet) + ',' + LineEnding);
    // chart part (P1/P2) sung on each track
    if (not Song.isDuet) then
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
    Put('  "marks": [');
    for Index := 0 to High(fMarks) do
    begin
      if (Index > 0) then
        Put(',');
      with fMarks[Index] do
        Put(LineEnding + '    {"time": ' + Num(Time, 3) +
            ', "beat": ' + IntToStr(Beat) +
            ', "track": ' + IntToStr(Track) +
            ', "line": ' + IntToStr(LineIndex) +
            ', "startBeat": ' + IntToStr(StartBeat) +
            ', "endBeat": ' + IntToStr(EndBeat) +
            ', "text": ' + JsonString(Text) + '}');
    end;
    Put(LineEnding + '  ],' + LineEnding);

    Put('  "pitchLog": ' + JsonBool(fPitchLog) + ',' + LineEnding);
    Put('  "toneAbsMidiOffset": 36,' + LineEnding);
    Put('  "chartToneMidiOffset": 60,' + LineEnding);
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

    // write a temporary file and rename it, so no half written .json
    // file is left behind
    TempName := FeedbackPath.Append(BaseName + '.json.tmp');
    try
      FileStream := TBinaryFileStream.Create(TempName, fmCreate);
      try
        Buffer.Position := 0;
        FileStream.CopyFrom(Buffer, Buffer.Size);
      finally
        FileStream.Free;
      end;
      if (not TempName.Rename(FileName)) then
        raise EInOutError.Create('Could not rename ' + TempName.ToNative + ' to ' + FileName.ToNative);
    except
      if (TempName.Exists) then
        TempName.DeleteFile();
      raise;
    end;
  finally
    Buffer.Free;
  end;

  Log.LogStatus('Sing feedback written to ' + FileName.ToNative, 'TSingFeedback.WriteFile');
end;

initialization

finalization
  FreeAndNil(singleton_SingFeedback);

end.
