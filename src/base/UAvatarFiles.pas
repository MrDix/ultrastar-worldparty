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

unit UAvatarFiles;

{* The pictures of the players: which files are offered, which one belongs to a
 * player, and how a file becomes a square picture. Works without window, see
 * tests/UnitTests.pas. The textures are in UAvatars.
 *
 * Everywhere 0 is the player logo and 1..n is an own picture, so the logo is
 * always the first choice and the default. *}

interface

{$MODE OBJFPC}

{$I switches.inc}

uses
  sdl2,
  SysUtils,
  UPath;

const
  // files that are larger are no pictures of a player
  DELETED_FOLDER = 'deleted'; // for pictures that were deleted in the game
  MAX_AVATAR_BYTES = 64 * 1024 * 1024;
  // the decoded picture has to fit into the memory of a 32 bit process
  MAX_AVATAR_PIXELS = 64 * 1000 * 1000;

type
  TFileResult = (
    frDone,
    frTaken, // there already is something with this name, another one may work
    frFailed // another name would not help
  );

  TAvatarFile = record
    Name: UTF8String; // without folder
    MD5: string;
    Shared: boolean; // from the folder of the game, not from that of the user
    AlsoShared: boolean; // of the user, and the folder of the game has the same file
    FileName: IPath;
  end;
  TAvatarFiles = array of TAvatarFile;

  TImageInfo = record
    Width, Height: integer;
    Orientation: integer; // 1..8 as in EXIF, 1: upright
  end;

{ the pictures in the folder of the user and in the folder of the game, sorted
  by name within each folder. The same file in both folders is listed once }
function FindAvatarFiles(const Folders: array of IPath): TAvatarFiles;
{ Number of the picture that was saved for a player: the same file, or the same
  content with another name or in the other folder, or another content with the
  same name in the same folder. Otherwise 0, the logo. Settings without folder
  belong to the folder of the user }
function FindAvatar(const Files: TAvatarFiles; const Name: UTF8String; const MD5: string;
  Shared: boolean = false): integer;
{ What has to be saved for a player. Only a picture (or the logo, then Picture is
  empty) that the player has chosen replaces the saved one. Otherwise the saved
  one stays as it is, even if its file is missing or has changed. Only if the
  same picture has another name or folder now, or an older version has saved
  only the MD5, the current name and folder are saved }
function AvatarToSave(const Saved, Picture: TAvatarFile; Chosen: boolean): TAvatarFile;
{ a random own picture, another one than the current if there is one, or the
  current number if there are no own pictures }
function RandomAvatar(Count, Current: integer): integer;
{ distance of an entry of the carousel to its center. Entries is the number of
  all entries, the logo included }
function CarouselDistance(Entry, Entries: integer; Center: real): real;

{ Reads name and MD5 of a picture. False if the file is not usable or if it was
  part of an old version of the game }
function ReadAvatarFile(const FileName: IPath; out Avatar: TAvatarFile): boolean;

{ Whether photos can be saved in the folder, which is created if necessary }
function CanSavePhoto(const Folder: IPath): boolean;
{ Gives a file another name. The system does it in one step and refuses a name
  that is taken, so a file of another program is never replaced. Fails on Unix if
  the file system does not support this }
function MoveToNewName(const Source, Target: IPath): TFileResult;
{ a photo as PNG file in the memory, or nil }
function EncodePhoto(Image: PSDL_Surface): TBytes;
{ Saves this file in the folder and describes it. False if that is not possible.
  An existing file is never changed. On Unix only the owner can read the photo }
function SavePhoto(const Folder: IPath; const Data: TBytes; Time: TDateTime; out Avatar: TAvatarFile): boolean;
{ Moves a picture, and its copy with the same name in another one of the
  folders, into the subfolder DELETED_FOLDER of its folder. The game never reads,
  overwrites or empties this subfolder. A file that is already gone is no error.
  False if that is not possible, or if the file is another picture now. All files
  are where they were then, if they can be moved back }
function MoveToDeleted(const Folders: array of IPath; const Avatar: TAvatarFile): boolean;

{ size and orientation of a JPEG or PNG file, without decoding it }
function ReadImageInfo(const FileName: IPath; out Info: TImageInfo): boolean;
{ the square in the middle of the picture, at most Size pixels wide, as
  SDL_PIXELFORMAT_ABGR8888, or nil if the file is not usable }
function LoadAvatarImage(const FileName: IPath; Size: integer): PSDL_Surface;
{ the square in the middle of the picture, at most Size pixels wide, as
  SDL_PIXELFORMAT_ABGR8888, or nil }
function SquareImage(Source: PSDL_Surface; Size: integer): PSDL_Surface;
{ whether the background, or a part of it, was cut out }
function IsTransparent(Image: PSDL_Surface): boolean;
{ a copy of the picture without transparency: the color is behind it, its parts
  are 0..1 }
