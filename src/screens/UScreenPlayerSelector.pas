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


unit UScreenPlayerSelector;

interface

{$MODE OBJFPC}

{$I switches.inc}

uses
  dglOpenGL,
  SysUtils,
  sdl2,
  UDisplay,
  UFiles,
  md5,
  UMenu,
  UIni,
  UMusic,
  UNote,
  UScreenPhoto,
  UScreenScore,
  UScreenSingController,
  ULog,
  UTexture,
  UThemes;

type
  TScreenPlayerSelector = class(TMenu)
    private
      PlayersCount:  cardinal;
      PlayerAvatar:  cardinal;
      PlayerName:    cardinal;
      PlayerColor:   cardinal;
      PlayerSelect:  cardinal;
      PlayerSelectLevel: cardinal;
      SingButtonPressed: boolean; //only change the screen with click on sing button
      SingButton: integer;
      ExitButton: integer;
      PhotoButton: integer;
      DeletePictureButton: integer;
      CountIndex:   integer;
      PlayerIndex:  integer;
      ColorIndex:   integer;
      LevelIndex:   integer;
      AvatarCurrent: real;
      AvatarTarget:  integer;

      NumVisibleAvatars:      integer;
      DistanceVisibleAvatars: integer;

      isScrolling: boolean;   // true if avatar flow is about to move

      PlayerCurrent:       array [0..UIni.IMaxPlayerCount-1] of integer;
      PlayerCurrentText:   array [0..UIni.IMaxPlayerCount-1] of integer;
      PlayerCurrentAvatar: array [0..UIni.IMaxPlayerCount-1] of integer;

      PlayerNames:   array [0..UIni.IMaxPlayerCount-1] of UTF8String;
      PlayerAvatars: array [0..UIni.IMaxPlayerCount-1] of integer;
      AvatarChosen:  array [0..UIni.IMaxPlayerCount-1] of boolean; // otherwise the saved one stays
      PlayerLevel:   array [0..UIni.IMaxPlayerCount-1] of integer;
      Num: array[0..UIni.IMaxPlayerCount-1] of integer; // colors of the active players
      Colors: array[0..UIni.IMaxPlayerCount-1] of integer; // chosen colors, also of players that are not active
      APlayerColor: array of integer;

      PlayerAvatarButton: array of integer; // carousel: the logo and the own pictures
      SpareAvatarButtons: array of integer; // of deleted pictures, used again for the next one
      Photo: TScreenPhoto; // dialog, draws and gets all input while it is visible
    public
      OpenedInOptions: boolean;

      constructor Create; override;
      destructor Destroy; override;
      function ParseInput(PressedKey: cardinal; CharCode: UCS4Char; PressedDown: boolean): boolean; override;
      function ParseMouse(MouseButton: integer; BtnDown: boolean; X, Y: integer): boolean; override;

      procedure OnShow; override;
      procedure OnHide; override;
      function Draw: boolean; override;

      procedure SetAnimationProgress(Progress: real); override;
      procedure SetAvatarScroll;
      procedure SkipTo(Target: cardinal);
      procedure ChooseAvatar(Number: integer);

      procedure PlayerColorButton(K: integer);
      function NoRepeatColors(ColorP: integer; CurrentInteraction: integer; Pos: integer):integer;
      procedure RefreshPlayers();
      procedure RefreshProfile();
      procedure RefreshColor();

      procedure ChangeSelectPlayerPosition(Player: integer);

      procedure GenerateAvatars();
      procedure TakePhoto();
      function KeepPhoto(Image: PSDL_Surface): boolean;
      function IsPictureSelected(): boolean;
      procedure AskDeletePicture();
      procedure DeletePicture();
      procedure RefreshPhotoButtons();
      procedure DrawSelection();
      procedure SetPlayerAvatar(Player: integer);
      function SavePlayers(): boolean;
      procedure SavePictures();
  end;

const
  PlayerColors: array[0..16] of UTF8String = ('Blue', 'Red', 'Green', 'Yellow', 'Magenta', 'Orange', 'Pink',  'Violet', 'Brown', 'Gray', 'DarkBlue', 'Sky', 'Cyan', 'Flame', 'Orchid', 'Harlequin', 'GreenYellow');

  // numbers of the interactions
  iaPlayer = 1;
  iaAvatar = 5;
  iaPhoto = 6;
  iaDeletePicture = 7;
  iaExit = 8;
  iaSing = 9;

implementation

uses
  Math,
  UAvatarFiles,
  UAvatars,
  UCommon,
  UDrawTexture,
  UGraphic,
  ULanguage,
  UMenuButton,
  UPath,
  UPathUtils,
  UPhotoCamera,
  USkins,
  USongs,
  UTime,
  UUnicodeUtils;

function TScreenPlayerSelector.ParseMouse(MouseButton: integer; BtnDown: boolean; X, Y: integer): boolean;
var
  I, Front: integer;
