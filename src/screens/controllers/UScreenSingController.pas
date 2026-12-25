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

unit UScreenSingController;

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  dglOpenGL,
  sdl2,
  SysUtils,
  TextGL,
  UAvatars,
  UCommon,
  UDisplay,
  UFiles,
  UGraphicClasses,
  UHookableEvent,
  UIni,
  ULog,
  ULyrics,
  UMenu,
  UMusic,
  UPath,
  UScreenSingView,
  USingFeedback,
  USingFeedbackDialog,
  USingScores,
  USkins,
  USongs,
  UTexture,
  UThemes,
  UTime;


type
  TPos = record // CurrentSong.Lines[part].Line[line].Note[note]
    part: integer;
    line: integer;
    note: integer;
    CP: integer;
  end;

  TLyricsSyncSource = class(TSyncSource)
    function GetClock(): real; override;
  end;

  TMusicSyncSource = class(TSyncSource)
    function GetClock(): real; override;
  end;

  TTimebarMode = (
    tbmCurrent,   // current song position
    tbmRemaining, // remaining time
    tbmTotal      // total time
  );

type
  TScreenSingController = class(TMenu)
  private

    StartNote:     TPos;

    procedure LoadNextSong();
    procedure RefreshLines();

    procedure SongError();

    procedure InitLyrics();
    function CurrentMarkBeat(out Beat: integer; out Time: real): boolean;
    function FindMarkTargets(out Targets: array of integer; out Beat: integer; out Time: real): boolean;
    procedure OpenFeedbackDialog();
    procedure CloseFeedbackDialog(DialogResult: TFeedbackDialogResult);
    function FeedbackLineLabel(CP, LineIndex: integer; WithPart: boolean): UTF8String;
    procedure SwallowFeedbackKey(PressedKey: cardinal; CharCode: UCS4Char);
    function FeedbackKeySwallowed(PressedKey: cardinal; CharCode: UCS4Char): boolean;
  public
    eSongLoaded: THookableEvent; //< event is called after lyrics of a song are loaded on OnShow
    Paused:     boolean; //pause Mod
    NumEmptySentences: array [0..1] of integer;
    // views
    fShowVisualization: boolean;
    fShowBackground: boolean;

    fCurrentVideo: IVideo;
    fVideoClip:    IVideo;
    fLyricsSync: TLyricsSyncSource;
    fMusicSync: TMusicSyncSource;
    fTimebarMode: TTimebarMode;

    PlayMidi: boolean;

    removeVoice: boolean;
    fShowWebcam: boolean;

    Act_Level: integer;
    Act_MD5Song: string;

    MedleyStart, MedleyEnd: real;

    Lyrics: TLyricEngine;
    LyricsDuetP1: TLyricEngine;
    LyricsDuetP2: TLyricEngine;

    // score manager:
    Scores: TSingScores;

    //the song was sung to the end
    SungToEnd: boolean;

    //use pause
    SungPaused: boolean;

    //jumped to another line of the song, so the score is not comparable
    SongSeeked: boolean;
    // the score was detected from the vocals track of the song (developer
    // mode), it is neither saved nor sent
    ScoredFromVocals: boolean;
    // the missing microphone warning was shown, it is shown once per session
    MicWarningShown: boolean;

    // sing feedback: the comment dialog (key M) and the lines it is about
    FeedbackDialog: TSingFeedbackDialog;
    FeedbackTargets: array [0..1] of integer; // line index per track, -1 for none
    FeedbackBeat: integer;   // beat and time when the dialog was opened
    FeedbackTime: real;
    FeedbackPaused: boolean; // the dialog paused the song and resumes it
    // the key that opened or closed the dialog is ignored until it is
    // released, so its auto repeat neither types into the comment nor
    // reaches the sing screen (e.g. Escape would leave the song)
    FeedbackSwallowKey:  TSDL_ScanCode;
    FeedbackSwallowChar: UCS4Char;

    // some settings to be set by plugins
    Settings: record
      Finish: Boolean; //< if true, screen will finish on next draw

      LyricsVisible: Boolean; //< shows or hides lyrics
      NotesVisible: Integer; //< if bit[playernum] is set the notes for the specified player are visible. By default all players notes are visible

      PlayerEnabled: Integer; //< defines whether a player can score atm

      SoundEnabled: Boolean; //< mute or unmute sound
    end;

    // MIDI
    ChannelOff  : integer;

    MidiFadeIn: boolean;
    MidiFadeOut: boolean;
    FadeTime: cardinal;

    InfoMessageBG: cardinal;
    InfoMessageText: cardinal;

    MessageTime: cardinal;
    MessageTimeFade: cardinal;

    TextMedleyFadeOut: boolean;
    TextMedleyFadeTime: cardinal;

    // names
    PlayerNames: array [1..IMaxPlayerCount] of UTF8String;
    PlayerDuetNames:array [1..IMaxPlayerCount] of UTF8String;

    Tex_Background: TTexture;
    FadeOut: boolean;

    procedure ClearSettings;
    procedure ApplySettings; //< applies changes of settings record
    procedure EndSong;

    constructor Create; override;
    destructor Destroy; override;
    procedure OnShow; override;
    procedure OnShowFinish; override;
    procedure OnHide; override;
    function Draw: boolean; override;

    function ShouldHandleInput(PressedKey: cardinal; CharCode: UCS4Char;
      PressedDown: boolean; out SuppressKey: boolean): boolean; override;
    function ParseInput(PressedKey: cardinal; CharCode: UCS4Char;
      PressedDown: boolean): boolean; override;

    function FinishedMusic: boolean;
	function ParseMouse(MouseButton: integer; BtnDown: boolean; X, Y: integer): boolean; override;

    procedure AutoSendScore;
    procedure AutoSaveScore;

    procedure Finish; virtual;
    procedure WriteSingFeedback();
    procedure DrawFeedbackOverlay();
    { A key was released (called by the main loop for every key up). }
    procedure FeedbackKeyReleased(Scancode: TSDL_ScanCode);
    procedure Pause; // toggle pause
    procedure SeekLine(Forward: boolean); // jump to the previous or next line
    procedure UpdateMedleyStats(medley_end: boolean);
    procedure OnSentenceEnd(CP: integer; SentenceIndex: cardinal);     // for linebonus + singbar
    procedure OnSentenceChange(CP: integer; SentenceIndex: cardinal);  // for golden notes
  end;

var screenSingViewRef: TScreenSingView;
    TotalTime:              real;

implementation

uses
  Classes,
  Math,
  UDatabase,
  UDllManager,
  UDraw,
  UGraphic,
  ULanguage,
  UNote,
  URecord,
  USong,
  UParty,
  UPathUtils,
  UUnicodeUtils,
  UWebcam,
  UWebSDK;

const
  MAX_MESSAGE = 3;
  MedleyFadeIn = 8;
  MedleyFadeOut = 2;

// method for input parsing. if false is returned, getnextwindow
// should be checked to know the next window to load;

function TScreenSingController.ShouldHandleInput(PressedKey: cardinal; CharCode: UCS4Char;
  PressedDown: boolean; out SuppressKey: boolean): boolean;
begin
  Result := true;
  // while a comment is typed, F11 and F12 must not switch the window mode or quit
  SuppressKey := FeedbackDialog.Visible;
end;

function TScreenSingController.ParseInput(PressedKey: Cardinal; CharCode: UCS4Char;
  PressedDown: boolean): boolean;
var
  i1: integer;
  Color:      TRGB;
  DialogResult: TFeedbackDialogResult;
