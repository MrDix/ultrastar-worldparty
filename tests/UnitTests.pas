{* UltraStar WorldParty - Karaoke Game
 *
 * UltraStar WorldParty is the legal property of its developers, whose names
 * are too numerous to list here. Please refer to the COPYRIGHT.txt file
 * distributed with this source distribution.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 *}

program UnitTests;

{* Tests of the platform dependent code that work without window and sound.
 * Built and started by "make check" (see src/Makefile.in). *}

{$MODE OBJFPC}{$H+}
{$CODEPAGE UTF8}

{$I switches.inc}

uses
  {$IFDEF UNIX}
  cthreads,
  cwstring,
  BaseUnix,
  {$ENDIF}
  Classes,
  ctypes,
  IniFiles,
  Math,
  SDL2,
  SysUtils,
  opencv_core,
  opencv_highgui,
  opencv_imgproc,
  opencv_types,
  UAvatarFiles,
  UCommandLine,
  UCommon,
  UFilesystem,
  UImage,
  UIni,
  ULog,
  UMusic,
  UPath,
  UPathUtils,
  UPlatform,
  URecord,
  USingFeedback,
  USong,
  UUnicodeUtils,
  {$IFDEF UseBASS}
  UAudioInput_Bass,
  UAudioPlayback_Bass,
  {$ENDIF}
  // like in the game: used if BASS cannot open the sound device
  UAudioInput_SDL,
  UAudioPlayback_SDL,
  UAudioDecoder_FFmpeg;

var
  Failures: integer = 0;
  TestDir: string;

procedure Check(Condition: boolean; const Name: string);
begin
  if Condition then
    WriteLn('ok      ', Name)
  else
  begin
    WriteLn('FAILED  ', Name);
    Inc(Failures);
  end;
end;

procedure CheckEquals(const Expected, Actual, Name: string);
begin
  Check(Expected = Actual, Name);
  if Expected <> Actual then
    WriteLn('          expected "', Expected, '" but got "', Actual, '"');
end;

procedure WriteFile(const Name, Content: string);
var
  Stream: TFileStream;
begin
  ForceDirectories(ExtractFilePath(TestDir + Name));
  Stream := TFileStream.Create(TestDir + Name, fmCreate);
  try
    if Content <> '' then
      Stream.WriteBuffer(Content[1], Length(Content));
  finally
    Stream.Free;
  end;
end;

procedure TestPaths;
var
  Same: boolean;
  Found: IPath;