begin
  if Self.Photo.Visible then
    Exit(Self.Photo.ParseMouse(MouseButton, BtnDown, X, Y));

  Result := true;
  if BtnDown then
    case MouseButton of
      SDL_BUTTON_LEFT: //only change the screen if sing button is clicked
        Self.SingButtonPressed := Self.Interaction in [iaPhoto..iaSing];
      SDL_BUTTON_MIDDLE:
        begin
          Result := Self.ParseInput(SDLK_RETURN, 0, true);
          Exit();
        end;
      SDL_BUTTON_WHEELDOWN, SDL_BUTTON_WHEELUP: //rotate profile or avatar
        if Self.Interaction in [iaPlayer, iaAvatar] then
        begin
          Self.ParseInput(IfThen(MouseButton = SDL_BUTTON_WHEELDOWN, SDLK_RIGHT, SDLK_LEFT), 0, true);
          Exit();
        end;
    end;

  Result := inherited ParseMouse(MouseButton, BtnDown, X, Y);
  Self.SingButtonPressed := true; //the return key works again after a click
  if Self.Photo.Visible then
    Exit();
  Self.TransferMouseCords(X, Y);
  for I := 0 to UIni.IMaxPlayerCount - 1 do //on click change to selected player settings or on mouse hover set the focus
    if
      Self.Statics[Self.PlayerCurrentAvatar[I]].Visible
      and (
        Self.InRegion(X, Y, Self.Statics[Self.PlayerCurrent[I]].GetMouseOverArea())
        or Self.InRegion(X, Y, Self.Text[Self.PlayerCurrentText[I]].GetMouseOverArea())
      )
    then
    begin
      Self.Interaction := 1;
      if BtnDown then
      begin
        Self.PlayerIndex := I;
        Self.SkipTo(Self.PlayerAvatars[I]);
        Self.RefreshProfile();
      end;
      Exit();
    end;

  Front := -1;
  for I := 0 to High(Self.PlayerAvatarButton) do //on click change avatar or on mouse hover set the focus
    if
      Self.Button[Self.PlayerAvatarButton[I]].Visible
      and Self.InRegion(X, Y, Self.Button[Self.PlayerAvatarButton[I]].GetMouseOverArea())
      and ((Front = -1) or (Self.Button[Self.PlayerAvatarButton[I]].Z > Self.Button[Self.PlayerAvatarButton[Front]].Z))
    then
      Front := I;

  if Front <> -1 then
  begin
    Self.Interaction := 5;
    if BtnDown then
      Self.ChooseAvatar(Front);
  end;
end;

function TScreenPlayerSelector.ParseInput(PressedKey: cardinal; CharCode: UCS4Char; PressedDown: boolean): boolean;
begin
  if Self.Photo.Visible then
    Exit(Self.Photo.ParseInput(PressedKey, CharCode, PressedDown));

  Result := true;
  if (PressedDown) then
  begin // Key Down
    if (not Button[PlayerName].Selected) then
    begin
      // check normal keys
      case UCS4UpperCase(CharCode) of
        Ord('R'):
          begin
            //one of the own pictures, the logo stays reachable in the carousel
            Randomize();
            Self.ChooseAvatar(UAvatarFiles.RandomAvatar(High(Self.PlayerAvatarButton), Self.PlayerAvatars[Self.PlayerIndex]));
          end;
      end;
    end
    else if (Interaction = 2) and (IsPrintableChar(CharCode)) then //pass printable chars to button
    begin
      if Length(Button[PlayerName].Text[0].Text) < 12 then
      begin
        Button[PlayerName].Text[0].Text := Button[PlayerName].Text[0].Text +UCS4ToUTF8String(CharCode);
        PlayerNames[PlayerIndex] := Button[PlayerName].Text[0].Text;
      end;
      Exit;
    end;
    // check special keys
    case PressedKey of

      SDLK_BACKSPACE:
        begin
          if (Interaction = 2) then
          begin
            Button[PlayerName].Text[0].DeleteLastLetter();
            PlayerNames[PlayerIndex] := Button[PlayerName].Text[0].Text;
          end
          else
            Self.ParseInput(SDLK_ESCAPE, CharCode, PressedDown);
        end;
      SDLK_ESCAPE :
          if Self.OpenedInOptions then
            Self.FadeTo(@UGraphic.ScreenOptions, UMusic.SoundLib.Back)
          else
            Self.FadeTo(@UGraphic.ScreenSong);
      SDLK_RETURN:
        begin
          if not Self.SingButtonPressed then
            Exit();

          //these two save nothing before the photo is kept or deleted
          if Self.SelInteraction = iaPhoto then
          begin
            Self.TakePhoto();
            Exit();
          end
          else if Self.SelInteraction = iaDeletePicture then
          begin
            Self.AskDeletePicture();
            Exit();
          end;

          Self.SavePlayers();
          if Self.SelInteraction in [iaExit, iaSing] then
            if Self.OpenedInOptions then
              Self.FadeTo(@UGraphic.ScreenOptions, UMusic.SoundLib.Back)
            else
              Self.FadeTo(@UGraphic.ScreenSing);
        end;

      SDLK_DELETE:
        if Self.SelInteraction in [iaAvatar..iaDeletePicture] then
          Self.AskDeletePicture();

      // Up and Down could be done at the same time,
      // but I don't want to declare variables inside
      // functions like this one, called so many times
      SDLK_DOWN:
      begin
        InteractNext;
      end;

      SDLK_UP:
      begin
        InteractPrev;
      end;

      SDLK_RIGHT:
        begin

          if (Interaction in [0, 3, 4]) then
            InteractInc;

          if (Interaction = 1) then // Player selection
            begin //TODO: adapt this to new playersize
              if Self.PlayerIndex < StrToInt(UIni.IPlayers[Self.CountIndex]) - 1 then
            begin
              PlayerIndex := PlayerIndex + 1;

              RefreshProfile();

              isScrolling := true;
              AvatarTarget := PlayerAvatars[PlayerIndex];
            end;
          end;

          if (Interaction = 0) then //Number of players
            begin
				RefreshPlayers();
				AudioPlayback.PlaySound(SoundLib.Option);
			end;

          if (Interaction = 3) then //Player color
          begin
            RefreshColor();
            SelectsS[PlayerColor].SetSelect(true);
			AudioPlayback.PlaySound(SoundLib.Option);
          end;


          if (Interaction = 4) then //level color
          begin
            PlayerLevel[PlayerIndex] := LevelIndex;
			AudioPlayback.PlaySound(SoundLib.Option);
          end;

          if (Interaction = 5) then  //avatar selection
            Self.ChooseAvatar(IfThen(Self.AvatarTarget + 1 >= Length(Self.PlayerAvatarButton), 0, Round(Self.AvatarTarget) + 1));

        end;
      SDLK_LEFT:
        begin

          if (Interaction in [0, 3, 4]) then
            InteractDec;

          if (Interaction = 1) then
          begin
            if (PlayerIndex > 0) then
            begin
              PlayerIndex := PlayerIndex - 1;

              RefreshProfile();

              isScrolling := true;
              AvatarTarget := PlayerAvatars[PlayerIndex];
            end;
          end;


          if (Interaction = 0) then
            begin
				RefreshPlayers();
				AudioPlayback.PlaySound(SoundLib.Option);
			end;

          if (Interaction = 3) then
          begin
            RefreshColor();
            SelectsS[PlayerColor].SetSelect(true);
			AudioPlayback.PlaySound(SoundLib.Option);
          end;

          if (Interaction = 4) then
          begin
            PlayerLevel[PlayerIndex] := LevelIndex;
			AudioPlayback.PlaySound(SoundLib.Option);
          end;


          if (Interaction = 5) then
            Self.ChooseAvatar(IfThen(Self.AvatarTarget - 1 < 0, Length(Self.PlayerAvatarButton) - 1, Round(Self.AvatarTarget) - 1));

        end;

    end;
  end;
