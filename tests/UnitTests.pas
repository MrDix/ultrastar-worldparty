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
  dl,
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
  UCutout,
  UFilesystem,
  UImage,
  UIni,
  ULog,
  UMusic,
  UNetwork,
  UPath,
  UPathUtils,
  UPhotoCamera,
  UPlatform,
  URecord,
  USingFeedback,
  USong,
  UUnicodeUtils,
  UWebcam,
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

var
  Code: cint; // not on the stack, a thread that is too slow could still write to it

{ no floating point exceptions, the C libraries do not expect them }
procedure TestFloatingPoint;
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

var
  // whether files can be moved without replacing one, see TestMoveSupport
  CanMove: boolean = true;

{$IF DEFINED(DARWIN)}
function renamex_np(Source, Target: PChar; Flags: cuint): cint; cdecl; external 'c' name 'renamex_np';
{$ENDIF}

{ Asks the system whether it can move files in the test folder without replacing
  one. This does not use the code of the game, so that a mistake there is not
  taken for a missing support: on Linux the function of the C library is called,
  the game has its own system call. Only the errors for "not supported" count,
  everything else is a failure and the tests expect the support }
procedure TestMoveSupport;
{$IF DEFINED(DARWIN) OR (DEFINED(LINUX) AND (DEFINED(CPUX86_64) OR DEFINED(CPUI386) OR DEFINED(CPUARM) OR DEFINED(CPUAARCH64)))}
const
  NOT_SUPPORTED = {$IFDEF DARWIN}45{$ELSE}95{$ENDIF}; // ENOTSUP
{$IFDEF LINUX}
type
  TRenameAt2 = function(SourceFolder: cint; Source: PChar; TargetFolder: cint; Target: PChar; Flags: cuint): cint; cdecl;
  TErrnoLocation = function(): pcint; cdecl;
var
  RenameAt2: TRenameAt2;
  ErrnoLocation: TErrnoLocation;
{$ENDIF}
var
  Taken, Free: cint;

  // 0 or the error
  function Move(const Source, Target: string): cint;
  begin
    Result := 0;
    {$IFDEF DARWIN}
    if renamex_np(PChar(TestDir + Source), PChar(TestDir + Target), 4) <> 0 then
      Result := fpGetErrno();
    {$ELSE}
    if RenameAt2(-100, PChar(TestDir + Source), -100, PChar(TestDir + Target), 1) <> 0 then
      Result := ErrnoLocation()^;
    {$ENDIF}
  end;

begin
  {$IFDEF LINUX}
  Pointer(RenameAt2) := dlsym(nil, 'renameat2');
  Pointer(ErrnoLocation) := dlsym(nil, '__errno_location');
  if not Assigned(RenameAt2) or not Assigned(ErrnoLocation) then
  begin
    WriteLn('skipped move: old C library, the support of the file system is expected');
    Exit;
  end;
  {$ENDIF}
  WriteFile('Probe/a.txt', 'a');
  WriteFile('Probe/b.txt', 'b');
  Taken := Move('Probe/a.txt', 'Probe/b.txt');
  Free := Move('Probe/a.txt', 'Probe/c.txt');
  // some systems notice first that the name is taken
  CanMove := not ((Free = ESysENOSYS) or (Free = ESysEINVAL) or (Free = NOT_SUPPORTED));
  if CanMove then
    Check((Taken = ESysEEXIST) and (Free = 0) and (ReadFile('Probe/b.txt') = 'b') and (ReadFile('Probe/c.txt') = 'a'),
          'move: supported by the file system (' + IntToStr(Taken) + ', ' + IntToStr(Free) + ')')
  else
    WriteLn('skipped move: not supported by the file system (', Free, '), only the safe failure is tested');
end;
{$ELSE}
begin
  // Windows always can. The game has no such call for the other systems
  CanMove := {$IFDEF MSWINDOWS}true{$ELSE}false{$ENDIF};
end;
{$ENDIF}

{ like in the game: a name, or PATH_NONE }
function SavePhoto(const Folder: IPath; Image: PSDL_Surface; Time: TDateTime): IPath;
var
  Avatar: TAvatarFile;
begin
  if UAvatarFiles.SavePhoto(Folder, EncodePhoto(Image), Time, Avatar) then
    Result := Avatar.FileName
  else
    Result := PATH_NONE;
end;

var
  OldMemory: TMemoryManager;
  FailAt: integer = 0; // number of the allocation in this thread that fails
  FailThread: TThreadID;

procedure CountAllocation;
begin
  if (FailAt = 0) or (GetCurrentThreadId() <> FailThread) then
    Exit;
  Dec(FailAt);
  if FailAt = 0 then // only this one
    raise EOutOfMemory.Create('test');
end;

function FailingGetMem(Size: PtrUInt): Pointer;
begin
  CountAllocation;
  Result := OldMemory.GetMem(Size);
end;

function FailingAllocMem(Size: PtrUInt): Pointer;
begin
  CountAllocation;
  Result := OldMemory.AllocMem(Size);
end;

function FailingReallocMem(var Data: Pointer; Size: PtrUInt): Pointer;
begin
  if Size > 0 then
    CountAllocation;
  Result := OldMemory.ReallocMem(Data, Size);
end;

{ every allocation of memory fails once }
procedure TestPhotoMemory;
const
  LIMIT = 5000;
var
  Folder, Saved: IPath;
  Image, Picture: PSDL_Surface;
  Memory: TMemoryManager;
  Frame: IplImage;
  Data: array of byte;
  Surfaces, I, Files, Failed: integer;
  Good, Finished: boolean;
