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

unit UScreenPhoto;

{* The dialog that takes a photo of a player with the webcam. It belongs to the
 * profiles, which stay visible behind it. The webcam is only on while the
 * dialog is open.
 *
 * After the photo was taken, the person is cut out in the background. The player
 * chooses between this and the whole photo, only the chosen one is saved. *}

interface

{$MODE OBJFPC}

{$I switches.inc}

uses
  sdl2,
  UCommon,
  UCutout,
  UMenu,
  UPhotoCamera,
  UTexture;

type
  { saves the photo, false if that is not possible }
  TKeepPhotoEvent = function(Photo: PSDL_Surface): boolean of object;

  TScreenPhoto = class(TMenu)
    private
      type
        TStep = (stOpening, stLive, stCountdown, stCutting, stReview, stFailed);
      var
        Camera: TPhotoCamera;
        Step: TStep;
        Waiting: boolean; // the message that the driver takes long is shown
        OnKeep: TKeepPhotoEvent;
        Cutout: TCutout;
        Picture: PSDL_Surface;
        Person: PSDL_Surface; // the picture with a transparent background, or nil
        ShowPerson: boolean;  // the player chose this one
        Color: TRGB;          // of the player, behind the person
        PictureTexture: TTexture;
        PreviewDrawn: boolean; // this texture, at least once
        CountdownStart: cardinal;
        LastNumber: integer;
        TextTitle, TextMessage, TextCountdown: integer;
        ButtonPhoto, ButtonSwitch, ButtonAgain, ButtonCancel: integer; // also their interactions
      procedure SetStep(NewStep: TStep; const Message: UTF8String);
      procedure SwitchOn();
      procedure SwitchOff();
      procedure Forget();
      procedure Leave();
      procedure SetPictureTexture();
      procedure Review(const Message: UTF8String);
      procedure FailWithoutPreview();
      procedure UpdatePicture();
      procedure UpdateCutout();
      procedure Update();
      procedure DrawPicture();
      procedure DrawOutline();
    public
      Visible: boolean;
      constructor Create(); override;
      destructor Destroy(); override;
      procedure Open(const PlayerName: UTF8String; const PlayerColor: TRGB; Handler: TKeepPhotoEvent);
      { the way out of everything: switches the webcam off and forgets the
        picture }
      procedure Close();
      function ParseInput(PressedKey: cardinal; CharCode: UCS4Char; PressedDown: boolean): boolean; override;
      function Draw(): boolean; override;
  end;

implementation

uses
  dglOpenGL,
  Math,
  SysUtils,
  UAvatarFiles,
  UGraphic,
  ULanguage,
  ULog,
  UMusic,
  UThemes,
  UWebcam;

const
  COUNTDOWN = 3; // seconds
  // macOS asks for the permission at the first use. The webcam may be refused
  // until the question is answered, so the message mentions "Try again".
  NO_WEBCAM = {$IFDEF DARWIN}'SING_PLAYER_PHOTO_PERMISSION'{$ELSE}'SING_PLAYER_PHOTO_NO_WEBCAM'{$ENDIF};

constructor TScreenPhoto.Create();
begin
  inherited Create();
  Self.LoadFromTheme(UThemes.Theme.Photo);
  Self.TextTitle := Self.AddText(UThemes.Theme.Photo.TextTitle);
  Self.TextMessage := Self.AddText(UThemes.Theme.Photo.TextMessage);
  Self.TextCountdown := Self.AddText(UThemes.Theme.Photo.TextCountdown);
  Self.ButtonPhoto := Self.AddButton(UThemes.Theme.Photo.ButtonPhoto);
  Self.ButtonSwitch := Self.AddButton(UThemes.Theme.Photo.ButtonSwitch);
  Self.ButtonAgain := Self.AddButton(UThemes.Theme.Photo.ButtonAgain);
  Self.ButtonCancel := Self.AddButton(UThemes.Theme.Photo.ButtonCancel);
  Self.Camera := TPhotoCamera.Create();
  Self.Cutout := TCutout.Create();