end;

{ false if the settings are only valid until the end of the game }
function TScreenPlayerSelector.SavePlayers(): boolean;
var
  I: integer;
  Avatar: UAvatarFiles.TAvatarFile;
  Avatars: array [0..UIni.IMaxPlayerCount-1] of string;
  AvatarFiles: array [0..UIni.IMaxPlayerCount-1] of UTF8String;
  AvatarShared: array [0..UIni.IMaxPlayerCount-1] of boolean;
begin
  for I := 0 to UIni.IMaxPlayerCount - 1 do
  begin
    Avatar := UAvatarFiles.AvatarToSave(UAvatars.GetAvatarsList().GetSavedFile(I),
      UAvatars.GetAvatarsList().GetFile(Self.PlayerAvatars[I]), Self.AvatarChosen[I]);
    Self.AvatarChosen[I] := false;
    Avatars[I] := Avatar.MD5;
    AvatarFiles[I] := Avatar.Name;
    AvatarShared[I] := Avatar.Shared;
  end;
  for I := 0 to StrToInt(UIni.IPlayers[Self.CountIndex]) - 1 do
    Self.Colors[I] := Self.Num[I];

  Result := UIni.Ini.SavePlayers(Self.CountIndex, Self.PlayerNames, Self.Colors, Self.PlayerLevel, Avatars, AvatarFiles, AvatarShared);
  UAvatars.GetAvatarsList().LoadConfig();
end;

{ after a photo was kept or a picture was deleted }
procedure TScreenPlayerSelector.SavePictures();
begin
  if not Self.SavePlayers() then
    UGraphic.ScreenPopupError.ShowPopup(ULanguage.Language.Translate('SING_PLAYER_AVATAR_NOT_REMEMBERED'));
end;

{ creates or updates the carousel }
procedure TScreenPlayerSelector.GenerateAvatars();
var
  I, Old, Spare, Current: integer;
begin
  Current := Self.SelInteraction; //changed by AddButton
  Old := Length(Self.PlayerAvatarButton);
  for I := UAvatars.GetAvatarsList().Count() + 1 to Old - 1 do
  begin
    Self.Button[Self.PlayerAvatarButton[I]].Visible := false;
    SetLength(Self.SpareAvatarButtons, Length(Self.SpareAvatarButtons) + 1);
    Self.SpareAvatarButtons[High(Self.SpareAvatarButtons)] := Self.PlayerAvatarButton[I];
  end;

  SetLength(Self.PlayerAvatarButton, UAvatars.GetAvatarsList().Count() + 1);
  for I := 0 to High(Self.PlayerAvatarButton) do
  begin
    if I >= Old then
    begin
      Spare := High(Self.SpareAvatarButtons);
      if Spare >= 0 then
      begin
        Self.PlayerAvatarButton[I] := Self.SpareAvatarButtons[Spare];
        SetLength(Self.SpareAvatarButtons, Spare);
      end
      else
        Self.PlayerAvatarButton[I] := Self.AddButton(UThemes.Theme.PlayerSelector.PlayerAvatar);
    end;
    Self.Button[Self.PlayerAvatarButton[I]].Texture := UAvatars.GetAvatarsList().GetTexture(I, Self.Num[Self.PlayerIndex]);
    Self.Button[Self.PlayerAvatarButton[I]].Selectable := false;
    Self.Button[Self.PlayerAvatarButton[I]].Selected := false;
    Self.Button[Self.PlayerAvatarButton[I]].Visible := false;
  end;

  //without own pictures there is nothing to choose
  Self.Button[Self.PlayerAvatar].Visible := UAvatars.GetAvatarsList().Count() > 0;
  Self.Interaction := Current;