begin
  Result := true;
  if PressedDown and FeedbackKeySwallowed(PressedKey, CharCode) then
    Exit;

  // the comment dialog of the sing feedback takes all keys while it is open
  if (FeedbackDialog.Visible) then
  begin
    if (PressedDown) then
    begin
      DialogResult := FeedbackDialog.ParseInput(PressedKey, CharCode);
      if (DialogResult <> fdrNone) then
        SwallowFeedbackKey(PressedKey, CharCode);
      CloseFeedbackDialog(DialogResult);
    end;
    Exit;
  end;

  if (PressedDown) then
  begin // key down
    // check normal keys
    case UCS4UpperCase(CharCode) of
      //Restart and pause song
      Ord('R'):
      begin
        if ScreenSong.Mode = smMedley then Exit;
        for i1 := 0 to High(Player) do
        with Player[i1] do
        begin
          Score          := 0;
          ScoreLine      := 0;
          ScoreGolden    := 0;

          ScoreInt       := 0;
          ScoreLineInt   := 0;
          ScoreGoldenInt := 0;
          ScoreTotalInt  := 0;

          ScoreLast      := 0;

          LastSentencePerfect := false;
        end;
        AudioPlayback.SetPosition(CurrentSong.Start);
        if (Assigned(fCurrentVideo)) then
           fCurrentVideo.Position := CurrentSong.VideoGAP + CurrentSong.Start;// + (CurrentSong.gap / 1000.0 - 5.0);
        SongSeeked := false;
        Scores.KillAllPopUps;
        // setup score manager
        Scores.ClearPlayers; // clear old player values
        Color.R := 0;
        Color.G := 0;
        Color.B := 0;

        // add new players
        for i1 := 0 to PlayersPlay - 1 do
        begin
          Scores.AddPlayer(Tex_ScoreBG[i1], Color);
        end;
        LyricsState.SetCurrentTime(CurrentSong.Start);

        // the song starts again, drop its feedback like the scores
        SingFeedback.Clear();

        // the lines and lyrics at the start of the song, the players' notes
        RefreshLines();

        Scores.Init;
        Exit;
      end;

      // show visualization
      Ord('V'):
      begin
        if fShowWebcam then
        begin
          Webcam.Release;
          fShowWebCam:=false;
        end;
        if ((fShowBackground = true) and (Ini.VideoEnabled = 1) and CurrentSong.Video.IsSet())
                             or (fShowVisualization and not CurrentSong.Background.IsSet()) then //switch to video
        begin
          Log.LogStatus('decided to switch to video', 'UScreenSing.ParseInput');
          fShowBackground := false;
          fCurrentVideo := nil;
          fShowVisualization := false;
          fCurrentVideo := fVideoClip;
          if (Assigned(fCurrentVideo)) then
               fCurrentVideo.Position := CurrentSong.VideoGAP + CurrentSong.Start + AudioPlayback.Position;
          Log.LogStatus('finished switching to video', 'UScreenSing.ParseInput');
        end
        else
        begin
          // without visualizations: video -> background -> video
          if (fShowVisualization or (Visualization = nil)) and CurrentSong.Background.IsSet() then
          begin //switch to Background only
            Log.LogStatus('decided to switch to background', 'UScreenSing.ParseInput');
            fShowBackground := true;
            fCurrentVideo := nil;
            fShowVisualization := false;
            Log.LogStatus('finished switching to background', 'UScreenSing.ParseInput');
          end
          else if (Visualization <> nil) then
          begin //Video is currently visible, change to visualization
            Log.LogStatus('decided to switch to visualization', 'UScreenSing.ParseInput');
            fShowVisualization := true;
            fCurrentVideo := Visualization.Open(PATH_NONE);
            fCurrentVideo.play;
            Log.LogStatus('finished switching to visualization', 'UScreenSing.ParseInput');
          end
          else if (fCurrentVideo = nil) and (fVideoClip <> nil) then
          begin //the video was replaced by the webcam
            fCurrentVideo := fVideoClip;
            fCurrentVideo.Position := CurrentSong.VideoGAP + CurrentSong.Start + AudioPlayback.Position;
          end;
        end;
        Exit;
      end;

      // show Webcam
      Ord('W'):
      begin
        if (fShowWebCam = false) then
        begin
          fCurrentVideo := nil;
          fShowVisualization := false;
          fShowBackground := false;
          Webcam.Restart;
          if (Webcam.Capture = nil) then
          begin
            fShowWebCam := false;
            fShowBackground := true;
            ScreenPopupError.ShowPopup(Language.Translate('SING_OPTIONS_WEBCAM_NO_WEBCAM'))
          end
          else
            fShowWebCam := true;
        //  ChangeEffectLastTick := SDL_GetTicks;
        //  SelectsS[WebcamParamsSlide].Visible := true;
        //  LastTickFrame := SDL_GetTicks;
        end
        else
        begin
          Webcam.Release;
          fShowWebCam:=false;
        end;
        Exit;
      end;

      // pause
     Ord('P'), Ord(' '):
      begin
        Pause;
        Exit;
      end;

      // toggle time display
      Ord('T'):
      begin
        if (fTimebarMode = High(TTimebarMode)) then
          fTimebarMode := Low(TTimebarMode)
        else
          Inc(fTimebarMode);

        Ini.SingTimebarMode := Ord(fTimebarMode);
        Ini.SaveSingTimebarMode;
        Exit;
      end;

      // mark the current line as wrong and comment on it (sing feedback)
      Ord('M'):
      begin
        if (SingFeedback.MarkLinesEnabled) then
        begin
          OpenFeedbackDialog();
          if (FeedbackDialog.Visible) then
            SwallowFeedbackKey(SDLK_M, CharCode);
          Exit;
        end;
      end;

      // skip intro
      Ord('S'):
      begin
        if (AudioPlayback.Position < CurrentSong.gap / 1000 - 6) then
        begin
          AudioPlayback.SetPosition(CurrentSong.gap / 1000.0 - 5.0);
            if (Assigned(fCurrentVideo)) then
               fCurrentVideo.Position := CurrentSong.VideoGAP + CurrentSong.Start + (CurrentSong.gap / 1000.0 - 5.0);
        end;
        Exit;
      end;
    end;

    // check special keys
    case PressedKey of
      SDLK_ESCAPE,
      SDLK_BACKSPACE:
      begin
        // record sound hack:
        //Sound[0].BufferLong
        if ScreenSong.Mode = smMedley then
          PlaylistMedley.NumMedleySongs := PlaylistMedley.CurrentMedleySong;

        Finish;
        FadeOut := true;
        AudioPlayback.PlaySound(SoundLib.Back);
      end;

      // jump to the previous or next line of the lyrics
      SDLK_LEFT:
        SeekLine(false);
      SDLK_RIGHT:
        SeekLine(true);

      SDLK_TAB: // change visualization preset
      begin
        if fShowVisualization then
          fCurrentVideo.Position := now; // move to a random position

        if (fShowWebcam) then
        begin
          if (Ini.WebCamEffect < 10) then
            Ini.WebCamEffect := Ini.WebCamEffect + 1
          else
            Ini.WebCamEffect := 0;
        end;
      end;
    end;
  end;
end;

procedure TScreenSingController.Pause;
begin
  if (not Paused) then  // enable pause
  begin
    // pause time
    Paused := true;

    LyricsState.Pause();

    // pause music
      AudioPlayback.Pause;

    // pause video
    if (fCurrentVideo <> nil) then
      fCurrentVideo.Pause;

  end
  else              // disable pause
  begin
    LyricsState.Start();

    // play music
      AudioPlayback.Play;

    // video
    if (fCurrentVideo <> nil) then
      fCurrentVideo.Pause;

    Paused := false;
  end;
end;

procedure TScreenSingController.SeekLine(Forward: boolean);
const
  // going back within this time after the start of a line jumps to the line
  // before it, otherwise to the start of the current line
  BackThreshold = 1.0;
  // lands safely behind the start beat of the line despite rounding
  BeatOffset = 0.01;
  // a target closer than this to the current time is no jump
  MinJump = 0.005;
var
  CurrentTime, LineTime, Target: real;
  NextStart, CurrentStart, PreviousStart: real;
  HasNext, HasCurrent, HasPrevious: boolean;
  CP, MaxCP, I: integer;

  // time of the first sung note of a line; false for lines without notes
  // and lines behind the end of the song (#END), which are never sung
  function SungLineStart(Track, Index: integer; out Time: real): boolean;
  begin
    Result := false;
    Time := 0;
    if (Length(CurrentSong.Lines[Track].Line[Index].Note) = 0) then
      Exit;
    Time := GetTimeFromBeat(CurrentSong.Lines[Track].Line[Index].Note[0].Start);
    if (CurrentSong.Finish > 0) and (Time * 1000 >= CurrentSong.Finish) then
      Exit;
    Result := true;
  end;

begin
  // jumping would distort the result of a competition or medley
  if not (ScreenSong.Mode in [smNormal, smPlaylistRandom]) then
    Exit;

  MaxCP := 0;
  if (CurrentSong.isDuet) and (PlayersPlay <> 1) then
    MaxCP := 1;

  // the lines of both duet tracks form one sequence of line starts
  CurrentTime := LyricsState.GetCurrentTime();
  NextStart := 0;
  CurrentStart := 0;
  HasNext := false;
  HasCurrent := false;
  for CP := 0 to MaxCP do
    for I := 0 to CurrentSong.Lines[CP].High do
    begin
      if not SungLineStart(CP, I, LineTime) then
        Continue;

      if (LineTime > CurrentTime) then
      begin
        // the next line is the first one that has not started yet
        if not HasNext or (LineTime < NextStart) then
        begin
          NextStart := LineTime;
          HasNext := true;
        end;
      end
      else if not HasCurrent or (LineTime > CurrentStart) then
      begin
        // the current line is the last one that has started
        CurrentStart := LineTime;
        HasCurrent := true;
      end;
    end;

  if Forward then
  begin
    if not HasNext then
      Exit;
    Target := NextStart;
  end
  else
  begin
    // before the first line there is nothing to go back to
    if not HasCurrent then
      Exit;
    Target := CurrentStart;

    // within the first second of a line go to the line before it
    if (CurrentTime - CurrentStart < BackThreshold) then
    begin
      PreviousStart := 0;
      HasPrevious := false;
      for CP := 0 to MaxCP do
        for I := 0 to CurrentSong.Lines[CP].High do
          if SungLineStart(CP, I, LineTime) and (LineTime < CurrentStart) and
             (not HasPrevious or (LineTime > PreviousStart)) then
          begin
            PreviousStart := LineTime;
            HasPrevious := true;
          end;
      if HasPrevious then
        Target := PreviousStart;
    end;
  end;

  // never jump before the start of the song (#START)
  Target := Max(CurrentSong.Start, Target + BeatOffset * 60 / CurrentSong.BPM);
  // e.g. going back while standing at #START
  if (Abs(Target - CurrentTime) < MinJump) then
    Exit;
  SongSeeked := true;

  // move the lyrics first, the music may synchronize to them
  LyricsState.SetCurrentTime(Target);
  AudioPlayback.SetPosition(Target);
  // the visualization uses the position to pick a preset, so only move a video
  if (Assigned(fCurrentVideo)) and (fCurrentVideo = fVideoClip) then
    fCurrentVideo.Position := CurrentSong.VideoGAP + Target;

  Scores.KillAllPopUps;
  RefreshLines();
  // the sing feedback keeps what was recorded, see README
  SingFeedback.NoteSeek();
end;

// Selects the lines at the current lyrics time after the time was set to
// another position of the song (line seek, restart): the current lines, the
// lyrics, the golden note effects and the players' notes of the line
procedure TScreenSingController.RefreshLines();
var
  CP, MaxCP, I: integer;
begin
  MaxCP := 0;
  if (CurrentSong.isDuet) and (PlayersPlay <> 1) then
    MaxCP := 1;

  LyricsState.UpdateBeats();

  // the lyrics only move forward, so refill them from the current line on
  Lyrics.Clear(CurrentSong.BPM);
  LyricsDuetP1.Clear(CurrentSong.BPM);
  LyricsDuetP2.Clear(CurrentSong.BPM);

  for CP := 0 to MaxCP do
  begin
    CurrentSong.Lines[CP].Current := 0;
    for I := 0 to CurrentSong.Lines[CP].High do
    begin
      if LyricsState.CurrentBeat >= CurrentSong.Lines[CP].Line[I].Start then
        CurrentSong.Lines[CP].Current := I;
    end;
    NewSentence(CP, Self);
  end;
