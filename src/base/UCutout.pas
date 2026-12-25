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

unit UCutout;
{* Cuts out the person in the middle of a photo. Works without window, see
 * tests/UnitTests.pas.
 *
 * A network gets the photo and some points on the person, and returns what
 * belongs to them. The player stands where the outline in the preview is, so the
 * points are always the same. Everything is calculated on this computer, nothing
 * in this unit writes or sends pictures.
 *
 * The network is the file resources/cutout/person.wpn, see the text file beside
 * it. Without it the photos are used as they are. *}

interface

{$MODE OBJFPC}

{$I switches.inc}

uses
  Classes,
  sdl2,
  SysUtils,
  UNetwork,
  UPath;

const
  CUTOUT_SIZE = 512; // pixels, size of the input and output of the network

type
  TOutlinePoint = record
    X, Y: real; // 0..1, from the upper left corner of the photo
  end;
  TOutline = array of TOutlinePoint;

  TCutoutState = (
    cuNone,
    cuWorking,
    cuDone,
    cuNoPerson,
    cuNoNetwork // the file is missing or damaged, or there was an error
  );

  TCutoutThread = class(TThread)
    private
      FileName: IPath;
      Photo, Cutout: PSDL_Surface;
      State: TCutoutState; // changed only at the end of the thread
      Error: string;
      function IsCancelled(): boolean;
    protected
      procedure Execute(); override;
    public
      constructor Create(const NetworkFile: IPath; Image: PSDL_Surface);
      destructor Destroy(); override;
  end;

  { one calculation in the background }
  TCutout = class
    private
      Thread: TCutoutThread;
      StartTime: cardinal;
      Joined: boolean;
      procedure Join();
    public
      destructor Destroy(); override;
      { returns at once, Image is copied. An older calculation is cancelled }
      procedure Start(const NetworkFile: IPath; Image: PSDL_Surface);
      { ends the calculation and forgets the result, takes some milliseconds }
      procedure Cancel();
      function GetState(): TCutoutState;
      { the photo with a transparent background, or nil. The caller frees it }
      function TakeResult(): PSDL_Surface;
  end;

{ the line that shows where to stand: around the head, and from the neck to the
  shoulders on both sides }
function HeadOutline(): TOutline;
function ShoulderOutline(Right: boolean): TOutline;

function GetNetworkFile(): IPath;
{ raises an exception if the file is missing or if it is not exactly the one that
  belongs to this version of the game }
function LoadPersonNetwork(const FileName: IPath): TNetwork;
{ the input of the network: red, green, blue, and the points on the person }
function PrepareInput(Image: PSDL_Surface): TSingles;
{ Image is square and SDL_PIXELFORMAT_ABGR8888. Returns a copy with a transparent
  background, or nil if there is no person or if it was cancelled }
function CutOutPerson(Network: TNetwork; Image: PSDL_Surface; Cancelled: TCancelled = nil): PSDL_Surface;
{ Keeps only the part of the mask that is connected to the points on the person.
  False if this is no person: too narrow, or almost the whole photo }
function KeepPerson(var Mask: TSingles): boolean;
{ copy of the photo with the mask as transparency. The background is removed from
  the colors, too, also at the soft edge }
function ApplyMask(Image: PSDL_Surface; const Mask: TSingles): PSDL_Surface;

implementation

uses
  Math,
  md5,
  UCommon,
  ULog,
  UPathUtils;

const
  NETWORK_BYTES = 6174358;
  NETWORK_MD5 = 'c381ab8778157431fe77c525863eb29a';
  // on the forehead, face, neck and chest of the outline, in the middle of the photo
  POINTS: array[0..3] of single = (0.3, 0.42, 0.6, 0.8);
  // Without a person the network returns any object in the middle. Most of them are
  // narrower than a head in the outline
  MIN_WIDTH = 0.27;
  MAX_AREA = 0.97; // of the photo
  // the outline
  HEAD_Y = 0.38;
  HEAD_WIDTH = 0.17; // from the middle
  HEAD_HEIGHT = 0.235;
  NECK_WIDTH = 0.1;
  NECK_Y = 0.67;
  SHOULDER_WIDTH = 0.4;