end;

procedure TScreenPlayerSelector.TakePhoto();
begin
  if not UAvatarFiles.CanSavePhoto(UPathUtils.UserAvatarsPath) then //do not switch on the webcam for nothing
    UGraphic.ScreenPopupError.ShowPopup(ULanguage.Language.Translate('SING_PLAYER_PHOTO_NOT_SAVED'))
  else
    Self.Photo.Open(Self.PlayerNames[Self.PlayerIndex], UThemes.GetPlayerColor(Self.Num[Self.PlayerIndex]), @Self.KeepPhoto);
end;

{ The photo becomes the picture of the current player. The file is written when
  everything else is ready, so a complete photo never has to be removed. After a
  write error an empty file can be left, the game does not offer it }
function TScreenPlayerSelector.KeepPhoto(Image: PSDL_Surface): boolean;
var
  Data: TBytes;
  Number: integer;
begin
  Result := false;
  Data := UAvatarFiles.EncodePhoto(Image);
  if Data = nil then
    Exit;
  Number := UAvatars.GetAvatarsList().AddPhoto(Image);
  if Number = 0 then
  begin
    ULog.Log.LogError('Cannot use the new photo', 'TScreenPlayerSelector');
    Exit;
  end;
  Self.GenerateAvatars();
  if not UAvatars.GetAvatarsList().SavePhoto(Number, Data) then
  begin
    UAvatars.GetAvatarsList().Remove(Number);
    Self.GenerateAvatars();
    Self.RefreshProfile();
    Exit;
  end;
  Self.ChooseAvatar(Number);
  Self.RefreshProfile();
  Self.SavePictures();
  Result := true;
end;

{ whether the current player has a picture. The logo cannot be deleted }
function TScreenPlayerSelector.IsPictureSelected(): boolean;
begin
  Result := Self.PlayerAvatars[Self.PlayerIndex] > 0;
end;

procedure OnDeletePicture(Value: boolean; Data: Pointer);
begin
  if Value then
    UGraphic.ScreenPlayerSelector.DeletePicture();
end;

procedure TScreenPlayerSelector.AskDeletePicture();
begin
  if Self.IsPictureSelected() then
    UGraphic.ScreenPopupCheck.ShowPopup('SING_PLAYER_AVATAR_DELETE_ASK', @OnDeletePicture, nil, false);
end;

{ the file is only moved. All players with this picture get the logo }
procedure TScreenPlayerSelector.DeletePicture();
var
  Number, I: integer;
  Pictures: array [0..UIni.IMaxPlayerCount-1] of UAvatarFiles.TAvatarFile;
begin
  if not Self.IsPictureSelected() then
    Exit;
  Number := Self.PlayerAvatars[Self.PlayerIndex];
  if not UAvatarFiles.MoveToDeleted([UPathUtils.UserAvatarsPath, UPathUtils.AvatarsPath], UAvatars.GetAvatarsList().GetFile(Number)) then
  begin
    //another program has changed something, so the list may be wrong
    for I := 0 to UIni.IMaxPlayerCount - 1 do
      Pictures[I] := UAvatars.GetAvatarsList().GetFile(Self.PlayerAvatars[I]);
    UAvatars.GetAvatarsList().Reload();
    for I := 0 to UIni.IMaxPlayerCount - 1 do
      Self.PlayerAvatars[I] := UAvatars.GetAvatarsList().Find(Pictures[I]);
    Self.GenerateAvatars();
    Self.RefreshPlayers();
    UGraphic.ScreenPopupError.ShowPopup(ULanguage.Language.Translate('SING_PLAYER_AVATAR_NOT_DELETED'));
    Exit;
  end;

  UAvatars.GetAvatarsList().Remove(Number);
  for I := 0 to UIni.IMaxPlayerCount - 1 do
    if Self.PlayerAvatars[I] = Number then
    begin
      Self.PlayerAvatars[I] := 0;
      Self.AvatarChosen[I] := true;
    end
    else if Self.PlayerAvatars[I] > Number then
      Dec(Self.PlayerAvatars[I]);
  Self.GenerateAvatars();
  Self.RefreshPlayers();
  Self.SavePictures();
end;

procedure TScreenPlayerSelector.RefreshPhotoButtons();
begin
  Self.Button[Self.PhotoButton].Visible := UPhotoCamera.CameraSupported();
  Self.Button[Self.DeletePictureButton].Visible := Self.IsPictureSelected();
  if (Self.SelInteraction = iaDeletePicture) and not Self.Button[Self.DeletePictureButton].Visible then
    if Self.Button[Self.PhotoButton].Visible then
      Self.Interaction := iaPhoto
    else
      Self.Interaction := iaPlayer;
end;

procedure TScreenPlayerSelector.ChangeSelectPlayerPosition(Player: integer);
begin
  Self.Button[Self.PlayerSelect].X := UThemes.Theme.PlayerSelector.PlayerSelect[Player].X + UThemes.Theme.PlayerSelector.PlayerSelectCurrent.X;
  Self.Button[Self.PlayerSelect].Y := UThemes.Theme.PlayerSelector.PlayerSelect[Player].Y;
end;