function AddBackground(Image: PSDL_Surface; R, G, B: real): PSDL_Surface;
{ the same with a frame in this color }
function AddFrame(Image: PSDL_Surface; R, G, B: real): PSDL_Surface;

{$IFDEF UNIX}
var
  // only for tests: MoveToNewName fails with this error of the system
  TestMoveError: longint = 0;
{$ENDIF}

implementation

uses
  {$IFDEF MSWINDOWS}
  Windows,
  {$ELSE}
  BaseUnix,
  {$ENDIF}
  {$IFDEF LINUX}
  syscall,
  {$ENDIF}
  Classes,
  Math,
  md5,
  SDL2_image,
  UFilesystem,
  UImage,
  ULog;

const
  // MD5 of the pictures that were part of the game up to version 24.09. They
  // are not offered any more, even if the files are still there because a new
  // version was unpacked over an old one. See tests/check_old_avatars.py
  OLD_AVATARS: array[0..55] of string = (
    '01664747c945a1543df504df9da39882', '0466a439469858186bef83a8f70f761b',
    '057b3d35b1420093fe9ab02f453b19fe', '05903afbdec54c99174da3f1bebbe3e9',
    '093fbcbec71bbea5c386c10908aae896', '0dbdb81858298bfab68ca74cbb372bca',
    '0f3a374a25e49cd8d84bfc08e9fc279d', '0ff5d2545d7b9c7c8f661622c28fef15',
    '119ef05d8ea6b6cbcbea733bcd54b25e', '1e294d28af6df62b98679b307fa83780',
    '1f0d75b8aa270bff4a7bd3708d0e0853', '202a90147003916056fffe4e29667df3',
    '224c3fc0f0714da976afdaa7e97a069e', '244ab9f6d2e6f5be1cc4d43d7a7a467d',
    '251d7294394687775687c5e4b773bb88', '25fd0462b1eb31f5834aebcd0600b3f9',
    '27df1e2d62fb586cf843f61635d87253', '2dfe351c88a221a99710f67b69b399fc',
    '490b12124bbf5cccfef6b3b058ce6f96', '4c09908e1b03488055b4d11f43a4b192',
    '4c8c7fd4158198712a6b7d0d3067c9be', '546e2b51da6135d1b3ecd145cf1992fe',
    '574e4c493dec28504dc3062943cf107f', '6358ee4d83e1c1ead1f274472a575d8d',
    '64d9d754de0dd5baf3999295ae141d7c', '65b543c1a9faed4eb6a155dcd31d6fc1',
    '6bcc3b949cd61a054294ae46d09dbb22', '71072dcc5d68be6a17ba8f56836a3df2',
    '7a3219fb45a4fd9a316eb01e407b8b63', '7aa7828c6b2219ebdda0d22a091ede2c',
    '7d42cb24dd97826d523031523d3dec88', '7e2bc31f8fe2b00400159ab34ad33fd8',
    '81403b4284146c4e5c7070e974487995', '8674f83e6e598821b90280cb21da5771',
    '88f0fc29a035d586f3e8b4e0c0a7f37a', '8dfe48b613fb6fa12e921c5b4149fb2d',
    '98df85c542a989962a149b77e2d86af4', '9fd87708099f9780afa4bfdabab5f4d9',
    'a2eaa67f6dd35a3d6f2024592145cad0', 'a40e9b870c3db7acb2132ffc9b84c8ae',
    'b8534e2918e8ff1788922996c71e4f56', 'bb624117f54119b44760e610735a3e7a',
    'bbf708cf7c00bd43f982a9a46da38fc7', 'c04d2909848f1004c15bfb5aff8bec1f',
    'c93e8b97b4f1836b6df41b124dd7b3f7', 'cae36ce5beaefd15a7794b4025a7904e',
    'd41d6d2bd9350a8be132f8a0874f7add', 'd79467c4a5e8c66fc3b333d73ce70bfc',
    'e0960440e97d91eb2d000092def68a4e', 'e11e2a5ba77f8808d09352b43a93d871',
    'e87a5a9a633b28c407ddba6e855cce89', 'ec86aa080d1139d26169d90fb6b1e50f',
    'ed13041b17a4d0dbdbe59dba1bff2cc3', 'ef4296a224b6c326770c15de1dfeb47b',
    'f39634be5127b01934f46707ef3c2e67', 'fb6a9f8d44ea13b72ed5133dba87f32f'
  );

function IsOldAvatar(const MD5: string): boolean;
var
  Old: string;
begin
  Result := true;
  for Old in OLD_AVATARS do
    if Old = MD5 then
      Exit;
  Result := false;
end;

function FileMD5(const FileName: IPath): string;
var
  Stream: TBinaryFileStream;
  Context: TMD5Context;
  Digest: TMD5Digest;
  Buffer: array[0..65535] of byte;
  Count: longint;
