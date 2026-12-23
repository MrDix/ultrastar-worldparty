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

unit opencv_library;

{* Loads the webcam library on systems other than Windows. It is a small
 * wrapper around OpenCV (see wrapper/webcam.cpp) that is optional: without it
 * the game runs, just the webcam cannot be switched on. *}

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

uses
  dynlibs;

{* Returns NilHandle if the library is not available. *}
function WebcamLibrary: TLibHandle;

{* Replaces the function of dynlibs in the units that use this one. The names
 * have a prefix in the library, OpenCV itself might have functions with the
 * original names. *}
function GetProcAddress(Lib: TLibHandle; const Name: AnsiString): Pointer;

implementation

uses
  SysUtils;

const
  {$IFDEF DARWIN}
  LIBRARY_NAME = 'libworldparty-webcam.dylib';
  {$ELSE}
  LIBRARY_NAME = 'libworldparty-webcam.so';
  {$ENDIF}
  // relative to the folder of the executable
  FOLDERS: array[0..3] of string = (
    '',                            // started from the source tree
    '../Frameworks/',              // macOS application
    '../lib/ultrastar-worldparty/', // installed
    '../lib/'                      // AppImage
  );

var
  Handle: TLibHandle = NilHandle;
  Loaded: boolean = false;

function WebcamLibrary: TLibHandle;
var
  I: integer;
  FileName: string;
begin
  if not Loaded then
  begin
    Loaded := true;
    for I := Low(FOLDERS) to High(FOLDERS) do
    begin
      FileName := ExtractFilePath(ParamStr(0)) + FOLDERS[I] + LIBRARY_NAME;
      if (Handle = NilHandle) and FileExists(FileName) then
        Handle := LoadLibrary(FileName);
    end;
    if Handle = NilHandle then
      Handle := LoadLibrary(LIBRARY_NAME);
  end;
  Result := Handle;
end;

function GetProcAddress(Lib: TLibHandle; const Name: AnsiString): Pointer;
begin
  Result := dynlibs.GetProcAddress(Lib, 'worldparty_' + Name);
end;

end.