procedure TScreenPlayerSelector.RefreshPlayers();
var
  Count, I: integer;
  DesCol: TRGB;
begin

  Count := StrToInt(UIni.IPlayers[Self.CountIndex]);

  while (PlayerIndex > Count-1) do
    PlayerIndex := PlayerIndex - 1;

  // Player Colors
  for I := Count-1 downto 0 do
  begin
    if (Self.Colors[I] > 0) then
      Num[I] := NoRepeatColors(Self.Colors[I], I, 1)
    else
      Num[I] := NoRepeatColors(1, I, 1);

    DesCol := GetPlayerColor(Num[I]);

    Statics[PlayerCurrent[I]].Texture.ColR := DesCol.R;
    Statics[PlayerCurrent[I]].Texture.ColG := DesCol.G;
    Statics[PlayerCurrent[I]].Texture.ColB := DesCol.B;
  end;

  for I := 0 to UIni.IMaxPlayerCount-1 do
  begin
    Statics[PlayerCurrent[I]].Visible := I < Count;
    Text[PlayerCurrentText[I]].Visible := I < Count;
    Statics[PlayerCurrentAvatar[I]].Visible := I < Count;
  end;

  // list players
  for I := 0 to Count -1 do
  begin
    Text[PlayerCurrentText[I]].Text := PlayerNames[I];
    SetPlayerAvatar(I);
  end;

  RefreshProfile();

  AvatarTarget := PlayerAvatars[PlayerIndex];
  AvatarCurrent := AvatarTarget;

end;

procedure TScreenPlayerSelector.RefreshProfile();
var
  ITmp: array of UTF8String;
  Count, Max, I, J, Index: integer;
  Used: boolean;
begin
  // no-avatar for current player
  Self.Button[Self.PlayerAvatarButton[0]].Texture.TexNum := UAvatars.GetAvatarsList().GetPlayersNo()[PlayerIndex + 1].TexNum;

  Self.RefreshPhotoButtons();

  Button[PlayerName].Text[0].Text := PlayerNames[PlayerIndex];

  SelectsS[PlayerSelectLevel].SetSelectOpt(PlayerLevel[PlayerIndex]);

  Count := StrToInt(UIni.IPlayers[Self.CountIndex]);

  ChangeSelectPlayerPosition(PlayerIndex);
  Self.Text[2].Text := ULanguage.Language.Translate('SING_PLAYER_EDIT')+': '+ULanguage.Language.Translate('OPTION_PLAYER_'+IntToStr(Self.PlayerIndex + 1));
  PlayerColorButton(Num[PlayerIndex]);

  Max := Length(PlayerColors) - Count + 1;
  SetLength(ITmp, Max);

  APlayerColor := nil;
  SetLength(APlayerColor, Max);

  Index := 0;
  for I := 0 to High(PlayerColors) do      //for every color
  begin
    Used := false;

    for J := 0 to Count -1 do      //for every active player
    begin
      if (Num[J] - 1 = I) and (J <> PlayerIndex) then   //check if color is already used for not current player
      begin
        Used := true;
        break;
      end;
    end;

    if not (Used) then
    begin
      ITmp[Index] := ULanguage.Language.Translate('C_COLOR_'+PlayerColors[I]);
      APlayerColor[Index] := I + 1;
      Index := Index + 1;
    end;
  end;

  Self.UpdateSelectSlideOptions(UThemes.Theme.PlayerSelector.SelectPlayerColor, Self.PlayerColor, ITmp, Self.ColorIndex);

  for I := 0 to High(APlayerColor) do
  begin
    if (Num[PlayerIndex] = APlayerColor[I]) then
    begin
      SelectsS[PlayerColor].SetSelectOpt(I);
      break;
    end;
  end;

end;

procedure TScreenPlayerSelector.RefreshColor();
begin

  PlayerColorButton(APlayerColor[ColorIndex]);

end;

function TScreenPlayerSelector.NoRepeatColors(ColorP:integer; CurrentInteraction:integer; Pos:integer):integer;
var
  Z, Count:integer;
begin
  Count := StrToInt(UIni.IPlayers[Self.CountIndex]);

  if (ColorP > Length(PlayerColors)) then
    ColorP := NoRepeatColors(1, CurrentInteraction, Pos);

  if (ColorP <= 0) then
    ColorP := NoRepeatColors(High(PlayerColors), CurrentInteraction, Pos);

  for Z := Count -1 downto 0 do
  begin
    if (Num[Z] = ColorP) and (Z <> CurrentInteraction) then
      ColorP := NoRepeatColors(ColorP + Pos, CurrentInteraction, Pos)
  end;

  Result := ColorP;

end;

{ background of a field with white text: the color with this intensity, but not
  brighter than MaxLuma, for example with yellow }
function FieldColor(const Color: TRGB; Intensity, MaxLuma: real): TRGB;
begin
  Intensity := Min(Intensity, MaxLuma / Max(0.01, 0.299 * Color.R + 0.587 * Color.G + 0.114 * Color.B));
  Result.R := Color.R * Intensity;
  Result.G := Color.G * Intensity;
  Result.B := Color.B * Intensity;
end;

procedure TScreenPlayerSelector.PlayerColorButton(K: integer);
var
  I: integer;
  Col, DesCol: TRGB;