end;

constructor TScreenSingController.Create;
begin
  inherited Create;
  ScreenSing := self;
  screenSingViewRef := TScreenSingView.Create();
  FeedbackDialog := TSingFeedbackDialog.Create();

  ClearSettings;
end;

destructor TScreenSingController.Destroy;
begin
  // Finish has already taken the clocks away from the playback and the lyrics
  fLyricsSync.Free;
  fMusicSync.Free;
  Lyrics.Free;
  LyricsDuetP1.Free;
  LyricsDuetP2.Free;
  Scores.Free;
  eSongLoaded.Free;
  FeedbackDialog.Free;
  FreeAndNil(screenSingViewRef);
  inherited;
end;

procedure TScreenSingController.OnShow;
var
  V1:     boolean;
  V1TwoP: boolean;   // position of score box in two player mode
  V1ThreeP: boolean; // position of score box in three player mode
  V2R:    boolean;
  V2M:    boolean;
  V3R:    boolean;
  VDuet1ThreeP: boolean;
  VDuet2M:    boolean;
  VDuet3R:    boolean;
  V1FourP: boolean;
  V2FourP: boolean;
  V3FourP: boolean;
  V4FourP: boolean;
  V1SixP: boolean;
  V2SixP: boolean;
  V3SixP: boolean;
  V4SixP: boolean;
  V5SixP: boolean;
  V6SixP: boolean;
  V1DuetFourP: boolean;
  V2DuetFourP: boolean;
  V3DuetFourP: boolean;
  V4DuetFourP: boolean;
  V1DuetSixP: boolean;
  V2DuetSixP: boolean;
  V3DuetSixP: boolean;
  V4DuetSixP: boolean;
  V5DuetSixP: boolean;
  V6DuetSixP: boolean;
  BadPlayer: integer;
  I: integer;
begin
  inherited;

  Log.LogStatus('Begin', 'OnShow');

  FadeOut := false;

  screenSingViewRef.CloseMessage();

  //the song was sung to the end
  SungToEnd := false;
  SungPaused := false;
  SongSeeked := false;
  FeedbackDialog.Close();
  FeedbackPaused := false;
  FeedbackSwallowKey := SDL_SCANCODE_UNKNOWN;
  ScoredFromVocals := false;
  MicWarningShown := false;

  ClearSettings;
  Party.CallBeforeSing;

  // prepare players
  SetLength(Player, PlayersPlay);

  //Reset Player Medley stats
  if (ScreenSong.Mode = smMedley) then
  begin
    PlaylistMedley.CurrentMedleySong:=1;

    PlaylistMedley.NumPlayer := PlayersPlay;
    SetLength(PlaylistMedley.Stats, 0);
  end;

  fTimebarMode := TTimebarMode(Ini.SingTimebarMode);

  if (ScreenSong.Mode = smMedley) then
    CatSongs.Selected := PlaylistMedley.Song[PlaylistMedley.CurrentMedleySong-1];

  CurrentSong := CatSongs.Song[CatSongs.Selected];

  for I := 0 to High(screenSingViewRef.StaticDuet) do
    Statics[screenSingViewRef.StaticDuet[I]].Visible := CurrentSong.isDuet and (PlayersPlay > 1);

  Statics[screenSingViewRef.SongNameStatic].Visible := false;
  Text[screenSingViewRef.SongNameText].Visible := false;

  V1     := false;
  V1TwoP := false;
  V1ThreeP := false;
  V2R    := false;
  V2M    := false;
  V3R    := false;

  VDuet1ThreeP := false;
  VDuet2M := false;
  VDuet3R := false;

  V1FourP := false;
  V2FourP := false;
  V3FourP := false;
  V4FourP := false;

  V1SixP := false;
  V2SixP := false;
  V3SixP := false;
  V4SixP := false;
  V5SixP := false;
  V6SixP := false;

  V1DuetFourP := false;
  V2DuetFourP := false;
  V3DuetFourP := false;
  V4DuetFourP := false;

  V1DuetSixP := false;
  V2DuetSixP := false;
  V3DuetSixP := false;
  V4DuetSixP := false;
  V5DuetSixP := false;
  V6DuetSixP := false;

  case PlayersPlay of
    1:
    begin
      V1     := true;
    end;
    2:
    begin
      V1TwoP := true;
      V2R    := true;
    end;
    3:
    begin
      if (CurrentSong.isDuet) then
      begin
        VDuet1ThreeP := true;
        VDuet2M := true;
        VDuet3R := true;
      end
      else
      begin
        V1ThreeP := true;
        V2M    := true;
        V3R    := true;
      end;
    end;
    4:
    begin // double screen
      if (Ini.Screens = 1) then
      begin
        V1TwoP := true;
        V2R    := true;
      end
      else
      begin
        if (CurrentSong.isDuet) then
        begin
          V1DuetFourP := true;
          V2DuetFourP := true;
          V3DuetFourP := true;
          V4DuetFourP := true;
        end
        else
        begin
          V1FourP := true;
          V2FourP := true;
          V3FourP := true;
          V4FourP := true;
        end;
      end;
    end;
    6:
    begin // double screen
      if (Ini.Screens = 1) then
      begin
        if (CurrentSong.isDuet) then
        begin
          VDuet1ThreeP := true;
          VDuet2M := true;
          VDuet3R := true;
        end
        else
        begin
          V1ThreeP := true;
          V2M    := true;
          V3R    := true;
        end;
      end
      else
      begin
       if (CurrentSong.isDuet) then
        begin
          V1DuetSixP := true;
          V2DuetSixP := true;
          V3DuetSixP := true;
          V4DuetSixP := true;
          V5DuetSixP := true;
          V6DuetSixP := true;
        end
        else
        begin
          V1SixP := true;
          V2SixP := true;
          V3SixP := true;
          V4SixP := true;
          V5SixP := true;
          V6SixP := true;
        end;
      end;
    end;
  end;

  Text[screenSingViewRef.TextP1].Visible       := V1;
  Text[screenSingViewRef.TextP1TwoP].Visible   := V1TwoP;
  Text[screenSingViewRef.TextP2R].Visible      := V2R;
  Text[screenSingViewRef.TextP1ThreeP].Visible := V1ThreeP;
  Text[screenSingViewRef.TextP2M].Visible      := V2M;
  Text[screenSingViewRef.TextP3R].Visible      := V3R;
  Text[screenSingViewRef.TextDuetP1ThreeP].Visible := VDuet1ThreeP;
  Text[screenSingViewRef.TextDuetP2M].Visible      := VDuet2M;
  Text[screenSingViewRef.TextDuetP3R].Visible      := VDuet3R;
  Text[screenSingViewRef.TextP1FourP].Visible   := V1FourP;
  Text[screenSingViewRef.TextP2FourP].Visible   := V2FourP;
  Text[screenSingViewRef.TextP3FourP].Visible   := V3FourP;
  Text[screenSingViewRef.TextP4FourP].Visible   := V4FourP;
  Text[screenSingViewRef.TextP1SixP].Visible    := V1SixP;
  Text[screenSingViewRef.TextP2SixP].Visible    := V2SixP;
  Text[screenSingViewRef.TextP3SixP].Visible    := V3SixP;
  Text[screenSingViewRef.TextP4SixP].Visible    := V4SixP;
  Text[screenSingViewRef.TextP5SixP].Visible    := V5SixP;
  Text[screenSingViewRef.TextP6SixP].Visible    := V6SixP;
  Text[screenSingViewRef.TextP1DuetFourP].Visible   := V1DuetFourP;
  Text[screenSingViewRef.TextP2DuetFourP].Visible   := V2DuetFourP;
  Text[screenSingViewRef.TextP3DuetFourP].Visible   := V3DuetFourP;
  Text[screenSingViewRef.TextP4DuetFourP].Visible   := V4DuetFourP;
  Text[screenSingViewRef.TextP1DuetSixP].Visible    := V1DuetSixP;
  Text[screenSingViewRef.TextP2DuetSixP].Visible    := V2DuetSixP;
  Text[screenSingViewRef.TextP3DuetSixP].Visible    := V3DuetSixP;
  Text[screenSingViewRef.TextP4DuetSixP].Visible    := V4DuetSixP;
  Text[screenSingViewRef.TextP5DuetSixP].Visible    := V5DuetSixP;
  Text[screenSingViewRef.TextP6DuetSixP].Visible    := V6DuetSixP;

  BadPlayer := AudioInputProcessor.CheckPlayersConfig(PlayersPlay);
  // with the vocals input enabled the microphones are checked for each song,
  // see LoadNextSong()
  if (BadPlayer <> 0) and not VocalsInput.Enabled() then
  begin
    ScreenPopupError.ShowPopup(
        Format(Language.Translate('ERROR_PLAYER_NO_DEVICE_ASSIGNMENT'),
        [BadPlayer]));
  end;

  if (CurrentSong.isDuet) then
  begin
    if (PlayersPlay = 4) then
    begin
      screenSingViewRef.ColPlayer[0] := GetPlayerColor(Ini.PlayerColor[0]);
      screenSingViewRef.ColPlayer[1] := GetPlayerColor(Ini.PlayerColor[1]);
      screenSingViewRef.ColPlayer[2] := GetPlayerColor(Ini.PlayerColor[2]);
      screenSingViewRef.ColPlayer[3] := GetPlayerColor(Ini.PlayerColor[3]);
    end;
  end;

  // deactivate pause
  Paused := false;

  LoadNextSong();

  Log.LogStatus('End', 'OnShow');
end;

procedure TScreenSingController.onShowFinish;
var
  Index: integer;
