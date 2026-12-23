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

unit UPlatform;

// Comment by Eddie:
// This unit defines an interface for platform specific utility functions.
// The Interface is implemented in separate files for each platform:
// UPlatformWindows, UPlatformLinux and UPlatformMacOSX.

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  Classes,
  UPath,
  {$IFDEF WINDOWS}
  Windows, ShellAPI,
  {$ENDIF}
  {$IFDEF UNIX}
  BaseUnix,
  {$ENDIF}
  SysUtils;

type
  TPlatform = class
    function GetExecutionDir(): IPath;
    procedure Init; virtual;

    function TerminateIfAlreadyRunning(var WndTitle: string): boolean; virtual;
    procedure Halt; virtual;
    procedure RestartApplication; virtual;

    function GetLogPath:        IPath; virtual; abstract;
    function GetMusicPath:      IPath; virtual;
    function GetGameSharedPath: IPath; virtual; abstract;
    function GetGameUserPath:   IPath; virtual; abstract;
  end;

  function Platform(): TPlatform;

implementation

uses

  {$IF Defined(MSWINDOWS)}
  UPlatformWindows,
  {$ELSEIF Defined(DARWIN)}
  UPlatformMacOSX,
  {$ELSEIF Defined(UNIX)}
  UPlatformLinux,
  {$IFEND}
  ULog,
  UUnicodeUtils,
  UFilesystem;


// I modified it to use the Platform_singleton in this location (in the implementation)
// so that this variable can NOT be overwritten from anywhere else in the application.
// the accessor function platform, emulates all previous calls to work the same way.
var
  Platform_singleton: TPlatform;

function Platform: TPlatform;
begin
  Result := Platform_singleton;
end;

(**
 * Default Init() implementation
 *)
procedure TPlatform.Init;
begin
end;

(**
 * Default Halt() implementation
 *)
procedure TPlatform.Halt;
begin
  // Note: Application.terminate is NOT the same
  System.Halt;
end;

{$IFDEF UNIX}
(**
 * Starts the game again in a new process. No shell is involved, so the path
 * and the parameters may contain any character.
 *)
procedure RestartProcess();
var
  Args, Env: array of PAnsiChar;
  ExecName, ImageDir: AnsiString;
  ExecInfo, ImageInfo: BaseUnix.Stat;
  Pipe: TFilDes;
  Pid: TPid;
  Error: cint;
  I: integer;
begin
  ExecName := ParamStr(0);
  // The game in an AppImage is on a volume that disappears with this process,
  // the image itself has to be started again. The variables might also belong
  // to another AppImage that started the game.
  ImageDir := GetEnvironmentVariable('APPDIR');
  if (ImageDir <> '') and (GetEnvironmentVariable('APPIMAGE') <> '') and
     (fpStat(ExecName, ExecInfo) = 0) and
     (fpStat(ImageDir + '/usr/bin/' + ExtractFileName(ExecName), ImageInfo) = 0) and
     (ExecInfo.st_dev = ImageInfo.st_dev) and (ExecInfo.st_ino = ImageInfo.st_ino) then
    ExecName := GetEnvironmentVariable('APPIMAGE')
  else
    ImageDir := '';

  SetLength(Env, GetEnvironmentVariableCount + 2);
  for I := 0 to High(Env) - 2 do
    Env[I] := envp[I];
  // started with --appimage-extract-and-run, the game does not get this option
  if (Pos('/appimage_extracted_', ImageDir) > 0) then
    Env[High(Env) - 1] := 'APPIMAGE_EXTRACT_AND_RUN=1';

  SetLength(Args, argc + 1);
  Args[0] := PAnsiChar(ExecName);
  for I := 1 to argc - 1 do
    Args[I] := argv[I];
  Args[argc] := nil;

  // the new process reports an error through the pipe, otherwise the pipe is
  // closed when the program starts
  if (fpPipe(Pipe) <> 0) then
    raise EOSError.Create('pipe: ' + SysErrorMessage(fpGetErrno()));
  fpFcntl(Pipe[1], F_SETFD, 1 {FD_CLOEXEC});
  Pid := fpFork();
  if (Pid = 0) then
  begin
    // child process: do not inherit files, sockets and devices of the old one.
    // Only system calls are allowed here as other threads do not exist anymore.
    for I := 3 to 255 do
      if (I <> Pipe[1]) then
        fpClose(I);
    fpSetsid();
    fpExecve(PAnsiChar(ExecName), @Args[0], @Env[0]);
    Error := fpGetErrno();
    fpWrite(Pipe[1], Error, SizeOf(Error));
    fpExit(127);
  end;

  Error := fpGetErrno();
  fpClose(Pipe[1]);
  if (Pid > 0) then
  begin
    repeat
      I := fpRead(Pipe[0], Error, SizeOf(Error));
    until (I <> -1) or (fpGetErrno() <> ESysEINTR);
    if (I <> SizeOf(Error)) then
      Error := 0;
  end;
  fpClose(Pipe[0]);
  if (Error <> 0) or (Pid < 0) then
    raise EOSError.Create(ExecName + ': ' + SysErrorMessage(Error));
end;
{$ENDIF}

procedure TPlatform.RestartApplication;
begin
  {$IFDEF WINDOWS}
    ShellExecute(0, nil, PChar(ParamStr(0)), nil, nil, SW_SHOWNORMAL);
    System.Halt(0);
  {$ENDIF}
  {$IFDEF UNIX}
    RestartProcess();
    System.Halt(0);
  {$ENDIF}
end;

(**
 * Folder for songs outside of the game folders, unset if there is none
 *)
function TPlatform.GetMusicPath: IPath;
begin
  Result := PATH_NONE;
end;

{**
 * Returns the directory of the executable
 *}
function TPlatform.GetExecutionDir(): IPath;
var
  ExecName, ExecDir: IPath;
begin
  ExecName := Path(ParamStr(0));
  ExecDir := ExecName.GetPath;
  Result := ExecDir.GetAbsolutePath();
end;

(**
 * Default TerminateIfAlreadyRunning() implementation
 *)
function TPlatform.TerminateIfAlreadyRunning(var WndTitle: string): boolean;
begin
  Result := false;
end;

initialization
{$IF Defined(MSWINDOWS)}
  Platform_singleton := TPlatformWindows.Create;
{$ELSEIF Defined(DARWIN)}
  Platform_singleton := TPlatformMacOSX.Create;
{$ELSEIF Defined(UNIX)}
  Platform_singleton := TPlatformLinux.Create;
{$IFEND}

finalization
  Platform_singleton.Free;

end.
