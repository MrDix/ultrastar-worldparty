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

unit UNetwork;
{* Runs a small convolutional network on the processor, without any library. It
 * has the few operations that the network of UCutout needs, see also
 * dists/convert_cutout_network.py. *}

interface

{$MODE OBJFPC}

{$I switches.inc}
{$POINTERMATH ON}
{$IFDEF CPUI386}
  {$FPUTYPE SSE2} // the same results as on the other processors, and faster
{$ENDIF}

uses
  SysUtils;

type
  ENetwork = class(Exception);
  TSingles = array of single;
  TCancelled = function(): boolean of object;

  TNetwork = class
    private
      type
        TKind = (nkConvolution, nkDepthwise, nkAdd, nkMultiply, nkSigmoid, nkMean, nkConcatenate, nkResize);
        TStep = record
          Kind: TKind;
          A, B, Output: integer; // tensors
          Activation: integer;   // 0: none, 1: not negative, 3: from 0 to 6
          Stride, KernelHeight, KernelWidth: integer;
          Height, Width, Channels, ChannelsA: integer; // of the output and of A
          WeightData, Bias: TSingles;
          Weights: PSingle; // aligned to 16 bytes, see ReadWeights
        end;
        { height, width, channels }
        TTensor = record
          Height, Width, Channels: integer;
          LastUse: integer; // number of the step
          Data: TSingles;
          Values: PSingle; // aligned to 16 bytes
        end;
      var
        Steps: array of TStep;
        Tensors: array of TTensor;
        Input, Output: integer;
        Gathered: TSingles; // buffer of ConvolveRow
      procedure CheckShapes(const Step: TStep);
      procedure Allocate(var Tensor: TTensor);
      procedure ConvolveRow(const Step: TStep; Y: integer);
      procedure DepthwiseRow(const Step: TStep; Y: integer);
      procedure ResizeRow(const Step: TStep; Y: integer);
      procedure RunRow(const Step: TStep; Y: integer);
    public
      Portable: boolean; // without the instructions of a certain processor
      { Data is the content of the file. Raises ENetwork if it is damaged }
      constructor Create(const Data: TBytes; Height, Width, Channels: integer);
      { Values has the size that was given to Create. The result is nil if
        Cancelled returned true, it is called many times }
      function Run(const Values: TSingles; Cancelled: TCancelled = nil): TSingles;
  end;

implementation

uses
  Math;

const
  MAGIC: array[0..3] of char = 'WPN1';
  MAX_STEPS = 1000;
  MAX_SIDE = 4096;
  MAX_VALUES = 64 * 1024 * 1024; // of a tensor

function HalfToSingle(Value: word): single;
var
  Exponent, Bits: longword;
begin
  Exponent := (Value shr 10) and 31;
  if Exponent = 0 then
  begin
    Result := (Value and 1023) / (1 shl 24);
    if Value and $8000 <> 0 then
      Result := -Result;
    Exit;
  end;
  Bits := longword(Value and $8000) shl 16 or (Exponent + 112) shl 23 or longword(Value and 1023) shl 13;
  Move(Bits, Result, SizeOf(Result));
end;

function AlignedStart(const Data: TSingles): PSingle;
begin
  Result := PSingle((PtrUInt(@Data[0]) + 15) and not PtrUInt(15));
end;

{ Sums[0..7] := sums of Values[I] * Weights[I, 0..7]. The variables stay in
  registers on processors that have enough of them }
procedure SumPortable(Values, Weights, Sums: PSingle; Count: integer);
var
  S0, S1, S2, S3, S4, S5, S6, S7, V: single;
  I: integer;