begin
  // hide cursor on singscreen show
  //Display.SetCursor;

  // clear the scores of all players
  for Index := 0 to High(Player) do
    with Player[Index] do
    begin
      Score          := 0;
      ScoreLine      := 0;
      ScoreGolden    := 0;

      ScoreInt       := 0;
      ScoreLineInt   := 0;
      ScoreGoldenInt := 0;
      ScoreTotalInt  := 0;

      ScoreLast      := 0;

      LastSentencePerfect := false;
    end;

  // prepare music
  // Important: AudioPlayback must not be initialized in onShow() as TScreenSong
  // uses stops AudioPlayback in onHide() which interferes with TScreenSings onShow.
  PlayMidi := false;
  MidiFadeIn := false;

  AudioPlayback.Open(CurrentSong.Path.Append(CurrentSong.Mp3));
  if ScreenSong.Mode = smMedley then
    AudioPlayback.SetVolume(0.1)
  else
    AudioPlayback.SetVolume(1.0);
  //AudioPlayback.Position := CurrentSong.Start;
  AudioPlayback.Position := LyricsState.GetCurrentTime();


  // set time
  if (CurrentSong.Finish > 0) then
    LyricsState.TotalTime := CurrentSong.Finish / 1000
  else
  begin
    LyricsState.TotalTime := AudioPlayback.Length;
  end;

  LyricsState.UpdateBeats();

  // synchronize music
  if Ini.SyncTo = Ord(stLyrics) then
    AudioPlayback.SetSyncSource(fLyricsSync)
  else
    AudioPlayback.SetSyncSource(nil);

  // synchronize lyrics (do not set this before AudioPlayback is initialized)
  if Ini.SyncTo = Ord(stMusic) then
    LyricsState.SetSyncSource(fMusicSync)
  else
    LyricsState.SetSyncSource(nil);

  // start lyrics
  LyricsState.Start(true);

  // start music
  if ScreenSong.Mode = smMedley then
    AudioPlayback.FadeIn(MedleyFadeIn, 1.0)
  else
    AudioPlayback.Play();

  // Send Score
  Act_MD5Song := CurrentSong.MD5;
  Act_Level := Ini.PlayerLevel[0];

  // start timer
  CountSkipTimeSet;

end;

procedure TScreenSingController.SongError();
var
  I, len:  integer;

begin
  if ScreenSong.Mode <> smMedley then
  begin
    // error loading song -> go back to previous screen and show some error message
    Display.AbortScreenChange;

    // select new song in party mode
    if ScreenSong.Mode = smPartyClassic then
      ScreenSong.SelectRandomSong();

    if (Length(CurrentSong.LastError) > 0) then
      ScreenPopupError.ShowPopup(Format(Language.Translate(CurrentSong.LastError), [CurrentSong.ErrorLineNo]))
    else
      ScreenPopupError.ShowPopup(Language.Translate('ERROR_CORRUPT_SONG'));
    // FIXME: do we need this?
    CurrentSong.Path := CatSongs.Song[CatSongs.Selected].Path;
    Exit;
  end
  else
  begin
    if (PlaylistMedley.CurrentMedleySong<PlaylistMedley.NumMedleySongs) then
    begin
      //Error Loading Song in Medley Mode -> skip actual Medley Song an go on if possible
      len := Length(PlaylistMedley.Song);
      for I := PlaylistMedley.CurrentMedleySong-1 to len - 1 do
        PlaylistMedley.Song[I] := PlaylistMedley.Song[I+1];

      SetLength(PlaylistMedley.Song, Len-1);
      Dec(PlaylistMedley.NumMedleySongs);
      LoadNextSong;
      Exit;
    end
    else
    begin
      if (PlaylistMedley.NumMedleySongs=1) then
      begin
        //Error Loading Song in Medley Mode -> Go back to Song Screen and Show some Error Message
        Display.AbortScreenChange;

        // select new song in party mode
        if ScreenSong.Mode = smPartyClassic then
          ScreenSong.SelectRandomSong();

        if (Length(CurrentSong.LastError) > 0) then
          ScreenPopupError.ShowPopup(Format(Language.Translate(CurrentSong.LastError), [CurrentSong.ErrorLineNo]))
        else
          ScreenPopupError.ShowPopup(Language.Translate('ERROR_CORRUPT_SONG'));

        // FIXME: do we need this?
        CurrentSong.Path := CatSongs.Song[CatSongs.Selected].Path;
        Exit;
      end
      else
      begin
        //Error Loading Song in Medley Mode -> Finish actual round
        len := Length(PlaylistMedley.Song);
        SetLength(PlaylistMedley.Song, len-1);
        Dec(PlaylistMedley.NumMedleySongs);
        Finish;
        Exit;
      end;
    end;
  end;
end;

procedure TScreenSingController.LoadNextSong();
var
  Color:      TRGB;
  Index:      integer;
  BadPlayer:  integer;
  VideoFile:  IPath;
  BgFile:     IPath;
  LineCounts: array [0..1] of integer;

  function FindNote(beat: integer): TPos;
  var
    line:   integer;
    note:   integer;
    found:  boolean;
    min:    integer;
    diff:   integer;

  begin
    found := false;
    Result.part := 0;
    Result.line := 0;
    Result.note := 0;
    Result.CP := 0;
    for line := 0 to length(CurrentSong.Lines[0].Line) - 1 do
    begin
      for note := 0 to length(CurrentSong.Lines[0].Line[line].Note) - 1 do
      begin
        if (beat >= CurrentSong.Lines[0].Line[line].Note[note].Start) and
           (beat <= CurrentSong.Lines[0].Line[line].Note[note].Start + CurrentSong.Lines[0].Line[line].Note[note].Length) then
        begin
          Result.part := 0;
          Result.line := line;
          Result.note := note;
          Result.CP := 0;
          found:=true;
          break;
        end;
      end;
    end;

    if found then //found exactly
      exit;

    if CurrentSong.isDuet and (PlayersPlay <> 1) then
    begin
      for Line := 0 to length(CurrentSong.Lines[1].Line) - 1 do
      begin
        for Note := 0 to length(CurrentSong.Lines[1].Line[Line].Note) - 1 do
        begin
          if (beat>=CurrentSong.Lines[1].Line[Line].Note[Note].Start) and
            (beat<=CurrentSong.Lines[1].Line[Line].Note[Note].Start + CurrentSong.Lines[1].Line[Line].Note[Note].Length) then
          begin
            Result.CP := 1;
            Result.line := Line;
            Result.note := Note;
            found:=true;
            break;
          end;
        end;
      end;
    end;

    if found then //found exactly
      exit;

    min := high(integer);
    //second try (approximating)
    for line := 0 to length(CurrentSong.Lines[0].Line) - 1 do
    begin
      for note := 0 to length(CurrentSong.Lines[0].Line[line].Note) - 1 do
      begin
        diff := abs(CurrentSong.Lines[0].Line[line].Note[note].Start - beat);
        if diff < min then
        begin
          Result.part := 0;
          Result.line := line;
          Result.note := note;
          Result.CP := 0;
          min := diff;
        end;
      end;
    end;

    if CurrentSong.isDuet and (PlayersPlay <> 1) then
    begin
      for Line := 0 to length(CurrentSong.Lines[1].Line) - 1 do
      begin
        for Note := 0 to length(CurrentSong.Lines[1].Line[Line].Note) - 1 do
        begin
          diff := abs(CurrentSong.Lines[1].Line[Line].Note[Note].Start - beat);
          if diff<min then
          begin
            Result.CP := 1;
            Result.line := Line;
            Result.note := Note;
            min := diff;
          end;
        end;
      end;
    end;

  end;

