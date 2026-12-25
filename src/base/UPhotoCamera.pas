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

unit UPhotoCamera;

{* The webcam as source of the photos of the players. Works without window, see
 * tests/UnitTests.pas.
 *
 * Opening a camera can take seconds, and a call may never return if a driver
 * has a problem. That is why the camera is only used in a thread of its own,
 * and the game never waits for it without a limit.
 *
 * The pictures only exist in memory, nothing in this unit writes or sends
 * them. *}

interface

{$MODE OBJFPC}

{$I switches.inc}

uses
  Classes,
  sdl2,
  opencv_types;

const
  PHOTO_SIZE = 512; // pixels, larger pictures are scaled down

type
  { All methods are called in the same thread, but not in the main thread }
  TCameraSource = class
    public
      { switches the camera on, false if there is none or it cannot be used }
      function Open(): boolean; virtual; abstract;
      { waits for the next picture. A new square SDL_PIXELFORMAT_ABGR8888 surface
        or nil if there was no picture }
      function Read(): PSDL_Surface; virtual; abstract;
      { switches the camera off, also called if Open has failed }
      procedure Close(); virtual; abstract;
  end;

  TCameraState = (
    csOff,
    csOpening, // no picture yet
    csRunning,
    csFailed,  // there is no camera, or it cannot be used
    csLost     // no more pictures, for example because it was unplugged
  );

  TCameraThread = class(TThread)
    private
      Source: TCameraSource;
      Lock: TRTLCriticalSection;
      // the following ones are protected by Lock
      Picture: PSDL_Surface;
      PictureTime: cardinal;
      HasPictures, Failed, Done, Abandoned: boolean;
      procedure ReadPictures();
    protected
      procedure Execute(); override;
    public
      constructor Create(CameraSource: TCameraSource);
      destructor Destroy(); override;
  end;

  TPhotoCamera = class
    private
      Thread: TCameraThread;
      StartTime: cardinal;
    public
      OpenTimeout: cardinal; // milliseconds until the first picture
      LostTimeout: cardinal; // milliseconds between two pictures
      StopTimeout: cardinal; // milliseconds that Stop waits at most
      constructor Create();
      destructor Destroy(); override;
      { switches the camera on and returns at once. Source is freed by this
        class }
      procedure Start(Source: TCameraSource);
      { switches the camera off. False if a driver does not answer, the thread
        switches the camera off then as soon as the driver returns }
      function Stop(): boolean;
      function GetState(): TCameraState;
      { the newest picture if there is a new one, or nil. The caller frees it }
      function GetPicture(): PSDL_Surface;
  end;

{ false if the game was built without the library for webcams }
function CameraSupported(): boolean;
{ whether a thread still uses the webcam. After Stop only if the driver does not
  answer }
function CameraBusy(): boolean;
{ the webcam of the options, or the first one if the webcam is off there. The
  environment variable WORLDPARTY_TEST_CAMERA replaces it by a synthetic one,
  see TTestCamera }
function CreateCameraSource(): TCameraSource;
{ the square in the middle of the picture of a webcam, or nil. Brightness is
  added to every color }
function FrameToPicture(Frame: PIplImage; Brightness: integer): PSDL_Surface;

implementation

uses
  {$IFDEF MSWINDOWS}
  Windows,
  {$ENDIF}
  opencv_highgui,
  Math,
  SysUtils,
  UAvatarFiles,
  UCommon,
  UIni,
  UPath;

var
  // Number of threads that use the webcam. The library is not made for two at
  // the same time, and there can be an old one if a driver does not answer.
  CameraUsers: longint = 0;

const
  TEST_CAMERA = 'WORLDPARTY_TEST_CAMERA';
  // The library for Windows waits a second for the next picture and then
  // returns the last one again, also if the camera was unplugged.
  REPEATED_PICTURE_TIME = 900;

type
  { the webcam, with the library that is also used in the sing screen }
  TWebcamSource = class(TCameraSource)
    private
      Capture: PCvCapture;
      Number, Width, Height, Brightness: integer;
    public
      constructor Create();
      function Open(): boolean; override;
      function Read(): PSDL_Surface; override;
      procedure Close(); override;
  end;

  { a moving synthetic picture for tests without a camera. The mode is one of
      picture    everything works
      empty      the same without a person
      missing    there is no camera
      busy       the camera opens but there are no pictures
      stuck      the driver does not return for a minute
      unplugged  no more pictures after four seconds
      frozen     the last picture is repeated after four seconds
    or the name of a JPG or PNG file that is used as picture }
  TTestCamera = class(TCameraSource)
    private
      Mode: string;
      StartTime: cardinal;
      Last: integer;
      Photo: PSDL_Surface; // of the file
    public
      constructor Create(const CameraMode: string);
      destructor Destroy(); override;
      function Open(): boolean; override;
      function Read(): PSDL_Surface; override;
      procedure Close(); override;
  end;