begin
  // not MD5File, as it does not support all characters in names on Windows
  Stream := TBinaryFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    MD5Init(Context);
    repeat
      Count := Stream.Read(Buffer, SizeOf(Buffer));
      if Count > 0 then
        MD5Update(Context, Buffer, Count);
    until Count <= 0;
    MD5Final(Context, Digest);
  finally
    Stream.Free;
  end;
  Result := MD5Print(Digest);
end;

function ReadAvatarFile(const FileName: IPath; out Avatar: TAvatarFile): boolean;
var
  Image: TImageInfo;
begin
  Result := false;
  Avatar.Name := FileName.GetName().ToUTF8();
  Avatar.Shared := false;
  Avatar.AlsoShared := false;
  Avatar.FileName := FileName;
  if not ReadImageInfo(FileName, Image) or (Int64(Image.Width) * Image.Height > MAX_AVATAR_PIXELS) then
  begin
    Log.LogWarn('Not a picture or too large: "' + FileName.ToNative() + '"', 'ReadAvatarFile');
    Exit;
  end;

  try
    Avatar.MD5 := FileMD5(FileName);
  except
    on E: Exception do
    begin
      Log.LogWarn('Cannot read "' + FileName.ToNative() + '": ' + E.Message, 'ReadAvatarFile');
      Exit;
    end;
  end;
  Result := not IsOldAvatar(Avatar.MD5);
end;

procedure AddFolder(const Folder: IPath; Shared: boolean; var Files: TAvatarFiles);
var
  Iterator: IFileIterator;
  Info: TFileInfo;
  Avatar: TAvatarFile;
  Extension: string;
  First, I: integer;
  Known: boolean;
begin
  First := Length(Files);
  Iterator := FileSystem.FileFind(Folder.Append('*'), 0);
  while Iterator.HasNext() do
  begin
    Info := Iterator.Next();
    // not as pattern, that would miss names like PHOTO.JPG on Linux
    Extension := LowerCase(Info.Name.GetExtension().ToUTF8());
    if (Extension <> '.jpg') and (Extension <> '.jpeg') and (Extension <> '.png') then
      Continue;

    if Info.Size > MAX_AVATAR_BYTES then
    begin
      Log.LogWarn('Too large: "' + Folder.Append(Info.Name).ToNative() + '"', 'FindAvatarFiles');
      Continue;
    end;
    if not ReadAvatarFile(Folder.Append(Info.Name), Avatar) then
      Continue;
    Avatar.Shared := Shared;

    // the same file in both folders is offered once
    Known := false;
    for I := 0 to First - 1 do
      if (Files[I].Name = Avatar.Name) and (Files[I].MD5 = Avatar.MD5) then
      begin
        Files[I].AlsoShared := true;
        Known := true;
      end;
    if Known then
      Continue;

    I := Length(Files);
    SetLength(Files, I + 1);
    while (I > First) and (CompareText(Files[I - 1].Name, Avatar.Name) > 0) do
    begin
      Files[I] := Files[I - 1];
      Dec(I);
    end;
    Files[I] := Avatar;
  end;
end;

function FindAvatarFiles(const Folders: array of IPath): TAvatarFiles;
var
  I, J: integer;
  Known: boolean;
begin
  Result := nil;
  for I := 0 to High(Folders) do
  begin
    if (Folders[I] = nil) or Folders[I].IsUnset() then
      Continue;
    // both folders are the same in portable mode
    Known := false;
    for J := 0 to I - 1 do
      Known := Known or ((Folders[J] <> nil) and Folders[J].Equals(Folders[I]));
    if not Known then
      AddFolder(Folders[I], I > 0, Result)
    else
      for J := 0 to High(Result) do
        Result[J].AlsoShared := true;
  end;
end;

function IsInFolder(const Avatar: TAvatarFile; Shared: boolean): boolean;
begin
  Result := (Avatar.Shared = Shared) or (Shared and Avatar.AlsoShared);
end;

function FindAvatar(const Files: TAvatarFiles; const Name: UTF8String; const MD5: string;
  Shared: boolean): integer;
var
  I: integer;
begin
  if (Name <> '') and (MD5 <> '') then
    for I := 0 to High(Files) do
      if (Files[I].Name = Name) and (Files[I].MD5 = MD5) then
        Exit(I + 1);
  // renamed, or saved by an older version, which only knew the MD5
  if MD5 <> '' then
    for I := 0 to High(Files) do
      if Files[I].MD5 = MD5 then
        Exit(I + 1);
  // Replaced by another picture. One with this name in the other folder is not
  // the picture of the player.
  if Name <> '' then
  begin
    for I := 0 to High(Files) do
      if IsInFolder(Files[I], Shared) and (Files[I].Name = Name) then
        Exit(I + 1);
    for I := 0 to High(Files) do
      if IsInFolder(Files[I], Shared) and SameText(Files[I].Name, Name) then
        Exit(I + 1);
  end;
  Result := 0;
end;

function AvatarToSave(const Saved, Picture: TAvatarFile; Chosen: boolean): TAvatarFile;
var
  Same: boolean;