end;

destructor TScreenPhoto.Destroy();
begin
  Self.Close();
  Self.Camera.Free;
  Self.Cutout.Free;
  inherited Destroy();
end;

procedure TScreenPhoto.Open(const PlayerName: UTF8String; const PlayerColor: TRGB; Handler: TKeepPhotoEvent);
begin
  Self.Color := PlayerColor;
  Self.OnKeep := Handler;
  Self.Text[Self.TextTitle].Text := StringReplace(ULanguage.Language.Translate('SING_PLAYER_PHOTO_TITLE'), '%s', PlayerName, []);
  Self.Visible := true;
  Self.Background.OnShow();
  Self.SwitchOn();
end;

procedure TScreenPhoto.Close();
begin
  Self.Visible := false;
  Self.SwitchOff();
  Self.Forget();
  if Self.PictureTexture.TexNum <> 0 then
    UTexture.Texture.UnLoadTexture(Self.PictureTexture);
end;

{ the player closes the dialog }
procedure TScreenPhoto.Leave();
begin
  Self.Close();
  // no message if the player cancels while the driver still opens the webcam
  if UPhotoCamera.CameraMayBeOn() and not UGraphic.ScreenPopupError.Visible then
    UGraphic.ScreenPopupError.ShowPopup(ULanguage.Language.Translate('SING_OPTIONS_WEBCAM_BUSY'));
end;

{ a calculation that is still running is cancelled }
procedure TScreenPhoto.Forget();
begin
  Self.Cutout.Cancel();
  Self.ShowPerson := false;
  if Self.Person <> nil then
    SDL_FreeSurface(Self.Person);
  Self.Person := nil;
  if Self.Picture <> nil then
    SDL_FreeSurface(Self.Picture);
  Self.Picture := nil;
end;

procedure TScreenPhoto.SwitchOn();
begin
  // the other screens switch it off themselves, this is only to be sure
  if Assigned(UWebcam.Webcam) then
    UWebcam.Webcam.Release();
  Self.Forget();
  Log.LogStatus('Webcam on', 'TScreenPhoto');
  Self.Camera.Start(UPhotoCamera.CreateCameraSource());
  Self.Waiting := false;
  Self.SetStep(stOpening, 'SING_PLAYER_PHOTO_OPENING');
end;

procedure TScreenPhoto.SwitchOff();
begin
  if Self.Camera.GetState() = csOff then
    Exit;
  if Self.Camera.Stop() then
    Log.LogStatus('Webcam off', 'TScreenPhoto')
  else if UPhotoCamera.CameraMayBeOn() then
    Log.LogError('The driver of the webcam does not answer', 'TScreenPhoto')
  else
    Log.LogStatus('Webcam off as soon as it is open', 'TScreenPhoto');
end;

procedure TScreenPhoto.SetStep(NewStep: TStep; const Message: UTF8String);
begin
  Self.Step := NewStep;
  Self.Text[Self.TextMessage].Text := ULanguage.Language.Translate(Message);
  Self.Text[Self.TextCountdown].Visible := NewStep = stCountdown;

  Self.Button[Self.ButtonPhoto].Visible := NewStep in [stLive, stReview, stFailed];
  Self.Button[Self.ButtonSwitch].Visible := (NewStep = stReview) and (Self.Person <> nil);
  Self.Button[Self.ButtonAgain].Visible := NewStep in [stCutting, stReview];
  if Self.ShowPerson then // the button has the name of the other one
    Self.Button[Self.ButtonSwitch].Text[0].Text := ULanguage.Language.Translate('SING_PLAYER_PHOTO_ORIGINAL')
  else
    Self.Button[Self.ButtonSwitch].Text[0].Text := ULanguage.Language.Translate('SING_PLAYER_PHOTO_CUTOUT');
  case NewStep of
    stLive: Self.Button[Self.ButtonPhoto].Text[0].Text := ULanguage.Language.Translate('SING_PLAYER_PHOTO_TAKE');
    stReview: Self.Button[Self.ButtonPhoto].Text[0].Text := ULanguage.Language.Translate('SING_PLAYER_PHOTO_KEEP');
    stFailed: Self.Button[Self.ButtonPhoto].Text[0].Text := ULanguage.Language.Translate('SING_PLAYER_PHOTO_RETRY');
  end;

  // Without a first button nothing is selected, so that an additional press of
  // the return key does not cancel
  if Self.Button[Self.ButtonPhoto].Visible then
    Self.Interaction := Self.ButtonPhoto
  else
    Self.Interaction := -1;