{$IFDEF MSWINDOWS}
function CoInitializeEx(Reserved: Pointer; Model: DWORD): HRESULT; stdcall; external 'ole32.dll';
procedure CoUninitialize(); stdcall; external 'ole32.dll';
{$ENDIF}

function Elapsed(Since: cardinal): cardinal; inline;
begin
  {$PUSH}{$Q-}{$R-}
  Result := SDL_GetTicks() - Since;
  {$POP}
end;

function CameraSupported(): boolean;
begin
  Result := Assigned(cvCreateCameraCapture) or (GetEnvironmentVariable(TEST_CAMERA) <> '');
end;

function CameraBusy(): boolean;
begin
  Result := InterLockedExchangeAdd(CameraUsers, 0) > 0;
end;

function CreateCameraSource(): TCameraSource;
var
  Mode: string;
begin
  Mode := GetEnvironmentVariable(TEST_CAMERA);
  if Mode <> '' then
    Result := TTestCamera.Create(Mode)
  else
    Result := TWebcamSource.Create();
end;

function FrameToPicture(Frame: PIplImage; Brightness: integer): PSDL_Surface;
var
  Source: PSDL_Surface;
  Line: array of byte;
  Upper, Lower, Pixel: PByte;
  I: integer;
  Values: array[byte] of byte;
begin
  Result := nil;
  if (Frame = nil) or (Frame^.imageData = nil) or (Frame^.nChannels <> 3) or (Frame^.depth <> 8) or
    (Frame^.width <= 0) or (Frame^.height <= 0) or (Frame^.widthStep < Frame^.width * 3) then
    Exit;

  // blue, green, red
  Source := SDL_CreateRGBSurfaceFrom(Frame^.imageData, Frame^.width, Frame^.height, 24, Frame^.widthStep,
    {$IFDEF ENDIAN_LITTLE}$FF0000, $00FF00, $0000FF{$ELSE}$0000FF, $00FF00, $FF0000{$ENDIF}, 0);
  if Source = nil then
    Exit;
  Result := UAvatarFiles.SquareImage(Source, PHOTO_SIZE);
  SDL_FreeSurface(Source);
  if Result = nil then
    Exit;

  if Frame^.origin = 1 then // the first line is at the bottom
  begin
    SetLength(Line, Result^.pitch);
    for I := 0 to Result^.h div 2 - 1 do
    begin
      Upper := PByte(Result^.pixels) + I * Result^.pitch;
      Lower := PByte(Result^.pixels) + (Result^.h - 1 - I) * Result^.pitch;
      Move(Upper^, Line[0], Result^.pitch);
      Move(Lower^, Upper^, Result^.pitch);
      Move(Line[0], Lower^, Result^.pitch);
    end;
  end;

  if Brightness <> 0 then
  begin
    for I := 0 to 255 do
      Values[I] := EnsureRange(I + Brightness, 0, 255);
    for I := 0 to Result^.w * Result^.h - 1 do
    begin
      Pixel := PByte(Result^.pixels) + (I div Result^.w) * Result^.pitch + (I mod Result^.w) * 4;
      Pixel[0] := Values[Pixel[0]];
      Pixel[1] := Values[Pixel[1]];
      Pixel[2] := Values[Pixel[2]];
    end;
  end;
end;

{ TWebcamSource }

constructor TWebcamSource.Create();
begin
  inherited Create();
  // read here, the settings belong to the main thread
  Self.Number := Max(UIni.Ini.WebCamID - 1, 0);
  UCommon.ParseResolutionString(UIni.IWebcamResolution[UIni.Ini.WebcamResolution], Self.Width, Self.Height);
  // The mirror and the effects of the options are not used for photos
  Self.Brightness := (UIni.Ini.WebCamBrightness - 100) * 255 div 100;
end;