begin
  // background texture (garbage disposal)
  if Tex_Background.TexNum > 0 then
    UTexture.Texture.UnLoadTexture(Tex_Background);

  // reset video playback engine
  fCurrentVideo := nil;

  // setup score manager
  Scores.ClearPlayers; // clear old player values
  Color.R := 0;
  Color.G := 0;
  Color.B := 0;

  // add new players
  for Index := 0 to PlayersPlay - 1 do
  begin
    Scores.AddPlayer(Tex_ScoreBG[Index], Color);
  end;

  Scores.Init; // get positions for players

  // FIXME: sets path and filename to ''
  ResetSingTemp;

  if ScreenSong.Mode = smMedley then
  begin
    if length(PlaylistMedley.Song) >= PlaylistMedley.CurrentMedleySong then
    begin
      CatSongs.Selected := PlaylistMedley.Song[PlaylistMedley.CurrentMedleySong-1];
      //Music.Open(CatSongs.Song[CatSongs.Selected].Path + CatSongs.Song[CatSongs.Selected].Mp3);
    end
    else
    begin
      SongError;
      Exit;
    end;
  end;

  CurrentSong := CatSongs.Song[CatSongs.Selected];

  if not CurrentSong.Analyse(ScreenSong.DuetChange) then
  begin
    SongError();
    Exit;
  end;

  // the lines of the song file, before a medley cuts them (sing feedback)
  for Index := 0 to High(LineCounts) do
    if (Index <= High(CurrentSong.Lines)) then
      LineCounts[Index] := Length(CurrentSong.Lines[Index].Line)
    else
      LineCounts[Index] := 0;

  // Set up Medley timings
  if ScreenSong.Mode = smMedley then
  begin
    CurrentSong.SetMedleyMode();

    if (PlaylistMedley.NumMedleySongs > 1) then
      Text[screenSingViewRef.SongNameText].Text := IntToStr(PlaylistMedley.CurrentMedleySong) +
        '/' + IntToStr(PlaylistMedley.NumMedleySongs) + ': ' +
        CurrentSong.Artist + ' - ' + CurrentSong.Title
    else
      Text[screenSingViewRef.SongNameText].Text := CurrentSong.Artist + ' - ' + CurrentSong.Title;

    //medley start and end timestamps
    StartNote := FindNote(CurrentSong.Medley.StartBeat - round(CurrentSong.BPM * MedleyFadeIn / 60));
    MedleyStart := GetTimeFromBeat(CurrentSong.Lines[0].Line[StartNote.line].Note[0].Start);

    //check Medley-Start
    if MedleyStart + MedleyFadeIn * 0.5 > GetTimeFromBeat(CurrentSong.Medley.StartBeat) then
      MedleyStart := Max(0, GetTimeFromBeat(CurrentSong.Medley.StartBeat) - MedleyFadeIn);

    MedleyEnd := GetTimeFromBeat(CurrentSong.Medley.EndBeat) + MedleyFadeOut;
  end;

  {*
   * == Background ==
   * We have five types of backgrounds:
   *   + Blank        : Nothing has been set, this is our fallback
   *   + Picture      : Picture has been set, and exists - otherwise we fallback
   *   + Video        : Video has been set, and exists - otherwise we fallback
   *   + Visualization: + Off                 : No visualization
   *                    + WhenNoVideo         : Overwrites blank and picture
   *                    + WhenNoVideoAndImage : Overwrites blank
   *                    + On                  : Overwrites blank, picture and video
   *}

  {*
   * set background to: video
   * Note: ffmpeg / this is also used for many background formats"
   *}
  fShowVisualization := false;
  VideoFile := CurrentSong.Path.Append(CurrentSong.Video);
  if (Ini.VideoEnabled = 1) and CurrentSong.Video.IsSet() and VideoFile.IsFile then
  begin
    fVideoClip := VideoPlayback.Open(VideoFile);
    fCurrentVideo := fVideoClip;
    if (fVideoClip <> nil) then
    begin
      fShowVisualization := false;
      if ScreenSong.Mode = smMedley then
        fCurrentVideo.Position := CurrentSong.VideoGAP + MedleyStart
      else
        fCurrentVideo.Position := CurrentSong.VideoGAP + CurrentSong.Start;
      fCurrentVideo.Play;
    end;
  end;

  {*
   * set background to: picture
   *}
  if (CurrentSong.Background.IsSet) then
  begin
    BgFile := CurrentSong.Path.Append(CurrentSong.Background);
    try
      Tex_Background := Texture.LoadTexture(BgFile);
    except
      Log.LogError('Background could not be loaded: ' + BgFile.ToNative);
      Tex_Background.TexNum := 0;
    end
  end
  else
  begin
    Tex_Background.TexNum := 0;
  end;

  {*
   * set background to: visualization (Overwrites all)
   *}
  if (TVisualizerOption(Ini.VisualizerOption) in [voOn]) then
  begin
    fShowVisualization := true;
    fCurrentVideo := Visualization.Open(PATH_NONE);
    if (fCurrentVideo <> nil) then
      fCurrentVideo.Play;
  end

  {*
   * set background to: visualization (if video and image is not set)
   *}
  else if (TVisualizerOption(Ini.VisualizerOption) in [voWhenNoVideoAndImage]) and
     (not CurrentSong.Background.IsSet) and (fVideoClip = nil) then
  begin
    fShowVisualization := true;
    fCurrentVideo := Visualization.Open(PATH_NONE);
    if fCurrentVideo <> nil then
      fCurrentVideo.Play;
  end

  {*
   * set background to: visualization (Videos are still shown)
   *}
  else if ((TVisualizerOption(Ini.VisualizerOption) in [voWhenNoVideo]) and
     (fVideoClip = nil)) then
  begin
    fShowVisualization := true;
    fCurrentVideo := Visualization.Open(PATH_NONE);
    if fCurrentVideo <> nil then
      fCurrentVideo.Play;
  end;

  // prepare lyrics timer
  LyricsState.Reset();

  if ScreenSong.Mode = smMedley then
  begin
    LyricsState.SetCurrentTime(MedleyStart);
    LyricsState.StartTime := CurrentSong.Gap;
    LyricsState.TotalTime := MedleyEnd;
  end
  else
  begin
    LyricsState.SetCurrentTime(CurrentSong.Start);
    LyricsState.StartTime := CurrentSong.Gap;
    if CurrentSong.Finish > 0 then
      LyricsState.TotalTime := CurrentSong.Finish / 1000
    else
      LyricsState.TotalTime := AudioPlayback.Length;
  end;

  LyricsState.UpdateBeats();

  // prepare and start voice-capture, in developer mode the vocals track of
  // the song can replace the microphones
  if CurrentSong.Vocals.IsSet and VocalsInput.Open(CurrentSong.Path.Append(CurrentSong.Vocals)) then
  begin
    AudioInput.CaptureStop;
    ScoredFromVocals := true;
  end
  else
  begin
    if VocalsInput.Enabled() then
    begin
      if CurrentSong.Vocals.IsSet then
        Log.LogWarn('The vocals file could not be used, the microphones are used instead', 'TScreenSingController.LoadNextSong');
      // the popup takes the input, do not repeat it while a medley is running
      BadPlayer := AudioInputProcessor.CheckPlayersConfig(PlayersPlay);
      if (BadPlayer <> 0) and not MicWarningShown then
      begin
        MicWarningShown := true;
        ScreenPopupError.ShowPopup(
            Format(Language.Translate('ERROR_PLAYER_NO_DEVICE_ASSIGNMENT'),
            [BadPlayer]));
      end;
    end;
    VocalsInput.Close();
    AudioInput.CaptureStart;
  end;

  // start recording the sing feedback of this song
  SingFeedback.StartSong(CurrentSong, VocalsInput.Active, ScreenSong.DuetChange and CurrentSong.isDuet,
      LineCounts);

  // main text
  InitLyrics();

  // set position of line bonus - line bonus end
  // set number of empty sentences for line bonus
  NumEmptySentences[0] := 0;
  NumEmptySentences[1] := 0;

  if (CurrentSong.isDuet) and (PlayersPlay <> 1) then
  begin
    for Index := Low(CurrentSong.Lines[1].Line) to High(CurrentSong.Lines[1].Line) do
    if CurrentSong.Lines[1].Line[Index].TotalNotes = 0 then
      Inc(NumEmptySentences[1]);

    for Index := Low(CurrentSong.Lines[0].Line) to High(CurrentSong.Lines[0].Line) do
    if CurrentSong.Lines[0].Line[Index].TotalNotes = 0 then
      Inc(NumEmptySentences[0]);
  end
  else
  begin
    for Index := Low(CurrentSong.Lines[0].Line) to High(CurrentSong.Lines[0].Line) do
      if CurrentSong.Lines[0].Line[Index].TotalNotes = 0 then
        Inc(NumEmptySentences[0]);
  end;

  eSongLoaded.CallHookChain(False);

  if (ScreenSong.Mode = smMedley) and (PlaylistMedley.CurrentMedleySong>1) then
    onShowFinish;
end;

{ Clears the lyrics and fills their queues from the first line. }
procedure TScreenSingController.InitLyrics();
begin
  Lyrics.Clear(CurrentSong.BPM);
  LyricsDuetP1.Clear(CurrentSong.BPM);
  LyricsDuetP2.Clear(CurrentSong.BPM);

  if (CurrentSong.isDuet) and (PlayersPlay <> 1) then
  begin
    // initialize lyrics by filling its queue
    while (not LyricsDuetP1.IsQueueFull) and
          (LyricsDuetP1.LineCounter <= High(CurrentSong.Lines[0].Line)) do
    begin
      LyricsDuetP1.AddLine(@CurrentSong.Lines[0].Line[LyricsDuetP1.LineCounter]);
    end;

    // initialize lyrics by filling its queue
    while (not LyricsDuetP2.IsQueueFull) and
          (LyricsDuetP2.LineCounter <= High(CurrentSong.Lines[1].Line)) do
    begin
      LyricsDuetP2.AddLine(@CurrentSong.Lines[1].Line[LyricsDuetP2.LineCounter]);
    end;
  end
  else
  begin
    // initialize lyrics by filling its queue
    while (not Lyrics.IsQueueFull) and
          (Lyrics.LineCounter <= High(CurrentSong.Lines[0].Line)) do
    begin
      Lyrics.AddLine(@CurrentSong.Lines[0].Line[Lyrics.LineCounter]);
    end;
  end;

  // kill all stars not killed yet (goldenstarstwinkle mod)
  GoldenRec.SentenceChange(0);
  if (CurrentSong.isDuet) and (PlayersPlay <> 1) then
    GoldenRec.SentenceChange(1);
end;

procedure TScreenSingController.ClearSettings;
begin
  Settings.Finish := False;
  Settings.LyricsVisible := True;
  Settings.NotesVisible := high(Integer);
  Settings.PlayerEnabled := high(Integer);
  Settings.SoundEnabled := True;
end;

{ applies changes of settings record }
procedure TScreenSingController.ApplySettings;
begin
  //
end;

procedure TScreenSingController.EndSong;
begin
  Settings.Finish := True;
end;

procedure TScreenSingController.OnHide;
begin
  // background texture
  if Tex_Background.TexNum > 0 then
    UTexture.Texture.UnLoadTexture(Tex_Background);

  if fShowWebcam then
        begin
          Webcam.Release;
          fShowWebCam:=false;
        end;
  Background.OnFinish;
 // Display.SetCursor; hide cursor
end;

function TScreenSingController.Draw: boolean;
begin
  // a swallowed key whose key up got lost (e.g. the window lost the focus)
  // works again once it is up; all queued events are handled by now
  if (FeedbackSwallowKey <> SDL_SCANCODE_UNKNOWN) and
     (PByteArray(SDL_GetKeyboardState(nil))^[FeedbackSwallowKey] = 0) then
    FeedbackSwallowKey := SDL_SCANCODE_UNKNOWN;
  Result := screenSingViewRef.Draw();
end;

function TScreenSingController.FinishedMusic: boolean;
begin
  Result := AudioPlayback.Finished;
end;

procedure TScreenSingController.Finish;
var
  I, J:     integer;
  len, num: integer;

