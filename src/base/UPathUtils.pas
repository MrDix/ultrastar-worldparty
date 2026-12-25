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

unit UPathUtils;

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  SysUtils,
  Classes,
  UPath;

var
  // Absolute Paths
  GamePath:         IPath;
  SoundPath:        IPath;
  SongPaths:        IInterfaceList;
  BuiltinSongPaths: IInterfaceList; // song paths scanned regardless of the configuration
  DynamicSongPaths: IInterfaceList;
  DisabledSongPath: IPath; // trash folder for disabled songs (PATH_NONE if unset)
  LogPath:          IPath;
  ThemePath:        IPath;
  SkinsPath:        IPath;
  ScreenshotsPath:  IPath;
  FeedbackPath:     IPath; // sing feedback files, created when the first file is written
  CoverPaths:       IInterfaceList;
  LanguagesPath:    IPath;
  PluginPath:       IPath;
  VisualsPath:      IPath;
  FontPath:         IPath;
  ResourcesPath:    IPath;
  PlaylistPath:     IPath;
  WebsitePath:      IPath;
  WebScoresPath:    IPath;
  SoundFontsPath:   IPath;
  AvatarsPath:      IPath; // beside the game, where older versions had the pictures
  UserAvatarsPath:  IPath; // the player's own pictures
  ConfigPath:       IPath;
  DatabasePath:     IPath;

function FindPath(out PathResult: IPath; const RequestedPath: IPath; NeedsWritePermission: boolean): boolean;
procedure InitializePaths();
procedure InitializeSongPaths();
procedure AddSongPath(const Path: IPath); overload;
procedure AddSongPath(const Path: IPath; const bMakeDir: boolean); overload;
procedure AddDynamicSongPath(const Path: IPath);
function IsDynamicSongPath(const Path: IPath): boolean;
function PathsOverlap(const PathA, PathB: IPath): boolean;
procedure SetDisabledSongPath(const Path: IPath);
function GetConfigFileName(): IPath;
function GetDatabaseFileName(): IPath;

implementation

uses
  StrUtils,
  UPlatform,
  UCommandLine,
  ULog;

procedure AddSpecialPath(var PathList: IInterfaceList; const Path: IPath; const bMakeDir: boolean);
var
  Index: integer;
  PathAbs, PathTmp: IPath;
  OldPath, OldPathAbs, OldPathTmp: IPath;
begin
  if (PathList = nil) then
    PathList := TInterfaceList.Create;

  if Path.Equals(PATH_NONE) then
    Exit;

  if bMakeDir then
    if not Path.CreateDirectory(true) then
      Exit;

  PathTmp := Path.GetAbsolutePath();
  PathAbs := PathTmp.AppendPathDelim();

  // check if path or a part of the path was already added
  for Index := 0 to PathList.Count-1 do
  begin
    OldPath := PathList[Index] as IPath;
    OldPathTmp := OldPath.GetAbsolutePath();
    OldPathAbs := OldPathTmp.AppendPathDelim();

    // check if the new directory is a sub-directory of a previously added one.
    // This is also true, if both paths point to the same directories.
    if (PathAbs.IsChildOf(OldPathAbs, false) or OldPathAbs.Equals(PathAbs)) then
      // ignore the new path
      Exit;

    // check if a previously added directory is a sub-directory of the new one.
    if (OldPathAbs.IsChildOf(PathAbs, false)) then
    begin
      // replace the old with the new one.
      PathList[Index] := PathAbs;
      Exit;
    end;
  end;

  PathList.Add(PathAbs);
end;

// checks whether the given path equals or lies inside one of the paths
// of the given list
function IsPathWithinList(const Path: IPath; const List: IInterfaceList): boolean;
var
  Index: integer;
  PathAbs, ListPathAbs: IPath;
begin
  Result := false;
  if (List = nil) or Path.Equals(PATH_NONE) then
    Exit;

  PathAbs := Path.GetAbsolutePath().AppendPathDelim();
  for Index := 0 to List.Count - 1 do
  begin
    ListPathAbs := (List[Index] as IPath).GetAbsolutePath().AppendPathDelim();
    if (PathAbs.IsChildOf(ListPathAbs, false) or ListPathAbs.Equals(PathAbs)) then
    begin
      Result := true;
      Exit;
    end;
  end;
end;

// checks whether both paths point to the same directory or one of them lies
// inside the other one
function PathsOverlap(const PathA, PathB: IPath): boolean;
var
  AbsA, AbsB: IPath;
begin
  Result := false;
  if PathA.IsUnset() or PathB.IsUnset() then
    Exit;

  AbsA := PathA.GetAbsolutePath().AppendPathDelim();
  AbsB := PathB.GetAbsolutePath().AppendPathDelim();
  Result := AbsA.Equals(AbsB) or AbsA.IsChildOf(AbsB, false) or AbsB.IsChildOf(AbsA, false);
end;

// checks whether the given path overlaps one of the paths of the given list
function IsPathOverlappingList(const Path: IPath; const List: IInterfaceList): boolean;
var
  Index: integer;
begin
  Result := false;
  if (List = nil) then
    Exit;

  for Index := 0 to List.Count - 1 do
    if PathsOverlap(Path, List[Index] as IPath) then
    begin
      Result := true;
      Exit;
    end;
end;

procedure AddSongPath(const Path: IPath);
begin
  AddSongPath(Path, true);
end;

procedure AddSongPath(const Path: IPath; const bMakeDir: boolean);
begin
  // songs of a directory in both lists would be loaded twice
  if IsPathOverlappingList(Path, DynamicSongPaths) then
  begin
    Log.LogWarn('Ignoring song path overlapping a dynamic song path: ' + Path.ToNative, 'AddSongPath');
    Exit;
  end;
  AddSpecialPath(SongPaths, Path, bMakeDir);