begin

  Col := FieldColor(GetPlayerColor(K), 1, 0.62);

  Button[PlayerName].SelectColR:= Col.R;
  Button[PlayerName].SelectColG:= Col.G;
  Button[PlayerName].SelectColB:= Col.B;

  SelectsS[PlayerColor].SBGColR:= Col.R;
  SelectsS[PlayerColor].SBGColG:= Col.G;
  SelectsS[PlayerColor].SBGColB:= Col.B;

  SelectsS[PlayerSelectLevel].SBGColR:= Col.R;
  SelectsS[PlayerSelectLevel].SBGColG:= Col.G;
  SelectsS[PlayerSelectLevel].SBGColB:= Col.B;

  DesCol := GetPlayerColor(K);

  Statics[PlayerCurrent[PlayerIndex]].Texture.ColR := DesCol.R;
  Statics[PlayerCurrent[PlayerIndex]].Texture.ColG := DesCol.G;
  Statics[PlayerCurrent[PlayerIndex]].Texture.ColB := DesCol.B;

  Button[PlayerAvatar].DeselectColR:= DesCol.R;
  Button[PlayerAvatar].DeselectColG:= DesCol.G;
  Button[PlayerAvatar].DeselectColB:= DesCol.B;

  Col := FieldColor(DesCol, 0.7, 0.45);

  Button[PlayerName].DeselectColR:= Col.R;
  Button[PlayerName].DeselectColG:= Col.G;
  Button[PlayerName].DeselectColB:= Col.B;

  SelectsS[PlayerColor].SBGDColR := Col.R;
  SelectsS[PlayerColor].SBGDColG:= Col.G;
  SelectsS[PlayerColor].SBGDColB:= Col.B;

  SelectsS[PlayerSelectLevel].SBGDColR := Col.R;
  SelectsS[PlayerSelectLevel].SBGDColG:= Col.G;
  SelectsS[PlayerSelectLevel].SBGDColB:= Col.B;

  Button[PlayerAvatarButton[0]].Texture.ColR := DesCol.R;
  Button[PlayerAvatarButton[0]].Texture.ColG := DesCol.G;
  Button[PlayerAvatarButton[0]].Texture.ColB := DesCol.B;

  if (PlayerAvatars[PlayerIndex] = 0) then
  begin
    Statics[PlayerCurrentAvatar[PlayerIndex]].Texture.ColR := DesCol.R;
    Statics[PlayerCurrentAvatar[PlayerIndex]].Texture.ColG := DesCol.G;
    Statics[PlayerCurrentAvatar[PlayerIndex]].Texture.ColB := DesCol.B;
  end
  else
    Self.Statics[Self.PlayerCurrentAvatar[Self.PlayerIndex]].Texture.TexNum :=
      UAvatars.GetAvatarsList().GetIcon(Self.PlayerIndex, Self.PlayerAvatars[Self.PlayerIndex], K).TexNum;

  //the color is behind the pictures that were cut out
  for I := 1 to High(Self.PlayerAvatarButton) do
    Self.Button[Self.PlayerAvatarButton[I]].Texture.TexNum := UAvatars.GetAvatarsList().GetTexture(I, K).TexNum;

  SelectsS[PlayerColor].SetSelect(false);
  SelectsS[PlayerSelectLevel].SetSelect(false);
  Button[PlayerName].SetSelect(false);
  Button[PlayerAvatar].SetSelect(false);

  Num[PlayerIndex] := K;
  Self.Colors[PlayerIndex] := K;
end;

constructor TScreenPlayerSelector.Create;
var
  I: integer;
begin
  inherited Create;

  Self.LoadFromTheme(UThemes.Theme.PlayerSelector);
  Self.PlayersCount := Self.AddSelectSlide(UThemes.Theme.PlayerSelector.SelectPlayersCount, Self.CountIndex, UIni.IPlayers);
  Self.PlayerSelect := Self.AddButton(UThemes.Theme.PlayerSelector.PlayerSelectCurrent);

  for I := 0 to UIni.IMaxPlayerCount -1 do
  begin
    Self.PlayerCurrentAvatar[I] := Self.AddStatic(UThemes.Theme.PlayerSelector.PlayerSelectAvatar[I]);
    Self.PlayerCurrent[I] := Self.AddStatic(UThemes.Theme.PlayerSelector.PlayerSelect[I]);
    Self.PlayerCurrentText[I] := Self.AddText(UThemes.Theme.PlayerSelector.PlayerSelectText[I]);
  end;


  Self.PlayerName := Self.AddButton(UThemes.Theme.PlayerSelector.PlayerButtonName);
  Button[PlayerName].Text[0].Writable := true;
  Self.PlayerColor := AddSelectSlide(UThemes.Theme.PlayerSelector.SelectPlayerColor, Self.ColorIndex, PlayerColors, 'OPTION_VALUE_');
  Self.PlayerSelectLevel := Self.AddSelectSlide(UThemes.Theme.PlayerSelector.SelectPlayerLevel, Self.LevelIndex, UIni.IDifficulty, 'OPTION_VALUE_');
  Self.PlayerAvatar := Self.AddButton(UThemes.Theme.PlayerSelector.PlayerButtonAvatar);
  Self.PhotoButton := Self.AddButton(UThemes.Theme.PlayerSelector.PhotoButton);
  Self.DeletePictureButton := Self.AddButton(UThemes.Theme.PlayerSelector.DeletePictureButton);
  Self.ExitButton := Self.AddButton(UThemes.Theme.PlayerSelector.ExitButton);
  Self.SingButton := Self.AddButton(UThemes.Theme.PlayerSelector.SingButton);

  Self.Photo := TScreenPhoto.Create();

  isScrolling := false;
  GenerateAvatars();

  Self.NumVisibleAvatars := UThemes.Theme.PlayerSelector.PlayerScrollAvatar.NumAvatars;
  Self.DistanceVisibleAvatars := UThemes.Theme.PlayerSelector.PlayerScrollAvatar.DistanceAvatars;

  Interaction := 0;
