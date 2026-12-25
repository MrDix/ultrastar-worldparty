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

unit UAvatars;

interface

{$MODE OBJFPC}

{$I switches.inc}

uses
  SDL2,
  SysUtils,
  UAvatarFiles,
  UIni,
  UPath,
  UTexture;

type
  TAvatarPlayerTextures = array[1..UIni.IMaxPlayerCount] of TTexture;

  { the player logo (number 0) and the own pictures (from 1), see UAvatarFiles }
  TAvatarList = class
    private
      Files: TAvatarFiles;
      Images: array of PSDL_Surface;
      Textures: array of TTexture;
      Transparent: array of boolean;
      TextureColors: array of integer; // behind the transparent pictures
      AvatarPlayerTextures: TAvatarPlayerTextures;
      AvatarPlayerNoTextures: TAvatarPlayerTextures;
      FramedTextures: TAvatarPlayerTextures; // own pictures in AvatarPlayerTextures
      IconTextures: TAvatarPlayerTextures; // for GetIcon
      IconNumbers, IconColors: array[1..UIni.IMaxPlayerCount] of integer;
      PartyColors: boolean;
      procedure SetCount(Count: integer);
      procedure LoadFiles();
      function CreateTexture(Number, Color: integer): TTexture;
      { Makes the textures of GetPlayers new, the old ones are not valid any
        more. Only for LoadConfig, which also makes the screens new that have
        copies of them }
      procedure SetPlayers(Party: boolean);
    public
      constructor Create();
      function Count(): integer; // own pictures
      function GetFile(Number: integer): TAvatarFile; // empty for the logo
      { for the carousel, with the color of a player (see UThemes.GetPlayerColor)
        behind transparent pictures. The texture for the last color is not valid
        any more then }
      function GetTexture(Number, Color: integer): TTexture;
      { the same for the small picture of a player (from 0) in the profiles }
      function GetIcon(Player, Number, Color: integer): TTexture;
      { Adds a photo as last picture, which has no file yet. Returns its number, or
        0 if that is not possible }
      function AddPhoto(Photo: PSDL_Surface): integer;
      { Creates the file of this picture, Data is the encoded photo. False if that
        is not possible, then the picture has to be removed }
      function SavePhoto(Number: integer; const Data: TBytes): boolean;
      { forgets a picture, the numbers of the following ones become smaller }
      procedure Remove(Number: integer);
      { Reads the folders again. The numbers belong to other pictures then, and
        the screens with the pictures of the players are new }
      procedure Reload();
      { number of this picture (see UAvatarFiles.FindAvatar), 0 for the logo }
      function Find(const Avatar: TAvatarFile): integer;
      { What is saved for the player (from 0) in the settings, the file can be
        missing }
      function GetSavedFile(Player: integer): TAvatarFile;
      { number of the saved picture of the player (from 0), 0 for the logo }
      function GetSaved(Player: integer): integer;
      { valid until the next LoadConfig, only for screens that it creates }
      function GetPlayers(): TAvatarPlayerTextures;
      function GetPlayersNo(): TAvatarPlayerTextures;
      { new sing and score screens with the pictures and colors of the players,
        or only with logos if the singers are teams or players of a party }
      procedure LoadConfig(Party: boolean = false);
      { back to the players, their colors and pictures after a party }
      procedure EndParty();
  end;

function GetAvatarsList(): TAvatarList;
procedure SetAvatarsList();

implementation

uses
  UCommon,
  UGraphic,
  ULog,
  UNote,
  UPathUtils,
  UScreenScore,
  UScreenSingController,
  USkins,
  UThemes;

const
  AVATAR_SIZE = 256; // pixels

var
  AvatarsList: TAvatarList;

function GetAvatarsList(): TAvatarList;
begin
  Result := AvatarsList;
end;

procedure SetAvatarsList();
begin
  AvatarsList := UAvatars.TAvatarList.Create();
end;

constructor TAvatarList.Create();
var
  I: integer;
begin
  inherited Create();
  Self.LoadFiles();
  for I := 1 to UIni.IMaxPlayerCount do
    Self.AvatarPlayerNoTextures[I] := UTexture.Texture.LoadTexture(USkins.Skin.GetTextureFileName('NoAvatar_P' + IntToStr(I)), TEXTURE_TYPE_TRANSPARENT, $FFFFFF);

  Self.LoadConfig();
end;

procedure TAvatarList.Reload();
begin
  while Self.Count() > 0 do
    Self.Remove(Self.Count());
  Self.LoadFiles();
  Self.LoadConfig();
end;

{ the list has to be empty }
procedure TAvatarList.LoadFiles();
var
  I, Used: integer;
  Image: PSDL_Surface;