end;

procedure AddDynamicSongPath(const Path: IPath);
begin
  if IsPathOverlappingList(Path, SongPaths) then
  begin
    Log.LogWarn('Ignoring dynamic song path overlapping an existing song path: ' + Path.ToNative, 'AddDynamicSongPath');
    Exit;
  end;
  AddSpecialPath(DynamicSongPaths, Path, false);
end;

// checks whether the given path lies inside one of the configured
// dynamic song directories
function IsDynamicSongPath(const Path: IPath): boolean;
begin
  Result := IsPathWithinList(Path, DynamicSongPaths);
end;

procedure SetDisabledSongPath(const Path: IPath);
begin
  if Path.Equals(PATH_NONE) then
    Exit;
  // a trash folder inside a scanned directory would get rescanned again
  if IsPathWithinList(Path, SongPaths) or IsPathWithinList(Path, DynamicSongPaths) then
  begin
    Log.LogWarn('Ignoring disabled song path inside a scanned song path: ' + Path.ToNative, 'SetDisabledSongPath');
    Exit;
  end;
  DisabledSongPath := Path.GetAbsolutePath().AppendPathDelim();
end;

procedure AddCoverPath(const Path: IPath);
begin
  AddSpecialPath(CoverPaths, Path, true);
end;

function GetConfigFileName(): IPath;
begin
  if (ConfigPath <> nil) and (not ConfigPath.Equals(PATH_NONE)) then
    Result := ConfigPath.Append('config.ini')
  else
    Result := Platform.GetGameUserPath().Append('config.ini');
end;

function GetDatabaseFileName(): IPath;
begin
  if (DatabasePath <> nil) and (not DatabasePath.Equals(PATH_NONE)) then
    Result := DatabasePath.Append('Ultrastar.db')
  else
    Result := Platform.GetGameUserPath().Append('Ultrastar.db');
end;

(**
 * Initialize a path variable
 * After setting paths, make sure that paths exist
 *)
function FindPath(
  out PathResult: IPath;
  const RequestedPath: IPath;
  NeedsWritePermission: boolean): boolean;
begin
  Result := false;

  (*if (RequestedPath.Equals(PATH_NONE)) then
    Exit;*)

  // Make sure the directory exists
  if (not RequestedPath.CreateDirectory(true)) then
  begin
    PathResult := PATH_NONE;
    Exit;
  end;

  PathResult := RequestedPath.AppendPathDelim();

  if (NeedsWritePermission) and RequestedPath.IsReadOnly() then
    Exit;

  Result := true;
end;

(**
 * Function sets all absolute paths e.g. song path and makes sure the directorys exist
 *)
procedure InitializePaths;
var
  SharedPath, UserPath: IPath;
begin
  // Log directory (must be writable)
  if (not FindPath(LogPath, Platform.GetLogPath, true)) then
  begin
    Log.FileOutputEnabled := false;
    Log.LogWarn('Log directory "'+ Platform.GetLogPath.ToNative +'" not available', 'InitializePaths');
  end;

  SharedPath := Platform.GetGameSharedPath;
  UserPath := Platform.GetGameUserPath;

  FindPath(SoundPath,     SharedPath.Append('sounds'),    false);
  FindPath(ThemePath,     SharedPath.Append('themes'),    false);
  FindPath(SkinsPath,     SharedPath.Append('themes'),    false);
  FindPath(LanguagesPath, SharedPath.Append('languages'), false);
  FindPath(PluginPath,    SharedPath.Append('plugins'),   false);
  FindPath(VisualsPath,   SharedPath.Append('visuals'),   false);
  FindPath(FontPath,      SharedPath.Append('fonts'),     false);
  FindPath(ResourcesPath, SharedPath.Append('resources'), false);
  FindPath(WebsitePath,   SharedPath.Append('webs'), false);
  FindPath(SoundFontsPath, SharedPath.Append('soundfonts'), false);
  FindPath(AvatarsPath, SharedPath.Append('avatars'), false);

  // Playlists are not shared as we need one directory to write too
  FindPath(PlaylistPath, UserPath.Append('playlists'), true);

  // Screenshot directory (must be writable)
  if (not FindPath(ScreenshotsPath, UserPath.Append('screenshots'), true)) then
  begin
    Log.LogWarn('Screenshot directory "'+ UserPath.ToNative +'" not available', 'InitializePaths');
  end;

  // Own pictures of the players
  if (not FindPath(UserAvatarsPath, UserPath.Append('avatars'), true)) then
    Log.LogWarn('Avatar directory "' + UserPath.Append('avatars').ToNative + '" not available or not writable', 'InitializePaths');

  // Sing feedback directory, see USingFeedback
  FeedbackPath := UserPath.Append('feedback');

  // Add category cover paths
  AddCoverPath(SharedPath.Append('covers'));
  AddCoverPath(UserPath.Append('covers'));
end;

procedure InitializeSongPaths();
var
  Index: integer;
begin
  SongPaths := TInterfaceList.Create();
  DynamicSongPaths := TInterfaceList.Create();
  DisabledSongPath := PATH_NONE;
  AddSongPath(UCommandLine.Params.SongPath);
  AddSongPath(UPlatform.Platform().GetGameUserPath().Append('songs'));
  {$IF Defined(DARWIN)}
    AddSongPath(UPlatform.Platform().GetMusicPath());
  {$ELSE}
    AddSongPath(UPlatform.Platform().GetGameSharedPath().Append('songs'));
  {$IFEND}

  // remember the paths added so far, they are not part of the configuration
  BuiltinSongPaths := TInterfaceList.Create();
  for Index := 0 to SongPaths.Count - 1 do
    BuiltinSongPaths.Add(SongPaths[Index]);
end;

end.