end;

procedure TScreenPhoto.UpdatePicture();
var
  New: PSDL_Surface;
begin
  New := Self.Camera.GetPicture();
  if New = nil then
    Exit;
  if Self.Picture <> nil then
    SDL_FreeSurface(Self.Picture);
  Self.Picture := New;
  Self.SetPictureTexture();
end;

{ Shows the picture, or the person in front of the color of the player. If this
  is not possible, the choice becomes the picture: ShowPerson is always what the
  player sees, and what is saved }
procedure TScreenPhoto.SetPictureTexture();
var
  Colored: PSDL_Surface;
begin
  Self.PreviewDrawn := false;
  if Self.PictureTexture.TexNum <> 0 then
    UTexture.Texture.UnLoadTexture(Self.PictureTexture);
  if Self.ShowPerson then
  begin
    Colored := UAvatarFiles.AddBackground(Self.Person, Self.Color.R, Self.Color.G, Self.Color.B);
    if Colored <> nil then
    begin
      Self.PictureTexture := UTexture.Texture.CreateTexture(Colored, nil);
      SDL_FreeSurface(Colored);
    end;
    Self.ShowPerson := Self.PictureTexture.TexNum <> 0;
  end;
  if not Self.ShowPerson then
    Self.PictureTexture := UTexture.Texture.CreateTexture(Self.Picture, nil);
end;

{ The only way to the step where the photo can be kept: the player always sees
  what is saved }
procedure TScreenPhoto.Review(const Message: UTF8String);
begin
  if Self.PictureTexture.TexNum = 0 then
    Self.SetPictureTexture(); // maybe it works now
  if Self.PictureTexture.TexNum <> 0 then
    Self.SetStep(stReview, Message)
  else
    Self.FailWithoutPreview();
end;

procedure TScreenPhoto.FailWithoutPreview();
begin
  Log.LogError('Cannot create the texture of the photo', 'TScreenPhoto');
  Self.SetStep(stFailed, 'SING_PLAYER_PHOTO_NOT_SHOWN');
end;

procedure TScreenPhoto.UpdateCutout();
begin
  case Self.Cutout.GetState() of
    cuWorking:
      Exit;
    cuDone:
      begin
        Self.Person := Self.Cutout.TakeResult();
        Self.ShowPerson := Self.Person <> nil;
        Self.SetPictureTexture();
        Self.Review('SING_PLAYER_PHOTO_LIVE');
      end;
    cuNoPerson:
      Self.Review('SING_PLAYER_PHOTO_NO_PERSON');
    else
      Self.Review('SING_PLAYER_PHOTO_NO_CUTOUT');
  end;
  Self.Cutout.Cancel(); // finished, frees the memory
end;

procedure TScreenPhoto.Update();
var
  Number: integer;
  Passed: cardinal;
