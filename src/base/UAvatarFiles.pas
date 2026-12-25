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

{ Whether photos can be saved in the folder and files can be removed there, which
  is also needed to give a photo its name. Tries it with an empty file: a
  read-only folder of Windows can be writable, and access rights are not visible
  in its attributes }
function CanSavePhoto(const Folder: IPath): boolean;
{ Creates an empty file. On Unix only its owner can read it, also after a photo
  was written into it }
function CreateNewFile(const FileName: IPath): TFileResult;
{ Gives a file another name. An existing file is never replaced }
function MoveToNewName(const Source, Target: IPath): TFileResult;
{ Saves a photo in the folder and returns its name, or PATH_NONE. An existing
  file is never changed, and the photo gets its name when it is complete }
function SavePhoto(const Folder: IPath; Image: PSDL_Surface; Time: TDateTime): IPath;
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

implementation

uses
  {$IFDEF MSWINDOWS}
  Windows,
  {$ELSE}
  BaseUnix,
  {$ENDIF}
  Classes,
  Math,
  SysUtils,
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

{ whether the file contains exactly this picture }
function IsSaved(const FileName: IPath; Image: PSDL_Surface): boolean;
var
  Loaded, Converted: PSDL_Surface;
  Y: integer;
begin
  Result := false;
  Loaded := LoadImage(FileName);
  if Loaded = nil then
    Exit;
  Converted := SDL_ConvertSurfaceFormat(Loaded, SDL_PIXELFORMAT_ABGR8888, 0);
  SDL_FreeSurface(Loaded);
  if Converted = nil then
    Exit;
  Result := (Converted^.w = Image^.w) and (Converted^.h = Image^.h);
  for Y := 0 to Image^.h - 1 do
    Result := Result and CompareMem(PixelAt(Converted, 0, Y), PixelAt(Image, 0, Y), Image^.w * 4);
  SDL_FreeSurface(Converted);
end;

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

function CreateNewFile(const FileName: IPath): TFileResult;
var
  Handle: THandle;
begin
  Result := frDone;
  {$IFDEF MSWINDOWS}
  Handle := CreateFileW(PWideChar(FileName.ToWide()), GENERIC_WRITE, 0, nil, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Result := NameResult(GetLastError(), FileName)
  else
    CloseHandle(Handle);
  {$ELSE}
  Handle := fpOpen(FileName.ToNative(), O_WRONLY or O_CREAT or O_EXCL, &600);
  if Handle >= 0 then
    fpClose(Handle)
  else if fpGetErrno() = ESysEEXIST then
    Result := frTaken
  else
    Result := frFailed;
  {$ENDIF}
end;

function MoveToNewName(const Source, Target: IPath): TFileResult;
begin
  {$IFDEF MSWINDOWS}
  Result := frDone;
  if not MoveFileW(PWideChar(Source.ToWide()), PWideChar(Target.ToWide())) then // never replaces a file
    Result := NameResult(GetLastError(), Target);
  {$ELSE}
  // Renaming replaces a file. That is why the name is reserved with an empty file
  // of our own, only this one is replaced.
  Result := CreateNewFile(Target);
  if (Result = frDone) and (fpRename(PChar(Source.ToNative()), PChar(Target.ToNative())) <> 0) then
  begin
    Result := frFailed;
    if not Target.DeleteFile() then
      Log.LogWarn('Cannot remove the empty file "' + Target.ToNative() + '"', 'MoveToNewName');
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

{ reserves a free name in the folder for a file that is not finished }
function CreateTemporary(const Folder: IPath; const Name: string; out Target, Temporary: IPath): boolean;
var
  Number: integer;
  Created: TFileResult;
begin
  Folder.CreateDirectory(true); // if it was deleted since the game was started
  for Number := 1 to MAX_NAMES do
  begin
    Target := Folder.Append(NumberedName(Name, '.png', Number));
    if Target.Exists() then
      Continue;
    // the game does not offer files with this extension
    Temporary := Folder.Append(Target.GetName().ToUTF8() + '.tmp');
    Created := CreateNewFile(Temporary);
    if Created <> frTaken then
      Exit(Created = frDone);
  end;
  Result := false;
end;

function CanSavePhoto(const Folder: IPath): boolean;
var
  Target, Temporary: IPath;
begin
  Result := (Folder <> nil) and Folder.IsSet() and
    CreateTemporary(Folder, 'Webcam photo test', Target, Temporary) and Temporary.DeleteFile();
end;

function SavePhoto(const Folder: IPath; Image: PSDL_Surface; Time: TDateTime): IPath;
var
  Name: string;
  Target, Temporary: IPath;
  Moved: TFileResult;
  I: integer;
begin
  Result := PATH_NONE;
  if (Folder = nil) or Folder.IsUnset() or (Image = nil) then
    Exit;

  Name := FormatDateTime('"Webcam photo "yyyy"-"mm"-"dd" "hh"-"nn"-"ss', Time);
  for I := 1 to MAX_NAMES do
  begin
    if not CreateTemporary(Folder, Name, Target, Temporary) then
      Break;
    Moved := frFailed;
    if (IMG_SavePNG(Image, PChar(Temporary.ToUTF8())) = 0) and IsSaved(Temporary, Image) then
      Moved := MoveToNewName(Temporary, Target);
    if Moved = frDone then
      Exit(Target);
    // try the next name only if another program took this one in the meantime
    if not Temporary.DeleteFile() or (Moved = frFailed) then
      Break;
  end;
  Log.LogError('Cannot save a photo in "' + Folder.ToNative() + '"', 'SavePhoto');
end;

{ moves one file, the subfolder is created if necessary }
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