begin
  Folder := Path(TestDir + 'Memory');
  Image := SDL_CreateRGBSurface(0, 40, 40, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
  SavePhoto(Folder, Image, Now()); // the libraries may keep something at the first time
  Files := 1;
  SetLength(Data, 60 * 180);
  FillChar(Frame, SizeOf(Frame), 0);
  Frame.nChannels := 3;
  Frame.depth := 8;
  Frame.origin := 1;
  Frame.width := 60;
  Frame.height := 60;
  Frame.widthStep := 180;
  Frame.imageData := @Data[0];

  GetMemoryManager(OldMemory);
  Memory := OldMemory;
  Memory.GetMem := @FailingGetMem;
  Memory.AllocMem := @FailingAllocMem;
  Memory.ReallocMem := @FailingReallocMem;
  FailThread := GetCurrentThreadId();
  SetMemoryManager(Memory);
  try
    Surfaces := SDL_GetNumAllocations();
    Good := true;
    Finished := false;
    Failed := 0;
    I := 1;
    while Good and not Finished and (I < LIMIT) do
    begin
      Saved := nil;
      FailAt := I;
      try
        Saved := SavePhoto(Folder, Image, 0);
      except
        Good := false;
      end;
      Finished := FailAt > 0; // there were not so many
      FailAt := 0;
      if Saved.IsSet() then
        Inc(Files)
      else
        Inc(Failed);
      Good := Good and (SDL_GetNumAllocations() = Surfaces);
      Inc(I);
    end;
    Check(Good and Finished and (Failed > 2) and Saved.IsSet(),
          'memory: a photo that cannot be saved is no crash, nothing is lost (' + IntToStr(Failed) + ' of ' + IntToStr(I - 1) + ')');
    Check(Length(FindAvatarFiles([Folder])) = Files, 'memory: only complete photos are offered');

    Good := true;
    Finished := false;
    Failed := 0;
    I := 1;
    while not Finished and (I < LIMIT) do
    begin
      Picture := nil;
      FailAt := I;
      try
        Picture := FrameToPicture(@Frame, 0);
      except
        on E: EOutOfMemory do
          Inc(Failed); // caught by the thread of the camera
      end;
      Finished := FailAt > 0;
      FailAt := 0;
      if Picture <> nil then
        SDL_FreeSurface(Picture);
      Good := Good and (SDL_GetNumAllocations() = Surfaces);
      Inc(I);
    end;
    Check(Good and Finished and (Failed > 0), 'memory: nothing is lost with a picture of the camera');
  finally
    FailAt := 0;
    SetMemoryManager(OldMemory);
  end;
  SDL_FreeSurface(Image);
end;

procedure TestPhotoFiles;
const
  RED = $E00000;
  BLUE = $0000E0;
  NAME = 'Webcam photo 2026-12-25 14-03-02.png';
var
  Folder, First, Second: IPath;
  Image, Loaded: PSDL_Surface;
  Part: TSDL_Rect;
  Files: TAvatarFiles;
  Time: TDateTime;
  Content: string;
  Avatar, Described: TAvatarFile;
  {$IFDEF UNIX}
  Info: stat;
  {$ENDIF}
begin
  Image := SDL_CreateRGBSurface(0, 40, 40, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
  SDL_FillRect(Image, nil, SDL_MapRGBA(Image^.format, $E0, 0, 0, 255));
  Part.x := 20;
  Part.y := 0;
  Part.w := 20;
  Part.h := 20;
  SDL_FillRect(Image, @Part, SDL_MapRGBA(Image^.format, 0, 0, $E0, 255));

  Time := EncodeDate(2026, 12, 25) + EncodeTime(14, 3, 2, 0);
  Folder := Path(TestDir + 'Ph'#$C3#$B6'tos/new');
  First := SavePhoto(Folder, Image, Time);
  Check(First.Equals(Folder.Append(NAME)) and First.Exists(), 'photos: saved with date and time, the folder is created');
  Content := ReadFile('Ph'#$C3#$B6'tos/new/' + NAME);
  Second := SavePhoto(Folder, Image, Time);
  CheckEquals('Webcam photo 2026-12-25 14-03-02 (2).png', Second.GetName().ToUTF8(), 'photos: a second one gets another name');
  Check(ReadFile('Ph'#$C3#$B6'tos/new/' + NAME) = Content, 'photos: the first one is not changed');
  Files := FindAvatarFiles([Folder]);
  Check(Length(Files) = 2, 'photos: both are offered');
  Check(UAvatarFiles.SavePhoto(Path(TestDir + 'Described'), EncodePhoto(Image), Time, Described) and
        ReadAvatarFile(Path(TestDir + 'Described/' + NAME), Avatar) and Described.FileName.Equals(Avatar.FileName) and
        (Described.Name = Avatar.Name) and (Described.MD5 = Avatar.MD5) and not Described.Shared,
        'photos: described like the file at the next start');
  Check((EncodePhoto(nil) = nil) and not UAvatarFiles.SavePhoto(Folder, nil, Time, Avatar), 'photos: nothing to save');

  Loaded := LoadAvatarImage(First, 40);
  Check((Loaded <> nil) and HasColor(Loaded, 5, 5, RED) and HasColor(Loaded, 35, 5, BLUE) and
        HasColor(Loaded, 35, 35, RED), 'photos: neither turned nor mirrored');
  SDL_FreeSurface(Loaded);

  // an unfinished photo of a crash is not offered and not overwritten
  WriteFile('Photos/' + NAME, StringOfChar(#0, 8) + Copy(Content, 9, Length(Content)));
  Check(Length(FindAvatarFiles([Path(TestDir + 'Photos')])) = 0, 'photos: unfinished ones are not offered');
  ForceDirectories(TestDir + 'Photos/Webcam photo 2026-12-25 14-03-02 (2).png');
  {$IFDEF UNIX}
  Check(fpSymlink('nowhere', PChar(TestDir + 'Photos/Webcam photo 2026-12-25 14-03-02 (3).png')) = 0, 'photos: a link');
  {$ELSE}
  WriteFile('Photos/Webcam photo 2026-12-25 14-03-02 (3).png', 'x');
  {$ENDIF}
  Second := SavePhoto(Path(TestDir + 'Photos'), Image, Time);
  CheckEquals('Webcam photo 2026-12-25 14-03-02 (4).png', Second.GetName().ToUTF8(), 'photos: files, folders and links are not replaced');
  Check((Copy(ReadFile('Photos/' + NAME), 1, 8) = StringOfChar(#0, 8)) and not Path(TestDir + 'Photos/nowhere').Exists() and
        (ReadFile('Photos/Webcam photo 2026-12-25 14-03-02 (4).png') = Content), 'photos: and not changed');

  WriteFile('file', 'x');
  Check(SavePhoto(Path(TestDir + 'file/folder'), Image, Time).IsUnset(), 'photos: a folder that cannot be used is no crash');
  Check(SavePhoto(PATH_NONE, Image, Time).IsUnset(), 'photos: no folder');
  Check(CanSavePhoto(Folder) and not CanSavePhoto(PATH_NONE) and not CanSavePhoto(Path(TestDir + 'file/folder')),
        'photos: a folder that cannot be used is noticed before');
  Check(Length(FindAvatarFiles([Folder])) = 2, 'photos: nothing is left of this check');
  {$IFDEF UNIX}
  Check((fpStat(First.ToNative(), Info) = 0) and (Info.st_mode and &777 = &600), 'photos: only the owner can read them');
  if CanMove then
    Check(ReadAvatarFile(First, Avatar) and MoveToDeleted([Folder], Avatar) and
          (fpStat(Folder.Append('deleted').Append(NAME).ToNative(), Info) = 0) and (Info.st_mode and &777 = &600) and
          (MoveToNewName(Folder.Append('deleted').Append(NAME), First) = frDone), 'photos: also after they were deleted');
  {$ENDIF}
  WriteFile('Photos/a.tmp', 'new');
  WriteFile('Photos/b.txt', 'old');
  ForceDirectories(TestDir + 'Photos/folder');
  if CanMove then
  begin
    Check((MoveToNewName(Path(TestDir + 'Photos/a.tmp'), Path(TestDir + 'Photos/b.txt')) = frTaken) and
          (ReadFile('Photos/a.tmp') = 'new') and (ReadFile('Photos/b.txt') = 'old'),
          'photos: a file that appears at the last moment is not replaced');
    Check((MoveToNewName(Path(TestDir + 'Photos/a.tmp'), Path(TestDir + 'Photos/c.txt')) = frDone) and
          (ReadFile('Photos/c.txt') = 'new') and not Path(TestDir + 'Photos/a.tmp').Exists(),
          'photos: a new name is given');
    Check((MoveToNewName(Path(TestDir + 'Photos/a.tmp'), Path(TestDir + 'Photos/d.txt')) = frFailed) and
          not Path(TestDir + 'Photos/d.txt').Exists(), 'photos: a missing file is a failure, nothing is left');
    Check((MoveToNewName(Path(TestDir + 'Photos/c.txt'), Path(TestDir + 'Photos/folder')) = frTaken) and
          (MoveToNewName(Path(TestDir + 'Photos/c.txt'), Path(TestDir + 'file/a.txt')) = frFailed) and
          (ReadFile('Photos/c.txt') = 'new'), 'photos: the name of a folder is taken, too');
  {$IFDEF UNIX}
    Check((MoveToNewName(Path(TestDir + 'Photos/c.txt'), Path(TestDir + 'Photos/Webcam photo 2026-12-25 14-03-02 (3).png')) = frTaken) and
          (fpReadLink(TestDir + 'Photos/Webcam photo 2026-12-25 14-03-02 (3).png') = 'nowhere'), 'photos: the name of a link, too');
  {$ENDIF}
  end
  else
  begin
    Check((MoveToNewName(Path(TestDir + 'Photos/a.tmp'), Path(TestDir + 'Photos/c.txt')) = frFailed) and
          (ReadFile('Photos/a.tmp') = 'new') and not Path(TestDir + 'Photos/c.txt').Exists(),
          'photos: without support a file keeps its name');
    Check((MoveToNewName(Path(TestDir + 'Photos/a.tmp'), Path(TestDir + 'Photos/b.txt')) <> frDone) and
          (MoveToNewName(Path(TestDir + 'Photos/a.tmp'), Path(TestDir + 'Photos/folder')) <> frDone) and
          (ReadFile('Photos/a.tmp') = 'new') and (ReadFile('Photos/b.txt') = 'old') and
          Path(TestDir + 'Photos/folder').IsDirectory(), 'photos: without support nothing is replaced');
    {$IFDEF UNIX}
    Check((MoveToNewName(Path(TestDir + 'Photos/a.tmp'), Path(TestDir + 'Photos/Webcam photo 2026-12-25 14-03-02 (3).png')) <> frDone) and
          (fpReadLink(TestDir + 'Photos/Webcam photo 2026-12-25 14-03-02 (3).png') = 'nowhere') and
          (ReadFile('Photos/a.tmp') = 'new'), 'photos: and no link either');
    {$ENDIF}
    WriteLn('skipped photos: moving files (not supported by the file system)');
  end;
  {$IFDEF MSWINDOWS}
  FileSetAttr(TestDir + 'Photos', faReadOnly);
  Check(CanSavePhoto(Path(TestDir + 'Photos')), 'photos: the attribute of a folder does not matter');
  FileSetAttr(TestDir + 'Photos', 0);
  {$ENDIF}
  SDL_FreeSurface(Image);
end;

{ In this folder files can be created, but neither deleted nor renamed. False if
  this is not possible here }
function KeepFiles(const Folder: string; Keep: boolean): boolean;
begin
  try
    {$IFDEF MSWINDOWS}
    if Keep then
      Result := ExecuteProcess('icacls.exe', [Folder, '/q', '/deny', '*S-1-1-0:(OI)(CI)(DE,DC)']) = 0
    else
      Result := ExecuteProcess('icacls.exe', [Folder, '/q', '/remove:d', '*S-1-1-0']) = 0;
    {$ELSE}
    // Linux, needs an administrator with the right to do this
    if Keep then
      Result := (fpGetUID() = 0) and (ExecuteProcess('/usr/bin/chattr', ['+a', Folder]) = 0)
    else
      Result := ExecuteProcess('/usr/bin/chattr', ['-a', Folder]) = 0;
    {$ENDIF}
  except
    Result := false; // there is no such program
  end;
end;

{ all files of a folder }
function CountFiles(const Folder: string): integer;
var
  Search: TSearchRec;
begin
  Result := 0;
  if FindFirst(Folder + '/*', faAnyFile, Search) = 0 then
    repeat
      if Search.Attr and faDirectory = 0 then
        Inc(Result);
    until FindNext(Search) <> 0;
  FindClose(Search);
end;

procedure TestFoldersThatKeepFiles;
var
  Image: PSDL_Surface;
  Folder: IPath;
  Avatar: TAvatarFile;
  Kept: boolean;
begin
  WritePicture('Keep/photos/a.jpg', 30, 30, [0]);
  WritePicture('Keep/trash/b.jpg', 30, 30, [0]);
  WriteFile('Keep/trash/deleted/old.jpg', 'x');
  Folder := Path(TestDir + 'Keep/photos');
  Kept := KeepFiles(TestDir + 'Keep/photos', true);
  if Kept then
  begin
    CanSavePhoto(Folder);
    Check(CountFiles(TestDir + 'Keep/photos') = 1, 'keep: nothing is left of the check');
    Image := SDL_CreateRGBSurface(0, 40, 40, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
    Check(SavePhoto(Folder, Image, Now()).IsFile() and (CountFiles(TestDir + 'Keep/photos') = 2),
          'keep: saving a photo needs no other rights');
    SDL_FreeSurface(Image);
    Check(ReadAvatarFile(Folder.Append('a.jpg'), Avatar) and not MoveToDeleted([Folder], Avatar) and
          Folder.Append('a.jpg').IsFile() and (CountFiles(TestDir + 'Keep/photos/deleted') = 0),
          'keep: a picture that must stay is not moved');
    KeepFiles(TestDir + 'Keep/photos', false);
  end
  else
    WriteLn('skipped  keep: folders that keep their files');

  {$IFDEF UNIX}
  // The picture can go, a new name is no problem, but it cannot come back. Without
  // support of the file system it stays
  Folder := Path(TestDir + 'Keep/trash');
  if Kept and KeepFiles(TestDir + 'Keep/trash/deleted', true) then
  begin
    Check(ReadAvatarFile(Folder.Append('b.jpg'), Avatar) and (MoveToDeleted([Folder], Avatar) = CanMove) and
          (Folder.Append('b.jpg').IsFile() <> CanMove) and
          (CountFiles(TestDir + 'Keep/trash/deleted') = IfThen(CanMove, 2, 1)),
          'keep: a picture can be moved to such a folder');
    KeepFiles(TestDir + 'Keep/trash/deleted', false);
  end;
  {$ENDIF}
end;

procedure TestDeletedPictures;
const
  RED = $E00000;
var
  User, Shared: IPath;
  Files: TAvatarFiles;
  Avatar: TAvatarFile;
  Content: string;

  function Has(const Name: string): boolean;
  begin
    Result := Path(TestDir + Name).IsFile();
  end;

  // finds the pictures again, like at the next start of the game
  function Count(): integer;
  begin
    Files := FindAvatarFiles([User, Shared]);
    Result := Length(Files);
  end;

  procedure TestMoves();
  begin
    Check(MoveToDeleted([User, Shared], Files[0]) and not Files[0].FileName.Exists() and
          (ReadFile('Trash/user/deleted/M'#$C3#$BC'ller.jpg') = Content), 'deleted: the file is moved');
    Check(MoveToDeleted([User, Shared], Files[0]), 'deleted: it is no error if it is gone');
    Check(Count() = 0, 'deleted: the subfolder is not listed');

    // the next one with this name
    WritePicture('Trash/user/M'#$C3#$BC'ller.jpg', 60, 60, [RED, 0]);
    Check((Count() = 1) and MoveToDeleted([User, Shared], Files[0]) and
          (ReadFile('Trash/user/deleted/M'#$C3#$BC'ller.jpg') = Content) and
          Has('Trash/user/deleted/M'#$C3#$BC'ller (2).jpg'), 'deleted: older deleted pictures are not overwritten');

    // back again
    Check(Path(TestDir + 'Trash/user/deleted/M'#$C3#$BC'ller.jpg').Rename(User.Append('M'#$C3#$BC'ller.jpg')) and
          (Count() = 1), 'deleted: a picture that is moved back is offered again');

    // a copy in the folder of the game would come back at the next start
    WriteFile('Trash/game/M'#$C3#$BC'ller.jpg', Content);
    WritePicture('Trash/game/other.jpg', 40, 40, [RED]);
    Check((Count() = 2) and MoveToDeleted([User, Shared], Files[0]) and Has('Trash/user/deleted/M'#$C3#$BC'ller.jpg') and
          Has('Trash/game/deleted/M'#$C3#$BC'ller.jpg') and (Count() = 1), 'deleted: a copy in the other folder, too');
  end;

begin
  User := Path(TestDir + 'Trash/user');
  Shared := Path(TestDir + 'Trash/game');
  WritePicture('Trash/user/M'#$C3#$BC'ller.jpg', 50, 50, [RED]);
  Content := ReadFile('Trash/user/M'#$C3#$BC'ller.jpg');
  Check(Count() = 1, 'deleted: there is a picture');
  if CanMove then
    TestMoves()
  else
  begin
    Check(not MoveToDeleted([User, Shared], Files[0]) and (ReadFile('Trash/user/M'#$C3#$BC'ller.jpg') = Content) and
          not Has('Trash/user/deleted/M'#$C3#$BC'ller.jpg') and (Count() = 1),
          'deleted: without support the picture stays');
    Check(User.Append('M'#$C3#$BC'ller.jpg').DeleteFile(), 'deleted: not needed any more');
    WriteLn('skipped deleted: moving pictures (not supported by the file system)');
  end;

  // not possible: "deleted" is a file. Nothing is changed then
  WriteFile('Trash/readonly/deleted', 'x');
  WriteFile('Trash/user/same.jpg', Content);
  WriteFile('Trash/readonly/same.jpg', Content);
  Shared := Path(TestDir + 'Trash/readonly');
  Check(Count() = 1, 'deleted: the copy is offered once');
  Check(not MoveToDeleted([User, Shared], Files[0]) and Has('Trash/user/same.jpg') and Has('Trash/readonly/same.jpg') and
        not Has('Trash/user/deleted/same.jpg') and (ReadFile('Trash/readonly/deleted') = 'x'),
        'deleted: nothing is changed if one of them cannot be moved');

  // replaced by another picture after the player has seen the old one
  WriteFile('Trash/user/changed.jpg', Content);
  Check(ReadAvatarFile(User.Append('changed.jpg'), Avatar), 'deleted: a picture is read');
  WritePicture('Trash/user/changed.jpg', 30, 30, [0]);
  Check(not MoveToDeleted([User, Shared], Avatar) and Has('Trash/user/changed.jpg') and
        not Has('Trash/user/deleted/changed.jpg'), 'deleted: another picture with this name stays');

  // the picture is gone and the copy cannot be moved. Only what was moved goes
  // back, so nothing appears at the old place
  WriteFile('Trash/user/gone.jpg', Content);
  WriteFile('Trash/user/deleted/gone.jpg', 'x');
  WriteFile('Trash/readonly/gone.jpg', Content);
  Check(ReadAvatarFile(User.Append('gone.jpg'), Avatar) and User.Append('gone.jpg').DeleteFile(), 'deleted: a picture goes');
  Check(not MoveToDeleted([User, Shared], Avatar) and not Has('Trash/user/gone.jpg') and
        (ReadFile('Trash/user/deleted/gone.jpg') = 'x') and Has('Trash/readonly/gone.jpg'), 'deleted: only moved files go back');
  Check(Shared.Append('gone.jpg').DeleteFile(), 'deleted: the copy goes, too');

  {$IFDEF UNIX}
  // After the move this link leads to nowhere, like a file that was replaced
  // while it was moved
  WriteFile('Trash/link/files/real.jpg', Content);
  Check(fpSymlink('files/real.jpg', PChar(TestDir + 'Trash/link/a.jpg')) = 0, 'deleted: a link');
  Shared := Path(TestDir + 'Trash/link');
  Check(ReadAvatarFile(Shared.Append('a.jpg'), Avatar) and not MoveToDeleted([User, Shared], Avatar) and
        (fpReadLink(TestDir + 'Trash/link/a.jpg') = 'files/real.jpg') and Has('Trash/link/files/real.jpg') and
        (fpReadLink(TestDir + 'Trash/link/deleted/a.jpg') = ''), 'deleted: what is not the picture after the move goes back');

  // a file system that cannot move without replacing
  WriteFile('Trash/simple/a.jpg', Content);
  Shared := Path(TestDir + 'Trash/simple');
  Check(ReadAvatarFile(Shared.Append('a.jpg'), Avatar), 'deleted: a picture is there');
  TestMoveError := ESysEINVAL;
  Check(not MoveToDeleted([User, Shared], Avatar) and Has('Trash/simple/a.jpg') and
        not Shared.Append('deleted').Exists(), 'deleted: nothing is changed without support of the file system');
  TestMoveError := 0;
  if CanMove then
    Check(MoveToDeleted([User, Shared], Avatar) and Has('Trash/simple/deleted/a.jpg'), 'deleted: and moved with it');

  if fpGetUID() <> 0 then
  begin
    WriteFile('Trash/locked/a.jpg', Content);
    fpChmod(TestDir + 'Trash/locked', &555);
    Shared := Path(TestDir + 'Trash/locked');
    Check(ReadAvatarFile(Shared.Append('a.jpg'), Avatar) and not MoveToDeleted([User, Shared], Avatar) and
          Has('Trash/locked/a.jpg') and not Shared.Append('deleted').Exists(), 'deleted: read-only folder');
    // the subfolder can be written, but the picture cannot be taken away
    fpChmod(TestDir + 'Trash/locked', &755);
    WriteFile('Trash/locked/deleted/old.jpg', 'x');
    fpChmod(TestDir + 'Trash/locked', &555);
    Check(not MoveToDeleted([User, Shared], Avatar) and Has('Trash/locked/a.jpg') and
          not Has('Trash/locked/deleted/a.jpg'), 'deleted: no second file is left');
    fpChmod(TestDir + 'Trash/locked', &755);
  end
  else
    WriteLn('skipped deleted: folders without permissions (started as root)');
  {$ELSE}
  // a file that another program has open cannot be moved
  WriteFile('Trash/open/a.jpg', Content);
  Shared := Path(TestDir + 'Trash/open');
  Check(ReadAvatarFile(Shared.Append('a.jpg'), Avatar), 'deleted: a file is read');
  with TFileStream.Create(TestDir + 'Trash/open/a.jpg', fmOpenRead or fmShareDenyWrite) do
    try
      Check(not MoveToDeleted([User, Shared], Avatar) and Has('Trash/open/a.jpg') and
            not Shared.Append('deleted').Exists(), 'deleted: open file, the empty subfolder is removed');
    finally
      Free;
    end;
  Check(MoveToDeleted([User, Shared], Avatar) and Has('Trash/open/deleted/a.jpg'), 'deleted: it works after that');

  // The first file is moved, the second one cannot be, and no files can be
  // created in the first folder, so the first one cannot be moved back
  User := Path(TestDir + 'Trash/oneway');
  Shared := Path(TestDir + 'Trash/readonly');
  WriteFile('Trash/oneway/same.jpg', Content);
  WriteFile('Trash/oneway/deleted/old.jpg', 'x');
  Check((Count() = 1) and not Files[0].Shared and Files[0].AlsoShared, 'deleted: both copies are one picture');
  Avatar := Files[0];
  Check(ExecuteProcess('icacls.exe', [ExcludeTrailingPathDelimiter(User.ToNative()), '/q', '/deny', '*S-1-1-0:(WD)']) = 0,
        'deleted: a folder without new files');
  Check(not MoveToDeleted([User, Shared], Avatar) and not Has('Trash/oneway/same.jpg') and
        Has('Trash/oneway/deleted/same.jpg') and Has('Trash/readonly/same.jpg'), 'deleted: one of two files is left');
  ExecuteProcess('icacls.exe', [ExcludeTrailingPathDelimiter(User.ToNative()), '/q', '/remove:d', '*S-1-1-0']);
  Check((Count() = 1) and Files[0].Shared and (FindAvatar(Files, Avatar.Name, Avatar.MD5, Avatar.Shared) = 1),
        'deleted: the players keep this one');
  {$ENDIF}
end;

procedure TestFrames;
const
  RED = $FF0000;
  GREEN = $00FF00;
  BLUE = $0000FF;
var
  Frame: IplImage;
  Data: array[0..95] of byte; // 7 x 4 pixels, blue, green, red, with padding
  Image: PSDL_Surface;

  procedure Fill(X, Y: integer; Color: cardinal);
  begin
    Data[Y * 24 + X * 3] := Color and $FF;
    Data[Y * 24 + X * 3 + 1] := (Color shr 8) and $FF;
    Data[Y * 24 + X * 3 + 2] := Color shr 16;
  end;

begin
  FillChar(Data, SizeOf(Data), 0);
  Fill(0, 0, $FFFFFF); // not in the square
  Fill(1, 0, RED);
  Fill(4, 0, GREEN);
  Fill(1, 3, BLUE);
  FillChar(Frame, SizeOf(Frame), 0);
  Frame.nChannels := 3;
  Frame.depth := 8;
  Frame.width := 7;
  Frame.height := 4;
  Frame.widthStep := 24;
  Frame.imageData := @Data;

  Image := FrameToPicture(@Frame, 0);
  Check((Image <> nil) and (Image^.w = 4) and (Image^.h = 4), 'camera: the square in the middle');
  Check(HasColor(Image, 0, 0, RED) and HasColor(Image, 3, 0, GREEN) and HasColor(Image, 0, 3, BLUE) and
        HasColor(Image, 2, 2, 0), 'camera: colors and position');
  SDL_FreeSurface(Image);

  Frame.origin := 1;
  Image := FrameToPicture(@Frame, 0);
  Check(HasColor(Image, 0, 3, RED) and HasColor(Image, 3, 3, GREEN) and HasColor(Image, 0, 0, BLUE), 'camera: upside down');
  SDL_FreeSurface(Image);
  Frame.origin := 0;

  Image := FrameToPicture(@Frame, 100);
  Check(HasColor(Image, 0, 0, $FF6464) and HasColor(Image, 2, 2, $646464), 'camera: brightness');
  SDL_FreeSurface(Image);

  Check(FrameToPicture(nil, 0) = nil, 'camera: no picture');
  Frame.nChannels := 1;
  Check(FrameToPicture(@Frame, 0) = nil, 'camera: unknown format');
  Frame.nChannels := 3;
  Frame.widthStep := 20;
  Check(FrameToPicture(@Frame, 0) = nil, 'camera: wrong size of a line');
  Frame.widthStep := 24;
  Frame.width := 0;
  Check(FrameToPicture(@Frame, 0) = nil, 'camera: empty picture');
end;

type
  TFakeMode = (fmGood, fmMissing, fmNoPictures, fmStuck, fmBlocked, fmHangs, fmHangsLater, fmLost, fmRepeated, fmException);

  // a camera without device, counts what is done with it
  TFakeCamera = class(TCameraSource)
    Mode: TFakeMode;
    Pictures: integer;
    constructor Create(CameraMode: TFakeMode);
    destructor Destroy; override;
    function Open(): boolean; override;
    function Read(): PSDL_Surface; override;
    procedure Close(); override;
  end;

var
  Opened, Reading, Closed, Freed: longint;
  // Lets one call of the driver return, for the modes that wait in Open (fmStuck),
  // for the first picture (fmBlocked), after some pictures (fmHangs), or in Open and
  // Close (fmHangsLater). A thread that has not ended can still use it, so it is
  // only destroyed after all of them were released
  DriverAnswers: PRTLEvent;

constructor TFakeCamera.Create(CameraMode: TFakeMode);
begin
  inherited Create;
  Mode := CameraMode;
end;

destructor TFakeCamera.Destroy;
begin
  InterLockedIncrement(Freed);
  inherited;
end;

function TFakeCamera.Open(): boolean;
begin
  InterLockedIncrement(Opened);
  if Mode in [fmStuck, fmHangsLater] then
    RTLEventWaitFor(DriverAnswers, 60000);
  Result := Mode <> fmMissing;
end;

function TFakeCamera.Read(): PSDL_Surface;
begin
  Result := nil;
  SDL_Delay(5);
  InterLockedIncrement(Reading);
  if ((Mode = fmBlocked) and (Pictures = 0)) or ((Mode = fmHangs) and (Pictures = 3)) then
    RTLEventWaitFor(DriverAnswers, 60000);
  if (Mode = fmNoPictures) or ((Mode = fmLost) and (Pictures = 3)) then
    Exit;
  if (Mode = fmException) and (Pictures = 3) then
    raise Exception.Create('test');
  if (Mode = fmRepeated) and (Pictures = 3) then
    SDL_Delay(1000)
  else
    Inc(Pictures);
  Result := SDL_CreateRGBSurface(0, 8, 8, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
  SDL_FillRect(Result, nil, $FF000000 + cardinal(Pictures));
end;

procedure TFakeCamera.Close();
begin
  if Mode = fmHangsLater then
    RTLEventWaitFor(DriverAnswers, 60000);
  InterLockedIncrement(Closed);
end;

var
  Captures: integer;

function CountCaptures(Index: longint): PCvCapture; cdecl;
begin
  Inc(Captures);
  Result := nil;
end;

procedure TestPhotoCamera;
var
  OldCapture: Pointer;
  SingWebcam: TWebcam;
  Camera: TPhotoCamera;
  Picture: PSDL_Surface;
  Start: cardinal;
  Good: boolean;
  I: integer;

  procedure Use(Mode: TFakeMode);
  begin
    Opened := 0;
    Reading := 0;
    Closed := 0;
    Freed := 0;
    Camera.Start(TFakeCamera.Create(Mode));
  end;

  // waits until the state is reached, or some seconds
  function Reaches(State: TCameraState): boolean;
  var
    I: integer;
  begin
    for I := 1 to 400 do
    begin
      if Camera.GetState() = State then
        Exit(true);
      SDL_Delay(10);
    end;
    Result := false;
  end;

  // waits for a counter of the fake camera, or some seconds
  function Counts(var Counter: longint; Value: longint): boolean;
  var
    I: integer;
  begin
    for I := 1 to 400 do
    begin
      if InterLockedExchangeAdd(Counter, 0) = Value then
        Exit(true);
      SDL_Delay(10);
    end;
    Result := false;
  end;

  function IsReleased(): boolean;
  begin
    Result := (Opened = 1) and (Closed = 1) and (Freed = 1);
  end;

  // waits for this value of CameraMayBeOn, or some seconds
  function MayBeOn(Value: boolean): boolean;
  var
    I: integer;
  begin
    for I := 1 to 400 do
    begin
      if CameraMayBeOn() = Value then
        Exit(true);
      SDL_Delay(10);
    end;
    Result := false;
  end;

  // False if a thread does not reach the point where the test needs it. It may
  // still wait for the event then, so the test ends and nothing is freed
  function IsThere(Good: boolean; const Name: string): boolean;
  begin
    Check(Good, Name);
    Result := Good;
  end;

begin
  Camera := TPhotoCamera.Create();
  Camera.WaitTimeout := 300;
  Camera.OpenTimeout := 1000;
  Camera.LostTimeout := 500;
  Camera.StopTimeout := 3000;
  Camera.CancelTimeout := 3000; // the computer can be busy
  Check((Camera.GetState() = csOff) and (Camera.GetPicture() = nil) and Camera.Stop(), 'camera: it is off at first');

  Use(fmGood);
  Check(Reaches(csRunning), 'camera: there are pictures');
  Picture := Camera.GetPicture();
  Check(Picture <> nil, 'camera: a picture is returned');
  SDL_FreeSurface(Picture);
  SDL_Delay(700);
  Check(Camera.GetState() = csRunning, 'camera: it stays on');
  Check((Closed = 0) and Camera.Stop() and IsReleased(), 'camera: it is switched off');
  Check((Camera.GetState() = csOff) and (Camera.GetPicture() = nil), 'camera: no pictures afterwards');

  Use(fmGood);
  Check(Reaches(csRunning), 'camera: it can be switched on again');
  Camera.Start(TFakeCamera.Create(fmGood));
  Check((Closed = 1) and (Freed = 1) and Reaches(csRunning) and (Opened = 2), 'camera: the old one is released first');
  Check(Camera.Stop() and (Closed = 2) and (Freed = 2), 'camera: and the new one, too');

  // at once, often before the thread runs
  Good := true;
  Start := SDL_GetTicks();
  for I := 1 to 50 do
  begin
    Use(fmGood);
    Good := Good and Camera.Stop() and (Opened = Closed) and (Freed = 1);
  end;
  Check(Good and (SDL_GetTicks() - Start < 3000), 'camera: it can be stopped immediately');

  Use(fmMissing);
  Check(Reaches(csFailed), 'camera: a missing one is reported');
  Check(Camera.Stop() and IsReleased(), 'camera: and released');

  Use(fmNoPictures);
  Check(Camera.GetState() = csOpening, 'camera: it takes some time');
  Check(Reaches(csFailed), 'camera: one without pictures is reported');
  Check(Camera.Stop() and IsReleased(), 'camera: and released, too');

  Use(fmLost);
  Check(Reaches(csRunning) and Reaches(csLost), 'camera: the end of the pictures is reported');
  Check(Camera.Stop() and IsReleased(), 'camera: and released after a loss');

  Use(fmRepeated);
  Check(Reaches(csRunning) and Reaches(csLost), 'camera: repeating the last picture is a loss, too');
  Check(Camera.Stop() and IsReleased(), 'camera: and released after repeated pictures');

  Use(fmException);
  Check(Reaches(csLost), 'camera: an exception is a loss');
  Check(Camera.Stop() and IsReleased(), 'camera: and released after an exception');
  Check(not CameraBusy(), 'camera: another one can use it then');

  // the driver answers after a long time, for example after a question
  DriverAnswers := RTLEventCreate();
  Use(fmStuck);
  Check(Reaches(csWaiting) and (Opened = 1), 'camera: the player can be told that it takes long');
  SDL_Delay(Camera.OpenTimeout + 200);
  Check(Camera.GetState() = csWaiting, 'camera: this is not a failure');
  RTLEventSetEvent(DriverAnswers);
  if not IsThere(Reaches(csRunning), 'camera: there are pictures when the driver answers') or
    not IsThere(Camera.Stop() and IsReleased() and not CameraMayBeOn(), 'camera: and it is released') then
    Exit;

  // it is open, but the driver does not return the first picture
  Use(fmBlocked);
  if not IsThere(Counts(Reading, 1) and Reaches(csWaiting), 'camera: waiting for the first picture') then
    Exit;
  Check(not CameraMayBeOn(), 'camera: this is known only after it should have stopped');
  Camera.StopTimeout := 500;
  Camera.CancelTimeout := 0;
  Start := SDL_GetTicks();
  Check(not Camera.Stop() and (SDL_GetTicks() - Start >= 500) and CameraMayBeOn() and CameraBusy() and (Closed = 0),
        'camera: an open one gets time to stop, and it is known that it may be on');
  RTLEventSetEvent(DriverAnswers);
  if not IsThere(Counts(Freed, 1), 'camera: the driver answers') then
    Exit;
  Check(IsReleased() and not CameraBusy() and not CameraMayBeOn(), 'camera: it is switched off when the driver answers');

  // no more pictures, given up, and the player tries it again
  Use(fmHangs);
  if not IsThere(Reaches(csRunning) and Reaches(csLost), 'camera: the driver does not return a later picture') then
    Exit;
  Check(not Camera.Stop() and CameraMayBeOn(), 'camera: it may be on');
  Camera.CancelTimeout := 3000;
  Camera.Start(TFakeCamera.Create(fmGood));
  Check(Reaches(csWaiting) and CameraMayBeOn(), 'camera: also while the next one waits');
  Check(Camera.Stop() and (Opened = 1) and (Freed = 1) and CameraMayBeOn(), 'camera: and after that was cancelled');
  RTLEventSetEvent(DriverAnswers);
  if not IsThere(Counts(Freed, 2), 'camera: the driver answers again') then
    Exit;
  Check((Opened = 1) and (Closed = 1) and not CameraBusy() and not CameraMayBeOn(), 'camera: then it is off');

  // given up while it was opened, and the driver opens it later but does not close it
  Use(fmHangsLater);
  if not IsThere(Counts(Opened, 1), 'camera: the driver opens it') then
    Exit;
  Camera.CancelTimeout := 100;
  Check(not Camera.Stop() and not CameraMayBeOn(), 'camera: it is not open yet');
  RTLEventSetEvent(DriverAnswers);
  Check(MayBeOn(true) and (Closed = 0), 'camera: later it may be on');
  RTLEventSetEvent(DriverAnswers);
  if not IsThere(Counts(Freed, 1), 'camera: the driver closes it') then
    Exit;
  Check(IsReleased() and not CameraMayBeOn(), 'camera: and then it is off');
  Camera.StopTimeout := 3000;
  Camera.CancelTimeout := 3000;

  Use(fmStuck);
  if not IsThere(Counts(Opened, 1), 'camera: the driver is asked') then
    Exit;
  Camera.CancelTimeout := 100;
  Start := SDL_GetTicks();
  Check(not Camera.Stop() and (SDL_GetTicks() - Start < 1000), 'camera: cancelling does not wait for the driver');
  Check(not CameraMayBeOn(), 'camera: it was not open yet');
  Check((Camera.GetState() = csOff) and (Closed = 0) and CameraBusy(), 'camera: it is given up');
  Camera.CancelTimeout := 3000;

  // the sing screen and a second dialog must not use the library now
  OldCapture := Pointer(cvCreateCameraCapture);
  Pointer(cvCreateCameraCapture) := @CountCaptures;
  Captures := 0;
  Ini.WebCamID := 1;
  SingWebcam := TWebcam.Create();
  SingWebcam.Restart();
  Check(CameraBusy() and (Captures = 0) and (SingWebcam.Capture = nil) and
        (SingWebcam.GetProblem() = 'SING_OPTIONS_WEBCAM_BUSY'), 'camera: other screens do not open it meanwhile');
  Camera.Start(TFakeCamera.Create(fmGood));
  Check(Reaches(csWaiting) and (Opened = 1), 'camera: a second dialog waits');
  Check(Camera.Stop() and (Opened = 1) and (Freed = 1) and CameraBusy(),
        'camera: the second one can be cancelled');
  Camera.Start(TFakeCamera.Create(fmGood));
  Check(Reaches(csWaiting) and (Opened = 1), 'camera: a third dialog waits');
  RTLEventSetEvent(DriverAnswers);
  Good := Counts(Freed, 2);
  Check(Good and (Closed = 1), 'camera: the first one is switched off when the driver answers');
  if Good then
  begin
    RTLEventDestroy(DriverAnswers);
    Check(Reaches(csRunning) and (Opened = 2), 'camera: then the third one has pictures');
    Check(Camera.Stop() and (Closed = 2) and (Freed = 3) and not CameraBusy(), 'camera: and is switched off');
    SingWebcam.Restart();
    Check((Captures = 1) and (SingWebcam.GetProblem() = 'SING_OPTIONS_WEBCAM_NO_WEBCAM'), 'camera: other screens can open it again');
  end;
  SingWebcam.Free;
  Ini.WebCamID := 0;
  Pointer(cvCreateCameraCapture) := OldCapture;
  if not Good then
    Exit; // the thread may still wait for the event, so nothing is freed

  Use(fmGood);
  Check(Reaches(csRunning), 'camera: another one works after that');
  Camera.StopTimeout := 3000;
  Camera.Free;
  Check(IsReleased(), 'camera: it is off after the end of the dialog');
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

  // the settings cannot be written, here because the file is a folder
  Digests[1] := '4567';
  Path(TestDir + 'folder.ini').CreateDirectory();
  Ini.Filename := Path(TestDir + 'folder.ini');
  Check(not Ini.SavePlayers(1, NAMES, COLORS, LEVELS, Digests, Files, Shared) and (Ini.PlayerAvatar[1] = '4567'),
        'players: used and reported if they cannot be saved');
  Ini.Filename := Path(TestDir + 'players.ini');
  {$IFDEF MSWINDOWS}
  FileSetAttr(TestDir + 'players.ini', faReadOnly);
  Check(not Ini.SavePlayers(1, NAMES, COLORS, LEVELS, Digests, Files, Shared) and (Saved('PlayerAvatar', 'P2') = ''),
        'players: read-only settings are reported');
  FileSetAttr(TestDir + 'players.ini', 0);
  {$ENDIF}
  Check(Ini.SavePlayers(1, NAMES, COLORS, LEVELS, Digests, Files, Shared) and (Saved('PlayerAvatar', 'P2') = '4567'),
        'players: and saved again after that');
end;

function NewSurface(Width, Height: integer): PSDL_Surface;
begin
  Result := SDL_CreateRGBSurface(0, Width, Height, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
end;

procedure SetPixel(Image: PSDL_Surface; X, Y: integer; R, G, B: byte; A: byte = 255);
var
  Target: PByte;
begin
  Target := PByte(Image^.pixels) + Y * Image^.pitch + X * 4;
  Target[0] := R;
  Target[1] := G;
  Target[2] := B;
  Target[3] := A;
end;

function GetPixel(Image: PSDL_Surface; X, Y: integer): cardinal; // $AABBGGRR
begin
  Result := LEtoN(PLongWord(PByte(Image^.pixels) + Y * Image^.pitch + X * 4)^);
end;

procedure TestTransparentPictures;
var
  Image, Colored, Loaded: PSDL_Surface;
  FileName: IPath;
begin
  Image := NewSurface(24, 24);
  SDL_FillRect(Image, nil, $FF302010);
  Check(not IsTransparent(Image), 'transparent: an ordinary picture is not');
  Colored := AddBackground(Image, 1, 0.5, 0);
  Check(GetPixel(Colored, 3, 3) = $FF302010, 'transparent: an ordinary picture does not change');
  SDL_FreeSurface(Colored);

  SetPixel(Image, 5, 5, 0, 0, 0, 0);
  SetPixel(Image, 6, 5, 200, 100, 0, 128);
  Check(IsTransparent(Image), 'transparent: one pixel is enough');
  Colored := AddBackground(Image, 0, 0, 1);
  Check((GetPixel(Colored, 5, 5) = $FFFF0000) and (GetPixel(Colored, 6, 5) = $FF7F3264) and
        (GetPixel(Colored, 7, 5) = $FF302010), 'transparent: the color is behind the picture');
  SDL_FreeSurface(Colored);
  Colored := AddFrame(Image, 0, 1, 0);
  Check((GetPixel(Colored, 0, 9) = $FF00FF00) and (GetPixel(Colored, 5, 5) = $FF00FF00) and
        (GetPixel(Colored, 7, 5) = $FF302010) and not IsTransparent(Colored), 'transparent: also with a frame');
  SDL_FreeSurface(Colored);

  FileName := SavePhoto(Path(TestDir + 'transparent'), Image, Now());
  Loaded := LoadAvatarImage(FileName, 24);
  Check((Loaded <> nil) and (GetPixel(Loaded, 5, 5) = 0) and (GetPixel(Loaded, 6, 5) = $800064C8) and
        (GetPixel(Loaded, 7, 5) = $FF302010), 'transparent: saved and loaded');
  if Loaded <> nil then
    SDL_FreeSurface(Loaded);
  SDL_FreeSurface(Image);
end;

{ A drawn figure in front of a pattern, another one beside it. The same as
  test_picture in dists/convert_cutout_network.py }
function DrawTestPicture(): PSDL_Surface;

  procedure Ellipse(CX, CY, RX, RY: integer; R, G, B: byte);
  var
    X, Y: integer;
  begin
    for Y := Max(CY - RY, 0) to Min(CY + RY, 511) do
      for X := Max(CX - RX, 0) to Min(CX + RX, 511) do
        if Sqr(Int64(X - CX) * RY) + Sqr(Int64(Y - CY) * RX) <= Sqr(Int64(RX) * RY) then
          SetPixel(Result, X, Y, R, G, B);
  end;

  procedure Figure(CX, CY: integer; R, G, B: byte);
  var
    Side: integer;
  begin
    Ellipse(CX, CY + 330, 170, 190, R, G, B);
    Ellipse(CX, CY + 110, 34, 60, 205, 150, 120);
    Ellipse(CX, CY - 20, 88, 108, 60, 40, 30);
    Ellipse(CX, CY + 12, 70, 92, 224, 172, 140);
    for Side := 0 to 1 do
    begin
      Ellipse(CX - 28 + 56 * Side, CY - 4, 12, 7, 245, 245, 245);
      Ellipse(CX - 28 + 56 * Side, CY - 4, 6, 6, 50, 40, 40);
      Ellipse(CX - 28 + 56 * Side, CY - 24, 16, 4, 60, 40, 30);
    end;
    Ellipse(CX, CY + 28, 8, 14, 205, 150, 120);
    Ellipse(CX, CY + 62, 26, 8, 170, 60, 60);
  end;

var
  X, Y, Light: integer;
begin
  Result := NewSurface(512, 512);
  for Y := 0 to 511 do
    for X := 0 to 511 do
    begin
      Light := 12 * Ord((X div 32 + Y div 32) mod 2 = 0);
      SetPixel(Result, X, Y, 70 + X div 8 + Light, 110 + Y div 8 + Light, 150 - X div 16 + Light);
    end;
  Figure(470, 250, 40, 130, 60);
  Figure(256, 200, 170, 40, 50);
end;

type
  { cancels after a number of calls }
  TCancelAfter = class
    Calls: integer;
    function IsCancelled(): boolean;
  end;

function TCancelAfter.IsCancelled(): boolean;
begin
  Dec(Self.Calls);
  Result := Self.Calls < 0;
end;

function NetworkFile(): string;
begin
  Result := ExtractFilePath(ParamStr(0)) + 'person.wpn';
end;

function ReadBytes(const Name: string): TBytes;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(Name, fmOpenRead or fmShareDenyWrite);
  SetLength(Result, Stream.Size);
  Stream.ReadBuffer(Result[0], Length(Result));
  Stream.Free;
end;

procedure WriteBytes(const Name: string; const Data: TBytes);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(TestDir + Name, fmCreate);
  Stream.WriteBuffer(Data[0], Length(Data));
  Stream.Free;
end;

procedure TestNetwork;
type
  TReference = record
    X, Y, Value: integer;
  end;
const
  // printed by dists/convert_cutout_network.py --reference: results of the
  // original network at the edge of the figure, in thousandths
  REFERENCE: array[0..42] of TReference = (
    (X: 256; Y: 72; Value: 143), (X: 277; Y: 75; Value: 794), (X: 298; Y: 85; Value: 311),
    (X: 195; Y: 102; Value: 877), (X: 185; Y: 116; Value: 605), (X: 336; Y: 135; Value: 155),
    (X: 340; Y: 147; Value: 210), (X: 343; Y: 196; Value: 743), (X: 171; Y: 208; Value: 787),
    (X: 175; Y: 223; Value: 228), (X: 179; Y: 233; Value: 387), (X: 185; Y: 244; Value: 831),
    (X: 192; Y: 254; Value: 580), (X: 194; Y: 256; Value: 809), (X: 197; Y: 262; Value: 384),
    (X: 311; Y: 269; Value: 284), (X: 208; Y: 279; Value: 460), (X: 222; Y: 293; Value: 120),
    (X: 224; Y: 331; Value: 240), (X: 286; Y: 339; Value: 874), (X: 288; Y: 343; Value: 194),
    (X: 213; Y: 346; Value: 131), (X: 204; Y: 349; Value: 425), (X: 191; Y: 354; Value: 388),
    (X: 185; Y: 357; Value: 313), (X: 180; Y: 360; Value: 313), (X: 170; Y: 366; Value: 597),
    (X: 164; Y: 370; Value: 685), (X: 357; Y: 377; Value: 846), (X: 370; Y: 389; Value: 148),
    (X: 132; Y: 400; Value: 242), (X: 124; Y: 410; Value: 410), (X: 118; Y: 419; Value: 564),
    (X: 397; Y: 424; Value: 598), (X: 402; Y: 433; Value: 711), (X: 106; Y: 440; Value: 132),
    (X: 102; Y: 449; Value: 621), (X: 413; Y: 457; Value: 282), (X: 95; Y: 468; Value: 424),
    (X: 93; Y: 476; Value: 766), (X: 90; Y: 489; Value: 338), (X: 424; Y: 500; Value: 373),
    (X: 425; Y: 509; Value: 817));
var
  Network: TNetwork;
  Image: PSDL_Surface;
  Values, Fast, Slow: TSingles;
  Difference, Worst: single;
  I, J: integer;
  Start, TimeFast: cardinal;
  Data, Damaged: TBytes;
  Cancel: TCancelAfter;
  Good: boolean;

  function IsRefused(const Name: string): boolean;
  var
    Loaded: TNetwork;
  begin
    Result := false;
    try
      Loaded := LoadPersonNetwork(Path(Name));
      Loaded.Free;
    except
      on E: Exception do
        Result := true;
    end;
  end;

  { without weights, see dists/convert_cutout_network.py for the numbers }
  function MakeNetwork(const Numbers: array of longint): TBytes;
  var
    I, Value: longint;
  begin
    SetLength(Result, 4 + Length(Numbers) * 4);
    Move('WPN1', Result[0], 4);
    for I := 0 to High(Numbers) do
    begin
      Value := NtoLE(Numbers[I]);
      Move(Value, Result[4 + I * 4], 4);
    end;
  end;

  { an error message, but no crash. A changed file can also be valid }
  function IsHandled(const Content: TBytes): boolean;
  var
    Loaded: TNetwork;
  begin
    try
      Loaded := TNetwork.Create(Content, 512, 512, 4);
      Loaded.Free;
      Result := true;
    except
      on E: Exception do
        Result := E is ENetwork;
    end;
  end;

begin
  Network := LoadPersonNetwork(Path(NetworkFile()));
  Image := DrawTestPicture();
  Values := PrepareInput(Image);
  SDL_FreeSurface(Image);
  Start := SDL_GetTicks();
  Fast := Network.Run(Values);
  TimeFast := SDL_GetTicks() - Start;
  Network.Portable := true;
  Start := SDL_GetTicks();
  Slow := Network.Run(Values);
  WriteLn('        time of the network: ', TimeFast, ' ms, portable: ', SDL_GetTicks() - Start, ' ms');
  Check((Length(Fast) = 512 * 512) and (Length(Slow) = 512 * 512), 'network: size of the result');

  Worst := 0;
  for I := 0 to High(REFERENCE) do
  begin
    J := REFERENCE[I].Y * 512 + REFERENCE[I].X;
    Worst := Max(Worst, Max(Abs(Fast[J] - REFERENCE[I].Value / 1000), Abs(Slow[J] - REFERENCE[I].Value / 1000)));
  end;
  Check(Worst < 0.002, 'network: the results of the original one (' + FloatToStrF(Worst, ffFixed, 8, 6) + ')');
  Worst := 0;
  for I := 0 to High(Fast) do
  begin
    Difference := Abs(Fast[I] - Slow[I]);
    if not (Difference <= Worst) then
      Worst := Difference;
  end;
  Check(Worst < 0.0002, 'network: the same with and without special instructions (' + FloatToStrF(Worst, ffFixed, 8, 6) + ')');
  Network.Portable := false;
  Slow := Network.Run(Values);
  Check(CompareMem(@Fast[0], @Slow[0], Length(Fast) * SizeOf(single)), 'network: always the same result');

  Cancel := TCancelAfter.Create;
  Good := true;
  for I := 0 to 3 do
  begin
    Cancel.Calls := I * 1000;
    Good := Good and (Network.Run(Values, @Cancel.IsCancelled) = nil) and (Cancel.Calls = -1);
  end;
  Cancel.Free;
  Slow := Network.Run(Values);
  Check(Good and CompareMem(@Fast[0], @Slow[0], Length(Fast) * SizeOf(single)), 'network: cancelled, and usable again');
  Network.Free;

  Data := ReadBytes(NetworkFile());
  Check(IsRefused(TestDir + 'missing.wpn'), 'network: missing file');
  Damaged := Copy(Data, 0, Length(Data) - 1);
  WriteBytes('short.wpn', Damaged);
  Check(IsRefused(TestDir + 'short.wpn') and IsHandled(Damaged), 'network: incomplete file');
  Damaged := Copy(Data);
  Damaged[Length(Damaged) div 2] := Damaged[Length(Damaged) div 2] xor 1;
  WriteBytes('changed.wpn', Damaged);
  Check(IsRefused(TestDir + 'changed.wpn'), 'network: one changed bit');
  WriteFile('empty.wpn', '');
  Check(IsRefused(TestDir + 'empty.wpn') and IsHandled(nil), 'network: empty file');

  // small networks: "multiply" with a full second input that has one row, and with
  // the mean of each channel
  Network := TNetwork.Create(MakeNetwork([1, 2, 0, 1,
    3, 0, 0, 1, 0, 0, 0, 0, 1, 3, 1, 1]), 1, 3, 1);
  Slow := Network.Run(TSingles.Create(2, 3, 5));
  Network.Free;
  Check((Length(Slow) = 3) and (Slow[0] = 4) and (Slow[1] = 9) and (Slow[2] = 25), 'network: multiply one row');
  Network := TNetwork.Create(MakeNetwork([2, 3, 0, 2,
    5, 0, -1, 1, 0, 0, 0, 0, 1, 1, 2, 2,
    3, 0, 1, 2, 0, 0, 0, 0, 2, 1, 2, 2]), 2, 1, 2);
  Slow := Network.Run(TSingles.Create(1, 10, 3, 30));
  Network.Free;
  Check((Length(Slow) = 4) and (Slow[0] = 2) and (Slow[1] = 200) and (Slow[2] = 6) and (Slow[3] = 600),
        'network: multiply with one value per channel');
  // without the comparison of the content
  Good := true;
  for I := 0 to 67 do // the header and the first step
    for J := 0 to 2 do
    begin
      Damaged := Copy(Data);
      case J of
        0: Damaged[I] := Damaged[I] xor 1;
        1: Damaged[I] := $7F;
        2: Damaged[I] := $FF;
      end;
      Good := Good and IsHandled(Damaged);
    end;
  for I := 1 to 60 do
    Good := Good and IsHandled(Copy(Data, 0, I * I * 7));
  Check(Good, 'network: nothing in a file leads to a crash');
end;

procedure TestCutout;
var
  Image, Cut, Small: PSDL_Surface;
  Mask: TSingles;
  X, Y, I: integer;
  Good, Clean: boolean;
  Cutout: TCutout;
  Network: TNetwork;
  Start: cardinal;
  State: TCutoutState;

  procedure Fill(X1, Y1, X2, Y2: integer; Value: single);
  var
    X, Y: integer;
  begin
    for Y := Y1 to Y2 do
      for X := X1 to X2 do
        Mask[Y * 512 + X] := Value;
  end;

  function WaitForEnd(): TCutoutState;
  begin
    Start := SDL_GetTicks();
    repeat
      SDL_Delay(5);
      Result := Cutout.GetState();
    until (Result <> cuWorking) or (SDL_GetTicks() - Start > 60000);
  end;

begin
  SetLength(Mask, 512 * 512);
  Fill(0, 0, 511, 511, 0);
  Fill(156, 100, 356, 511, 1);
  Fill(357, 100, 357, 511, 0.3); // soft edge
  Fill(420, 100, 500, 300, 1);   // somebody else
  Check(KeepPerson(Mask) and (Mask[300 * 512 + 256] = 1) and (Mask[300 * 512 + 357] = single(0.3)) and
        (Mask[200 * 512 + 450] = 0), 'cut-out: only the person in the middle stays');
  Fill(0, 0, 511, 511, 0);
  Check(not KeepPerson(Mask), 'cut-out: nobody');
  Fill(420, 0, 511, 511, 1);
  Check(not KeepPerson(Mask), 'cut-out: nobody in the middle');
  Fill(216, 0, 296, 511, 1);
  Check(not KeepPerson(Mask), 'cut-out: an object that is narrower than a head');
  Fill(0, 0, 511, 511, 1);
  Check(not KeepPerson(Mask), 'cut-out: the whole photo is no person');

  // blue background that shines through at the edge
  Image := NewSurface(512, 512);
  SDL_FillRect(Image, nil, $FFFF0000);
  Fill(0, 0, 511, 511, 0);
  Fill(156, 100, 356, 511, 1);
  for Y := 100 to 511 do
    for X := 156 to 356 do
      SetPixel(Image, X, Y, 200, 100, 0);
  for I := 1 to 3 do
  begin
    Fill(356 + I, 100, 356 + I, 511, 1 - I / 4);
    for Y := 100 to 511 do
      SetPixel(Image, 356 + I, Y, 200 - 50 * I, 100 - 25 * I, 64 * I);
  end;
  Cut := ApplyMask(Image, Mask);
  Good := (GetPixel(Cut, 256, 300) = $FF0064C8) and (GetPixel(Cut, 20, 20) = 0) and
    InRange(GetPixel(Cut, 358, 300) shr 24, 100, 160);
  Clean := true;
  for Y := 0 to 511 do
    for X := 0 to 511 do
      Clean := Clean and ((GetPixel(Cut, X, Y) shr 16) and 255 < 40);
  Check(Good, 'cut-out: transparent background');
  Check(Clean, 'cut-out: nothing of the background is left in the colors');
  SDL_FreeSurface(Cut);
  SDL_FreeSurface(Image);

  // everything together, with the figure at the side
  Network := LoadPersonNetwork(Path(NetworkFile()));
  Image := DrawTestPicture();
  Cut := CutOutPerson(Network, Image);
  Check((Cut <> nil) and (GetPixel(Cut, 256, 212) = GetPixel(Image, 256, 212)) and
        (GetPixel(Cut, 256, 450) = GetPixel(Image, 256, 450)) and (GetPixel(Cut, 470, 260) = 0) and
        (GetPixel(Cut, 490, 500) = 0) and (GetPixel(Cut, 30, 30) = 0), 'cut-out: a figure beside another one');
  if Cut <> nil then
    SDL_FreeSurface(Cut);
  Small := SquareImage(Image, 240); // smaller than the network
  Cut := CutOutPerson(Network, Small);
  Check((Cut <> nil) and (Cut^.w = 240) and (GetPixel(Cut, 120, 100) = GetPixel(Small, 120, 100)) and
        (GetPixel(Cut, 220, 122) = 0) and (GetPixel(Cut, 14, 14) = 0), 'cut-out: a small photo');
  if Cut <> nil then
    SDL_FreeSurface(Cut);
  SDL_FreeSurface(Small);
  Network.Free;

  Cutout := TCutout.Create;
  Check((Cutout.GetState() = cuNone) and (Cutout.TakeResult() = nil), 'cut-out: nothing to do');
  Cutout.Start(Path(NetworkFile()), Image);
  SDL_FillRect(Image, nil, 0); // the thread has a copy
  State := WaitForEnd();
  Cut := Cutout.TakeResult();
  Check((State = cuDone) and (Cut <> nil) and (GetPixel(Cut, 256, 212) shr 24 = 255) and (GetPixel(Cut, 470, 260) = 0),
        'cut-out: in the background');
  Check(Cutout.TakeResult() = nil, 'cut-out: the result can be taken once');
  if Cut <> nil then
    SDL_FreeSurface(Cut);

  SDL_FreeSurface(Image);
  Image := DrawTestPicture();
  Good := true;
  for I := 0 to 24 do // at every moment, also before the thread runs
  begin
    Cutout.Start(Path(NetworkFile()), Image);
    SDL_Delay(I * I div 2);
    Start := SDL_GetTicks();
    if I mod 2 = 0 then
      Cutout.Cancel()
    else
      Cutout.Start(Path(NetworkFile()), Image);
    Good := Good and (SDL_GetTicks() - Start < 500);
  end;
  Cutout.Cancel();
  Check(Good and (Cutout.GetState() = cuNone), 'cut-out: cancelled at once');
  Cutout.Start(Path(TestDir + 'missing.wpn'), Image);
  Check((WaitForEnd() = cuNoNetwork) and (Cutout.TakeResult() = nil), 'cut-out: the network is missing');
  Cutout.Start(Path(TestDir + 'changed.wpn'), Image);
  Check(WaitForEnd() = cuNoNetwork, 'cut-out: the network is damaged');
  Cutout.Start(Path(NetworkFile()), Image);
  Check(WaitForEnd() = cuDone, 'cut-out: and it works again');
  Cutout.Start(Path(NetworkFile()), Image);
  Cutout.Free; // while it is working
  SDL_FreeSurface(Image);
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

  // never opens a real camera, and macOS could ask for the permission
  {$IFDEF DARWIN}
  WriteLn('skipped  webcam: a missing camera is no error');
  {$ELSE}
  if FileExists('/dev/video63') or (GetEnvironmentVariable('WORLDPARTY_WEBCAM') <> '') then
    WriteLn('skipped  webcam: a missing camera is no error')
  else
  begin
    Capture := cvCreateCameraCapture(63);
    Check(Capture = nil, 'webcam: a missing camera is no error');
  end;
  {$ENDIF}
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
    TestMoveSupport;
    TestPhotoFiles;
    TestPhotoMemory;
    TestDeletedPictures;
    TestFoldersThatKeepFiles;
    TestFrames;
    TestPhotoCamera;
    TestSavePlayers;
    TestTransparentPictures;
    TestNetwork;
    TestCutout;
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