begin
  if Self.Step = stCutting then
    Self.UpdateCutout();
  if not (Self.Step in [stOpening, stLive, stCountdown]) then
    Exit;

  Self.UpdatePicture();
  if (Self.Picture <> nil) and (Self.PictureTexture.TexNum = 0) then
  begin
    Self.SwitchOff();
    Self.FailWithoutPreview();
    Exit;
  end;
  case Self.Camera.GetState() of
    csWaiting:
      if not Self.Waiting then
      begin
        Self.Waiting := true;
        Log.LogStatus('Still waiting for the driver of the webcam', 'TScreenPhoto');
        Self.SetStep(stOpening, 'SING_PLAYER_PHOTO_WAITING');
      end;
    csRunning:
      if (Self.Step = stOpening) and (Self.Picture <> nil) then
        Self.SetStep(stLive, 'SING_PLAYER_PHOTO_OUTLINE');
    csFailed:
      begin
        Self.SwitchOff();
        Self.SetStep(stFailed, NO_WEBCAM);
      end;
    csLost:
      begin
        Self.SwitchOff();
        Self.SetStep(stFailed, 'SING_PLAYER_PHOTO_LOST');
      end;
  end;

  if Self.Step = stCountdown then
  begin
    Passed := SDL_GetTicks() - Self.CountdownStart;
    Number := COUNTDOWN - integer(Passed div 1000);
    if Number <= 0 then
    begin
      UMusic.AudioPlayback.PlaySound(UMusic.SoundLib.Start);
      Self.SwitchOff();
      Self.Cutout.Start(UCutout.GetNetworkFile(), Self.Picture);
      Self.SetStep(stCutting, 'SING_PLAYER_PHOTO_CUTTING');
    end
    else if Number <> Self.LastNumber then
    begin
      Self.LastNumber := Number;
      Self.Text[Self.TextCountdown].Text := IntToStr(Number);
      UMusic.AudioPlayback.PlaySound(UMusic.SoundLib.Option);
    end;
  end;
end;

function TScreenPhoto.ParseInput(PressedKey: cardinal; CharCode: UCS4Char; PressedDown: boolean): boolean;
var
  Saved: boolean;
begin
  Result := true;
  if not PressedDown then
    Exit;

  case PressedKey of
    SDLK_ESCAPE, SDLK_BACKSPACE:
      begin
        UMusic.AudioPlayback.PlaySound(UMusic.SoundLib.Back);
        Self.Leave();
      end;
    SDLK_RIGHT, SDLK_DOWN, SDLK_TAB:
      Self.InteractNext();
    SDLK_LEFT, SDLK_UP:
      if Self.Interaction = -1 then
        Self.InteractNext()
      else
        Self.InteractPrev();
    SDLK_RETURN, SDLK_SPACE:
      if Self.Interaction = Self.ButtonCancel then
        Self.ParseInput(SDLK_ESCAPE, 0, true)
      else if Self.Interaction = Self.ButtonAgain then
        Self.SwitchOn()
      else if Self.Interaction = Self.ButtonSwitch then
      begin
        Self.ShowPerson := not Self.ShowPerson;
        Self.SetPictureTexture();
        Self.Review('SING_PLAYER_PHOTO_LIVE');
        if Self.Button[Self.ButtonSwitch].Visible then
          Self.Interaction := Self.ButtonSwitch;
        UMusic.AudioPlayback.PlaySound(UMusic.SoundLib.Option);
      end
      else if Self.Interaction = Self.ButtonPhoto then
        case Self.Step of
          stLive:
            begin
              Self.CountdownStart := SDL_GetTicks();
              Self.LastNumber := 0;
              Self.SetStep(stCountdown, 'SING_PLAYER_PHOTO_OUTLINE');
            end;
          stReview:
            if Self.PreviewDrawn then // else the key was pressed before the player could see it
            begin
              if Self.ShowPerson then
                Saved := Self.OnKeep(Self.Person)
              else
                Saved := Self.OnKeep(Self.Picture);
              if Saved then
                Self.Leave()
              else
                Self.Review('SING_PLAYER_PHOTO_NOT_SAVED');
            end;
          stFailed:
            Self.SwitchOn();
        end;
  end;
end;

procedure TScreenPhoto.DrawPicture();
var
  Left, Right: real;