function TWebcamSource.Open(): boolean;
begin
  if Assigned(cvCreateCameraCapture) then
    Self.Capture := cvCreateCameraCapture(Self.Number);
  Result := Self.Capture <> nil;
  if Result then
  begin
    cvSetCaptureProperty(Self.Capture, CV_CAP_PROP_FRAME_WIDTH, Self.Width);
    cvSetCaptureProperty(Self.Capture, CV_CAP_PROP_FRAME_HEIGHT, Self.Height);
  end;
end;

function TWebcamSource.Read(): PSDL_Surface;
begin
  Result := FrameToPicture(cvQueryFrame(Self.Capture), Self.Brightness);
end;

procedure TWebcamSource.Close();
begin
  if Self.Capture <> nil then
    cvReleaseCapture(@Self.Capture);
  Self.Capture := nil;
end;

{ TTestCamera }

constructor TTestCamera.Create(const CameraMode: string);
begin
  inherited Create();
  Self.Mode := CameraMode;
end;

destructor TTestCamera.Destroy();
begin
  if Self.Photo <> nil then
    SDL_FreeSurface(Self.Photo);
  inherited Destroy();
end;

function TTestCamera.Open(): boolean;
begin
  SDL_Delay(500);
  if Self.Mode = 'stuck' then
    SDL_Delay(60000);
  Self.StartTime := SDL_GetTicks();
  if FileExists(Self.Mode) then
    Self.Photo := UAvatarFiles.LoadAvatarImage(UPath.Path(Self.Mode), PHOTO_SIZE);
  Result := Self.Mode <> 'missing';
end;

function TTestCamera.Read(): PSDL_Surface;
const
  SIZE = 256;
var
  Part: TSDL_Rect;

  procedure Fill(X, Y, W, H: integer; Color: cardinal);
  begin
    Part.x := X;
    Part.y := Y;
    Part.w := W;
    Part.h := H;
    SDL_FillRect(Result, @Part, Color);
  end;