begin
  Self.Files := UAvatarFiles.FindAvatarFiles([UPathUtils.UserAvatarsPath, UPathUtils.AvatarsPath]);
  Self.SetCount(Length(Self.Files));
  Used := 0;
  for I := 0 to High(Self.Files) do
  begin
    Image := UAvatarFiles.LoadAvatarImage(Self.Files[I].FileName, AVATAR_SIZE);
    if Image = nil then //broken file
      Continue;

    Self.Files[Used] := Self.Files[I];
    Self.Images[Used] := Image;
    Self.Transparent[Used] := UAvatarFiles.IsTransparent(Image);
    Self.Textures[Used] := Self.CreateTexture(Used + 1, 0);
    if Self.Textures[Used].TexNum = 0 then
      SDL_FreeSurface(Image)
    else
      Inc(Used);
  end;
  Self.SetCount(Used);
end;

procedure TAvatarList.SetCount(Count: integer);
begin
  SetLength(Self.Files, Count);
  SetLength(Self.Images, Count);
  SetLength(Self.Textures, Count);
  SetLength(Self.Transparent, Count);
  SetLength(Self.TextureColors, Count);
end;

function TAvatarList.CreateTexture(Number, Color: integer): TTexture;
var
  Col: TRGB;
  Colored: PSDL_Surface;
begin
  if not Self.Transparent[Number - 1] then
    Exit(UTexture.Texture.CreateTexture(Self.Images[Number - 1], Self.Files[Number - 1].FileName));

  FillChar(Result, SizeOf(Result), 0);
  Col := UThemes.GetPlayerColor(Color);
  Colored := UAvatarFiles.AddBackground(Self.Images[Number - 1], Col.R, Col.G, Col.B);
  if Colored = nil then
    Exit;
  Result := UTexture.Texture.CreateTexture(Colored, Self.Files[Number - 1].FileName);
  SDL_FreeSurface(Colored);
end;

function TAvatarList.Count(): integer;
begin
  Result := Length(Self.Files);
end;

function TAvatarList.GetFile(Number: integer): TAvatarFile;
begin
  if Number > 0 then
    Result := Self.Files[Number - 1]
  else
  begin
    Result.Name := '';
    Result.MD5 := '';
    Result.Shared := false;
    Result.AlsoShared := false;
    Result.FileName := nil;
  end;
end;

function TAvatarList.GetSavedFile(Player: integer): TAvatarFile;
begin
  Result := Self.GetFile(0);
  Result.Name := UIni.Ini.PlayerAvatarFile[Player];
  Result.MD5 := UIni.Ini.PlayerAvatar[Player];
  Result.Shared := UIni.Ini.PlayerAvatarShared[Player];
end;

function TAvatarList.GetTexture(Number, Color: integer): TTexture;
var
  New: TTexture;
begin
  if Number = 0 then
    Exit(Self.AvatarPlayerNoTextures[1]);
  if Self.Transparent[Number - 1] and (Self.TextureColors[Number - 1] <> Color) then
  begin
    New := Self.CreateTexture(Number, Color);
    if New.TexNum <> 0 then
    begin
      UTexture.Texture.UnLoadTexture(Self.Textures[Number - 1]);
      Self.Textures[Number - 1] := New;
      Self.TextureColors[Number - 1] := Color;
    end;
  end;
  Result := Self.Textures[Number - 1];
end;

function TAvatarList.GetIcon(Player, Number, Color: integer): TTexture;
begin
  Inc(Player);
  if (Number = 0) or not Self.Transparent[Number - 1] then
  begin
    if Self.IconTextures[Player].TexNum <> 0 then
      UTexture.Texture.UnLoadTexture(Self.IconTextures[Player]);
    Self.IconNumbers[Player] := 0;
    if Number = 0 then
      Exit(Self.AvatarPlayerNoTextures[Player]);
    Exit(Self.Textures[Number - 1]);
  end;

  if (Self.IconTextures[Player].TexNum = 0) or (Self.IconNumbers[Player] <> Number) or
    (Self.IconColors[Player] <> Color) then
  begin
    if Self.IconTextures[Player].TexNum <> 0 then
      UTexture.Texture.UnLoadTexture(Self.IconTextures[Player]);
    Self.IconTextures[Player] := Self.CreateTexture(Number, Color);
    Self.IconNumbers[Player] := Number;
    Self.IconColors[Player] := Color;
  end;
  Result := Self.IconTextures[Player];
end;

function TAvatarList.AddPhoto(Photo: PSDL_Surface): integer;
var
  Image: PSDL_Surface;
  Number: integer;
begin
  Result := 0;
  Image := UAvatarFiles.SquareImage(Photo, AVATAR_SIZE);
  if Image = nil then
    Exit;
  Number := Self.Count() + 1;
  try
    Self.SetCount(Number);
    Self.Files[Number - 1] := Self.GetFile(0);
    Self.Images[Number - 1] := Image;
    Self.Transparent[Number - 1] := UAvatarFiles.IsTransparent(Image);
    Self.TextureColors[Number - 1] := 0;
    Self.Textures[Number - 1] := Self.CreateTexture(Number, 0);
    if Self.Textures[Number - 1].TexNum <> 0 then
      Exit(Number);
  except
    on E: Exception do // not enough memory
      Log.LogError(E.Message, 'TAvatarList.AddPhoto');
  end;
  SDL_FreeSurface(Image);
  Self.SetCount(Number - 1);
