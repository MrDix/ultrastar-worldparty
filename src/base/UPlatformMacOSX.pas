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

unit UPlatformMacOSX;

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  Classes,
  UPlatform,
  UPath;

type
  {**
   * @abstract(Provides macOS specific details.)
   *
   * The game is distributed as application bundle WorldParty.app:
   *   Contents/MacOS       executable and libraries
   *   Contents/Resources   themes, languages, fonts, ... (read-only)
   *
   * A bundle must not be changed after it was signed and it may be started from
   * a read-only disk image. So nothing is written to it, all files of the user
   * are stored in the folders designated by the system:
   *   ~/Library/Application Support/UltraStar WorldParty   config, scores, ...
   *   ~/Library/Logs/UltraStar WorldParty                  log files
   *   ~/Music/UltraStar WorldParty                         songs
   *
   * If the executable is started from the "game" folder of the source code all
   * files are read from and written to this folder.
   *}
  TPlatformMacOSX = class(TPlatform)
    private
      UseLocalDirs: boolean; //< the executable is not part of a bundle

      function GetHomeDir: IPath;
    public
      procedure Init; override;

      function GetLogPath:        IPath; override;
      function GetMusicPath:      IPath; override;
      function GetGameSharedPath: IPath; override;
      function GetGameUserPath:   IPath; override;
  end;

implementation

uses
  BaseUnix,
  SysUtils;

const
  USER_FOLDER = 'UltraStar WorldParty';

procedure TPlatformMacOSX.Init;
var
  LocalDir: IPath;
begin
  inherited Init();
  LocalDir := GetExecutionDir();
  UseLocalDirs := LocalDir.Append('languages').IsDirectory() and
                  (fpAccess(LocalDir.ToNative(), W_OK) = 0);
end;

function TPlatformMacOSX.GetHomeDir: IPath;
begin
  Result := Path(GetEnvironmentVariable('HOME'), pdAppend);
end;

function TPlatformMacOSX.GetLogPath: IPath;
begin
  if UseLocalDirs then
    Result := GetExecutionDir()
  else
    Result := GetHomeDir.Append('Library/Logs').Append(USER_FOLDER, pdAppend);
end;

function TPlatformMacOSX.GetMusicPath: IPath;
begin
  Result := GetHomeDir.Append('Music').Append(USER_FOLDER, pdAppend);
end;

function TPlatformMacOSX.GetGameSharedPath: IPath;
begin
  if UseLocalDirs then
    Result := GetExecutionDir()
  else
    Result := GetExecutionDir().GetParent().Append('Resources', pdAppend);
end;

function TPlatformMacOSX.GetGameUserPath: IPath;
begin
  if UseLocalDirs then
    Result := GetExecutionDir()
  else
    Result := GetHomeDir.Append('Library/Application Support').Append(USER_FOLDER, pdAppend);
end;

end.