begin
  Result := nil;
  if (Self.Mode = 'busy') or ((Self.Mode = 'unplugged') and (Elapsed(Self.StartTime) > 4000)) then
    Exit;
  if (Self.Mode = 'frozen') and (Elapsed(Self.StartTime) > 4000) then
    SDL_Delay(1000)
  else
  begin
    SDL_Delay(33);
    Self.Last := (Elapsed(Self.StartTime) div 20) mod SIZE;
  end;

  if Self.Photo <> nil then
  begin
    Result := SDL_ConvertSurfaceFormat(Self.Photo, SDL_PIXELFORMAT_ABGR8888, 0);
    Exit;
  end;

  // colors as $AABBGGRR
  Result := SDL_CreateRGBSurface(0, SIZE, SIZE, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
  if Result = nil then
    Exit;
  SDL_FillRect(Result, nil, $FF806040);
  Fill(Self.Last, 0, 12, SIZE, $FFA08060);        // moves to the right
  if Self.Mode = 'empty' then
    Exit;
  Fill(88, 70, 80, 110, $FF90B8F0);               // face
  Fill(104, 100, 14, 14, $FF202020);
  Fill(138, 100, 14, 14, $FF202020);
  Fill(108, 145, 40, 8, $FF3030C0);
  Fill(64, 190, 128, 66, $FF30A030);              // body
  Fill(76, 200, 10, 46, $FFFFFFFF);               // the letter F on it shows
  Fill(76, 200, 34, 10, $FFFFFFFF);               // whether the picture is
  Fill(76, 218, 24, 10, $FFFFFFFF);               // mirrored
end;

procedure TTestCamera.Close();
begin
end;

{ TCameraThread }

constructor TCameraThread.Create(CameraSource: TCameraSource);
begin
  Self.Source := CameraSource;
  InitCriticalSection(Self.Lock);
  inherited Create(false);
end;

destructor TCameraThread.Destroy();
begin
  inherited Destroy();
  if Self.Picture <> nil then
    SDL_FreeSurface(Self.Picture);
  Self.Source.Free;
  DoneCriticalSection(Self.Lock);
end;

procedure TCameraThread.Execute();
begin
  // the library was written in C++ and does not expect them
  UCommon.DisableFloatingPointExceptions();
  {$IFDEF MSWINDOWS}
  CoInitializeEx(nil, 0); // for this thread, multithreaded
  {$ENDIF}
  if InterLockedIncrement(CameraUsers) = 1 then
    try
      try
        if Self.Source.Open() then
          Self.ReadPictures();
      finally
        Self.Source.Close();
      end;
    except
      // reported as failure or loss of the camera
    end;
  InterLockedDecrement(CameraUsers);
  {$IFDEF MSWINDOWS}
  CoUninitialize();
  {$ENDIF}

  EnterCriticalSection(Self.Lock);
  Self.Failed := true;
  Self.Done := true;
  Self.FreeOnTerminate := Self.Abandoned;
  LeaveCriticalSection(Self.Lock);
end;

procedure TCameraThread.ReadPictures();
var
  New: PSDL_Surface;
  Before: cardinal;
  Repeated: boolean;
  Digest, LastDigest: cardinal;

  { of the pixels, to compare two pictures }
  function GetDigest(): cardinal;
  var
    Pixel: PLongWord;
    I: integer;
  begin
    Result := 0;
    Pixel := New^.pixels;
    {$PUSH}{$Q-}{$R-}
    for I := 1 to New^.pitch div 4 * New^.h do
    begin
      Result := Result * 31 + Pixel^;
      Inc(Pixel);
    end;
    {$POP}
  end;

begin
  LastDigest := 0;
  while not Self.Terminated do
  begin
    Before := SDL_GetTicks();
    New := Self.Source.Read();
    if New = nil then
    begin
      SDL_Delay(20);
      Continue;
    end;

    Digest := GetDigest();
    Repeated := (Digest = LastDigest) and (Elapsed(Before) >= REPEATED_PICTURE_TIME);
    LastDigest := Digest;
    if Repeated then
    begin
      SDL_FreeSurface(New);
      Continue;
    end;

    EnterCriticalSection(Self.Lock);
    if Self.Picture <> nil then
      SDL_FreeSurface(Self.Picture);
    Self.Picture := New;
    Self.PictureTime := SDL_GetTicks();
    Self.HasPictures := true;
    LeaveCriticalSection(Self.Lock);
  end;
end;

{ TPhotoCamera }

constructor TPhotoCamera.Create();
begin
  inherited Create();
  Self.OpenTimeout := 10000;
  Self.LostTimeout := 3000;
  Self.StopTimeout := 2000;
end;

destructor TPhotoCamera.Destroy();
begin
  Self.Stop();
  inherited Destroy();
end;

procedure TPhotoCamera.Start(Source: TCameraSource);
begin
  Self.Stop();
  Self.StartTime := SDL_GetTicks();
  Self.Thread := TCameraThread.Create(Source);
end;

function TPhotoCamera.Stop(): boolean;
var
  StopTime: cardinal;
begin
  Result := true;
  if Self.Thread = nil then
    Exit;

  Self.Thread.Terminate();
  StopTime := SDL_GetTicks();
  repeat
    EnterCriticalSection(Self.Thread.Lock);
    // Execute is skipped if the thread was stopped before it could start
    Result := Self.Thread.Done or Self.Thread.Finished;
    if not Result and (Elapsed(StopTime) >= Self.StopTimeout) then
    begin
      // the thread frees itself at its end and must not be used any more
      Self.Thread.Abandoned := true;
      LeaveCriticalSection(Self.Thread.Lock);
      Self.Thread := nil;
      Exit;
    end;
    LeaveCriticalSection(Self.Thread.Lock);
    if not Result then
      SDL_Delay(5);
  until Result;

  Self.Thread.WaitFor();
  FreeAndNil(Self.Thread);
end;

function TPhotoCamera.GetState(): TCameraState;
begin
  if Self.Thread = nil then
    Exit(csOff);
  EnterCriticalSection(Self.Thread.Lock);
  if Self.Thread.HasPictures then
  begin
    if Self.Thread.Failed or (Elapsed(Self.Thread.PictureTime) > Self.LostTimeout) then
      Result := csLost
    else
      Result := csRunning;
  end
  else if Self.Thread.Failed or (Elapsed(Self.StartTime) > Self.OpenTimeout) then
    Result := csFailed
  else
    Result := csOpening;
  LeaveCriticalSection(Self.Thread.Lock);
end;

function TPhotoCamera.GetPicture(): PSDL_Surface;
begin
  if Self.Thread = nil then
    Exit(nil);
  EnterCriticalSection(Self.Thread.Lock);
  Result := Self.Thread.Picture;
  Self.Thread.Picture := nil;
  LeaveCriticalSection(Self.Thread.Lock);
end;

end.