begin
  S0 := 0;
  S1 := 0;
  S2 := 0;
  S3 := 0;
  S4 := 0;
  S5 := 0;
  S6 := 0;
  S7 := 0;
  for I := 1 to Count do
  begin
    V := Values^;
    S0 := S0 + V * Weights[0];
    S1 := S1 + V * Weights[1];
    S2 := S2 + V * Weights[2];
    S3 := S3 + V * Weights[3];
    S4 := S4 + V * Weights[4];
    S5 := S5 + V * Weights[5];
    S6 := S6 + V * Weights[6];
    S7 := S7 + V * Weights[7];
    Inc(Values);
    Inc(Weights, 8);
  end;
  Sums[0] := S0;
  Sums[1] := S1;
  Sums[2] := S2;
  Sums[3] := S3;
  Sums[4] := S4;
  Sums[5] := S5;
  Sums[6] := S6;
  Sums[7] := S7;
end;

{ Sums[I] := Sums[I] + Values[I] * Weights[I] }
procedure MultiplyAddPortable(Sums, Values, Weights: PSingle; Count: integer);
var
  I: integer;
begin
  for I := 0 to Count - 1 do
    Sums[I] := Sums[I] + Values[I] * Weights[I];
end;

{$IFDEF CPUI386}
  {$ASMMODE INTEL}
  {$DEFINE USE_SSE}

{ the same as SumPortable for two pixels: Sums[0..7] of Values1, Sums[8..15] of
  Values2. Weights is aligned, Count is at least 1 }
procedure SumSSE(Values1, Values2, Weights, Sums: PSingle; Count: integer); assembler; nostackframe; stdcall;
asm
  push ebx
  push esi
  push edi
  mov eax, [esp+16]
  mov edx, [esp+20]
  mov ecx, [esp+24]
  mov edi, [esp+28]
  mov esi, [esp+32]
  xorps xmm0, xmm0
  xorps xmm1, xmm1
  xorps xmm2, xmm2
  xorps xmm3, xmm3
@Next:
  movss xmm4, [eax]
  movss xmm5, [edx]
  shufps xmm4, xmm4, 0
  shufps xmm5, xmm5, 0
  movaps xmm6, [ecx]
  movaps xmm7, xmm6
  mulps xmm6, xmm4
  mulps xmm7, xmm5
  addps xmm0, xmm6
  addps xmm2, xmm7
  movaps xmm6, [ecx+16]
  mulps xmm4, xmm6
  mulps xmm5, xmm6
  addps xmm1, xmm4
  addps xmm3, xmm5
  add eax, 4
  add edx, 4
  add ecx, 32
  dec esi
  jnz @Next
  movups [edi], xmm0
  movups [edi+16], xmm1
  movups [edi+32], xmm2
  movups [edi+48], xmm3
  pop edi
  pop esi
  pop ebx
  ret 20
end;

{ the same as MultiplyAddPortable for Count * 4 values, Count is at least 1 }
procedure MultiplyAddSSE(Sums, Values, Weights: PSingle; Count: integer); assembler; nostackframe; stdcall;
asm
  push ebx
  mov eax, [esp+8]
  mov edx, [esp+12]
  mov ecx, [esp+16]
  mov ebx, [esp+20]
@Next:
  movups xmm0, [edx]
  movups xmm1, [ecx]
  mulps xmm0, xmm1
  movups xmm2, [eax]
  addps xmm0, xmm2
  movups [eax], xmm0
  add eax, 16
  add edx, 16
  add ecx, 16
  dec ebx
  jnz @Next
  pop ebx
  ret 16
end;
{$ENDIF}

{$IF Defined(CPUX86_64) and Defined(UNIX)}
  {$ASMMODE INTEL}
  {$DEFINE USE_SSE}

// parameters in rdi, rsi, rdx, rcx, r8
procedure SumSSE(Values1, Values2, Weights, Sums: PSingle; Count: integer); assembler; nostackframe;
asm
  xorps xmm0, xmm0
  xorps xmm1, xmm1
  xorps xmm2, xmm2
  xorps xmm3, xmm3