function HeadOutline(): TOutline;
const
  COUNT = 64;
var
  I: integer;
  First, Angle: real;
begin
  // open at the neck
  First := ArcSin(NECK_WIDTH / HEAD_WIDTH);
  SetLength(Result, COUNT + 1);
  for I := 0 to COUNT do
  begin
    Angle := First + (2 * Pi - 2 * First) * I / COUNT;
    Result[I].X := 0.5 + HEAD_WIDTH * Sin(Angle);
    Result[I].Y := HEAD_Y + HEAD_HEIGHT * Cos(Angle);
  end;
end;

function ShoulderOutline(Right: boolean): TOutline;
const
  COUNT = 24;
var
  I: integer;
  Angle: real;
begin
  SetLength(Result, COUNT + 2);
  Result[0].X := NECK_WIDTH;
  Result[0].Y := HEAD_Y + HEAD_HEIGHT * Sqrt(1 - Sqr(NECK_WIDTH / HEAD_WIDTH));
  for I := 0 to COUNT do
  begin
    Angle := Pi / 2 * I / COUNT;
    Result[I + 1].X := NECK_WIDTH + (SHOULDER_WIDTH - NECK_WIDTH) * Sin(Angle);
    Result[I + 1].Y := NECK_Y + (1 - NECK_Y) * (1 - Cos(Angle));
  end;
  for I := 0 to High(Result) do
    if Right then
      Result[I].X := 0.5 + Result[I].X
    else
      Result[I].X := 0.5 - Result[I].X;
end;

function GetNetworkFile(): IPath;
begin
  Result := UPathUtils.ResourcesPath.Append('cutout').Append('person.wpn');
end;

function LoadPersonNetwork(const FileName: IPath): TNetwork;
var
  Stream: TBinaryFileStream;
  Data: TBytes;
begin
  Stream := TBinaryFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    if Stream.Size <> NETWORK_BYTES then
      raise ENetwork.Create('wrong size of the file');
    SetLength(Data, NETWORK_BYTES);
    Stream.ReadBuffer(Data[0], Length(Data));
  finally
    Stream.Free;
  end;
  if MD5Print(MD5Buffer(Data[0], Length(Data))) <> NETWORK_MD5 then
    raise ENetwork.Create('wrong content of the file');
  Result := TNetwork.Create(Data, CUTOUT_SIZE, CUTOUT_SIZE, 4);
end;

function PixelAt(Surface: PSDL_Surface; X, Y: integer): PByte; inline;
begin
  Result := PByte(Surface^.pixels) + Y * Surface^.pitch + X * 4;
end;

function PrepareInput(Image: PSDL_Surface): TSingles;
var
  X, Y, X1, Y1, X2, Y2, I, C: integer;
  PartX, PartY, Upper, Lower, Point: single;
  P11, P12, P21, P22: PByte;

  { bilinear, relative to the centers of the pixels }
  procedure GetSource(Index, Size: integer; out First, Second: integer; out Part: single);
  begin
    Part := Max((Index + 0.5) * Size / CUTOUT_SIZE - 0.5, 0);
    First := Min(Trunc(Part), Size - 1);
    Part := Part - First;
    Second := Min(First + 1, Size - 1);
  end;

begin
  SetLength(Result, CUTOUT_SIZE * CUTOUT_SIZE * 4);
  I := 0;
  for Y := 0 to CUTOUT_SIZE - 1 do
  begin
    GetSource(Y, Image^.h, Y1, Y2, PartY);
    for X := 0 to CUTOUT_SIZE - 1 do
    begin
      GetSource(X, Image^.w, X1, X2, PartX);
      P11 := PixelAt(Image, X1, Y1);
      P12 := PixelAt(Image, X2, Y1);
      P21 := PixelAt(Image, X1, Y2);
      P22 := PixelAt(Image, X2, Y2);
      for C := 0 to 2 do
      begin
        Upper := P11[C] + PartX * (P12[C] - P11[C]);
        Lower := P21[C] + PartX * (P22[C] - P21[C]);
        Result[I + C] := (Upper + PartY * (Lower - Upper)) / 255;
      end;
      Inc(I, 4);
    end;
  end;

  for C := 0 to High(POINTS) do // small spots
    for Y := Max(Trunc(POINTS[C] * CUTOUT_SIZE) - 40, 0) to Min(Trunc(POINTS[C] * CUTOUT_SIZE) + 40, CUTOUT_SIZE - 1) do
      for X := CUTOUT_SIZE div 2 - 40 to CUTOUT_SIZE div 2 + 40 do
      begin
        Point := Exp(-(Sqr(X - CUTOUT_SIZE / 2) + Sqr(Y - POINTS[C] * CUTOUT_SIZE)) / 128);
        I := (Y * CUTOUT_SIZE + X) * 4 + 3;
        Result[I] := Max(Result[I], Point);
      end;