begin
  Same := (Saved.MD5 <> '') and (Picture.MD5 = Saved.MD5);
  // the same file can be in both folders, then the saved folder stays
  if Same and (Picture.Name = Saved.Name) and IsInFolder(Picture, Saved.Shared) then
    Result := Saved
  else if Chosen or Same then
    Result := Picture
  else
    Result := Saved;
end;

function RandomAvatar(Count, Current: integer): integer;
begin
  if Count <= 0 then
    Exit(Current);
  if (Count = 1) or (Current < 1) or (Current > Count) then
    Exit(Random(Count) + 1);
  // one of the others
  Result := Random(Count - 1) + 1;
  if Result >= Current then
    Inc(Result);
end;

function CarouselDistance(Entry, Entries: integer; Center: real): real;
begin
  Result := Entry - Center;
  if Result < -Entries / 2 then
    Result := Result + Entries
  else if Result > Entries / 2 then
    Result := Result - Entries;
end;

{ orientation in the EXIF data of a JPEG file, 1 if there is none }
function ReadOrientation(const Data: TBytes): integer;
var
  BigEndian: boolean;

  function Value(Position: Int64; Count: integer): Int64;
  var
    I: integer;
  begin
    Result := 0;
    if (Position < 0) or (Position + Count > Length(Data)) then
      Exit;
    for I := 0 to Count - 1 do
      if BigEndian then
        Result := Result shl 8 or Data[Position + I]
      else
        Result := Result or Int64(Data[Position + I]) shl (8 * I);
  end;

const
  TIFF = 6; // position of the TIFF header, after "Exif" and two zeros
var
  Directory: Int64;
  I: integer;
begin
  Result := 1;
  if (Length(Data) < TIFF + 8) or (Data[0] <> Ord('E')) or (Data[1] <> Ord('x')) or
    (Data[2] <> Ord('i')) or (Data[3] <> Ord('f')) then
    Exit;
  BigEndian := Data[TIFF] = Ord('M');
  Directory := TIFF + Value(TIFF + 4, 4);
  for I := 0 to Value(Directory, 2) - 1 do
    if Value(Directory + 2 + I * 12, 2) = $0112 then
    begin
      Result := Value(Directory + 2 + I * 12 + 8, 2);
      if (Result < 1) or (Result > 8) then
        Result := 1;
      Exit;
    end;
end;

function ReadImageInfo(const FileName: IPath; out Info: TImageInfo): boolean;
var
  Stream: TBinaryFileStream;

  function ReadNumber(Count: integer): Int64;
  var
    I: integer;
    Buffer: array[0..3] of byte;
  begin
    Stream.ReadBuffer(Buffer, Count);
    Result := 0;
    for I := 0 to Count - 1 do
      Result := Result shl 8 or Buffer[I];
  end;

  procedure ReadJPEG();
  var
    Marker, Size: integer;
    Data: TBytes;
  begin
    while true do
    begin
      if ReadNumber(1) <> $FF then
        Exit;
      repeat
        Marker := ReadNumber(1);
      until Marker <> $FF;
      if (Marker = $01) or ((Marker >= $D0) and (Marker <= $D8)) then
        Continue; // without content
      if (Marker = $D9) or (Marker = $DA) then
        Exit; // the picture starts, but there was no size
      Size := ReadNumber(2) - 2;
      if Size < 0 then
        Exit;
      if (Marker >= $C0) and (Marker <= $CF) and not (Marker in [$C4, $C8, $CC]) then
      begin
        ReadNumber(1);
        Info.Height := ReadNumber(2);
        Info.Width := ReadNumber(2);
        Exit;
      end;
      if (Marker = $E1) and (Info.Orientation = 1) and (Size > 0) then
      begin
        SetLength(Data, Size);
        Stream.ReadBuffer(Data[0], Size);
        Info.Orientation := ReadOrientation(Data);
      end
      else
        Stream.Seek(Size, soFromCurrent);
    end;
  end;

var
  Signature: Int64;
begin
  Info.Width := 0;
  Info.Height := 0;
  Info.Orientation := 1;
  try
    Stream := TBinaryFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      Signature := ReadNumber(4);
      if Signature = $89504E47 then // PNG
      begin
        Stream.Seek(16, soFromBeginning);
        Info.Width := Min(ReadNumber(4), MaxInt);
        Info.Height := Min(ReadNumber(4), MaxInt);
      end
      else if Signature shr 16 = $FFD8 then
      begin
        Stream.Seek(2, soFromBeginning);
        ReadJPEG();
      end;
    finally
      Stream.Free;
    end;
  except
    on E: Exception do // for example the end of the file
      Info.Width := 0;
  end;
  Result := (Info.Width > 0) and (Info.Height > 0);
end;