@Next:
  movss xmm4, [rdi]
  movss xmm5, [rsi]
  shufps xmm4, xmm4, 0
  shufps xmm5, xmm5, 0
  movaps xmm6, [rdx]
  movaps xmm7, xmm6
  mulps xmm6, xmm4
  mulps xmm7, xmm5
  addps xmm0, xmm6
  addps xmm2, xmm7
  movaps xmm6, [rdx+16]
  mulps xmm4, xmm6
  mulps xmm5, xmm6
  addps xmm1, xmm4
  addps xmm3, xmm5
  add rdi, 4
  add rsi, 4
  add rdx, 32
  dec r8d
  jnz @Next
  movups [rcx], xmm0
  movups [rcx+16], xmm1
  movups [rcx+32], xmm2
  movups [rcx+48], xmm3
end;

procedure MultiplyAddSSE(Sums, Values, Weights: PSingle; Count: integer); assembler; nostackframe;
asm
@Next:
  movups xmm0, [rsi]
  movups xmm1, [rdx]
  mulps xmm0, xmm1
  movups xmm2, [rdi]
  addps xmm0, xmm2
  movups [rdi], xmm0
  add rdi, 16
  add rsi, 16
  add rdx, 16
  dec ecx
  jnz @Next
end;
{$IFEND}

{ adds the bias and limits the values }
procedure Activate(Values, Bias: PSingle; Count, Activation: integer);
var
  I: integer;
  V: single;
begin
  for I := 0 to Count - 1 do
  begin
    V := Values[I] + Bias[I];
    if (Activation <> 0) and (V < 0) then
      V := 0;
    if (Activation = 3) and (V > 6) then
      V := 6;
    Values[I] := V;
  end;
end;

{ number of missing pixels before the first one, so that the kernel fits }
function Padding(InputSize, OutputSize, Stride, Kernel: integer): integer;
begin
  Result := Max((OutputSize - 1) * Stride + Kernel - InputSize, 0) div 2;
end;

constructor TNetwork.Create(const Data: TBytes; Height, Width, Channels: integer);
var
  Position: SizeInt;

  procedure Require(Condition: boolean);
  begin
    if not Condition then
      raise ENetwork.Create('the file is damaged');
  end;

  function ReadInteger(): longint;
  begin
    Require(Position + 4 <= Length(Data));
    Move(Data[Position], Result, 4);
    Result := LEtoN(Result);
    Inc(Position, 4);
  end;

  { stored as one kernel after the other. For ordinary convolutions the weights
    of eight channels of the output are side by side afterwards }
  procedure ReadWeights(var Step: TStep);
  var
    Size, I, J: integer;

    function ReadHalf(): single;
    var
      Value: word;
    begin
      Move(Data[Position], Value, 2);
      Result := HalfToSingle(LEtoN(Value));
      Inc(Position, 2);
    end;

  begin
    Size := Step.KernelHeight * Step.KernelWidth;
    if Step.Kind = nkConvolution then
      Size := Size * Step.ChannelsA;
    Require(Position + (Int64(Size) + 1) * Step.Channels * 2 <= Length(Data));
    SetLength(Step.WeightData, Size * ((Step.Channels + 7) and not 7) + 4);
    Step.Weights := AlignedStart(Step.WeightData);
    if Step.Kind = nkDepthwise then
      for I := 0 to Size * Step.Channels - 1 do
        Step.Weights[I] := ReadHalf()
    else
      for I := 0 to Step.Channels - 1 do
        for J := 0 to Size - 1 do
          Step.Weights[(I and not 7) * Size + J * 8 + I and 7] := ReadHalf();
    SetLength(Step.Bias, Step.Channels);
    for I := 0 to Step.Channels - 1 do
      Step.Bias[I] := ReadHalf();
  end;

var
  I, Number: integer;