end;

function TAvatarList.SavePhoto(Number: integer; const Data: TBytes): boolean;
var
  Avatar: TAvatarFile;
begin
  Result := UAvatarFiles.SavePhoto(UPathUtils.UserAvatarsPath, Data, Now(), Avatar);
  if Result then
    Self.Files[Number - 1] := Avatar;
end;

procedure TAvatarList.Remove(Number: integer);
var
  I: integer;
begin
  SDL_FreeSurface(Self.Images[Number - 1]);
  UTexture.Texture.UnLoadTexture(Self.Textures[Number - 1]);
  for I := Number to High(Self.Files) do
  begin
    Self.Files[I - 1] := Self.Files[I];
    Self.Images[I - 1] := Self.Images[I];
    Self.Textures[I - 1] := Self.Textures[I];
    Self.Transparent[I - 1] := Self.Transparent[I];
    Self.TextureColors[I - 1] := Self.TextureColors[I];
  end;
  Self.SetCount(Self.Count() - 1);
  for I := 1 to UIni.IMaxPlayerCount do //the numbers belong to other pictures now
    Self.IconNumbers[I] := 0;
end;

function TAvatarList.Find(const Avatar: TAvatarFile): integer;
begin
  Result := UAvatarFiles.FindAvatar(Self.Files, Avatar.Name, Avatar.MD5, Avatar.Shared);
end;

function TAvatarList.GetSaved(Player: integer): integer;
begin
  Result := Self.Find(Self.GetSavedFile(Player));
end;

function TAvatarList.GetPlayers(): TAvatarPlayerTextures;
begin
  Result := Self.AvatarPlayerTextures;
end;

function TAvatarList.GetPlayersNo(): TAvatarPlayerTextures;
begin
  Result := Self.AvatarPlayerNoTextures;
end;

procedure TAvatarList.SetPlayers(Party: boolean);
var
  Col: TRGB;
  I, Number: integer;
  Framed: PSDL_Surface;
begin
  Self.PartyColors := Party;
  for I := 1 to UIni.IMaxPlayerCount do
  begin
    //the color of the notes in the sing screen
    Col := UThemes.GetPlayerColor(UIni.Ini.SingColor[I - 1]);
    Number := 0;
    if not Party then
      Number := Self.GetSaved(I - 1);

    if Self.FramedTextures[I].TexNum <> 0 then
      UTexture.Texture.UnLoadTexture(Self.FramedTextures[I]);

    if Number > 0 then
    begin
      Framed := UAvatarFiles.AddFrame(Self.Images[Number - 1], Col.R, Col.G, Col.B);
      if Framed <> nil then
      begin
        Self.FramedTextures[I] := UTexture.Texture.CreateTexture(Framed, Self.Files[Number - 1].FileName);
        SDL_FreeSurface(Framed);
        if Self.FramedTextures[I].TexNum <> 0 then
        begin
          Self.AvatarPlayerTextures[I] := Self.FramedTextures[I];
          Continue;
        end;
      end;
    end;

    Self.AvatarPlayerTextures[I] := Self.AvatarPlayerNoTextures[I];
    Self.AvatarPlayerTextures[I].ColR := Col.R;
    Self.AvatarPlayerTextures[I].ColG := Col.G;
    Self.AvatarPlayerTextures[I].ColB := Col.B;
  end;
end;

procedure TAvatarList.LoadConfig(Party: boolean = false);
begin
  Self.SetPlayers(Party);
  if not Party then //needed to create the score screen
    UNote.PlayersPlay := StrToInt(UIni.IPlayers[UIni.Ini.Players]);

  UThemes.LoadPlayersColors();
  UThemes.Theme.ThemeScoreLoad();
  if Assigned(UGraphic.ScreenScore) then
  begin
    //the menus only have the addresses of these variables, not the screens
    FreeAndNil(UGraphic.ScreenScore);
    FreeAndNil(UGraphic.ScreenSing);
    UGraphic.ScreenScore := UScreenScore.TScreenScore.Create();
    UGraphic.ScreenSing := UScreenSingController.TScreenSingController.Create();
  end;
end;

procedure TAvatarList.EndParty();
var
  I: integer;
  Changed: boolean;
begin
  Changed := Self.PartyColors;
  for I := 0 to UIni.IMaxPlayerCount - 1 do
  begin
    Changed := Changed or (UIni.Ini.SingColor[I] <> UIni.Ini.PlayerColor[I]);
    UIni.Ini.SingColor[I] := UIni.Ini.PlayerColor[I];
  end;
  if Changed then
    Self.LoadConfig();
end;

end.