function CreateSurface(Width, Height: integer): PSDL_Surface;
begin
  Result := SDL_CreateRGBSurface(0, Width, Height, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
end;

function PixelAt(Surface: PSDL_Surface; X, Y: integer): PByte; inline;
begin
  Result := PByte(Surface^.pixels) + Y * Surface^.pitch + X * 4;
end;

{ turns the square picture upright }
procedure Turn(var Image: PSDL_Surface; Orientation: integer);
var
  Turned: PSDL_Surface;
  X, Y, Last, SourceX, SourceY: integer;
begin
  if Orientation = 1 then
    Exit;
  Turned := CreateSurface(Image^.w, Image^.h);
  if Turned = nil then
    Exit;
  Last := Image^.w - 1;
  for Y := 0 to Last do
    for X := 0 to Last do
    begin
      SourceX := X;
      SourceY := Y;
      if Orientation >= 5 then
      begin
        SourceX := Y;
        SourceY := X;
      end;
      if Orientation in [2, 3, 7, 8] then
        SourceX := Last - SourceX;
      if Orientation in [3, 4, 6, 7] then
        SourceY := Last - SourceY;
      PLongWord(PixelAt(Turned, X, Y))^ := PLongWord(PixelAt(Image, SourceX, SourceY))^;
    end;
  SDL_FreeSurface(Image);
  Image := Turned;
end;

function SquareImage(Source: PSDL_Surface; Size: integer): PSDL_Surface;
var
  Rows: PSDL_Surface;
  Part: TSDL_Rect;
  Side, Left, Top, X, Y, SourceX, SourceY, FirstX, LastX, Count: integer;
  Sum: array[0..3] of cardinal;
  Pixel: PByte;
begin
  Side := Min(Source^.w, Source^.h);
  Left := (Source^.w - Side) div 2;
  Top := (Source^.h - Side) div 2;
  Size := Min(Size, Side);
  // converted in small parts, a copy of a large picture may not fit into memory
  Rows := CreateSurface(Side, Side div Size + 1);
  Result := CreateSurface(Size, Size);
  if (Rows <> nil) and (Result <> nil) then
  begin
    SDL_SetSurfaceBlendMode(Source, SDL_BLENDMODE_NONE);
    for Y := 0 to Size - 1 do
    begin
      Part.x := Left;
      Part.y := Top + Int64(Y) * Side div Size;
      Part.w := Side;
      Part.h := Top + Int64(Y + 1) * Side div Size - Part.y;
      SDL_FillRect(Rows, nil, 0);
      SDL_BlitSurface(Source, @Part, Rows, nil);
      for X := 0 to Size - 1 do
      begin
        // average of all pixels that become this one
        FirstX := Int64(X) * Side div Size;
        LastX := Int64(X + 1) * Side div Size - 1;
        FillChar(Sum, SizeOf(Sum), 0);
        for SourceY := 0 to Part.h - 1 do
        begin
          Pixel := PixelAt(Rows, FirstX, SourceY);
          for SourceX := FirstX to LastX do
          begin
            Inc(Sum[0], Pixel[0] * Pixel[3]);
            Inc(Sum[1], Pixel[1] * Pixel[3]);
            Inc(Sum[2], Pixel[2] * Pixel[3]);
            Inc(Sum[3], Pixel[3]);
            Inc(Pixel, 4);
          end;
        end;
        Count := (LastX - FirstX + 1) * Part.h;
        Pixel := PixelAt(Result, X, Y);
        if Sum[3] > 0 then
        begin
          Pixel[0] := Sum[0] div Sum[3];
          Pixel[1] := Sum[1] div Sum[3];
          Pixel[2] := Sum[2] div Sum[3];
        end;
        Pixel[3] := Sum[3] div cardinal(Count);
      end;
    end;
  end
  else if Result <> nil then
  begin
    SDL_FreeSurface(Result);
    Result := nil;
  end;
  if Rows <> nil then
    SDL_FreeSurface(Rows);
end;

function LoadAvatarImage(const FileName: IPath; Size: integer): PSDL_Surface;
var
  Info: TImageInfo;
  Source: PSDL_Surface;
begin
  Result := nil;
  if not ReadImageInfo(FileName, Info) or (Int64(Info.Width) * Info.Height > MAX_AVATAR_PIXELS) then
    Exit;
  Source := LoadImage(FileName);
  if Source = nil then
    Exit;
  Result := SquareImage(Source, Size);
  SDL_FreeSurface(Source);
  if Result <> nil then
    Turn(Result, Info.Orientation);
end;

type
  TPNGSignature = array[0..7] of byte;

const
  // limit for the numbers behind a name
  MAX_NAMES = 1000;

{$IFDEF MSWINDOWS}
{ the reason why a new name could not be used. The error of a folder with this
  name is "access denied" }
function NameResult(Error: DWORD; const FileName: IPath): TFileResult;
begin
  if (Error = ERROR_FILE_EXISTS) or (Error = ERROR_ALREADY_EXISTS) or FileName.IsDirectory() then
    Result := frTaken
  else
    Result := frFailed;
end;
{$ENDIF}

{ creates a file. On Unix only its owner can read it }
function CreateNewFile(const FileName: IPath; out Handle: THandle): TFileResult;
begin
  Result := frDone;
  {$IFDEF MSWINDOWS}
  Handle := CreateFileW(PWideChar(FileName.ToWide()), GENERIC_WRITE, 0, nil, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Result := NameResult(GetLastError(), FileName);
  {$ELSE}
  Handle := fpOpen(FileName.ToNative(), O_WRONLY or O_CREAT or O_EXCL, &600);
  if Handle < 0 then
    if fpGetErrno() = ESysEEXIST then
      Result := frTaken
    else
      Result := frFailed;
  {$ENDIF}
end;

{$IFDEF UNIX}
{$IFDEF DARWIN}
function renamex_np(Source, Target: PChar; Flags: cuint): cint; cdecl; external 'c' name 'renamex_np';
{$ENDIF}

{ Renames a file if the new name is free, in one step. Returns 0 or the error of
  the system. File systems without this function answer EINVAL or ENOTSUP }
function RenameIfFree(const Source, Target: RawByteString): cint;
{$IF DEFINED(DARWIN)}
const
  RENAME_EXCL = 4;
begin
  Result := 0;
  if renamex_np(PChar(Source), PChar(Target), RENAME_EXCL) <> 0 then
    Result := fpGetErrno();
end;
{$ELSEIF DEFINED(LINUX) AND (DEFINED(CPUX86_64) OR DEFINED(CPUI386) OR DEFINED(CPUARM) OR DEFINED(CPUAARCH64))}
const
  // renameat2 as system call, as older C libraries do not have it
  SYS_RENAMEAT2 = {$IF DEFINED(CPUX86_64)}316{$ELSEIF DEFINED(CPUI386)}353{$ELSEIF DEFINED(CPUARM)}382{$ELSE}276{$ENDIF};
  CURRENT_FOLDER = -100; // AT_FDCWD
  RENAME_NOREPLACE = 1;
begin
  Result := 0;
  if do_syscall(SYS_RENAMEAT2, TSysParam(CURRENT_FOLDER), TSysParam(PChar(Source)),
    TSysParam(CURRENT_FOLDER), TSysParam(PChar(Target)), RENAME_NOREPLACE) <> 0 then
    Result := fpGetErrno();
end;
{$ELSE}
begin
  Result := ESysENOSYS;
end;
{$ENDIF}
{$ENDIF}

function MoveToNewName(const Source, Target: IPath): TFileResult;
{$IFDEF UNIX}
var
  Error: cint;
{$ENDIF}
begin
  Result := frDone;
  {$IFDEF MSWINDOWS}
  if not MoveFileW(PWideChar(Source.ToWide()), PWideChar(Target.ToWide())) then // never replaces a file
    Result := NameResult(GetLastError(), Target);
  {$ELSE}
  Error := TestMoveError;
  if Error = 0 then
    Error := RenameIfFree(Source.ToNative(), Target.ToNative());
  if Error = ESysEEXIST then
    Result := frTaken
  else if Error <> 0 then
  begin
    // There is no other way without the risk to replace or delete a file that
    // another program puts there at the same time
    Log.LogWarn('"' + Source.ToNative() + '" cannot become "' + Target.ToNative() + '": ' +
      SysErrorMessage(Error) + ' (' + IntToStr(Error) + ')', 'MoveToNewName');
    Result := frFailed;
  end;
  {$ENDIF}
end;

{ the name of a file, with a number behind it from the second one on }
function NumberedName(const Stem, Extension: UTF8String; Number: integer): UTF8String;
begin
  Result := Stem;
  if Number > 1 then
    Result := Result + ' (' + IntToStr(Number) + ')';
  Result := Result + Extension;
end;

function CanSavePhoto(const Folder: IPath): boolean;
{$IFDEF MSWINDOWS}
const
  DELETE_ACCESS = $00010000; // DELETE in the documentation of Windows
var
  Handle: THandle;
{$ENDIF}
begin
  Result := false;
  if (Folder = nil) or Folder.IsUnset() then
    Exit;
  Folder.CreateDirectory(true); // if it was deleted since the game was started
  {$IFDEF MSWINDOWS}
  // A read-only folder can be writable, and access rights are not visible in its
  // attributes. The system removes this file with the handle.
  Handle := CreateFileW(PWideChar(Folder.Append('Webcam photo test ' + IntToStr(GetCurrentProcessId()) + '.tmp').ToWide()),
    GENERIC_WRITE or DELETE_ACCESS, 0, nil, CREATE_NEW, FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
  Result := Handle <> INVALID_HANDLE_VALUE;
  if Result then
    CloseHandle(Handle);
  {$ELSE}
  Result := Folder.IsDirectory() and (fpAccess(Folder.ToNative(), W_OK or X_OK) = 0);
  {$ENDIF}
end;

{ The picture as PNG file in the memory, empty if this is not possible. Raises an
  exception if there is not enough memory }
function EncodePNG(Image: PSDL_Surface): TBytes;
var
  Target: PSDL_RWops;
  Loaded, Converted: PSDL_Surface;
  Size: Int64;
  Y: integer;
  Good: boolean;
begin
  // more than the picture needs without any compression
  SetLength(Result, Image^.w * Image^.h * 5 + 65536);
  Target := SDL_RWFromMem(@Result[0], Length(Result));
  if Target = nil then
    Exit(nil);
  try
    Good := IMG_SavePNG_RW(Image, Target, 0) = 0;
    Size := SDL_RWtell(Target);
  finally
    SDL_RWclose(Target);
  end;
  if not Good or (Size <= SizeOf(TPNGSignature)) or (Size >= Length(Result)) then
    Exit(nil);
  SetLength(Result, Size);

  // not every version of the library reports all errors
  Good := false;
  Loaded := nil;
  Converted := nil;
  try
    Loaded := IMG_Load_RW(SDL_RWFromMem(@Result[0], Size), 1);
    if Loaded <> nil then
      Converted := SDL_ConvertSurfaceFormat(Loaded, SDL_PIXELFORMAT_ABGR8888, 0);
    if Converted <> nil then
    begin
      Good := (Converted^.w = Image^.w) and (Converted^.h = Image^.h);
      if Good then
        for Y := 0 to Image^.h - 1 do
          Good := Good and CompareMem(PixelAt(Converted, 0, Y), PixelAt(Image, 0, Y), Image^.w * 4);
    end;
  finally
    if Converted <> nil then
      SDL_FreeSurface(Converted);
    if Loaded <> nil then
      SDL_FreeSurface(Loaded);
  end;
  if not Good then
    Result := nil;
end;

{ Writes a PNG file. The signature is the last part, so a file that is not complete
  is no picture for the game }
function WritePNG(Handle: THandle; const Data: TBytes): boolean;
const
  EMPTY: TPNGSignature = (0, 0, 0, 0, 0, 0, 0, 0);
var
  Rest: integer;
begin
  Rest := Length(Data) - SizeOf(EMPTY);
  Result := (FileWrite(Handle, EMPTY, SizeOf(EMPTY)) = SizeOf(EMPTY)) and
    (FileWrite(Handle, Data[SizeOf(EMPTY)], Rest) = Rest) and FileFlush(Handle) and
    (FileSeek(Handle, 0, fsFromBeginning) = 0) and
    (FileWrite(Handle, Data[0], SizeOf(EMPTY)) = SizeOf(EMPTY));
end;

function EncodePhoto(Image: PSDL_Surface): TBytes;
begin
  Result := nil;
  if Image = nil then
    Exit;
  try
    Result := EncodePNG(Image);
  except
    on E: Exception do // for example not enough memory
      Log.LogError(E.Message, 'EncodePhoto');
  end;
  if Result = nil then
    Log.LogError('Cannot encode a photo', 'EncodePhoto');
end;

{ The new file gets its final name at once and is only written with its handle. So
  nothing has to be renamed or deleted, where another program could have put a file
  of its own in the meantime. Nothing can fail any more after it was written. }
function SavePhoto(const Folder: IPath; const Data: TBytes; Time: TDateTime; out Avatar: TAvatarFile): boolean;
var
  Name: string;
  Handle: THandle;
  Number: integer;
begin
  Result := false;
  if (Folder = nil) or Folder.IsUnset() or (Data = nil) then
    Exit;

  try
    Avatar.MD5 := MD5Print(MD5Buffer(Data[0], Length(Data)));
    Avatar.Shared := false;
    Avatar.AlsoShared := false;
    Name := FormatDateTime('"Webcam photo "yyyy"-"mm"-"dd" "hh"-"nn"-"ss', Time);
    Folder.CreateDirectory(true); // if it was deleted since the game was started
    for Number := 1 to MAX_NAMES do
    begin
      Avatar.Name := NumberedName(Name, '.png', Number);
      Avatar.FileName := Folder.Append(Avatar.Name);
      case CreateNewFile(Avatar.FileName, Handle) of
        frTaken:
          Continue;
        frFailed:
          Break;
      end;
      try
        Result := WritePNG(Handle, Data);
        if not Result then // for example no space, do not use more of it
          FileTruncate(Handle, 0);
      finally
        FileClose(Handle);
      end;
      if Result then
        Exit;
      Log.LogError('"' + Avatar.FileName.ToNative() + '" cannot be written, an empty file is left', 'SavePhoto');
      Break;
    end;
  except
    on E: Exception do // for example not enough memory
      Log.LogError(E.Message, 'SavePhoto');
  end;
  Log.LogError('Cannot save a photo in "' + Folder.ToNative() + '"', 'SavePhoto');
end;

{ moves one file into the subfolder for deleted ones, which is created if
  necessary }
function MoveToSubfolder(const FileName: IPath; out Target: IPath): boolean;
var
  Folder: IPath;
  Stem, Extension: UTF8String;
  Number: integer;
  Created: boolean;
  Moved: TFileResult;
begin
  Folder := FileName.GetPath().Append(DELETED_FOLDER);
  Created := not Folder.IsDirectory() and Folder.CreateDirectory();
  Extension := FileName.GetExtension().ToUTF8();
  Stem := FileName.GetName().ToUTF8();
  SetLength(Stem, Length(Stem) - Length(Extension));

  for Number := 1 to MAX_NAMES do
  begin
    Target := Folder.Append(NumberedName(Stem, Extension, Number));
    Moved := MoveToNewName(FileName, Target);
    if Moved <> frTaken then
      Break;
  end;
  Result := Moved = frDone;

  if not Result and Created then
    Folder.DeleteEmptyDir();
end;

function MoveToDeleted(const Folders: array of IPath; const Avatar: TAvatarFile): boolean;
var
  Sources, Targets: array of IPath;
  Moved: array of boolean; // only these ones are moved back
  Copy: IPath;
  I: integer;

  { whether the file still is this picture }
  function IsPicture(const FileName: IPath): boolean;
  begin
    try
      Result := FileName.IsFile() and (FileMD5(FileName) = Avatar.MD5);
    except
      Result := false; // not readable, so it is not offered either
    end;
  end;

  function IsCopy(): boolean;
  var
    J: integer;
  begin
    Result := false;
    for J := 0 to High(Sources) do
      if Sources[J].Equals(Copy) then
        Exit;
    Result := IsPicture(Copy);
  end;

begin
  // a copy would be offered at the next start of the game
  SetLength(Sources, 1);
  Sources[0] := Avatar.FileName;
  for I := 0 to High(Folders) do
    if (Folders[I] <> nil) and Folders[I].IsSet() then
    begin
      Copy := Folders[I].Append(Avatar.Name);
      if IsCopy() then
      begin
        SetLength(Sources, Length(Sources) + 1);
        Sources[High(Sources)] := Copy;
      end;
    end;

  Result := true;
  SetLength(Targets, Length(Sources));
  SetLength(Moved, Length(Sources)); // false
  for I := 0 to High(Sources) do
  begin
    if not Sources[I].Exists() then
      Continue;
    Moved[I] := IsPicture(Sources[I]) and MoveToSubfolder(Sources[I], Targets[I]);
    // another program can have replaced it in the last moment
    Result := Moved[I] and IsPicture(Targets[I]);
    if not Result then
    begin
      Log.LogError('Cannot move "' + Sources[I].ToNative() + '" to the subfolder "' + DELETED_FOLDER + '"', 'MoveToDeleted');
      Break;
    end;
    Log.LogStatus('"' + Sources[I].ToNative() + '" is now "' + Targets[I].ToNative() + '"', 'MoveToDeleted');
  end;

  if not Result then
    for I := 0 to High(Sources) do
      if Moved[I] and (MoveToNewName(Targets[I], Sources[I]) <> frDone) then
        Log.LogError('Cannot move "' + Targets[I].ToNative() + '" back', 'MoveToDeleted');
end;

function IsTransparent(Image: PSDL_Surface): boolean;
var
  X, Y: integer;
begin
  Result := true;
  for Y := 0 to Image^.h - 1 do
    for X := 0 to Image^.w - 1 do
      if PixelAt(Image, X, Y)[3] < 255 then
        Exit;
  Result := false;
end;

function AddBackground(Image: PSDL_Surface; R, G, B: real): PSDL_Surface;
var
  X, Y, I: integer;
  Source, Target: PByte;
  Color: array[0..2] of integer;
begin
  Result := CreateSurface(Image^.w, Image^.h);
  if Result = nil then
    Exit;
  Color[0] := Round(R * 255);
  Color[1] := Round(G * 255);
  Color[2] := Round(B * 255);
  for Y := 0 to Image^.h - 1 do
    for X := 0 to Image^.w - 1 do
    begin
      Source := PixelAt(Image, X, Y);
      Target := PixelAt(Result, X, Y);
      for I := 0 to 2 do
        Target[I] := (Source[I] * Source[3] + Color[I] * (255 - Source[3]) + 127) div 255;
      Target[3] := 255;
    end;
end;

function AddFrame(Image: PSDL_Surface; R, G, B: real): PSDL_Surface;
var
  X, Y, Width: integer;
  Pixel: PByte;
begin
  Result := AddBackground(Image, R, G, B);
  if Result = nil then
    Exit;
  Width := Max(1, Image^.w div 12);
  for Y := 0 to Image^.h - 1 do
    for X := 0 to Image^.w - 1 do
      if (X < Width) or (Y < Width) or (X >= Image^.w - Width) or (Y >= Image^.h - Width) then
      begin
        Pixel := PixelAt(Result, X, Y);
        Pixel[0] := Round(R * 255);
        Pixel[1] := Round(G * 255);
        Pixel[2] := Round(B * 255);
      end;
end;

end.