begin
  inherited Create();
  Require((Length(Data) > 4) and CompareMem(@Data[0], @MAGIC[0], 4));
  Position := 4;
  I := ReadInteger();
  Require((I > 0) and (I <= MAX_STEPS));
  SetLength(Self.Steps, I);
  I := ReadInteger();
  Require((I > 0) and (I <= 10 * MAX_STEPS));
  SetLength(Self.Tensors, I);
  Self.Input := ReadInteger();
  Self.Output := ReadInteger();
  Require(InRange(Self.Input, 0, High(Self.Tensors)) and InRange(Self.Output, 0, High(Self.Tensors)) and
    (Self.Input <> Self.Output));
  Self.Tensors[Self.Input].Height := Height;
  Self.Tensors[Self.Input].Width := Width;
  Self.Tensors[Self.Input].Channels := Channels;

  for I := 0 to High(Self.Steps) do
    with Self.Steps[I] do
    begin
      Number := ReadInteger();
      Require(InRange(Number, Ord(Low(TKind)), Ord(High(TKind))));
      Kind := TKind(Number);
      A := ReadInteger();
      B := ReadInteger();
      Output := ReadInteger();
      Activation := ReadInteger();
      Stride := ReadInteger();
      KernelHeight := ReadInteger();
      KernelWidth := ReadInteger();
      Self.Steps[I].Height := ReadInteger();
      Self.Steps[I].Width := ReadInteger();
      Self.Steps[I].Channels := ReadInteger();
      ChannelsA := ReadInteger();
      Self.CheckShapes(Self.Steps[I]);

      Self.Tensors[A].LastUse := I;
      if B >= 0 then
        Self.Tensors[B].LastUse := I;
      Self.Tensors[Output].Height := Self.Steps[I].Height;
      Self.Tensors[Output].Width := Self.Steps[I].Width;
      Self.Tensors[Output].Channels := Self.Steps[I].Channels;
      if Self.Steps[I].Kind in [nkConvolution, nkDepthwise] then
        ReadWeights(Self.Steps[I]);
    end;
  Require((Position = Length(Data)) and (Self.Tensors[Self.Output].Channels > 0));
end;

{ With these checks no step can read or write outside of its tensors }
procedure TNetwork.CheckShapes(const Step: TStep);

  procedure Require(Condition: boolean);
  begin
    if not Condition then
      raise ENetwork.Create('the file is damaged');
  end;

  { already there, see Create }
  function IsKnown(Index: integer): boolean;
  begin
    Result := InRange(Index, 0, High(Self.Tensors)) and (Self.Tensors[Index].Channels > 0);
  end;

  function IsSize(Index, Height, Width, Channels: integer): boolean;
  begin
    Result := (Self.Tensors[Index].Height = Height) and (Self.Tensors[Index].Width = Width) and
      (Self.Tensors[Index].Channels = Channels);
  end;

  function LikeOutput(Index: integer): boolean;
  begin
    Result := IsSize(Index, Step.Height, Step.Width, Step.Channels);
  end;

begin
  Require(InRange(Step.Height, 1, MAX_SIDE) and InRange(Step.Width, 1, MAX_SIDE) and InRange(Step.Channels, 1, MAX_SIDE) and
    (Int64(Step.Height) * Step.Width * Step.Channels <= MAX_VALUES));
  Require(IsKnown(Step.A) and (Self.Tensors[Step.A].Channels = Step.ChannelsA));
  Require(InRange(Step.Output, 0, High(Self.Tensors)) and not IsKnown(Step.Output));
  if Step.Kind in [nkAdd, nkMultiply, nkConcatenate] then
    Require(IsKnown(Step.B))
  else
    Require(Step.B = -1);
  Require(Step.Activation in [0, 1, 3]);

  case Step.Kind of
    nkConvolution, nkDepthwise:
      begin
        Require(InRange(Step.Stride, 1, 8) and InRange(Step.KernelHeight, 1, 16) and InRange(Step.KernelWidth, 1, 16));
        Require((Step.Height = (Self.Tensors[Step.A].Height + Step.Stride - 1) div Step.Stride) and
          (Step.Width = (Self.Tensors[Step.A].Width + Step.Stride - 1) div Step.Stride));
        Require((Step.Kind = nkConvolution) or (Step.Channels = Step.ChannelsA));
      end;
    nkAdd:
      Require(LikeOutput(Step.A) and LikeOutput(Step.B));
    nkMultiply: // B can be one value per channel
      Require(LikeOutput(Step.A) and (LikeOutput(Step.B) or IsSize(Step.B, 1, 1, Step.Channels)));
    nkSigmoid:
      Require(LikeOutput(Step.A));
    nkMean:
      Require((Step.Height = 1) and (Step.Width = 1) and (Step.Channels = Step.ChannelsA));
    nkConcatenate:
      Require(IsSize(Step.A, Step.Height, Step.Width, Step.ChannelsA) and
        IsSize(Step.B, Step.Height, Step.Width, Step.Channels - Step.ChannelsA));
    nkResize:
      Require(Step.Channels = Step.ChannelsA);
  end;