end;

function KeepPerson(var Mask: TSingles): boolean;
const
  KEEP = 4; // pixels around the person that stay as they are
  FADE = 10; // and the ones that stay in part, so that there is no edge
var
  Distance: array of byte; // to the person, in pixels
  Queue: array of integer;
  First, Last, I, Position, X, Y, Width: integer;
  Widths: array[0..CUTOUT_SIZE - 1] of integer; // pixels of the person in each row

  procedure Add(X, Y, NewDistance: integer);
  var
    Index: integer;
  begin
    if not InRange(X, 0, CUTOUT_SIZE - 1) or not InRange(Y, 0, CUTOUT_SIZE - 1) then
      Exit;
    Index := Y * CUTOUT_SIZE + X;
    if (Distance[Index] <> 255) or ((NewDistance = 0) and (Mask[Index] <= 0.5)) then
      Exit;
    Distance[Index] := NewDistance;
    Queue[Last] := Index;
    Inc(Last);
  end;

  procedure AddNeighbors(NewDistance: integer);
  begin
    X := Position mod CUTOUT_SIZE;
    Y := Position div CUTOUT_SIZE;
    Add(X - 1, Y, NewDistance);
    Add(X + 1, Y, NewDistance);
    Add(X, Y - 1, NewDistance);
    Add(X, Y + 1, NewDistance);
  end;

begin
  SetLength(Queue, Length(Mask));
  SetLength(Distance, Length(Mask));
  FillChar(Distance[0], Length(Distance), 255);
  First := 0;
  Last := 0;
  for I := 0 to High(POINTS) do
    Add(CUTOUT_SIZE div 2, Trunc(POINTS[I] * CUTOUT_SIZE), 0);
  while First < Last do
  begin
    Position := Queue[First];
    Inc(First);
    AddNeighbors(0);
  end;
  FillChar(Widths, SizeOf(Widths), 0);
  Width := 0;
  for I := 0 to Last - 1 do
  begin
    Inc(Widths[Queue[I] div CUTOUT_SIZE]);
    Width := Max(Width, Widths[Queue[I] div CUTOUT_SIZE]);
  end;
  Result := (Width >= MIN_WIDTH * CUTOUT_SIZE) and (Last <= MAX_AREA * Length(Mask));
  if not Result then
    Exit;

  First := 0;
  while First < Last do
  begin
    Position := Queue[First];
    Inc(First);
    if Distance[Position] < FADE then
      AddNeighbors(Distance[Position] + 1);
  end;
  for I := 0 to High(Mask) do
    if Distance[I] = 255 then
      Mask[I] := 0
    else if Distance[I] > KEEP then
      Mask[I] := Mask[I] * (FADE - Distance[I]) / (FADE - KEEP);
end;

function ApplyMask(Image: PSDL_Surface; const Mask: TSingles): PSDL_Surface;
const
  // distances to the inside of the person, for the colors of the edge
  RADIUS: array[0..2] of real = (0.008, 0.02, 0.05);