begin
  WriteFile('Folder/File.txt', 'x');
  Check(Path(TestDir + 'Folder').Exists(), 'a folder exists');
  Check(Path(TestDir + 'Folder').IsDirectory(), 'a folder is a folder');
  Check(not Path(TestDir + 'Folder').IsFile(), 'a folder is no file');
  Check(Path(TestDir + 'Folder/File.txt').IsFile(), 'a file is a file');
  Check(not Path(TestDir + 'Folder/File.txt').IsDirectory(), 'a file is no folder');
  Check(not Path(TestDir + 'missing').Exists(), 'a missing file does not exist');

  Check(Path('/a/b/').Equals(Path('/a/b')), 'the last delimiter is ignored');
  Check(Path('/a/B').Equals(Path('/a/b'), true), 'names that differ in case are equal on request');
  {$IFDEF UNIX} // ASCII only on Windows
  Check(Path(TestDir + #$C3#$84).Equals(Path(TestDir + #$C3#$A4), true), 'also with umlauts');
  {$ENDIF}
  Check(Path('/a/B').Equals(Path('/a/b')) <> FileSystem.IsCaseSensitive(), 'the file system decides by default');
  Check(not Path('/a/b').Equals(Path('/a/c'), true), 'different names are different');

  // on macOS it depends on the volume whether these are two folders
  WriteFile('Case/Pop/File.txt', 'x');
  ForceDirectories(TestDir + 'Case/pop');
  Same := Path(TestDir + 'Case/pop/File.txt').Exists();
  Check(Path(TestDir + 'Case/Pop').Equals(Path(TestDir + 'Case/pop/')) = Same,
        'folders are equal only if the volume ignores the case');
  Check(Path(TestDir + 'Case/pop/Sub').IsChildOf(Path(TestDir + 'Case/Pop'), false) = Same,
        'the same for their sub-folders');
  Check(Path(TestDir + 'Case/Pop/Sub').IsChildOf(Path(TestDir + 'Case/Pop'), false), 'a sub-folder is a child');
  Check(not Path(TestDir + 'Case/Pop2/Sub').IsChildOf(Path(TestDir + 'Case/Pop'), false), 'a similar name is no child');
  {$IFDEF UNIX}
  if fpSymlink(PAnsiChar(TestDir + 'Case/Pop'), PAnsiChar(TestDir + 'Case/POP')) = 0 then
    Check(Path(TestDir + 'Case/POP').Equals(Path(TestDir + 'Case/Pop')), 'two names of the same folder are equal');

  Check(not Path('/').Equals(PATH_NONE), 'the root folder is a path');
  Check(Path('/').Equals(Path('/')), 'the root folder is equal to itself');
  CheckEquals('/', Path('/').RemovePathDelim().ToUTF8(), 'the root folder keeps its delimiter');
  CheckEquals('/', Path('/a/').GetParent().ToUTF8(), 'the root folder is a parent');
  Check(Path('/').GetParent().IsUnset(), 'the root folder has no parent');
  Check(Path('/a').IsChildOf(Path('/'), false), 'all folders are children of the root folder');
  {$ENDIF}

  WriteFile(#$C3#$84'ffin/Na'#$C3#$AF've.txt', 'x');
  Check(Path(TestDir + #$C3#$84'ffin/Na'#$C3#$AF've.txt').IsFile(), 'non-ASCII names');
  Found := Path(TestDir + #$C3#$A4'FFIN/NA'#$C3#$8F'VE.TXT').AdjustCase(true);
  Check(Found.IsFile(), 'a file is found if the case of its name differs');
  // a name that is valid already is not changed (volumes that ignore the case)
  if FileSystem.IsCaseSensitive() and not Same then
    CheckEquals(TestDir + #$C3#$84'ffin/Na'#$C3#$AF've.txt', Found.ToUTF8(), 'the name on the disk is found');
end;

function LoadSong(const Name: string): TSong;
begin
  Result := TSong.Create(Path(TestDir + Name));
  if not Result.Analyse() then
    FreeAndNil(Result);
end;

const
  SONG_NOTES =
    '#BPM:300'#10'#GAP:1000'#10 +
    ': 0 4 0 la'#10': 4 4 2  la'#10'- 10'#10'* 12 4 4 la'#10'E'#10;

procedure TestSongs;
var
  Song, Other: TSong;
begin
  WriteFile('Songs/A/Tone.mp3', 'x');
  WriteFile('Songs/A/Media/Clip.mp4', 'x');
  WriteFile('Songs/A/Cover [CO].jpg', 'x');
  WriteFile('Songs/A/song.txt',
    '#TITLE:Tone'#10'#ARTIST:Test'#10'#MP3:TONE.MP3'#10'#COVER:cover [co].JPG'#10 +
    '#VIDEO:media\clip.MP4'#10 + SONG_NOTES);
  Song := LoadSong('Songs/A/song.txt');
  Check(Song <> nil, 'a song with file names in the wrong case is loaded');
  if Song <> nil then
  begin
    Check(Song.Path.Append(Song.Mp3).IsFile(), 'its audio file is found');
    Check(Song.Path.Append(Song.Cover).IsFile(), 'its cover is found');
    Check(Song.Path.Append(Song.Video).IsFile(), 'its video in a sub-folder is found');
    // MD5 of all lines after the header without line breaks
    CheckEquals('ec3da310684305d623b55b9dcae2a934', Song.MD5, 'the digest is the same on all systems');
  end;

  // Windows line breaks and an old encoding
  WriteFile('Songs/B/T'#$C3#$B6'ne.mp3', 'x');
  WriteFile('Songs/B/song.txt', StringReplace(
    '#ENCODING:CP1252'#10'#TITLE:T'#$F6'ne'#10'#ARTIST:Test'#10'#MP3:T'#$F6'ne.mp3'#10 +
    SONG_NOTES, #10, #13#10, [rfReplaceAll]));
  Other := LoadSong('Songs/B/song.txt');
  Check(Other <> nil, 'a song in an old encoding is loaded');
  if Other <> nil then
  begin
    CheckEquals('T'#$C3#$B6'ne', Other.Title, 'its title is converted');
    if Song <> nil then
      CheckEquals(Song.MD5, Other.MD5, 'the line breaks do not matter for the digest');
  end;
  Song.Free;
  Other.Free;

  WriteFile('Songs/C/song.txt', '#TITLE:Tone'#10'#ARTIST:Test'#10'#MP3:none.mp3'#10 + SONG_NOTES);
  Song := LoadSong('Songs/C/song.txt');
  Check(Song = nil, 'a song without audio file is rejected');
  Song.Free;
end;

procedure TestCharacters;
var
  Text: UTF8String;
begin
  Text := UTF8Encode(WideString(WideChar($E4)) + 'b');
  Check(IsAlphaChar(UCS4Char($E4)), 'an umlaut is a letter');
  Check(IsAlphaChar(UCS4Char($416)), 'a Cyrillic letter is a letter');
  Check(not IsAlphaChar(UCS4Char(Ord('1'))), 'a digit is no letter');
  CheckEquals(#$C3#$84'B', UTF8UpperCase(Text), 'upper case of umlauts');
end;

const
  RATE = 44100;
  TONE_LENGTH = RATE div 4;


// decodes a file with all tones and runs the pitch detection on it
procedure TestPitchDetection;
var
  Wave: TMemoryStream;
  Buffer: TCaptureBuffer;
  Tone, I: integer;
  Phase: double;
  Correct: integer;

  procedure Tag(const Name: string);
  begin
    Wave.WriteBuffer(Name[1], Length(Name));
  end;

begin
  Wave := TMemoryStream.Create;
  Buffer := TCaptureBuffer.Create;
  try
    Tag('RIFF');
    Wave.WriteDWord(36 + NumHalftones * TONE_LENGTH * 2);
    Tag('WAVEfmt ');
    Wave.WriteDWord(16);
    Wave.WriteWord(1); // PCM
    Wave.WriteWord(1); // mono
    Wave.WriteDWord(RATE);
    Wave.WriteDWord(RATE * 2);
    Wave.WriteWord(2);
    Wave.WriteWord(16);
    Tag('data');
    Wave.WriteDWord(NumHalftones * TONE_LENGTH * 2);
    Phase := 0;
    for Tone := 0 to NumHalftones - 1 do
      for I := 1 to TONE_LENGTH do
      begin
        Phase := Phase + 2 * Pi * BaseToneFreq * Power(2, Tone / 12) / RATE;
        // some overtones like a voice
        Wave.WriteWord(word(smallint(Round(9000 * Sin(Phase) + 6000 * Sin(2 * Phase) + 4000 * Sin(3 * Phase)))));
      end;
    Wave.SaveToFile(TestDir + 'tones.wav');

    Check(VocalsInput.Open(Path(TestDir + 'tones.wav')), 'an audio file is decoded');
    Correct := 0;
    for Tone := 0 to NumHalftones - 1 do
    begin
      VocalsInput.FillBuffer(Buffer, (Tone + 0.8) * TONE_LENGTH / RATE);
      Buffer.AnalyzeBuffer;
      if Buffer.ToneAbs = Tone then
        Inc(Correct)
      else
        WriteLn('        tone ', Tone, ' detected as ', Buffer.ToneAbs);
    end;
    CheckEquals(IntToStr(NumHalftones), IntToStr(Correct), 'all tones are detected');
    VocalsInput.FillBuffer(Buffer, 1000);
    Buffer.AnalyzeBuffer;
    Check(not Buffer.ToneValid, 'silence is no tone');
    VocalsInput.Close;
  finally
    Buffer.Free;
    Wave.Free;
  end;
end;

// mixing to stereo is requested from the decoder, the number of channels has
// to be known before the first frame
procedure TestSurroundSound;
const
  MaxWait = 5000; // ms without new data
var
  Buffer: TCaptureBuffer;
  FileName: IPath;
  Stream: TAudioDecodeStream;
  Data: array[0..8191] of byte;
  Size, Count, I: integer;
  LastData: QWord;
begin
  FileName := Path(ExtractFilePath(ParamStr(0)) + 'surround.ac3');
  Stream := nil;
  for I := 0 to AudioDecoders.Count - 1 do
    if Stream = nil then
      Stream := IAudioDecoder(AudioDecoders[I]).Open(FileName);
  Check(Stream <> nil, 'surround sound: opened');
  if Stream = nil then
    Exit;
  CheckEquals('2', IntToStr(Stream.GetAudioFormatInfo.Channels), 'surround sound: mixed to stereo');
  Size := 0;
  LastData := GetTickCount64;
  repeat
    Count := Stream.ReadData(@Data[0], SizeOf(Data));
    Inc(Size, Max(Count, 0));
    if Count > 0 then
      LastData := GetTickCount64
    else
      Sleep(1);
  until (Count < 0) or Stream.EOF or Stream.Error or
        (GetTickCount64 - LastData > MaxWait);
  // half a second, the last frame is filled up
  Check(InRange(Size / Stream.GetAudioFormatInfo.BytesPerSec, 0.49, 0.56),
        'surround sound: length (' + IntToStr(Size) + ' bytes)');
  Stream.Free;

  Check(VocalsInput.Open(FileName), 'surround sound: decoded');
  Buffer := TCaptureBuffer.Create;
  VocalsInput.FillBuffer(Buffer, 0.25);
  Buffer.AnalyzeBuffer;
  CheckEquals('33', IntToStr(Buffer.ToneAbs), 'surround sound: tone');
  Buffer.Free;
  VocalsInput.Close;
end;

// The samples of the file are numbered (0, 1, 2...), 8000 in a second. It has
// one index entry only, so after a seek many packets have to be dropped.
procedure TestSeek;
const
  MaxWait = 5000; // ms without new data
  Targets: array[0..6] of double = (1.3, 2.75, 0.05, 1.0, 0.3, 0, 2.0);
var
  Stream: TAudioDecodeStream;
  Data: array[0..63] of smallint; // less than a packet (320)
  Count, Total, First, I, Target: integer;
  LastData: QWord;
  Position, Delay: double;
begin
  Stream := nil;
  for I := 0 to AudioDecoders.Count - 1 do
    if Stream = nil then
      Stream := IAudioDecoder(AudioDecoders[I]).Open(Path(ExtractFilePath(ParamStr(0)) + 'ramp.nut'));
  Check(Stream <> nil, 'seek: opened');
  if Stream = nil then
    Exit;
  for Target := 0 to High(Targets) do
  begin
    Stream.Position := Targets[Target];
    First := -1;
    Delay := 0;
    Total := 0;
    LastData := GetTickCount64;
    repeat
      Count := Stream.ReadData(@Data[0], SizeOf(Data)) div SizeOf(Data[0]);
      if Count > 0 then
      begin
        LastData := GetTickCount64;
        if Total = 0 then
          First := Data[0];
        // the position is the one after the samples that were read
        Position := (Data[Count - 1] + 1) / 8000;
        if Abs(Position - Stream.Position) > Abs(Delay) then
          Delay := Position - Stream.Position;
        Inc(Total, Count);
      end
      else
        Sleep(1);
    until (Count < 0) or (Total >= 1600) or Stream.EOF or Stream.Error or
          (GetTickCount64 - LastData > MaxWait);
    {$IFDEF UNIX} // the version for Windows starts at the packet before
    Check(Abs(First - Targets[Target] * 8000) <= 1,
          Format('seek: %.2f s, starts there (%.4f)', [Targets[Target], First / 8000]));
    {$ENDIF}
    Check((Abs(Delay) < 0.0002) and (Total >= 1600),
          Format('seek: %.2f s, the clock is right (%.4f)', [Targets[Target], Delay]));
  end;
  Stream.Free;
end;

{ the thread of a library, like the one that calls the audio callback }
function FloatingPointThread(Data: pointer): integer; cdecl;
var
  Zero, Big: double;
  Text: string;
  Buffer: pointer;
begin
  Result := 0;
  try
    // the first use of a thread variable initializes the thread for Pascal
    Text := IntToStr(PtrUInt(Data));
    Buffer := GetMem(Length(Text));
    FreeMem(Buffer);
    Zero := Length(Text) - Length(Text);
    Big := 1e300 + Zero;
    if IsInfinite(1 / Zero) and IsNan(Zero / Zero) and
       IsInfinite(Big * Big) then
      Result := 1;
    if GetExceptionMask = [exInvalidOp, exDenormalized, exZeroDivide,
       exOverflow, exUnderflow, exPrecision] then
      Inc(Result, 2);
  except
    Result := -1;
  end;
end;

function PascalFloatingPointThread(Data: pointer): PtrInt;
begin
  PInteger(Data)^ := FloatingPointThread(Data);
  Result := 0;
end;

{ no floating point exceptions, the C libraries do not expect them }
procedure TestFloatingPoint;
var
  Code: cint;
begin
  Check(FloatingPointThread(nil) = 3, 'floating point: main thread');
  Code := 0;
  SDL_WaitThread(SDL_CreateThread(@FloatingPointThread, nil, nil), @Code);
  Check(Code = 3, 'floating point: thread of a library (' + IntToStr(Code) + ')');
  Code := 0;
  WaitForThreadTerminate(BeginThread(@PascalFloatingPointThread, @Code), 10000);
  Check(Code = 3, 'floating point: Pascal thread (' + IntToStr(Code) + ')');
end;

procedure TestMarksLock;
var
  Folder: string;
  LockFile: IPath;
  First, Second: TMarksLock;
begin
  Folder := TestDir + 'lock' + PathDelim;
  ForceDirectories(Folder);
  LockFile := Path(Folder + 'marks.lock');
  Check(AcquireMarksLock(LockFile, First) = mlrLocked, 'lock: new file');
  Check(AcquireMarksLock(LockFile, Second) = mlrBusy, 'lock: held by another writer');
  ReleaseMarksLock(First);
  Check(AcquireMarksLock(LockFile, First) = mlrLocked, 'lock: free again');
  ReleaseMarksLock(First);
  Check(AcquireMarksLock(Path(Folder + 'none' + PathDelim + 'marks.lock'), First) = mlrUnavailable,
        'lock: no folder');
  {$IFDEF UNIX}
  // a network file system does not lock a file that is opened read-only
  Check(FlockErrorResult(ESysEBADF, true) = mlrBusy, 'lock: refused for a read-only file');
  Check(FlockErrorResult(ESysENOLCK, true) = mlrBusy, 'lock: no locks, but read-only');
  Check(FlockErrorResult(ESysENOLCK, false) = mlrLocked, 'lock: file system without locks');
  Check(FlockErrorResult(ESysEWOULDBLOCK, false) = mlrBusy, 'lock: held');
  Check(FlockErrorResult(ESysEIO, false) = mlrBusy, 'lock: other errors');
  // the administrator may write to everything, there these always pass
  LockFile := Path(Folder + 'readonly.lock');
  FileClose(FileCreate(Folder + 'readonly.lock'));
  fpChmod(Folder + 'readonly.lock', $124 {octal 444});
  Check(AcquireMarksLock(LockFile, First) = mlrLocked, 'lock: read-only file');
  Check(AcquireMarksLock(LockFile, Second) = mlrBusy, 'lock: read-only file held by another writer');
  ReleaseMarksLock(First);
  if fpGetUID() <> 0 then
  begin
    fpChmod(Folder + 'readonly.lock', 0);
    Check(AcquireMarksLock(LockFile, First) = mlrBusy, 'lock: file without permissions');
    fpChmod(Folder, 0);
    Check(AcquireMarksLock(LockFile, First) = mlrUnavailable, 'lock: folder without permissions');
    fpChmod(Folder, $16D {octal 555});
    Check(AcquireMarksLock(Path(Folder + 'new.lock'), First) = mlrUnavailable, 'lock: read-only folder');
    fpChmod(Folder, $1ED {octal 755});
  end
  else
    WriteLn('skipped lock: files and folders without permissions (started as root)');
  {$ENDIF}
end;

{ a picture with vertical stripes of the given colors }
procedure WritePicture(const Name: string; Width, Height: integer; const Colors: array of cardinal);
var
  Image: PSDL_Surface;
  Part: TSDL_Rect;
  I: integer;
begin
  ForceDirectories(ExtractFilePath(TestDir + Name));
  Image := SDL_CreateRGBSurface(0, Width, Height, 24, $0000FF, $00FF00, $FF0000, 0);
  for I := 0 to High(Colors) do
  begin
    Part.x := Width * I div Length(Colors);
    Part.y := 0;
    Part.w := Width * (I + 1) div Length(Colors) - Part.x;
    Part.h := Height;
    SDL_FillRect(Image, @Part, SDL_MapRGB(Image^.format,
      Colors[I] shr 16, (Colors[I] shr 8) and $FF, Colors[I] and $FF));
  end;
  Check(WriteJPGImage(Path(TestDir + Name), Image, 95), 'the picture ' + Name + ' is written');
  SDL_FreeSurface(Image);
end;

function ReadFile(const Name: string): string;
var
  Stream: TFileStream;
begin
  Result := '';
  Stream := TFileStream.Create(TestDir + Name, fmOpenRead);
  try
    SetLength(Result, Stream.Size);
    Stream.ReadBuffer(Result[1], Length(Result));
  finally
    Stream.Free;
  end;
end;

{ JPEG has no exact colors }
function HasColor(Image: PSDL_Surface; X, Y: integer; Color: cardinal): boolean;
var
  Pixel: PByte;
begin
  Pixel := PByte(Image^.pixels) + Y * Image^.pitch + X * 4;
  Result := (Abs(Pixel[0] - integer(Color shr 16)) < 24) and
            (Abs(Pixel[1] - integer((Color shr 8) and $FF)) < 24) and
            (Abs(Pixel[2] - integer(Color and $FF)) < 24) and (Pixel[3] = 255);
end;

procedure TestAvatarFiles;
const
  RED = $E00000;
  GREEN = $00C000;
  BLUE = $0000E0;
  // orientation 6: has to be turned by 90 degrees clockwise
  EXIF = #$FF#$E1#0#34'Exif'#0#0'MM'#0'*'#0#0#0#8#0#1#1#$12#0#3#0#0#0#1#0#6#0#0#0#0#0#0;
  // size of a PNG file
  HUGE_PNG = #$89'PNG'#13#10#26#10#0#0#0#13'IHDR'#0#1#0#0#0#1#0#0#8#2#0#0#0;
  SMALL_PNG = #$89'PNG'#13#10#26#10#0#0#0#13'IHDR'#0#0#0#8#0#0#0#8#8#2#0#0#0;
var
  Files: TAvatarFiles;
  Image, Framed: PSDL_Surface;
  Picture, Replaced: string;
  I, Entries, Target, Count, Number: integer;
  Good: boolean;
  Seen: array[1..3] of boolean;
  Saved, Kept, Chosen, Moved: TAvatarFile;

  { what a profile save without choosing a picture would write }
  function IsKept(): boolean;
  var
    Number: integer;
    Shown: TAvatarFile;
  begin
    Number := FindAvatar(Files, Saved.Name, Saved.MD5, Saved.Shared);
    Shown := Default(TAvatarFile);
    if Number > 0 then
      Shown := Files[Number - 1];
    Kept := AvatarToSave(Saved, Shown, false);
    Result := (Kept.Name = Saved.Name) and (Kept.MD5 = Saved.MD5) and (Kept.Shared = Saved.Shared);
  end;

  function IsShown(Number: integer): boolean;
  begin
    Result := FindAvatar(Files, Saved.Name, Saved.MD5, Saved.Shared) = Number;
  end;

  function Find(): TAvatarFiles;
  begin
    Result := FindAvatarFiles([Path(TestDir + 'User'), Path(TestDir + 'Game')]);
  end;

begin
  // no own pictures: always the logo
  Files := FindAvatarFiles([Path(TestDir + 'missing'), PATH_NONE]);
  Check(Length(Files) = 0, 'avatars: missing folders are no error');
  Check(FindAvatar(Files, '', '') = 0, 'avatars: the logo is the default');
  Check(FindAvatar(Files, 'a.jpg', '0123') = 0, 'avatars: the logo replaces a missing picture');
  Check(RandomAvatar(0, 0) = 0, 'avatars: no random picture without pictures');

  WritePicture('User/b.jpg', 300, 100, [RED, GREEN, BLUE]);
  Files := Find();
  Check(Length(Files) = 1, 'avatars: one picture is found');
  Check(FindAvatar(Files, '', '') = 0, 'avatars: a picture is never assigned automatically');
  Check((RandomAvatar(1, 0) = 1) and (RandomAvatar(1, 1) = 1), 'avatars: the only picture is the random one');

  WritePicture('User/A'#$C3#$A4'.JPG', 100, 100, [BLUE]);
  WritePicture('Game/c.jpeg', 100, 100, [GREEN]);
  // the same file in both folders, and another picture with the same name
  WriteFile('Game/b.jpg', ReadFile('User/b.jpg'));
  WriteFile('User/text.jpg', 'no picture');
  WriteFile('User/empty.png', '');
  WriteFile('User/huge.png', HUGE_PNG);
  WriteFile('User/notes.txt', 'x');
  ForceDirectories(TestDir + 'User/folder.jpg');
  Files := Find();
  Check(Length(Files) = 3, 'avatars: only usable pictures are found, each one once');
  if Length(Files) <> 3 then
    Exit;
  CheckEquals('A'#$C3#$A4'.JPG', Files[0].Name, 'avatars: sorted by name, extension in any case');
  CheckEquals('b.jpg', Files[1].Name, 'avatars: second picture');
  CheckEquals('c.jpeg', Files[2].Name, 'avatars: the folder of the game comes last');
  Check(Length(FindAvatarFiles([Path(TestDir + 'User'), Path(TestDir + 'User/')])) = 2,
        'avatars: the same folder is read once');

  // the saved picture
  Check(FindAvatar(Files, '', '') = 0, 'avatars: the logo stays the logo');
  Check(FindAvatar(Files, 'b.jpg', Files[1].MD5) = 2, 'avatars: a picture is found');
  Check(FindAvatar(Files, '', Files[1].MD5) = 2, 'avatars: also with the settings of an older version');
  Check(FindAvatar(Files, 'old.jpg', Files[1].MD5) = 2, 'avatars: also with another name');
  Check(FindAvatar(Files, 'b.jpg', '0123') = 2, 'avatars: also with another content');
  Check(FindAvatar(Files, 'B.JPG', '0123') = 2, 'avatars: also with another case');
  Check(FindAvatar(Files, 'gone.jpg', '0123') = 0, 'avatars: the logo replaces a deleted picture');
  WritePicture('Game/b.jpg', 100, 100, [RED]);
  Files := Find();
  Check((Length(Files) = 4) and (FindAvatar(Files, 'b.jpg', Files[2].MD5) = 3),
        'avatars: two pictures with the same name');
  Check(not Files[1].Shared and Files[2].Shared, 'avatars: the folder of the picture is known');
  Check((FindAvatar(Files, 'b.jpg', '0123') = 2) and (FindAvatar(Files, 'b.jpg', '0123', true) = 3) and
        (FindAvatar(Files, 'c.jpeg', '0123') = 0) and (FindAvatar(Files, 'C.jpeg', '0123', true) = 4) and
        (FindAvatar(Files, 'A'#$C3#$A4'.JPG', '0123', true) = 0),
        'avatars: only a picture in the same folder replaces another one');
  // the saved picture of the game was renamed, another one of the user has its old name
  Replaced := Files[2].MD5;
  WriteFile('Game/renamed.jpg', ReadFile('Game/b.jpg'));
  DeleteFile(TestDir + 'Game/b.jpg');
  Files := Find();
  Check((Length(Files) = 4) and (FindAvatar(Files, 'b.jpg', Replaced, true) = 4),
        'avatars: the same picture with another name comes before another one with the same name');

  // The player has chosen the picture of the game. Later the user gets the same
  // file, then both change, or the picture of the game is missing for a while
  WritePicture('Game/both.jpg', 100, 100, [GREEN, RED]);
  Files := Find();
  Saved := Files[2];
  Chosen := Saved;
  Check((Saved.Name = 'both.jpg') and Saved.Shared and not Saved.AlsoShared and IsShown(3),
        'avatars: a picture of the game is chosen');
  Picture := ReadFile('Game/both.jpg');
  WriteFile('User/both.jpg', Picture);
  Files := Find();
  Check((Length(Files) = 5) and (Files[2].Name = 'both.jpg') and not Files[2].Shared and Files[2].AlsoShared and
        IsShown(3) and IsKept(), 'avatars: the same file of the user is shown once and changes nothing');
  Kept := AvatarToSave(Saved, Files[2], true);
  Check(Kept.Shared, 'avatars: also if the player selects the same picture again');
  Kept := AvatarToSave(Files[2], Files[2], true);
  Check(not Kept.Shared, 'avatars: the same for the one of the user');
  WritePicture('User/both.jpg', 100, 100, [RED]);
  WritePicture('Game/both.jpg', 100, 100, [BLUE, RED]);
  Files := Find();
  Check((Length(Files) = 6) and IsShown(4) and Files[3].Shared and
        (Files[3].Name = 'both.jpg') and IsKept(), 'avatars: then both change, the one of the game is used');
  WriteFile('User/both.jpg', ReadFile('Game/both.jpg'));
  Files := Find();
  Check((Length(Files) = 5) and IsShown(3) and IsKept(), 'avatars: both change to the same picture');
  // the picture is moved to the other folder, then renamed, then replaced
  Moved := Saved;
  DeleteFile(TestDir + 'Game/both.jpg');
  WriteFile('User/both.jpg', Picture);
  Files := Find();
  Number := FindAvatar(Files, Moved.Name, Moved.MD5, Moved.Shared);
  Moved := AvatarToSave(Moved, Files[Number - 1], false);
  Check((Moved.Name = 'both.jpg') and not Moved.Shared and (Moved.MD5 = Saved.MD5),
        'avatars: the folder of a moved picture is saved');
  WriteFile('User/new.jpg', Picture);
  DeleteFile(TestDir + 'User/both.jpg');
  Files := Find();
  Number := FindAvatar(Files, Moved.Name, Moved.MD5, Moved.Shared);
  Moved := AvatarToSave(Moved, Files[Number - 1], false);
  Check((Moved.Name = 'new.jpg') and (Moved.MD5 = Saved.MD5), 'avatars: the name of a renamed picture is saved');
  WritePicture('User/new.jpg', 100, 100, [RED, BLUE]);
  Files := Find();
  Number := FindAvatar(Files, Moved.Name, Moved.MD5, Moved.Shared);
  Check((Number > 0) and (Files[Number - 1].Name = 'new.jpg'), 'avatars: so it can be replaced after that');
  Kept := AvatarToSave(Moved, Files[Number - 1], false);
  Check((Kept.Name = 'new.jpg') and (Kept.MD5 = Moved.MD5), 'avatars: another content is not saved as the choice');
  DeleteFile(TestDir + 'User/new.jpg');
  Files := Find();
  Check(FindAvatar(Files, Moved.Name, Moved.MD5, Moved.Shared) = 0, 'avatars: the renamed picture is missing');
  Kept := AvatarToSave(Moved, Default(TAvatarFile), false);
  Check((Kept.Name = 'new.jpg') and (Kept.MD5 = Moved.MD5), 'avatars: then it stays the choice');

  // an older version has saved only the MD5
  Kept := Default(TAvatarFile);
  Kept.MD5 := Saved.MD5;
  Saved := Kept;
  Check(IsShown(0) and IsKept() and (Kept.MD5 <> ''), 'avatars: a missing choice of an older version is kept');
  WriteFile('Game/old.jpg', Picture);
  Files := Find();
  Number := FindAvatar(Files, '', Saved.MD5);
  Check(Number > 0, 'avatars: the choice of an older version is found');
  Kept := AvatarToSave(Saved, Files[Number - 1], false);
  Check((Kept.Name = 'old.jpg') and Kept.Shared and (Kept.MD5 = Saved.MD5),
        'avatars: it gets the name and the folder with the next save');
  WritePicture('Game/old.jpg', 100, 100, [BLUE]);
  Files := Find();
  Number := FindAvatar(Files, Kept.Name, Kept.MD5, Kept.Shared);
  Check((Number > 0) and (Files[Number - 1].Name = 'old.jpg'), 'avatars: so the picture can be replaced');
  Saved := Default(TAvatarFile);
  Kept := AvatarToSave(Saved, Saved, false);
  Check((Kept.Name = '') and (Kept.MD5 = ''), 'avatars: the logo stays the logo');
  DeleteFile(TestDir + 'Game/old.jpg');
  Files := Find();
  Saved := Chosen;
  DeleteFile(TestDir + 'Game/both.jpg');
  WritePicture('User/both.jpg', 100, 100, [RED]);
  Files := Find();
  Check((Length(Files) = 5) and IsShown(0) and IsKept(),
        'avatars: another picture with the same name in the other folder is not used');
  Kept := AvatarToSave(Saved, Default(TAvatarFile), true);
  Check((Kept.Name = '') and (Kept.MD5 = '') and not Kept.Shared, 'avatars: but the logo can be chosen');
  Kept := AvatarToSave(Saved, Files[2], true);
  Check((Kept.MD5 = Files[2].MD5) and not Kept.Shared, 'avatars: or the other picture');
  WriteFile('Game/both.jpg', Picture);
  Files := Find();
  Check((Length(Files) = 6) and IsShown(4) and (Files[3].MD5 = Saved.MD5), 'avatars: the picture is back with its file');
  DeleteFile(TestDir + 'Game/both.jpg');
  DeleteFile(TestDir + 'User/both.jpg');
  // one folder for both: the saved folder does not matter
  Files := FindAvatarFiles([Path(TestDir + 'User'), Path(TestDir + 'User')]);
  Check((FindAvatar(Files, 'b.jpg', '0123', true) = 2) and (FindAvatar(Files, 'b.jpg', '0123') = 2),
        'avatars: portable, a replaced picture is found');

  FillChar(Seen, SizeOf(Seen), 0);
  Good := true;
  for I := 1 to 500 do
  begin
    Target := RandomAvatar(3, 2);
    Good := Good and (Target in [1, 3]);
    if Target in [1, 3] then
      Seen[Target] := true;
  end;
  Check(Good and Seen[1] and Seen[3], 'avatars: the random picture is another picture, never the logo');

  // carousel: with any number of entries, the selected one is alone in front
  Good := true;
  for Entries := 1 to 60 do
    for Target := 0 to Entries - 1 do
    begin
      Count := 0;
      for I := 0 to Entries - 1 do
        if Abs(CarouselDistance(I, Entries, Target)) < 0.5 then
        begin
          Inc(Count);
          Good := Good and (I = Target);
        end;
      Good := Good and (Count = 1);
    end;
  Check(Good, 'avatars: no entry of the carousel covers another one');

  // the square in the middle
  Image := LoadAvatarImage(Path(TestDir + 'User/b.jpg'), 50);
  Check(Image <> nil, 'avatars: a picture is loaded');
  if Image = nil then
    Exit;
  Check((Image^.w = 50) and (Image^.h = 50), 'avatars: it is a square');
  Check(HasColor(Image, 3, 3, GREEN) and HasColor(Image, 46, 46, GREEN), 'avatars: it is not distorted');
  Framed := AddFrame(Image, 1, 0, 0);
  Check(HasColor(Framed, 0, 25, $FF0000) and HasColor(Framed, 49, 49, $FF0000) and
        HasColor(Framed, 25, 25, GREEN), 'avatars: it has a frame in the color of the player');
  Check(HasColor(Image, 2, 25, GREEN), 'avatars: the picture without frame is not changed');
  SDL_FreeSurface(Framed);
  SDL_FreeSurface(Image);

  // as for a texture: the size becomes a power of two, the pixels stay
  Image := SDL_CreateRGBSurface(0, 127, 127, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
  SDL_FillRect(Image, nil, $800000FF);
  Framed := CopyImage(Image);
  FitImage(Framed, 128, 128);
  Check((Framed^.w = 128) and (PLongWord(Framed^.pixels)^ = $800000FF) and
        (PLongWord(PByte(Framed^.pixels) + 126 * Framed^.pitch + 126 * 4)^ = $800000FF) and
        (PLongWord(PByte(Framed^.pixels) + 127 * 4)^ = 0),
        'avatars: half transparent pixels are not darkened');
  SDL_FreeSurface(Framed);
  SDL_FreeSurface(Image);

  // pictures of phones are turned with a mark in the file
  WritePicture('User/turned.jpg', 100, 100, [RED, BLUE]);
  Picture := ReadFile('User/turned.jpg');
  WriteFile('User/turned.jpg', Copy(Picture, 1, 2) + EXIF + Copy(Picture, 3, Length(Picture)));
  Image := LoadAvatarImage(Path(TestDir + 'User/turned.jpg'), 50);
  Check((Image <> nil) and HasColor(Image, 5, 5, RED) and HasColor(Image, 45, 5, RED) and
        HasColor(Image, 5, 45, BLUE), 'avatars: a picture of a phone is upright');
  SDL_FreeSurface(Image);

  WriteFile('User/broken.png', SMALL_PNG);
  Check(LoadAvatarImage(Path(TestDir + 'User/broken.png'), 50) = nil, 'avatars: a broken file is no error');
  Check(LoadAvatarImage(Path(TestDir + 'User/huge.png'), 50) = nil, 'avatars: a huge picture is no error');
  // every part of a file can be damaged
  for I := 0 to 40 do
  begin
    Replaced := Copy(Picture, 1, Length(Picture) * I div 40);
    WriteFile('User/cut.jpg', Replaced);
    Image := LoadAvatarImage(Path(TestDir + 'User/cut.jpg'), 50);
    if Image <> nil then
      SDL_FreeSurface(Image);
  end;
  Check(true, 'avatars: incomplete files are no error');
end;

procedure TestSavePlayers;
const
  NAMES: array[0..5] of UTF8String = ('A', 'B', 'C', 'D', 'E', 'F');
  LEVELS: array[0..5] of integer = (0, 1, 2, 0, 1, 2);
  COLORS: array[0..5] of integer = (6, 3, 1, 2, 4, 5);
var
  Digests: array[0..5] of string;
  Files: array[0..5] of UTF8String;
  Shared: array[0..5] of boolean;
  I: integer;

  function Saved(const Section, Player: string): string;
  var
    IniFile: TIniFile;
  begin
    IniFile := TIniFile.Create(TestDir + 'players.ini');
    Result := IniFile.ReadString(Section, Player, 'missing');
    IniFile.Free;
  end;

begin
  WriteFile('players.ini', '[General]'#10'Players=1'#10);
  Ini.Filename := Path(TestDir + 'players.ini');
  for I := 0 to 5 do
  begin
    Digests[I] := '';
    Files[I] := '';
    Shared[I] := false;
  end;

  // logo, picture, logo for the second player
  Ini.SavePlayers(4, NAMES, COLORS, LEVELS, Digests, Files, Shared);
  CheckEquals('6', Saved('General', 'Players'), 'players: the number is saved where it is read');
  CheckEquals('', Saved('PlayerAvatar', 'P2') + Saved('PlayerAvatarFile', 'P2'), 'players: the logo is saved');
  Check(Ini.SingColor[0] = 6, 'players: the color for singing is the color of the player');
  Digests[1] := '0123';
  Files[1] := 'M'#$C3#$A4'x.jpg';
  Shared[1] := true;
  Ini.SavePlayers(1, NAMES, COLORS, LEVELS, Digests, Files, Shared);
  CheckEquals('0123', Saved('PlayerAvatar', 'P2'), 'players: the picture is saved');
  CheckEquals(Files[1], Saved('PlayerAvatarFile', 'P2'), 'players: its name is saved');
  Check((Saved('PlayerAvatarShared', 'P2') = '1') and (Saved('PlayerAvatarShared', 'P1') = '0') and
        Ini.PlayerAvatarShared[1], 'players: its folder is saved');
  CheckEquals('', Saved('PlayerAvatar', 'P1') + Saved('PlayerAvatarFile', 'P1'), 'players: the other player keeps the logo');
  Check((Ini.PlayerAvatar[1] = '0123') and (Ini.PlayerAvatar[0] = ''), 'players: the picture is used at once');
  Digests[1] := '';
  Files[1] := '';
  Ini.SavePlayers(1, NAMES, COLORS, LEVELS, Digests, Files, Shared);
  CheckEquals('', Saved('PlayerAvatar', 'P2') + Saved('PlayerAvatarFile', 'P2'), 'players: back to the logo');
  Check((Ini.PlayerAvatar[1] = '') and (Ini.PlayerAvatarFile[1] = ''), 'players: also at once');
end;

{$IFDEF UNIX}
type
  PImageData = ^TImageData;
  TImageData = array[0..MaxInt - 1] of byte;

function Pixel(Image: PIplImage; X, Y, Channel: integer): integer;
begin
  Result := PImageData(Image^.imageData)^[Y * Image^.widthStep + X * Image^.nChannels + Channel];
end;

// checks the library and the way structures are passed to it
procedure TestWebcamLibrary;
var
  Image, Gray, Copy: PIplImage;
  Capture: PCvCapture;
  I: integer;
begin
  if not Assigned(cvCreateImage) then
  begin
    WriteLn('skipped webcam library (not built)');
    Check(GetEnvironmentVariable('REQUIRE_WEBCAM') = '', 'the webcam library is available');
    Exit;
  end;

  Image := cvCreateImage(CvSizeV(5, 3), 8, 3);
  Check((Image <> nil) and (Image^.width = 5) and (Image^.height = 3) and
        (Image^.nChannels = 3) and (Image^.widthStep = 16), 'webcam: size of an image');
  for I := 0 to 4 do
    PImageData(Image^.imageData)^[Image^.widthStep + I * 3] := 10 * I; // blue, second row

  cvAddS(Image, CV_RGB(3, 2, 1), Image);
  Check((Pixel(Image, 2, 1, 0) = 21) and (Pixel(Image, 2, 1, 1) = 2) and
        (Pixel(Image, 2, 1, 2) = 3), 'webcam: brightness');

  cvFlip(Image, nil, 1);
  Check((Pixel(Image, 0, 1, 0) = 41) and (Pixel(Image, 4, 1, 0) = 1), 'webcam: mirror');

  Copy := cvCloneImage(Image);
  cvNot(Copy, Copy);
  Check(Pixel(Copy, 0, 1, 0) = 255 - 41, 'webcam: negative');
  Check(Pixel(Image, 0, 1, 0) = 41, 'webcam: a clone is independent');

  Gray := cvCreateImage(CvSizeV(5, 3), 8, 1);
  cvCvtColor(Copy, Gray, CV_BGR2GRAY);
  Check(Pixel(Gray, 0, 0, 0) in [250..254], 'webcam: gray');
  cvThreshold(Gray, Gray, 60, 100, 3);
  cvCanny(Gray, Gray, 70, 70, 3);
  cvEqualizeHist(Gray, Gray);
  cvDilate(Image, Image, nil, 2);
  Check(Pixel(Image, 2, 0, 0) = 41, 'webcam: dilate');
  cvErode(Image, Image, nil, 2);
  cvSmooth(Image, Image, CV_BLUR, 11, 11);
  // the wrong number of channels must not crash
  cvCvtColor(Gray, Image, CV_BGR2GRAY);

  cvReleaseImage(@Image);
  cvReleaseImage(@Gray);
  cvReleaseImage(@Copy);
  Check((Image = nil) and (Gray = nil) and (Copy = nil), 'webcam: images are released');

  Capture := cvCreateCameraCapture(63);
  Check(Capture = nil, 'webcam: a missing camera is no error');
  Check(cvQueryFrame(nil) = nil, 'webcam: no frame without a camera');
end;
{$ENDIF}

begin
  TestDir := IncludeTrailingPathDelimiter(GetTempDir(false)) +
             'worldparty-tests-' + IntToStr(GetProcessID) + PathDelim;
  Platform.Init;
  Params := TCMDParams.Create;
  Log := TLog.Create;
  Log.SetLogFileLevel(0);
  Ini := TIni.Create;
  DefaultFormatSettings.DecimalSeparator := '.';
  DisableFloatingPointExceptions;
  try
    TestFloatingPoint;
    TestPaths;
    TestSongs;
    TestCharacters;
    TestAvatarFiles;
    TestSavePlayers;
    Ini.DeveloperMode := 1;
    Ini.VocalsInput := 1;
    SoundPath := Path(TestDir + 'none'); // no sounds needed
    InitializeSound;
    TestPitchDetection;
    TestSurroundSound;
    TestSeek;
    TestMarksLock;
    {$IFDEF UNIX}
    TestWebcamLibrary;
    {$ENDIF}
  except
    on E: Exception do
      Check(false, 'exception ' + E.ClassName + ': ' + E.Message);
  end;
  WriteLn(Failures, ' failed');
  if Failures > 0 then
    Halt(1);
end.