begin
  // a comment that was not saved is dropped; a pause made by the dialog
  // must not carry over to the next medley song (a pause by the player is
  // kept as before)
  FeedbackDialog.Close();
  if (FeedbackPaused) then
    Paused := false;
  FeedbackPaused := false;

  // before the next medley song is loaded
  WriteSingFeedback();

  AudioInput.CaptureStop;
  VocalsInput.Close();
  AudioPlayback.Stop;
  AudioPlayback.SetSyncSource(nil);

  if (ScreenSong.Mode = smNormal) and (SungPaused = false) and (SungToEnd) and
     (not SongSeeked) and (not ScoredFromVocals) and (Length(DllMan.Websites) > 0) then
  begin
    AutoSendScore;
    AutoSaveScore;
  end;

  LyricsState.Stop();
  LyricsState.SetSyncSource(nil);

  // close video files
  fVideoClip := nil;
  fCurrentVideo := nil;

  // kill all stars and effects
  GoldenRec.KillAll;

  if (Ini.SavePlayback = 1) then
  begin
    Log.BenchmarkStart(0);
    Log.LogVoice(0);
    if (PlayersPlay > 1) then
      Log.LogVoice(1);
    if (PlayersPlay > 2) then
      Log.LogVoice(2);
    Log.BenchmarkEnd(0);
    Log.LogBenchmark('Creating files', 0);
  end;

  SetFontItalic(false);

  if ScreenSong.Mode = smMedley then
  begin
    if not FadeOut then
    begin
      for I := 0 to PlayersPlay - 1 do
        PlaylistMedley.Stats[Length(PlaylistMedley.Stats) - 1].Player[I] := Player[I];

      Inc(PlaylistMedley.CurrentMedleySong);
      if PlaylistMedley.CurrentMedleySong <= PlaylistMedley.NumMedleySongs then
      begin
        LoadNextSong;
      end
      else
      begin
        //build sums
        len := Length(PlaylistMedley.Stats);
        num := PlaylistMedley.NumPlayer;

        SetLength(PlaylistMedley.Stats, len + 1);
        SetLength(PlaylistMedley.Stats[len].Player, num);

        for J := 0 to len - 1 do
        begin
          for I := 0 to num - 1 do
          begin
            PlaylistMedley.Stats[len].Player[I].Score :=
              PlaylistMedley.Stats[len].Player[I].Score +
              PlaylistMedley.Stats[J].Player[I].Score;

            PlaylistMedley.Stats[len].Player[I].ScoreLine :=
              PlaylistMedley.Stats[len].Player[I].ScoreLine +
              PlaylistMedley.Stats[J].Player[I].ScoreLine;

            PlaylistMedley.Stats[len].Player[I].ScoreGolden :=
              PlaylistMedley.Stats[len].Player[I].ScoreGolden +
              PlaylistMedley.Stats[J].Player[I].ScoreGolden;

            PlaylistMedley.Stats[len].Player[I].ScoreInt :=
              PlaylistMedley.Stats[len].Player[I].ScoreInt +
              PlaylistMedley.Stats[J].Player[I].ScoreInt;

            PlaylistMedley.Stats[len].Player[I].ScoreLineInt :=
              PlaylistMedley.Stats[len].Player[I].ScoreLineInt +
              PlaylistMedley.Stats[J].Player[I].ScoreLineInt;

            PlaylistMedley.Stats[len].Player[I].ScoreGoldenInt :=
              PlaylistMedley.Stats[len].Player[I].ScoreGoldenInt +
              PlaylistMedley.Stats[J].Player[I].ScoreGoldenInt;

            PlaylistMedley.Stats[len].Player[I].ScoreTotalInt :=
              PlaylistMedley.Stats[len].Player[I].ScoreTotalInt +
              PlaylistMedley.Stats[J].Player[I].ScoreTotalInt;
          end; //of for I
        end; //of for J

        //build mean on sum
        for I := 0 to num - 1 do
        begin
          PlaylistMedley.Stats[len].Player[I].Score := round(
            PlaylistMedley.Stats[len].Player[I].Score / len);

          PlaylistMedley.Stats[len].Player[I].ScoreLine := round(
            PlaylistMedley.Stats[len].Player[I].ScoreLine / len);

          PlaylistMedley.Stats[len].Player[I].ScoreGolden := round(
            PlaylistMedley.Stats[len].Player[I].ScoreGolden / len);

          PlaylistMedley.Stats[len].Player[I].ScoreInt := round(
            PlaylistMedley.Stats[len].Player[I].ScoreInt / len);

          PlaylistMedley.Stats[len].Player[I].ScoreLineInt := round(
            PlaylistMedley.Stats[len].Player[I].ScoreLineInt / len);

          PlaylistMedley.Stats[len].Player[I].ScoreGoldenInt := round(
            PlaylistMedley.Stats[len].Player[I].ScoreGoldenInt / len);

          PlaylistMedley.Stats[len].Player[I].ScoreTotalInt := round(
            PlaylistMedley.Stats[len].Player[I].ScoreTotalInt / len);
        end;

        Party.CallAfterSing;
        FadeOut:=true;
      end;
    end;
  end
  else
  begin
    SetLength(PlaylistMedley.Stats, 1);
    SetLength(PlaylistMedley.Stats[0].Player, PlayersPlay);
    for I := 0 to PlayersPlay - 1 do
      PlaylistMedley.Stats[0].Player[I] := Player[I];

    PlaylistMedley.Stats[0].SongArtist := CurrentSong.Artist;
    PlaylistMedley.Stats[0].SongTitle := CurrentSong.Title;

    if not FadeOut then
      Party.CallAfterSing;

    FadeOut := true;
  end;

end;

{ Returns the line of track CP that a mark at Beat refers to, or -1 if no
  line of the track has started yet: a line whose notes are being sung
  (the latest such line if lines overlap), else the line that ended last,
  as the player reacts to what was just heard. Distance is 0 for an active
  line, else the number of beats since its end (end beat exclusive). }
function MarkLineAt(CP, Beat: integer; out Distance: integer): integer;
var
  Index:     integer;
  LineEnd:   integer;
  LastEnd:   integer;
begin
  Result := -1;
  Distance := High(integer);
  LastEnd := Low(integer);
  for Index := 0 to CurrentSong.Lines[CP].High do
  begin
    with CurrentSong.Lines[CP].Line[Index] do
    begin
      // lines without notes or not started yet
      if (HighNote < 0) or (Beat < Note[0].Start) then
        Continue;
    end;
    LineEnd := LineEndBeat(CurrentSong.Lines[CP].Line[Index]);
    if (Beat < LineEnd) then
    begin
      // active: the latest active line wins
      Result := Index;
      Distance := 0;
    end
    else if (Distance > 0) and (LineEnd >= LastEnd) then
    begin
      // ended: the line that ended last wins, unless a line is active
      Result := Index;
      LastEnd := LineEnd;
      Distance := Beat - LineEnd + 1;
    end;
  end;
end;

{ The beat and song time a mark refers to now; false before the screen is
  shown. }
function TScreenSingController.CurrentMarkBeat(out Beat: integer; out Time: real): boolean;
begin
  Result := false;
  Beat := 0;
  Time := 0;
  // the lyrics timer must not be triggered before the screen is shown
  if (not ShowFinish) or (CurrentSong = nil) then
    Exit;

  // beat and lines from one time sample, the beats of LyricsState are
  // only updated on the next frame (e.g. right after a restart)
  Time := LyricsState.GetCurrentTime();
  Beat := Floor(GetMidBeat(Time - LyricsState.StartTime / 1000));
  Result := true;
end;

{ Finds the lines a mark refers to, see MarkLineAt: per track the line
  index or -1. In duets the active line is taken (both if both tracks are
  singing), else the line that ended last. False if no line has started. }
function TScreenSingController.FindMarkTargets(out Targets: array of integer; out Beat: integer;
    out Time: real): boolean;
var
  MaxCP, CP:         integer;
  BestDistance:      integer;
  Candidate:         array [0..1] of integer;
  CandidateDistance: array [0..1] of integer;
begin
  Result := false;
  for CP := 0 to High(Targets) do
    Targets[CP] := -1;
  if not CurrentMarkBeat(Beat, Time) then
    Exit;

  MaxCP := 0;
  if (CurrentSong.isDuet) and (PlayersPlay <> 1) then
    MaxCP := 1;

  Candidate[0] := -1;
  Candidate[1] := -1;
  CandidateDistance[0] := High(integer);
  CandidateDistance[1] := High(integer);
  BestDistance := High(integer);
  for CP := 0 to MaxCP do
  begin
    Candidate[CP] := MarkLineAt(CP, Beat, CandidateDistance[CP]);
    if (Candidate[CP] >= 0) and (CandidateDistance[CP] < BestDistance) then
      BestDistance := CandidateDistance[CP];
  end;

  for CP := 0 to MaxCP do
    if (Candidate[CP] >= 0) and (CandidateDistance[CP] = BestDistance) and (CP <= High(Targets)) then
    begin
      Targets[CP] := Candidate[CP];
      Result := true;
    end;
end;

{ The number of a line as shown to the players, e.g. "Line 23 / 95", with
  the chart part in duets, e.g. "P2  Line 23 / 95". The number is 1-based. }
function TScreenSingController.FeedbackLineLabel(CP, LineIndex: integer; WithPart: boolean): UTF8String;
var
  Number: UTF8String;
begin
  if (LineIndex >= 0) then
    Number := IntToStr(LineIndex + 1)
  else
    Number := '-';
  // the lines of the song file, also in a medley that sings only some of them
  Result := Format(Language.Translate('SING_FEEDBACK_LINE_NUMBER'),
      [Number, SingFeedback.LineCount(CP)]);
  if (WithPart) then
    Result := 'P' + IntToStr(SingFeedback.PartOfTrack(CP)) + '  ' + Result;
end;

{ Ignores the key until it is released, see FeedbackSwallowKey. Text input
  (CharCode) also ignores the character, e.g. the "m" repeated by the M
  key. }
procedure TScreenSingController.SwallowFeedbackKey(PressedKey: cardinal; CharCode: UCS4Char);
begin
  FeedbackSwallowChar := UCS4UpperCase(CharCode);
  FeedbackSwallowKey := SDL_GetScancodeFromKey(PressedKey);