end;

procedure TNetwork.Allocate(var Tensor: TTensor);
begin
  SetLength(Tensor.Data, Tensor.Height * Tensor.Width * Tensor.Channels + 4);
  Tensor.Values := AlignedStart(Tensor.Data);
end;

procedure TNetwork.ConvolveRow(const Step: TStep; Y: integer);
var
  Top, Left, Size, X, Second, C, Count: integer;
  Values: array[0..1] of PSingle;
  Sums: array[0..15] of single;
  Target, Weights: PSingle;

  { the values under the kernel, one after the other }
  function GetValues(X, Buffer: integer): PSingle;
  var
    KY, KX, SourceY, SourceX: integer;
    Next: PSingle;
  begin
    with Self.Tensors[Step.A] do
    begin
      if (Step.KernelHeight = 1) and (Step.KernelWidth = 1) then
        Exit(Values + (Y * Step.Stride * Width + X * Step.Stride) * Channels);
      Next := @Self.Gathered[Buffer * Size];
      Result := Next;
      for KY := 0 to Step.KernelHeight - 1 do
        for KX := 0 to Step.KernelWidth - 1 do
        begin
          SourceY := Y * Step.Stride - Top + KY;
          SourceX := X * Step.Stride - Left + KX;
          if InRange(SourceY, 0, Height - 1) and InRange(SourceX, 0, Width - 1) then
            Move(Values[(SourceY * Width + SourceX) * Channels], Next^, Channels * SizeOf(single))
          else
            FillChar(Next^, Channels * SizeOf(single), 0);
          Inc(Next, Channels);
        end;
    end;
  end;

begin
  Top := Padding(Self.Tensors[Step.A].Height, Step.Height, Step.Stride, Step.KernelHeight);
  Left := Padding(Self.Tensors[Step.A].Width, Step.Width, Step.Stride, Step.KernelWidth);
  Size := Step.KernelHeight * Step.KernelWidth * Step.ChannelsA;
  if Length(Self.Gathered) < 2 * Size then
    SetLength(Self.Gathered, 2 * Size);

  X := 0;
  while X < Step.Width do
  begin
    // two pixels at once, the last one can be alone
    Second := Min(X + 1, Step.Width - 1);
    Values[0] := GetValues(X, 0);
    Values[1] := GetValues(Second, 1);
    Target := Self.Tensors[Step.Output].Values + Y * Step.Width * Step.Channels;
    C := 0;
    while C < Step.Channels do
    begin
      Weights := Step.Weights + C * Size;
      {$IFDEF USE_SSE}
      if not Self.Portable then
        SumSSE(Values[0], Values[1], Weights, @Sums[0], Size)
      else
      {$ENDIF}
      begin
        SumPortable(Values[0], Weights, @Sums[0], Size);
        SumPortable(Values[1], Weights, @Sums[8], Size);
      end;
      Count := Min(Step.Channels - C, 8);
      Activate(@Sums[0], @Step.Bias[C], Count, Step.Activation);
      Move(Sums[0], Target[X * Step.Channels + C], Count * SizeOf(single));
      Activate(@Sums[8], @Step.Bias[C], Count, Step.Activation);
      Move(Sums[8], Target[Second * Step.Channels + C], Count * SizeOf(single));
      Inc(C, 8);
    end;
    Inc(X, 2);
  end;