begin
  // The live picture is like a mirror. The photo is not mirrored: it shows the
  // player like the others see them, and text on clothes is readable.
  if Self.Step in [stCutting, stReview] then
  begin
    Left := 0;
    Right := Self.PictureTexture.TexW;
  end
  else
  begin
    Left := Self.PictureTexture.TexW;
    Right := 0;
  end;

  glColor4f(1, 1, 1, 1);
  glEnable(GL_TEXTURE_2D);
  glBindTexture(GL_TEXTURE_2D, Self.PictureTexture.TexNum);
  with UThemes.Theme.Photo.Picture do
  begin
    glBegin(GL_QUADS);
      glTexCoord2f(Left, 0);
      glVertex2f(X, Y);
      glTexCoord2f(Left, Self.PictureTexture.TexH);
      glVertex2f(X, Y + H);
      glTexCoord2f(Right, Self.PictureTexture.TexH);
      glVertex2f(X + W, Y + H);
      glTexCoord2f(Right, 0);
      glVertex2f(X + W, Y);
    glEnd();
  end;
  glDisable(GL_TEXTURE_2D);
end;

{ dark and light, visible on every background }
procedure TScreenPhoto.DrawOutline();

  { a line with a constant width in all directions }
  procedure DrawLine(const Line: TOutline; Width: real);
  var
    I: integer;
    DX, DY, Long, RatioY: real;
  begin
    // pixels are not square in the units of the theme
    RatioY := (UGraphic.ScreenW / UGraphic.Screens / UGraphic.RenderW) / (UGraphic.ScreenH / UGraphic.RenderH);
    glBegin(GL_TRIANGLE_STRIP);
    for I := 0 to High(Line) do
      with UThemes.Theme.Photo.Picture do
      begin
        DX := (Line[Min(I + 1, High(Line))].X - Line[Max(I - 1, 0)].X) * W;
        DY := (Line[Min(I + 1, High(Line))].Y - Line[Max(I - 1, 0)].Y) * H / RatioY;
        Long := Max(Sqrt(DX * DX + DY * DY), 0.001);
        DX := DX / Long * Width / 2;
        DY := DY / Long * Width / 2;
        glVertex2f(X + Line[I].X * W - DY, Y + Line[I].Y * H + DX * RatioY);
        glVertex2f(X + Line[I].X * W + DY, Y + Line[I].Y * H - DX * RatioY);
      end;
    glEnd();
  end;

  procedure DrawAll(Width: real);
  begin
    DrawLine(UCutout.HeadOutline(), Width);
    DrawLine(UCutout.ShoulderOutline(false), Width);
    DrawLine(UCutout.ShoulderOutline(true), Width);
  end;

begin
  glEnable(GL_BLEND);
  glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
  glColor4f(0, 0, 0, UThemes.Theme.Photo.OutlineAlpha / 2);
  DrawAll(4);
  with UThemes.Theme.Photo.OutlineColor do
    glColor4f(R, G, B, UThemes.Theme.Photo.OutlineAlpha);
  DrawAll(2);
  glColor4f(1, 1, 1, 1);
end;

function TScreenPhoto.Draw(): boolean;
var
  I: integer;
begin
  if UGraphic.ScreenAct = 1 then // once per frame with two screens
    Self.Update();

  Self.DrawBG();
  for I := 0 to High(Self.Statics) do
    Self.Statics[I].Draw();
  if (Self.Picture <> nil) and (Self.PictureTexture.TexNum <> 0) and (Self.Step <> stFailed) then
  begin
    Self.DrawPicture();
    Self.PreviewDrawn := true;
    if Self.Step in [stLive, stCountdown] then
      Self.DrawOutline();
  end;
  for I := 0 to High(Self.Text) do
    Self.Text[I].Draw();
  for I := 0 to High(Self.Button) do
    Self.Button[I].Draw();
  Result := true;
end;

end.