end;

function TScreenSingController.FeedbackKeySwallowed(PressedKey: cardinal; CharCode: UCS4Char): boolean;
begin
  Result := false;
  if (FeedbackSwallowKey = SDL_SCANCODE_UNKNOWN) then
    Exit;
  // the latch is cleared when the key goes up (FeedbackKeyReleased), so the
  // auto repeats queued before that are still ignored
  if (CharCode <> 0) then
    Result := (FeedbackSwallowChar <> 0) and (UCS4UpperCase(CharCode) = FeedbackSwallowChar)
  else
    Result := (SDL_GetScancodeFromKey(PressedKey) = FeedbackSwallowKey);
end;

procedure TScreenSingController.FeedbackKeyReleased(Scancode: TSDL_ScanCode);
begin
  if (Scancode = FeedbackSwallowKey) then
    FeedbackSwallowKey := SDL_SCANCODE_UNKNOWN;
end;

{ Opens the comment dialog for the line currently sung (see FindMarkTargets)
  and pauses the song. A line that is already marked shows its mark. }
procedure TScreenSingController.OpenFeedbackDialog();
var
  CP:         integer;
  Title:      UTF8String;
  Lyric:      UTF8String;
  WasMarked:  boolean;
  Categories: TFeedbackCategories;
  Comment:    UTF8String;
begin
  if (FeedbackDialog.Visible) or
     (not FindMarkTargets(FeedbackTargets, FeedbackBeat, FeedbackTime)) then
    Exit;

  Title := '';
  Lyric := '';
  WasMarked := false;
  Categories := [];
  Comment := '';
  for CP := 0 to 1 do
  begin
    if (FeedbackTargets[CP] < 0) then
      Continue;
    if (Title <> '') then
      Title := Title + ', ';
    Title := Title + FeedbackLineLabel(CP, FeedbackTargets[CP], CurrentSong.isDuet);
    if (Lyric <> '') then
      Lyric := Lyric + '  /  ';
    Lyric := Lyric + CurrentSong.Lines[CP].Line[FeedbackTargets[CP]].Lyric;
    // the first marked line fills the dialog
    if (not WasMarked) and SingFeedback.GetMark(CP, FeedbackTargets[CP], Categories, Comment) then
      WasMarked := true;
  end;
  Title := Format(Language.Translate('SING_FEEDBACK_DIALOG_TITLE'), [Title]);

  if (not Paused) then
  begin
    Pause;
    FeedbackPaused := true;
  end;
  FeedbackDialog.Open(Title, Lyric, WasMarked, Categories, Comment);
end;

{ Applies the result of the comment dialog: saves or removes the mark of
  the lines, closes the dialog and resumes the song if the dialog paused
  it. Nothing happens for fdrNone. }
procedure TScreenSingController.CloseFeedbackDialog(DialogResult: TFeedbackDialogResult);
var
  CP: integer;
  Ok: boolean;
begin
  if (DialogResult = fdrNone) then
    Exit;

  // both lines of a duet are written as one, or not at all
  Ok := true;
  if (DialogResult in [fdrSave, fdrRemove]) then
    SingFeedback.BeginChanges();
  for CP := 0 to 1 do
  begin
    if (FeedbackTargets[CP] < 0) then
      Continue;
    case DialogResult of
      fdrSave:
        Ok := SingFeedback.SaveMark(CP, FeedbackTargets[CP], FeedbackBeat, FeedbackTime,
            CurrentSong.Lines[CP].Line[FeedbackTargets[CP]],
            FeedbackDialog.Categories, FeedbackDialog.Comment) and Ok;
      fdrRemove:
        // a line of a duet that was not marked has nothing to remove
        if SingFeedback.IsLineMarked(CP, FeedbackTargets[CP]) then
          Ok := SingFeedback.RemoveMark(CP, FeedbackTargets[CP], FeedbackBeat, FeedbackTime) and Ok;
    end;
  end;
  if (DialogResult in [fdrSave, fdrRemove]) then
  begin
    if (Ok) then
      Ok := SingFeedback.CommitChanges()
    else
      SingFeedback.CancelChanges();
  end;

  FeedbackDialog.Close();
  case DialogResult of
    fdrSave:
      if (Ok) then
        screenSingViewRef.WriteMessage(Language.Translate('SING_FEEDBACK_LINE_MARKED'))
      else
        screenSingViewRef.WriteMessage(Language.Translate('SING_FEEDBACK_NOT_SAVED'));
    fdrRemove:
      if (Ok) then
        screenSingViewRef.WriteMessage(Language.Translate('SING_FEEDBACK_MARK_REMOVED'))
      else
        screenSingViewRef.WriteMessage(Language.Translate('SING_FEEDBACK_NOT_SAVED'));
  end;

  if (FeedbackPaused) then
  begin
    FeedbackPaused := false;
    if (Paused) then
      Pause;
  end;
end;

{ Developer mode: shows the number of the current line in the top right
  corner, per track in duets (the line being sung, else the line that ended
  last, see MarkLineAt), marked lines in another color. }
procedure TScreenSingController.DrawFeedbackOverlay();
var
  Targets:  array [0..1] of integer;
  Distance: integer;
  Beat:     integer;
  Time:     real;
  HasBeat:  boolean;
  MaxCP:    integer;
  CP:       integer;
  Rows:     array of UTF8String;
  Marked:   array of boolean;
begin
  if (Ini.DeveloperMode <> 1) or (CurrentSong = nil) or (Length(CurrentSong.Lines) = 0) then
    Exit;

  MaxCP := 0;
  if (CurrentSong.isDuet) and (PlayersPlay <> 1) and (Length(CurrentSong.Lines) > 1) then
    MaxCP := 1;
  HasBeat := CurrentMarkBeat(Beat, Time);
  SetLength(Rows, MaxCP + 1);
  SetLength(Marked, MaxCP + 1);
  for CP := 0 to MaxCP do
  begin
    Targets[CP] := -1;
    if (HasBeat) then
      Targets[CP] := MarkLineAt(CP, Beat, Distance);
    Rows[CP] := FeedbackLineLabel(CP, Targets[CP], CurrentSong.isDuet);
    Marked[CP] := (Targets[CP] >= 0) and SingFeedback.IsLineMarked(CP, Targets[CP]);
    if (Marked[CP]) then
      Rows[CP] := Rows[CP] + '  ' + Language.Translate('SING_FEEDBACK_MARKED_TAG');
  end;
  DrawFeedbackLineInfo(Rows, Marked);
end;

{ Writes the sing feedback file of the current song, see USingFeedback. }
procedure TScreenSingController.WriteSingFeedback();
var
  Players: array of TFeedbackPlayer;
  I:       integer;
begin
  // also called on quit, when the song may have been finished long ago
  if (not SingFeedback.Recording) then
    Exit;

  SetLength(Players, PlayersPlay);
  for I := 0 to PlayersPlay - 1 do
  begin
    if (I + 1 <= High(PlayerNames)) then
      Players[I].Name := PlayerNames[I + 1]
    else
      Players[I].Name := '';
    // the hit rule of NewNote: the tone range comes from the player's level
    // in normal mode and from the difficulty in the other modes, the player
    // level 3 makes every compared note a hit in every mode
    if (ScreenSong.Mode = smNormal) then
      Players[I].Level := Ini.PlayerLevel[I]
    else
      Players[I].Level := Ini.Difficulty;
    Players[I].ToneRange := 2 - Players[I].Level;
    Players[I].ForcedHits := (Ini.PlayerLevel[I] = 3);
  end;
  SingFeedback.FinishSong(CurrentSong, Players);
end;

procedure TScreenSingController.OnSentenceEnd(CP: integer; SentenceIndex: cardinal); //ToDo: split and redo
var
  PlayerIndex: byte;
  CurrentPlayer: PPLayer;
  CurrentScore: real;
  Line:      PLine;
  LinePerfection: real;  // perfection of singing performance on the current line
  Rating:    integer;
  LineScore: real;
  LineBonus: real;
  MaxSongScore: integer; // max. points for the song (without line bonus)
  MaxLineScore: real;    // max. points for the current line
  // Index: integer;
const
  // TODO: move this to a better place
  MAX_LINE_RATING = 8;        // max. rating for singing performance
begin
  Line := @CurrentSong.Lines[CP].Line[SentenceIndex];

  // check for empty sentence
  if Line.TotalNotes <= 0 then
    Exit;

  // set max song score
  if Ini.LineBonus = 0 then
    MaxSongScore := MAX_SONG_SCORE
  else
    MaxSongScore := MAX_SONG_SCORE - MAX_SONG_LINE_BONUS;

  // Note: ScoreValue is the sum of all note values of the song
  MaxLineScore := MaxSongScore * (Line.TotalNotes / CurrentSong.Lines[CP].ScoreValue);

  for PlayerIndex := 0 to High(Player) do
  begin
    //PlayerIndex := Index;

    if (not CurrentSong.isDuet) or (PlayerIndex mod 2 = CP) or (PlayersPlay = 1)then
    begin
      CurrentPlayer := @Player[PlayerIndex];
      CurrentScore  := CurrentPlayer.Score + CurrentPlayer.ScoreGolden;

      // line bonus

      // points for this line
      LineScore := CurrentScore - CurrentPlayer.ScoreLast;

      // check for lines with low points
      if MaxLineScore <= 2 then
        LinePerfection := 1
      else
        // determine LinePerfection
        // Note: the "+2" extra points are a little bonus so the player does not
        // have to be that perfect to reach the bonus steps.
        LinePerfection := LineScore / (MaxLineScore - 2);

      // clamp LinePerfection to range [0..1]
      if LinePerfection < 0 then
        LinePerfection := 0
      else if LinePerfection > 1 then
        LinePerfection := 1;

      // add line-bonus if enabled
      if Ini.LineBonus > 0 then
      begin
        // line-bonus points (same for each line, no matter how long the line is)
        LineBonus := MAX_SONG_LINE_BONUS / (Length(CurrentSong.Lines[CP].Line) -
          NumEmptySentences[CP]);
        // apply line-bonus
        CurrentPlayer.ScoreLine :=
          CurrentPlayer.ScoreLine + LineBonus * LinePerfection;
        CurrentPlayer.ScoreLineInt := Floor(Round(CurrentPlayer.ScoreLine) / 10) * 10;
        // update total score
        CurrentPlayer.ScoreTotalInt :=
          CurrentPlayer.ScoreInt +
          CurrentPlayer.ScoreGoldenInt
          + CurrentPlayer.ScoreLineInt;

        // spawn rating pop-up
        Rating := Round(LinePerfection * MAX_LINE_RATING);
        Scores.SpawnPopUp(PlayerIndex, Rating, CurrentPlayer.ScoreTotalInt);
      end
      else
        Scores.RaiseScore(PlayerIndex, CurrentPlayer.ScoreTotalInt);

      // PerfectLineTwinkle (effect), part 1
      if Ini.EffectSing = 1 then
        CurrentPlayer.LastSentencePerfect := (LinePerfection >= 1);

      // refresh last score
      CurrentPlayer.ScoreLast := CurrentScore;
    end;
  end;

  // PerfectLineTwinkle (effect), part 2
  if Ini.EffectSing = 1 then
  begin
    GoldenRec.SpawnPerfectLineTwinkle;

    for PlayerIndex := 0 to High(Player) do
    begin
      CurrentPlayer := @Player[PlayerIndex];
      CurrentPlayer.LastSentencePerfect := false;
    end;
  end;

