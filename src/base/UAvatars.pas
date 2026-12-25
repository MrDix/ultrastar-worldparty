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
  UAvatarFiles,
  UIni,
  UTexture;

type
  TAvatarPlayerTextures = array[1..UIni.IMaxPlayerCount] of TTexture;

  { the player logo (number 0) and the own pictures (from 1), see UAvatarFiles }
  TAvatarList = class
    private
      Files: TAvatarFiles;
      Images: array of PSDL_Surface;
      Textures: array of TTexture;
      AvatarPlayerTextures: TAvatarPlayerTextures;
      AvatarPlayerNoTextures: TAvatarPlayerTextures;
      FramedTextures: TAvatarPlayerTextures; // own pictures in AvatarPlayerTextures
      PartyColors: boolean;
      { Makes the textures of GetPlayers new, the old ones are not valid any
        more. Only for LoadConfig, which also makes the screens new that have
        copies of them }
      procedure SetPlayers(Party: boolean);
    public
      constructor Create();
      function Count(): integer; // own pictures
      function GetFile(Number: integer): TAvatarFile; // empty for the logo
      function GetTexture(Number: integer): TTexture;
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
  SysUtils,
  UCommon,
  UGraphic,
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
  I, Used: integer;
  Image: PSDL_Surface;
begin
  inherited Create();
  Self.Files := UAvatarFiles.FindAvatarFiles([UPathUtils.UserAvatarsPath, UPathUtils.AvatarsPath]);
  SetLength(Self.Images, Length(Self.Files));
  SetLength(Self.Textures, Length(Self.Files));
  Used := 0;
  for I := 0 to High(Self.Files) do
  begin
    Image := UAvatarFiles.LoadAvatarImage(Self.Files[I].FileName, AVATAR_SIZE);
    if Image = nil then //broken file
      Continue;

    Self.Textures[Used] := UTexture.Texture.CreateTexture(Image, Self.Files[I].FileName);
    if Self.Textures[Used].TexNum = 0 then
    begin
      SDL_FreeSurface(Image);
      Continue;
    end;

    Self.Files[Used] := Self.Files[I];
    Self.Images[Used] := Image;
    Inc(Used);
  end;
  SetLength(Self.Files, Used);
  SetLength(Self.Images, Used);
  SetLength(Self.Textures, Used);

  for I := 1 to UIni.IMaxPlayerCount do
    Self.AvatarPlayerNoTextures[I] := UTexture.Texture.LoadTexture(USkins.Skin.GetTextureFileName('NoAvatar_P' + IntToStr(I)), TEXTURE_TYPE_TRANSPARENT, $FFFFFF);

  Self.LoadConfig();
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

function TAvatarList.GetTexture(Number: integer): TTexture;
begin
  if Number > 0 then
    Result := Self.Textures[Number - 1]
  else
    Result := Self.AvatarPlayerNoTextures[1];
end;

function TAvatarList.GetSaved(Player: integer): integer;
begin
  Result := UAvatarFiles.FindAvatar(Self.Files, UIni.Ini.PlayerAvatarFile[Player], UIni.Ini.PlayerAvatar[Player],
    UIni.Ini.PlayerAvatarShared[Player]);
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