var
  Size, X, Y, C, I, R, X1, X2, Y1, Y2, Count: integer;
  Alpha: TSingles;
  // sums of all pixels above and left of each one, only of the inside: number,
  // red, green, blue
  Sums: array of array[0..3] of longword;
  Source, Target: PByte;
  Part, Color: single;
  Estimate: array[0..2] of single;
  Found: boolean;

  function MaskAt(X, Y: integer): single;
  var
    PositionX, PositionY, Upper, Lower: single;
    XA, YA, XB, YB: integer;
  begin
    PositionX := EnsureRange((X + 0.5) * CUTOUT_SIZE / Size - 0.5, 0, CUTOUT_SIZE - 1);
    PositionY := EnsureRange((Y + 0.5) * CUTOUT_SIZE / Size - 0.5, 0, CUTOUT_SIZE - 1);
    XA := Trunc(PositionX);
    YA := Trunc(PositionY);
    XB := Min(XA + 1, CUTOUT_SIZE - 1);
    YB := Min(YA + 1, CUTOUT_SIZE - 1);
    Upper := Mask[YA * CUTOUT_SIZE + XA] + (PositionX - XA) * (Mask[YA * CUTOUT_SIZE + XB] - Mask[YA * CUTOUT_SIZE + XA]);
    Lower := Mask[YB * CUTOUT_SIZE + XA] + (PositionX - XA) * (Mask[YB * CUTOUT_SIZE + XB] - Mask[YB * CUTOUT_SIZE + XA]);
    Result := Upper + (PositionY - YA) * (Lower - Upper);
  end;

  { at least two pixels away from everything that is transparent }
  function IsInside(X, Y: integer): boolean;
  var
    NX, NY: integer;
  begin
    Result := true;
    for NY := Max(Y - 2, 0) to Min(Y + 2, Size - 1) do
      for NX := Max(X - 2, 0) to Min(X + 2, Size - 1) do
        if Alpha[NY * Size + NX] <= 0.93 then
          Exit(false);
  end;

  function SumOf(Channel: integer): Int64;
  begin
    Result := Int64(Sums[Y2 * (Size + 1) + X2][Channel]) - Sums[Y1 * (Size + 1) + X2][Channel] -
      Sums[Y2 * (Size + 1) + X1][Channel] + Sums[Y1 * (Size + 1) + X1][Channel];
  end;

begin
  Size := Image^.w;
  // before the surface, because this raises an exception if there is not enough
  // memory. Nothing is allocated after it
  SetLength(Alpha, Size * Size);
  SetLength(Sums, (Size + 1) * (Size + 1));
  Result := SDL_CreateRGBSurface(0, Size, Size, 32, $000000FF, $0000FF00, $00FF0000, $FF000000);
  if Result = nil then
    Exit;

  for Y := 0 to Size - 1 do
    for X := 0 to Size - 1 do // a little steeper than the mask
      Alpha[Y * Size + X] := EnsureRange((MaskAt(X, Y) - 0.12) / 0.8, 0, 1);

  for Y := 0 to Size - 1 do
    for X := 0 to Size - 1 do
    begin
      I := (Y + 1) * (Size + 1) + X + 1;
      for C := 0 to 3 do
        Sums[I][C] := Int64(Sums[I - 1][C]) + Sums[I - Size - 1][C] - Sums[I - Size - 2][C];
      if IsInside(X, Y) then
      begin
        Source := PixelAt(Image, X, Y);
        Inc(Sums[I][0]);
        for C := 0 to 2 do
          Inc(Sums[I][C + 1], Source[C]);
      end;
    end;

  for Y := 0 to Size - 1 do
    for X := 0 to Size - 1 do
    begin
      I := Y * Size + X;
      Target := PixelAt(Result, X, Y);
      Target[3] := Round(Alpha[I] * 255);
      if Target[3] = 0 then
      begin
        PLongWord(Target)^ := 0; // nothing of the background is saved
        Continue;
      end;
      Source := PixelAt(Image, X, Y);
      // The colors at the edge are mixed with the background. The colors of the
      // nearest pixels inside replace them.
      Part := EnsureRange((Alpha[I] - 0.55) / 0.4, 0, 1);
      Found := false;
      if Part < 1 then
        for R := 0 to High(RADIUS) do
        begin
          Count := Max(Round(RADIUS[R] * Size), 1);
          X1 := Max(X - Count, 0);
          Y1 := Max(Y - Count, 0);
          X2 := Min(X + Count + 1, Size);
          Y2 := Min(Y + Count + 1, Size);
          Count := SumOf(0);
          Found := Count * 30 > (X2 - X1) * (Y2 - Y1);
          if Found then
          begin
            for C := 0 to 2 do
              Estimate[C] := SumOf(C + 1) / Count;
            Break;
          end;
        end;
      for C := 0 to 2 do
      begin
        Color := Source[C];
        if Found then
          Color := Color * Part + Estimate[C] * (1 - Part);
        Target[C] := EnsureRange(Round(Color), 0, 255);
      end;
    end;