end;

destructor TScreenPlayerSelector.Destroy;
begin
  FreeAndNil(Self.Photo); //switches the webcam off
  inherited Destroy;
end;

procedure TScreenPlayerSelector.SetPlayerAvatar(Player: integer);
var
  Col: TRGB;
begin
  Self.Statics[Self.PlayerCurrentAvatar[Player]].Texture := UAvatars.GetAvatarsList().GetIcon(Player, Self.PlayerAvatars[Player], Self.Num[Player]);
  if (PlayerAvatars[Player] = 0) then
  begin
    Col := GetPlayerColor(Num[Player]);

    Statics[PlayerCurrentAvatar[Player]].Texture.ColR := Col.R;
    Statics[PlayerCurrentAvatar[Player]].Texture.ColG := Col.G;
    Statics[PlayerCurrentAvatar[Player]].Texture.ColB := Col.B;
  end;

  Self.Statics[Self.PlayerCurrentAvatar[Player]].Texture.X := UThemes.Theme.PlayerSelector.PlayerSelectAvatar[Player].X;
  Self.Statics[Self.PlayerCurrentAvatar[Player]].Texture.Y := UThemes.Theme.PlayerSelector.PlayerSelectAvatar[Player].Y;
  Self.Statics[Self.PlayerCurrentAvatar[Player]].Texture.W := UThemes.Theme.PlayerSelector.PlayerSelectAvatar[Player].W;
  Self.Statics[Self.PlayerCurrentAvatar[Player]].Texture.H := UThemes.Theme.PlayerSelector.PlayerSelectAvatar[Player].H;
  Self.Statics[Self.PlayerCurrentAvatar[Player]].Texture.Z := UThemes.Theme.PlayerSelector.PlayerSelectAvatar[Player].Z;

  Statics[PlayerCurrentAvatar[Player]].Texture.Int := 1;

end;

procedure TScreenPlayerSelector.OnShow;
var
  I: integer;
begin
  inherited;
  Self.SingButtonPressed := true;
  Self.Button[Self.ExitButton].Visible := Self.OpenedInOptions;
  Self.Button[Self.SingButton].Visible := not Self.OpenedInOptions;

  CountIndex := Ini.Players;

  for I := 0 to UIni.IMaxPlayerCount-1 do
  begin
    PlayerNames[I] := Ini.Name[I];
    PlayerLevel[I] := Ini.PlayerLevel[I];
    PlayerAvatars[I] := UAvatars.GetAvatarsList().GetSaved(I);
    Self.AvatarChosen[I] := false;
    Self.Colors[I] := Ini.PlayerColor[I];
    Self.Num[I] := 0; //the colors of the last time are not in use
  end;

  AvatarTarget := PlayerAvatars[PlayerIndex];
  AvatarCurrent := AvatarTarget;

  RefreshPlayers;

  // list players
  for I := 0 to StrToInt(UIni.IPlayers[Self.CountIndex]) - 1 do
  begin
    Text[PlayerCurrentText[I]].Text := Ini.Name[I];
    SetPlayerAvatar(I);
  end;

  PlayerColorButton(Num[PlayerIndex]);

  SelectsS[PlayersCount].SetSelectOpt(CountIndex);

  Button[PlayerName].Text[0].Text := PlayerNames[PlayerIndex];

  isScrolling := false;

  Interaction := 0;
end;

procedure TScreenPlayerSelector.OnHide;
begin
  inherited;
  Self.Photo.Close();
end;

procedure TScreenPlayerSelector.SetAvatarScroll;
var
  B, I:     integer;
  Angle:    real;
  Pos:      real;
  Padding:  real;
  X:        real;
  Factor:   real;
begin
  if High(Self.PlayerAvatarButton) < 1 then
    Exit();

  case NumVisibleAvatars of
    3: Factor := 1;
    5: Factor := 1.5;
    else Factor := 0;
   end;

  // Update positions of all avatars
  for I := 0 to High(Self.PlayerAvatarButton) do
  begin
    B := Self.PlayerAvatarButton[I];
    Button[B].Visible := true; // adjust visibility

    // Pos is the distance to the centered avatar
    Pos := UAvatarFiles.CarouselDistance(I, Length(Self.PlayerAvatarButton), AvatarCurrent);

    // Avoid overlapping of the front avatars.
    // Use an alternate position for the others.
    if (Abs(Pos) < (NumVisibleAvatars/2)) then
    begin
      if (NumVisibleAvatars > 1) then
      begin
        Angle := Pi * (Pos / NumVisibleAvatars); // Range: (-1/2*Pi .. +1/2*Pi)
        Self.Button[B].H := Abs(UThemes.Theme.PlayerSelector.PlayerAvatar.H * cos(Angle*0.8));
        Self.Button[B].W := Abs(UThemes.Theme.PlayerSelector.PlayerAvatar.W * cos(Angle*0.8));
        Padding := (Self.Button[B].W - UThemes.Theme.PlayerSelector.PlayerAvatar.W)/2;
        X := Sin(Angle*1.3) * 0.9;
        Self.Button[B].X := UThemes.Theme.PlayerSelector.PlayerAvatar.X + (UThemes.Theme.PlayerSelector.PlayerAvatar.W * Factor + DistanceVisibleAvatars) * X - Padding;
        Self.Button[B].Y := (UThemes.Theme.PlayerSelector.PlayerAvatar.Y  + (UThemes.Theme.PlayerSelector.PlayerAvatar.H - Abs(UThemes.Theme.PlayerSelector.PlayerAvatar.H * cos(Angle))) * 0.5);
        Self.Button[B].Z := 0.95 - Abs(Pos) * 0.01;
        Self.Button[B].Texture.Int := IfThen(I <> PlayerAvatars[PlayerIndex], 0.7, 1);
      end
      else
      begin
        Self.Button[B].X := UThemes.Theme.PlayerSelector.PlayerAvatar.X;
        Self.Button[B].Y := UThemes.Theme.PlayerSelector.PlayerAvatar.Y;
        AvatarCurrent := AvatarTarget;
        isScrolling := false;
      end
    end
    else
      Self.Button[B].Visible := false;
  end;