end;

 // Called on sentence change
 // SentenceIndex: index of the new active sentence
procedure TScreenSingController.OnSentenceChange(CP: integer; SentenceIndex: cardinal);  //ToDo: split and redo
var
  tmp_Lyric: TLyricEngine;
begin
  // goldenstarstwinkle
  GoldenRec.SentenceChange(CP);

  if (CurrentSong.isDuet) and (PlayersPlay <> 1) then
  begin
    if (CP = 1) then
      tmp_Lyric := LyricsDuetP2
    else
      tmp_Lyric := LyricsDuetP1;
  end
  else
    tmp_Lyric := Lyrics;

  // fill lyrics queue and set upper line to the current sentence
  while (tmp_Lyric.GetUpperLineIndex() < SentenceIndex) or
    (not tmp_Lyric.IsQueueFull) do
  begin
    // add the next line to the queue or a dummy if no more lines are available
    if (tmp_Lyric.LineCounter <= High(CurrentSong.Lines[CP].Line)) then
    begin
      tmp_Lyric.AddLine(@CurrentSong.Lines[CP].Line[tmp_Lyric.LineCounter]);
    end
    else
      tmp_Lyric.AddLine(nil);
  end;

end;

function TLyricsSyncSource.GetClock(): real;
begin
  Result := LyricsState.GetCurrentTime();
end;

function TMusicSyncSource.GetClock(): real;
begin
  Result := AudioPlayback.Position;
end;

procedure TScreenSingController.UpdateMedleyStats(medley_end: boolean);   //TODO: view or controller? unsure
var
  len, num, I : integer;

begin
  len := Length(PlaylistMedley.Stats);
  num := PlaylistMedley.NumPlayer;

  if (PlaylistMedley.CurrentMedleySong > len) and
    (PlaylistMedley.CurrentMedleySong <= PlaylistMedley.NumMedleySongs) then
  begin
    inc(len);
    SetLength(PlaylistMedley.Stats, len);
    SetLength(PlaylistMedley.Stats[len - 1].Player, num);
    PlaylistMedley.Stats[len-1].SongArtist := CurrentSong.Artist;
    PlaylistMedley.Stats[len-1].SongTitle := CurrentSong.Title;
  end;

  if PlaylistMedley.CurrentMedleySong <= PlaylistMedley.NumMedleySongs then
    for I := 0 to num - 1 do
      PlaylistMedley.Stats[len - 1].Player[I] := Player[I];
end;


procedure TScreenSingController.AutoSendScore;
var
  SendInfo: TSendInfo;
  SendStatus: byte;
  Send: boolean;
  TotalScore: integer;
  PlayerIndex, IndexWeb, IndexUser: integer;
begin
  for PlayerIndex := 1 to PlayersPlay do
  begin
    for IndexWeb := 0 to High(DataBase.NetworkUser) do
    begin
      for IndexUser := 0 to High(DataBase.NetworkUser[IndexWeb].Userlist) do
      begin
        Send := false;
        TotalScore := player[PlayerIndex - 1].ScoreInt + player[PlayerIndex - 1].ScoreLineInt + player[PlayerIndex - 1].ScoreGoldenInt;
        if
          (UIni.Ini.PlayerLevel[PlayerIndex] <> 3)
          and (UDatabase.DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoMode = 1)
          and (UDatabase.DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoPlayer = PlayerIndex - 1)
        then
          case (Act_Level) of
            0: Send := (TotalScore >= DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoScoreEasy);
            1: Send := (TotalScore >= DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoScoreMedium);
            2: Send := (TotalScore >= DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoScoreHard);
          end;

        if (Send) then
        begin

          DllMan.LoadWebsite(IndexWeb);

          SendInfo.Username := DataBase.NetworkUser[IndexWeb].UserList[IndexUser].Username;
          SendInfo.Password := DataBase.NetworkUser[IndexWeb].UserList[IndexUser].Password;
          SendInfo.ScoreInt := player[PlayerIndex - 1].ScoreInt;
          SendInfo.ScoreLineInt := player[PlayerIndex - 1].ScoreLineInt;
          SendInfo.ScoreGoldenInt := player[PlayerIndex - 1].ScoreGoldenInt;
          SendInfo.MD5Song := Act_MD5Song;
          SendInfo.Level := Act_Level;
          SendInfo.Name := player[PlayerIndex - 1].Name;

          SendStatus := DllMan.WebsiteSendScore(SendInfo);

          case SendStatus of
            0: ScreenPopupError.ShowPopup(Language.Translate('WEBSITE_NO_CONNECTION'));
            2: ScreenPopupError.ShowPopup(Language.Translate('WEBSITE_LOGIN_ERROR'));
            3: ScreenPopupInfo.ShowPopup(Language.Translate('WEBSITE_OK_SEND'));
            4: ScreenPopupError.ShowPopup(Language.Translate('WEBSITE_ERROR_SCORE'));
            5: ScreenPopupError.ShowPopup(Language.Translate('WEBSITE_ERROR_SCORE_DUPLICATED'));
            7: ScreenPopupError.ShowPopup(Language.Translate('WEBSITE_ERROR_SONG'));
          end;

       end;
      end;
    end;
  end;
end;

procedure TScreenSingController.AutoSaveScore;
var
  SendInfo: TSendInfo;
  ScoreFile: TextFile;
  EncryptText: string;
  WebName: UTF8String;
  Save: boolean;
  TotalScore: integer;
  PlayerIndex, IndexWeb, IndexUser: integer;
begin
  for PlayerIndex := 1 to PlayersPlay do
  begin
    for IndexWeb := 0 to High(DataBase.NetworkUser) do
    begin
      for IndexUser := 0 to High(DataBase.NetworkUser[IndexWeb].Userlist) do
      begin
        Save := false;
        TotalScore := player[PlayerIndex - 1].ScoreInt + player[PlayerIndex - 1].ScoreLineInt + player[PlayerIndex - 1].ScoreGoldenInt;
        if
          (UIni.Ini.PlayerLevel[PlayerIndex] <> 3)
          and (UDataBase.DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoMode = 2)
          and (UDataBase.DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoPlayer = PlayerIndex - 1)
        then
          case (Act_Level) of
            0: Save := (TotalScore >= DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoScoreEasy);
            1: Save := (TotalScore >= DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoScoreMedium);
            2: Save := (TotalScore >= DataBase.NetworkUser[IndexWeb].UserList[IndexUser].AutoScoreHard);
          end;

        if (Save) then
        begin

          DllMan.LoadWebsite(IndexWeb);

          SendInfo.Username := DataBase.NetworkUser[IndexWeb].UserList[IndexUser].Username;
          SendInfo.Password := DataBase.NetworkUser[IndexWeb].UserList[IndexUser].Password;
          SendInfo.ScoreInt := player[PlayerIndex - 1].ScoreInt;
          SendInfo.ScoreLineInt := player[PlayerIndex - 1].ScoreLineInt;
          SendInfo.ScoreGoldenInt := player[PlayerIndex - 1].ScoreGoldenInt;
          SendInfo.MD5Song := Act_MD5Song;
          SendInfo.Level := Act_Level;
          SendInfo.Name := player[PlayerIndex - 1].Name;

          WebName := DataBase.NetworkUser[IndexWeb].Website;
          EncryptText := DllMan.WebsiteEncryptScore(SendInfo);

          AssignFile(ScoreFile, WebScoresPath.Append(WebName + '.usc').ToNative);

          if FileExists(WebScoresPath.Append(WebName + '.usc').ToNative) then
            Append(ScoreFile)
          else
            Rewrite(ScoreFile);

          WriteLn(ScoreFile, DatetoStr(Now) + '|' + TimetoStr(Now) + '|' + EncryptText);

          Flush(ScoreFile);
          Close(ScoreFile);

          ScreenPopupInfo.ShowPopup(Language.Translate('WEBSITE_SAVE_SCORE'));

       end;
      end;
    end;
  end;
end;

function TScreenSingController.ParseMouse(MouseButton: integer;
                                BtnDown: boolean;
				X, Y: integer): boolean;
begin
  Result := true;
  if (FeedbackDialog.Visible) then
  begin
    TransferMouseCords(X, Y);
    CloseFeedbackDialog(FeedbackDialog.ParseMouse(MouseButton, BtnDown, X, Y));
    Exit;
  end;
  if (MouseButton = SDL_BUTTON_RIGHT) and BtnDown then
    ParseInput(SDLK_ESCAPE, 0, true);
end;

end.