end;

procedure TNetwork.DepthwiseRow(const Step: TStep; Y: integer);
var
  Top, Left, X, KY, KX, SourceY, SourceX, Fast: integer;
  Target, Values, Weights: PSingle;
begin
  Top := Padding(Self.Tensors[Step.A].Height, Step.Height, Step.Stride, Step.KernelHeight);
  Left := Padding(Self.Tensors[Step.A].Width, Step.Width, Step.Stride, Step.KernelWidth);
  Fast := 0; // number of channels that are calculated by MultiplyAddSSE
  {$IFDEF USE_SSE}
  if not Self.Portable then
    Fast := Step.Channels and not 3;
  {$ENDIF}
  for X := 0 to Step.Width - 1 do
  begin
    Target := Self.Tensors[Step.Output].Values + (Y * Step.Width + X) * Step.Channels;
    FillChar(Target^, Step.Channels * SizeOf(single), 0);
    for KY := 0 to Step.KernelHeight - 1 do
    begin
      SourceY := Y * Step.Stride - Top + KY;
      if not InRange(SourceY, 0, Self.Tensors[Step.A].Height - 1) then
        Continue;
      for KX := 0 to Step.KernelWidth - 1 do
      begin
        SourceX := X * Step.Stride - Left + KX;
        if not InRange(SourceX, 0, Self.Tensors[Step.A].Width - 1) then
          Continue;
        Values := Self.Tensors[Step.A].Values + (SourceY * Self.Tensors[Step.A].Width + SourceX) * Step.Channels;
        Weights := Step.Weights + (KY * Step.KernelWidth + KX) * Step.Channels;
        {$IFDEF USE_SSE}
        if Fast > 0 then
          MultiplyAddSSE(Target, Values, Weights, Fast div 4);
        {$ENDIF}
        MultiplyAddPortable(Target + Fast, Values + Fast, Weights + Fast, Step.Channels - Fast);
      end;
    end;
    Activate(Target, @Step.Bias[0], Step.Channels, Step.Activation);
  end;
end;

{ bilinear, relative to the centers of the pixels }
procedure TNetwork.ResizeRow(const Step: TStep; Y: integer);
var
  X, C, Y1, Y2, X1, X2: integer;
  PartY, PartX, Upper, Lower: single;
  Row1, Row2, Target: PSingle;

  procedure GetSource(Index, InputSize, OutputSize: integer; out First, Second: integer; out Part: single);
  begin
    Part := Max((Index + 0.5) * InputSize / OutputSize - 0.5, 0);
    First := Min(Trunc(Part), InputSize - 1);
    Part := Part - First;
    Second := Min(First + 1, InputSize - 1);
  end;

begin
  with Self.Tensors[Step.A] do
  begin
    GetSource(Y, Height, Step.Height, Y1, Y2, PartY);
    Row1 := Values + Y1 * Width * Channels;
    Row2 := Values + Y2 * Width * Channels;
  end;
  Target := Self.Tensors[Step.Output].Values + Y * Step.Width * Step.Channels;
  for X := 0 to Step.Width - 1 do
  begin
    GetSource(X, Self.Tensors[Step.A].Width, Step.Width, X1, X2, PartX);
    X1 := X1 * Step.Channels;
    X2 := X2 * Step.Channels;
    for C := 0 to Step.Channels - 1 do
    begin
      Upper := Row1[X1 + C] + PartX * (Row1[X2 + C] - Row1[X1 + C]);
      Lower := Row2[X1 + C] + PartX * (Row2[X2 + C] - Row2[X1 + C]);
      Target^ := Upper + PartY * (Lower - Upper);
      Inc(Target);
    end;
  end;