end;

function CutOutPerson(Network: TNetwork; Image: PSDL_Surface; Cancelled: TCancelled): PSDL_Surface;
var
  Mask: TSingles;
begin
  Result := nil;
  Mask := Network.Run(PrepareInput(Image), Cancelled);
  if (Mask <> nil) and KeepPerson(Mask) then
    Result := ApplyMask(Image, Mask);
end;

{ TCutoutThread }

constructor TCutoutThread.Create(const NetworkFile: IPath; Image: PSDL_Surface);
begin
  Self.FileName := NetworkFile;
  Self.Photo := SDL_ConvertSurfaceFormat(Image, SDL_PIXELFORMAT_ABGR8888, 0);
  Self.State := cuWorking;
  inherited Create(false);
end;

destructor TCutoutThread.Destroy();
begin
  inherited Destroy(); // waits for the end
  if Self.Photo <> nil then
    SDL_FreeSurface(Self.Photo);
  if Self.Cutout <> nil then
    SDL_FreeSurface(Self.Cutout);
end;

function TCutoutThread.IsCancelled(): boolean;
begin
  Result := Self.Terminated;
end;

procedure TCutoutThread.Execute();
var
  Network: TNetwork;
begin
  UCommon.DisableFloatingPointExceptions();
  Network := nil;
  try
    try
      if Self.Photo = nil then
        raise ENetwork.Create('no photo');
      Network := LoadPersonNetwork(Self.FileName);
      Self.Cutout := CutOutPerson(Network, Self.Photo, @Self.IsCancelled);
      if Self.Cutout <> nil then
        Self.State := cuDone
      else
        Self.State := cuNoPerson;
    finally
      Network.Free;
    end;
  except
    on E: Exception do // for example not enough memory
    begin
      Self.Error := E.Message;
      Self.State := cuNoNetwork;
    end;
  end;
end;

{ TCutout }

destructor TCutout.Destroy();
begin
  Self.Cancel();
  inherited Destroy();
end;

procedure TCutout.Start(const NetworkFile: IPath; Image: PSDL_Surface);
begin
  Self.Cancel();
  Self.StartTime := SDL_GetTicks();
  Self.Joined := false;
  try
    Self.Thread := TCutoutThread.Create(NetworkFile, Image);
  except
    on E: Exception do // the state is cuNone then
      Log.LogError('Cannot cut out the person: ' + E.Message, 'TCutout');
  end;
end;

procedure TCutout.Cancel();
begin
  if Self.Thread = nil then
    Exit;
  Self.Thread.Terminate();
  Self.Join();
  FreeAndNil(Self.Thread);
end;

{ waits for the end of the thread, allowed only once }
procedure TCutout.Join();
begin
  if not Self.Joined then
    Self.Thread.WaitFor();
  Self.Joined := true;
end;

function TCutout.GetState(): TCutoutState;
var
  First: boolean;
begin
  if Self.Thread = nil then
    Exit(cuNone);
  if not Self.Thread.Finished then
    Exit(cuWorking);
  First := not Self.Joined;
  Self.Join(); // afterwards the fields of the thread can be used
  Result := Self.Thread.State;
  if not First then
    Exit;
  if Result = cuNoNetwork then
    Log.LogError('Cannot cut out the person: ' + Self.Thread.Error + ' ("' + Self.Thread.FileName.ToNative() + '")', 'TCutout')
  else
    Log.LogStatus('Time to cut out the person: ' + IntToStr(SDL_GetTicks() - Self.StartTime) + ' ms', 'TCutout');
end;

function TCutout.TakeResult(): PSDL_Surface;
begin
  Result := nil;
  if Self.GetState() <> cuDone then
    Exit;
  Result := Self.Thread.Cutout;
  Self.Thread.Cutout := nil;
end;

end.