end;

procedure TScreenPlayerSelector.SetAnimationProgress(Progress: real);
begin
end;

procedure TScreenPlayerSelector.SkipTo(Target: cardinal);
begin
  Self.IsScrolling := true;
  if (Target = 0) and (Self.AvatarTarget = Length(Self.PlayerAvatarButton) - 1) then //go to initial song if reach the end of subselection list
    Self.AvatarCurrent := -1
  else if (Target = Length(Self.PlayerAvatarButton) - 1) and (Self.AvatarTarget = 0) then //go to final song if reach the start of subselection list
    Self.AvatarCurrent := Length(Self.PlayerAvatarButton);

  Self.AvatarTarget := Target;
  Self.PlayerAvatars[Self.PlayerIndex] := Self.AvatarTarget;
  Self.SetPlayerAvatar(Self.PlayerIndex);
  Self.RefreshPhotoButtons();
end;

{ the player has selected a picture or the logo }
procedure TScreenPlayerSelector.ChooseAvatar(Number: integer);
begin
  if Number = Self.PlayerAvatars[Self.PlayerIndex] then //a click on the current one changes nothing
    Exit;
  Self.SkipTo(Number);
  Self.AvatarChosen[Self.PlayerIndex] := true;
end;

{ a white frame around the selected element. The own pictures have a frame that
  becomes white }
procedure TScreenPlayerSelector.DrawSelection();
const
  LINE_X = 1.5;
  LINE_Y = 2;
var
  X, Y, W, H: real;
begin
  with Self.Interactions[Self.SelInteraction] do
    if Typ = iSelectS then
    begin
      X := Self.SelectsS[Num].TextureSBG.X;
      Y := Self.SelectsS[Num].TextureSBG.Y;
      W := Self.SelectsS[Num].TextureSBG.W;
      H := Self.SelectsS[Num].TextureSBG.H;
    end
    else if (Typ = iButton) and (Num <> Self.PlayerAvatar) and Self.Button[Num].Visible then
    begin
      X := Self.Button[Num].X;
      Y := Self.Button[Num].Y;
      W := Self.Button[Num].W;
      H := Self.Button[Num].H;
    end
    else
      Exit;

  glDisable(GL_TEXTURE_2D);
  UDrawTexture.DrawQuad(X - LINE_X, Y - LINE_Y, W + 2 * LINE_X, LINE_Y, 1, 1, 1);
  UDrawTexture.DrawQuad(X - LINE_X, Y + H, W + 2 * LINE_X, LINE_Y, 1, 1, 1);
  UDrawTexture.DrawQuad(X - LINE_X, Y, LINE_X, H, 1, 1, 1);
  UDrawTexture.DrawQuad(X + W, Y, LINE_X, H, 1, 1, 1);
end;

function TScreenPlayerSelector.Draw: boolean;
var
  dx: real;
  dt: real;
  I: integer;
begin
  DrawBG;

  if isScrolling then
  begin
    dx := AvatarTarget - AvatarCurrent;
    dt := TimeSkip * 7;

    if dt > 1 then
      dt := 1;

    AvatarCurrent := AvatarCurrent + dx*dt;

    if SameValue(AvatarCurrent, AvatarTarget, 0.002) then
    begin
      isScrolling := false;
      AvatarCurrent := AvatarTarget;
    end;
  end;

  SetAvatarScroll;

  // set current name = name in list
  Text[PlayerCurrentText[PlayerIndex]].Text := Button[PlayerName].Text[0].Text;

  //The panel of the theme comes first. It is half transparent and would make
  //everything behind it pale. The pictures and frames of the players come after
  //the button that marks the current one.
  for I := 0 to Self.PlayerCurrentAvatar[0] - 1 do
    Self.Statics[I].Draw;
  for I := 0 to High(Self.Button) do
    Self.Button[I].Draw;
  for I := 0 to High(Self.SelectsS) do
    Self.SelectsS[I].Draw;
  for I := Self.PlayerCurrentAvatar[0] to High(Self.Statics) do
    Self.Statics[I].Draw;
  for I := 0 to High(Self.Text) do
    Self.Text[I].Draw;

  if Self.Photo.Visible then
    Self.Photo.Draw()
  else
    Self.DrawSelection();

  Result := true;
end;

end.