end;

procedure TNetwork.RunRow(const Step: TStep; Y: integer);
var
  Size, I, X, C: integer;
  A, B, Target: PSingle;
  Sum: double;
begin
  Size := Step.Width * Step.Channels;
  Target := Self.Tensors[Step.Output].Values + Y * Size;
  A := Self.Tensors[Step.A].Values + Y * Step.Width * Step.ChannelsA;
  case Step.Kind of
    nkConvolution:
      Self.ConvolveRow(Step, Y);
    nkDepthwise:
      Self.DepthwiseRow(Step, Y);
    nkResize:
      Self.ResizeRow(Step, Y);
    nkAdd:
      begin
        B := Self.Tensors[Step.B].Values + Y * Size;
        for I := 0 to Size - 1 do
          Target[I] := A[I] + B[I];
      end;
    nkMultiply:
      begin
        B := Self.Tensors[Step.B].Values;
        if (Self.Tensors[Step.B].Height = 1) and (Self.Tensors[Step.B].Width = 1) then // one value per channel
          for X := 0 to Step.Width - 1 do
            for C := 0 to Step.Channels - 1 do
              Target[X * Step.Channels + C] := A[X * Step.Channels + C] * B[C]
        else
          for I := 0 to Size - 1 do
            Target[I] := A[I] * B[Y * Size + I];
      end;
    nkSigmoid:
      for I := 0 to Size - 1 do
        Target[I] := 1 / (1 + Exp(-EnsureRange(A[I], -50, 50)));
    nkMean: // of each channel, there is only one row
      begin
        Size := Self.Tensors[Step.A].Height * Self.Tensors[Step.A].Width;
        for C := 0 to Step.Channels - 1 do
        begin
          Sum := 0;
          for I := 0 to Size - 1 do
            Sum := Sum + A[I * Step.Channels + C];
          Target[C] := Sum / Size;
        end;
      end;
    nkConcatenate:
      begin
        C := Step.Channels - Step.ChannelsA;
        B := Self.Tensors[Step.B].Values + Y * Step.Width * C;
        for X := 0 to Step.Width - 1 do
        begin
          Move(A[X * Step.ChannelsA], Target[X * Step.Channels], Step.ChannelsA * SizeOf(single));
          Move(B[X * C], Target[X * Step.Channels + Step.ChannelsA], C * SizeOf(single));
        end;
      end;
  end;
end;

function TNetwork.Run(const Values: TSingles; Cancelled: TCancelled): TSingles;
var
  I, J, Y: integer;
  Stopped: boolean;
  First, Last: ^TTensor;
begin
  Result := nil;
  First := @Self.Tensors[Self.Input];
  Last := @Self.Tensors[Self.Output];
  if Length(Values) <> First^.Height * First^.Width * First^.Channels then
    raise ENetwork.Create('wrong size of the input');
  Self.Allocate(First^);
  Move(Values[0], First^.Values^, Length(Values) * SizeOf(single));

  Stopped := false;
  for I := 0 to High(Self.Steps) do
  begin
    Self.Allocate(Self.Tensors[Self.Steps[I].Output]);
    for Y := 0 to Self.Steps[I].Height - 1 do
    begin
      Stopped := Stopped or (Assigned(Cancelled) and Cancelled());
      if Stopped then
        Break;
      Self.RunRow(Self.Steps[I], Y);
    end;
    for J := 0 to High(Self.Tensors) do // not needed any more
      if (Self.Tensors[J].LastUse = I) and (J <> Self.Output) then
        Self.Tensors[J].Data := nil;
    if Stopped then
      Break;
  end;

  if not Stopped then
  begin
    SetLength(Result, Last^.Height * Last^.Width * Last^.Channels);
    Move(Last^.Values^, Result[0], Length(Result) * SizeOf(single));
  end;
  for J := 0 to High(Self.Tensors) do
    Self.Tensors[J].Data := nil;
end;

end.
