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

unit USingFeedbackDialog;

{**
 * The comment dialog of the sing feedback (key M in the sing screen):
 * categories, a free text and the buttons Save, Cancel and Remove mark.
 * Also draws the line numbers shown in developer mode.
 *
 * It is drawn directly with OpenGL in the 800x600 render coordinates on
 * top of the sing screen, so it does not depend on the theme.
 *}

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  SysUtils,
  USingFeedback;

type
  TFeedbackDialogResult = (fdrNone, fdrSave, fdrCancel, fdrRemove);
  TFeedbackDialogFocus = (fdfText, fdfSave, fdfCancel, fdfRemove);
  TTextLines = array of UTF8String;

  TSingFeedbackDialog = class
    private
      fVisible:    boolean;
      fTitle:      UTF8String;
      fLyric:      UTF8String;
      fWasMarked:  boolean;
      fCategories: TFeedbackCategories;
      fComment:    UTF8String;
      fFocus:      TFeedbackDialogFocus;
      fHover:      integer; // button or category under the mouse, -1 for none
      fScroll:     integer; // wrapped lines scrolled up from the end of the text
      fWrapped:    TTextLines;
      fWrappedFor: UTF8String; // the text fWrapped belongs to
      fWrapValid:  boolean;

      procedure AddText(const Text: UTF8String);
      procedure DeleteLastChar();
      procedure Paste();
      procedure ToggleCategory(Category: TFeedbackCategory);
      procedure MoveFocus(Forward: boolean);
      procedure ScrollBy(Lines: integer);
      procedure UpdateWrap();
      function FocusResult(): TFeedbackDialogResult;
      function ButtonVisible(Focus: TFeedbackDialogFocus): boolean;
      function HitTest(X, Y: real): integer;
    public
      constructor Create();
      { Shows the dialog. Title names the line(s), Lyric is the text of the
        line, WasMarked shows the Remove mark button. }
      procedure Open(const Title, Lyric: UTF8String; WasMarked: boolean;
          Categories: TFeedbackCategories; const Comment: UTF8String);
      procedure Close();
      { Handles a key; the result tells the caller to save, cancel or remove. }
      function ParseInput(PressedKey: cardinal; CharCode: UCS4Char): TFeedbackDialogResult;
      { Handles the mouse, X and Y in render coordinates (800x600). }
      function ParseMouse(MouseButton: integer; BtnDown: boolean; X, Y: real): TFeedbackDialogResult;
      procedure Draw();

      property Visible: boolean read fVisible;
      property Categories: TFeedbackCategories read fCategories;
      property Comment: UTF8String read fComment;
  end;

{ Draws the line numbers of developer mode in the top right corner, one row
  per entry. Marked rows are drawn in another color. }
procedure DrawFeedbackLineInfo(const Rows: array of UTF8String; const Marked: array of boolean);

implementation

uses
  Math,
  sdl2,
  dglOpenGL,
  TextGL,
  UCommon,
  UGraphic,
  ULanguage,
  UUnicodeUtils;

const
  // dialog layout in render coordinates
  DIALOG_X = 80;
  DIALOG_Y = 70;
  DIALOG_W = 640;
  DIALOG_H = 460;
  PADDING = 20;

  TITLE_SIZE = 26;
  LYRIC_SIZE = 18;
  LABEL_SIZE = 18;
  TEXT_SIZE = 19;
  HELP_SIZE = 15;
  BUTTON_SIZE = 20;

  CATEGORY_Y = DIALOG_Y + 84;
  CATEGORY_ROW_H = 28;
  CATEGORY_COL_W = (DIALOG_W - 2 * PADDING) div 2;
  CHECKBOX_SIZE = 16;

  COMMENT_LABEL_Y = DIALOG_Y + 148;
  TEXTBOX_Y = DIALOG_Y + 172;
  TEXTBOX_H = 176;
  TEXT_LINE_H = 23;
  TEXT_VISIBLE_LINES = 7;

  BUTTON_Y = DIALOG_Y + 362;
  BUTTON_H = 36;
  BUTTON_W = 150;
  REMOVE_BUTTON_W = 220;

  HELP_Y = DIALOG_Y + 408;

  // hit test codes besides the categories (0..3)
  HIT_TEXT = 10;
  HIT_SAVE = 11;
  HIT_CANCEL = 12;
  HIT_REMOVE = 13;

  CATEGORY_KEYS: array [TFeedbackCategory] of UTF8String = ('F1', 'F2', 'F3', 'F4');
  CATEGORY_LABELS: array [TFeedbackCategory] of UTF8String = (
    'SING_FEEDBACK_CATEGORY_TIMING', 'SING_FEEDBACK_CATEGORY_PITCH',
    'SING_FEEDBACK_CATEGORY_NOT_SUNG', 'SING_FEEDBACK_CATEGORY_OTHER');

{ drawing helpers }

procedure FillRect(X, Y, W, H: real; R, G, B, A: real);
begin
  glDisable(GL_TEXTURE_2D);
  glEnable(GL_BLEND);
  glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
  glColor4f(R, G, B, A);
  glBegin(GL_QUADS);
    glVertex2f(X, Y);
    glVertex2f(X, Y + H);
    glVertex2f(X + W, Y + H);
    glVertex2f(X + W, Y);
  glEnd();
end;

procedure FrameRect(X, Y, W, H: real; R, G, B, A: real; Thickness: real = 2);
begin
  FillRect(X, Y, W, Thickness, R, G, B, A);
  FillRect(X, Y + H - Thickness, W, Thickness, R, G, B, A);
  FillRect(X, Y + Thickness, Thickness, H - 2 * Thickness, R, G, B, A);
  FillRect(X + W - Thickness, Y + Thickness, Thickness, H - 2 * Thickness, R, G, B, A);
end;

procedure Triangle(X, Y, Size: real; Up: boolean; R, G, B, A: real);
begin
  glDisable(GL_TEXTURE_2D);
  glEnable(GL_BLEND);
  glColor4f(R, G, B, A);
  glBegin(GL_TRIANGLES);
  if (Up) then
  begin
    glVertex2f(X, Y + Size);
    glVertex2f(X + Size, Y + Size);
    glVertex2f(X + Size / 2, Y);
  end
  else
  begin
    glVertex2f(X, Y);
    glVertex2f(X + Size, Y);
    glVertex2f(X + Size / 2, Y + Size);
  end;
  glEnd();
end;

procedure SetFont(Style: integer; Size: real);
begin
  SetFontStyle(Style);
  SetFontItalic(false);
  SetFontReflection(false, 0);
  SetFontSize(Size);
end;

procedure PrintAt(X, Y: real; const Text: UTF8String; R, G, B, A: real);
begin
  glColor4f(R, G, B, A);
  SetFontPos(X, Y);
  glPrint(Text);
end;

{ Shortens Text with "..." so it fits into Width with the current font. }
function FitText(const Text: UTF8String; Width: real): UTF8String;
var
  Lo, Hi, Mid: integer;
begin
  Result := Text;
  if (glTextWidth(Result) <= Width) then
    Exit;
  // the longest start that fits with "...", by bisection: a few
  // measurements per frame instead of one per character
  Lo := 0;
  Hi := LengthUTF8(Text) - 1;
  while (Lo < Hi) do
  begin
    Mid := (Lo + Hi + 1) div 2;
    if (glTextWidth(UTF8Copy(Text, 1, Mid) + '...') <= Width) then
      Lo := Mid
    else
      Hi := Mid - 1;
  end;
  Result := UTF8Copy(Text, 1, Lo) + '...';
end;

procedure AppendLine(var Lines: TTextLines; const Line: UTF8String);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Line;
end;

{ The number of characters at the start of Word that fit into Width with
  the current font, at least 1 so a glyph wider than the box cannot stall
  the wrapping. Guess (e.g. the length of the previous line) bounds the
  search, which grows from there and then bisects, so long words without
  spaces cost a few measurements per line instead of one per character. }
function FittingPrefix(const Word: UTF8String; Width: real; Guess: integer): integer;
var
  Len, Lo, Hi, Mid: integer;
begin
  Len := LengthUTF8(Word);
  Lo := 1;
  Hi := Min(Len, Max(Guess, 8));
  while (Hi < Len) and (glTextWidth(UTF8Copy(Word, 1, Hi)) <= Width) do
  begin
    Lo := Hi;
    Hi := Min(Len, Hi * 2);
  end;
  while (Lo < Hi) do
  begin
    Mid := (Lo + Hi + 1) div 2;
    if (glTextWidth(UTF8Copy(Word, 1, Mid)) <= Width) then
      Lo := Mid
    else
      Hi := Mid - 1;
  end;
  Result := Max(1, Lo);
end;

{ Breaks a paragraph into lines that fit into Width with the current font:
  at spaces, and anywhere within words that are too long. }
procedure WrapParagraph(const Paragraph: UTF8String; Width: real; var Lines: TTextLines);
var
  Line:      UTF8String;
  Word:      UTF8String;
  Candidate: UTF8String;
  Rest:      UTF8String;
  SpacePos:  integer;
  Keep:      integer;
begin
  Line := '';
  Rest := Paragraph;
  repeat
    SpacePos := Pos(' ', Rest);
    if (SpacePos > 0) then
    begin
      Word := Copy(Rest, 1, SpacePos - 1);
      Delete(Rest, 1, SpacePos);
    end
    else
    begin
      Word := Rest;
      Rest := '';
    end;

    if (Line = '') then
      Candidate := Word
    else
      Candidate := Line + ' ' + Word;
    if (glTextWidth(Candidate) <= Width) then
      Line := Candidate
    else
    begin
      if (Line <> '') then
        AppendLine(Lines, Line);
      // a word wider than the box is broken anywhere
      Keep := 0;
      repeat
        Keep := FittingPrefix(Word, Width, Keep);
        if (Keep >= LengthUTF8(Word)) then
          Break;
        AppendLine(Lines, UTF8Copy(Word, 1, Keep));
        Word := UTF8Copy(Word, Keep + 1);
      until false;
      Line := Word;
    end;
    // a trailing space stays visible, so the cursor moves when it is typed
    if (SpacePos > 0) and (Rest = '') then
      Line := Line + ' ';
  until (Rest = '');
  AppendLine(Lines, Line);
end;

{ True for a character that can go into the comment: any code point
  except control characters (C0, DEL, C1), the line and paragraph
  separators and surrogates. Unlike
  IsPrintableChar it keeps characters beyond U+FFFF (e.g. U+20000). }
function IsCommentChar(Ch: UCS4Char): boolean;
begin
  Result := (Ch >= $20) and not ((Ch >= $7F) and (Ch <= $9F)) and
      (Ch <> $2028) and (Ch <> $2029) and not ((Ch >= $D800) and (Ch <= $DFFF));
end;

{ The characters of Text that can go into the comment, others are
  dropped. }
function PrintableText(const Text: UTF8String): UTF8String;
var
  Chars: UCS4String;
  Index: integer;
begin
  Result := '';
  Chars := UTF8ToUCS4String(Text);
  // the last element of a UCS4String is the terminating 0
  for Index := 0 to High(Chars) - 1 do
    if IsCommentChar(Chars[Index]) then
      Result := Result + UCS4ToUTF8String(Chars[Index]);
end;

{ TSingFeedbackDialog }

constructor TSingFeedbackDialog.Create();
begin
  inherited Create;
  fVisible := false;
  fHover := -1;
end;

procedure TSingFeedbackDialog.Open(const Title, Lyric: UTF8String; WasMarked: boolean;
    Categories: TFeedbackCategories; const Comment: UTF8String);
begin
  fTitle := Title;
  fLyric := Lyric;
  fWasMarked := WasMarked;
  fCategories := Categories;
  fComment := Comment;
  fFocus := fdfText;
  fHover := -1;
  fScroll := 0;
  fWrapValid := false;
  fVisible := true;
end;

procedure TSingFeedbackDialog.Close();
begin
  fVisible := false;
  fHover := -1;
end;

procedure TSingFeedbackDialog.AddText(const Text: UTF8String);
var
  Room: integer;
begin
  Room := FEEDBACK_MAX_COMMENT_LENGTH - LengthUTF8(fComment);
  if (Room <= 0) then
    Exit;
  if (LengthUTF8(Text) > Room) then
    fComment := fComment + UTF8Copy(Text, 1, Room)
  else
    fComment := fComment + Text;
  fFocus := fdfText;
  fScroll := 0;
end;

procedure TSingFeedbackDialog.DeleteLastChar();
begin
  if (fComment <> '') then
    fComment := UTF8Copy(fComment, 1, LengthUTF8(fComment) - 1);
  fScroll := 0;
end;

{ Pastes the clipboard: line feeds are kept, other control characters
  become spaces. }
procedure TSingFeedbackDialog.Paste();
var
  Data:  PAnsiChar;
  Text:  UTF8String;
  Index: integer;
begin
  Data := SDL_GetClipboardText();
  if (Data = nil) then
    Exit;
  Text := UTF8String(Data);
  SDL_free(Data);
  Text := StringReplace(Text, #13#10, #10, [rfReplaceAll]);
  for Index := 1 to Length(Text) do
    if (Text[Index] < ' ') and (Text[Index] <> #10) then
      Text[Index] := ' ';
  AddText(Text);
end;

procedure TSingFeedbackDialog.ToggleCategory(Category: TFeedbackCategory);
begin
  if (Category in fCategories) then
    Exclude(fCategories, Category)
  else
    Include(fCategories, Category);
end;

function TSingFeedbackDialog.ButtonVisible(Focus: TFeedbackDialogFocus): boolean;
begin
  Result := (Focus <> fdfRemove) or fWasMarked;
end;

procedure TSingFeedbackDialog.MoveFocus(Forward: boolean);
begin
  repeat
    if (Forward) then
    begin
      if (fFocus = High(TFeedbackDialogFocus)) then
        fFocus := Low(TFeedbackDialogFocus)
      else
        Inc(fFocus);
    end
    else
    begin
      if (fFocus = Low(TFeedbackDialogFocus)) then
        fFocus := High(TFeedbackDialogFocus)
      else
        Dec(fFocus);
    end;
  until ButtonVisible(fFocus);
end;

procedure TSingFeedbackDialog.ScrollBy(Lines: integer);
begin
  UpdateWrap();
  fScroll := EnsureRange(fScroll + Lines, 0, Max(0, Length(fWrapped) - TEXT_VISIBLE_LINES));
end;

procedure TSingFeedbackDialog.UpdateWrap();
var
  Rest:       UTF8String;
  BreakPos:   integer;
begin
  if fWrapValid and (fWrappedFor = fComment) then
    Exit;
  SetFont(ftNormal, TEXT_SIZE);
  SetLength(fWrapped, 0);
  Rest := fComment;
  repeat
    BreakPos := Pos(#10, Rest);
    if (BreakPos > 0) then
    begin
      WrapParagraph(Copy(Rest, 1, BreakPos - 1), DIALOG_W - 2 * PADDING - 24, fWrapped);
      Delete(Rest, 1, BreakPos);
      // an empty paragraph after the last line feed still gets its line
      if (Rest = '') then
        AppendLine(fWrapped, '');
    end
    else
    begin
      WrapParagraph(Rest, DIALOG_W - 2 * PADDING - 24, fWrapped);
      Rest := '';
    end;
  until (Rest = '');
  fWrappedFor := fComment;
  fWrapValid := true;
end;

function TSingFeedbackDialog.FocusResult(): TFeedbackDialogResult;
begin
  case fFocus of
    fdfCancel: Result := fdrCancel;
    fdfRemove: Result := fdrRemove;
    else       Result := fdrSave;
  end;
end;

function TSingFeedbackDialog.ParseInput(PressedKey: cardinal; CharCode: UCS4Char): TFeedbackDialogResult;
var
  Modifiers: TSDL_KeyMod;
  Ctrl:      boolean;
  Shift:     boolean;
begin
  Result := fdrNone;
  if (not fVisible) then
    Exit;

  // the modifiers of the key event itself: a Shift released before the
  // event is handled still counts for Shift+Enter
  Modifiers := KeyEventModifiers;
  // AltGr is Ctrl+Alt on Windows and types characters, it is no Ctrl shortcut
  Ctrl := ((Modifiers and KMOD_CTRL) <> 0) and ((Modifiers and KMOD_ALT) = 0);
  Shift := (Modifiers and KMOD_SHIFT) <> 0;

  // committed text (digits included) always goes into the comment, all of
  // it when an input method commits several characters at once; modifier
  // keys play no part, they only matter for key presses
  if (CharCode <> 0) then
  begin
    if (KeyEventText <> '') then
      AddText(PrintableText(KeyEventText))
    else if IsCommentChar(CharCode) then
      AddText(UCS4ToUTF8String(CharCode));
    Exit;
  end;

  case PressedKey of
    SDLK_F1: ToggleCategory(fcTiming);
    SDLK_F2: ToggleCategory(fcPitch);
    SDLK_F3: ToggleCategory(fcNotSung);
    SDLK_F4: ToggleCategory(fcOther);
    SDLK_1, SDLK_2, SDLK_3, SDLK_4:
      if (Ctrl) then
        ToggleCategory(TFeedbackCategory(PressedKey - SDLK_1));

    SDLK_RETURN:
      if Shift and (fFocus = fdfText) then
        AddText(#10)
      else
        Result := FocusResult();
    SDLK_ESCAPE:
      Result := fdrCancel;
    SDLK_DELETE:
      if Ctrl and fWasMarked then
        Result := fdrRemove;

    SDLK_TAB:
      MoveFocus(not Shift);
    SDLK_LEFT:
      if (fFocus <> fdfText) then
      begin
        MoveFocus(false);
        if (fFocus = fdfText) then
          MoveFocus(false);
      end;
    SDLK_RIGHT:
      if (fFocus <> fdfText) then
      begin
        MoveFocus(true);
        if (fFocus = fdfText) then
          MoveFocus(true);
      end;
    SDLK_DOWN:
      if (fFocus = fdfText) then
        fFocus := fdfSave;
    SDLK_UP:
      fFocus := fdfText;

    SDLK_BACKSPACE:
      DeleteLastChar();
    SDLK_V:
      if (Ctrl) then
        Paste();
    SDLK_PAGEUP:
      ScrollBy(TEXT_VISIBLE_LINES - 1);
    SDLK_PAGEDOWN:
      ScrollBy(-(TEXT_VISIBLE_LINES - 1));
  end;
end;

function TSingFeedbackDialog.HitTest(X, Y: real): integer;
var
  Category: TFeedbackCategory;
  CX, CY:   real;
begin
  Result := -1;
  for Category := Low(TFeedbackCategory) to High(TFeedbackCategory) do
  begin
    CX := DIALOG_X + PADDING + (Ord(Category) mod 2) * CATEGORY_COL_W;
    CY := CATEGORY_Y + (Ord(Category) div 2) * CATEGORY_ROW_H;
    if (X >= CX) and (X < CX + CATEGORY_COL_W - 8) and (Y >= CY - 4) and (Y < CY + CATEGORY_ROW_H - 4) then
    begin
      Result := Ord(Category);
      Exit;
    end;
  end;
  if (X >= DIALOG_X + PADDING) and (X < DIALOG_X + DIALOG_W - PADDING) and
     (Y >= TEXTBOX_Y) and (Y < TEXTBOX_Y + TEXTBOX_H) then
    Result := HIT_TEXT
  else if (Y >= BUTTON_Y) and (Y < BUTTON_Y + BUTTON_H) then
  begin
    if (X >= DIALOG_X + PADDING) and (X < DIALOG_X + PADDING + BUTTON_W) then
      Result := HIT_SAVE
    else if (X >= DIALOG_X + PADDING + BUTTON_W + 12) and (X < DIALOG_X + PADDING + 2 * BUTTON_W + 12) then
      Result := HIT_CANCEL
    else if fWasMarked and (X >= DIALOG_X + DIALOG_W - PADDING - REMOVE_BUTTON_W) and
            (X < DIALOG_X + DIALOG_W - PADDING) then
      Result := HIT_REMOVE;
  end;
end;

function TSingFeedbackDialog.ParseMouse(MouseButton: integer; BtnDown: boolean; X, Y: real): TFeedbackDialogResult;
var
  Hit: integer;
begin
  Result := fdrNone;
  if (not fVisible) then
    Exit;

  if BtnDown and (MouseButton = SDL_BUTTON_RIGHT) then
  begin
    Result := fdrCancel;
    Exit;
  end;
  if BtnDown and ((MouseButton = SDL_BUTTON_WHEELUP) or (MouseButton = SDL_BUTTON_WHEELDOWN)) then
  begin
    ScrollBy(IfThen(MouseButton = SDL_BUTTON_WHEELUP, 1, -1));
    Exit;
  end;

  Hit := HitTest(X, Y);
  // hovering only highlights, the keyboard focus stays where it is
  fHover := Hit;
  if not (BtnDown and (MouseButton = SDL_BUTTON_LEFT)) then
    Exit;

  case Hit of
    0..3:       ToggleCategory(TFeedbackCategory(Hit));
    HIT_TEXT:   fFocus := fdfText;
    HIT_SAVE:   Result := fdrSave;
    HIT_CANCEL: Result := fdrCancel;
    HIT_REMOVE: Result := fdrRemove;
  end;
end;

procedure TSingFeedbackDialog.Draw();
const
  ACCENT_R = 0.30; ACCENT_G = 0.62; ACCENT_B = 1.00;
var
  Category:   TFeedbackCategory;
  CX, CY:     real;
  Index:      integer;
  First:      integer;
  LastLine:   integer;
  TextX:      real;
  CaretX:     real;
  Count:      UTF8String;
  EnterAction: UTF8String;

  procedure DrawButton(X, W: real; Focus: TFeedbackDialogFocus; HitCode: integer; const Caption: UTF8String);
  var
    Shade: real;
  begin
    if (fFocus = Focus) then
      FillRect(X, BUTTON_Y, W, BUTTON_H, 0.20, 0.45, 0.85, 0.95)
    else
    begin
      if (fHover = HitCode) then
        Shade := 0.34
      else
        Shade := 0.22;
      FillRect(X, BUTTON_Y, W, BUTTON_H, Shade, Shade + 0.02, Shade + 0.08, 0.95);
    end;
    if (fFocus = Focus) then
      FrameRect(X, BUTTON_Y, W, BUTTON_H, 1, 1, 1, 0.9)
    else
      FrameRect(X, BUTTON_Y, W, BUTTON_H, 0.45, 0.5, 0.6, 0.9);
    SetFont(ftBold, BUTTON_SIZE);
    PrintAt(X + (W - glTextWidth(Caption)) / 2, BUTTON_Y + (BUTTON_H - BUTTON_SIZE) / 2 - 2, Caption, 1, 1, 1, 1);
  end;

begin
  if (not fVisible) then
    Exit;

  // dim the sing screen, then the panel
  FillRect(0, 0, RenderW, RenderH, 0, 0, 0, 0.55);
  FillRect(DIALOG_X, DIALOG_Y, DIALOG_W, DIALOG_H, 0.07, 0.09, 0.14, 0.96);
  FrameRect(DIALOG_X, DIALOG_Y, DIALOG_W, DIALOG_H, ACCENT_R, ACCENT_G, ACCENT_B, 1);

  // title and the lyrics of the line
  SetFont(ftBold, TITLE_SIZE);
  PrintAt(DIALOG_X + PADDING, DIALOG_Y + 12, FitText(fTitle, DIALOG_W - 2 * PADDING), 1, 1, 1, 1);
  SetFont(ftNormal, LYRIC_SIZE);
  SetFontItalic(true);
  PrintAt(DIALOG_X + PADDING, DIALOG_Y + 48, FitText(fLyric, DIALOG_W - 2 * PADDING), 0.75, 0.8, 0.9, 1);
  SetFontItalic(false);

  // categories
  for Category := Low(TFeedbackCategory) to High(TFeedbackCategory) do
  begin
    CX := DIALOG_X + PADDING + (Ord(Category) mod 2) * CATEGORY_COL_W;
    CY := CATEGORY_Y + (Ord(Category) div 2) * CATEGORY_ROW_H;
    if (fHover = Ord(Category)) then
      FillRect(CX - 4, CY - 4, CATEGORY_COL_W - 8, CATEGORY_ROW_H - 2, 1, 1, 1, 0.08);
    FrameRect(CX, CY + 2, CHECKBOX_SIZE, CHECKBOX_SIZE, 0.8, 0.85, 0.95, 1);
    if (Category in fCategories) then
      FillRect(CX + 4, CY + 6, CHECKBOX_SIZE - 8, CHECKBOX_SIZE - 8, ACCENT_R, ACCENT_G, ACCENT_B, 1);
    SetFont(ftBold, LABEL_SIZE);
    PrintAt(CX + CHECKBOX_SIZE + 8, CY, CATEGORY_KEYS[Category], ACCENT_R, ACCENT_G, ACCENT_B, 1);
    SetFont(ftNormal, LABEL_SIZE);
    PrintAt(CX + CHECKBOX_SIZE + 38, CY,
        FitText(Language.Translate(CATEGORY_LABELS[Category]), CATEGORY_COL_W - CHECKBOX_SIZE - 50),
        1, 1, 1, 1);
  end;

  // comment
  SetFont(ftNormal, LABEL_SIZE);
  PrintAt(DIALOG_X + PADDING, COMMENT_LABEL_Y, Language.Translate('SING_FEEDBACK_COMMENT'), 0.85, 0.88, 0.95, 1);
  Count := IntToStr(LengthUTF8(fComment)) + ' / ' + IntToStr(FEEDBACK_MAX_COMMENT_LENGTH);
  PrintAt(DIALOG_X + DIALOG_W - PADDING - glTextWidth(Count), COMMENT_LABEL_Y, Count, 0.6, 0.65, 0.75, 1);

  FillRect(DIALOG_X + PADDING, TEXTBOX_Y, DIALOG_W - 2 * PADDING, TEXTBOX_H, 0.02, 0.03, 0.06, 0.95);
  if (fFocus = fdfText) then
    FrameRect(DIALOG_X + PADDING, TEXTBOX_Y, DIALOG_W - 2 * PADDING, TEXTBOX_H, ACCENT_R, ACCENT_G, ACCENT_B, 1)
  else
    FrameRect(DIALOG_X + PADDING, TEXTBOX_Y, DIALOG_W - 2 * PADDING, TEXTBOX_H, 0.4, 0.45, 0.55, 1);

  UpdateWrap();
  fScroll := EnsureRange(fScroll, 0, Max(0, Length(fWrapped) - TEXT_VISIBLE_LINES));
  First := Max(0, Length(fWrapped) - TEXT_VISIBLE_LINES - fScroll);
  LastLine := Min(High(fWrapped), First + TEXT_VISIBLE_LINES - 1);
  TextX := DIALOG_X + PADDING + 10;
  SetFont(ftNormal, TEXT_SIZE);
  for Index := First to LastLine do
    PrintAt(TextX, TEXTBOX_Y + 6 + (Index - First) * TEXT_LINE_H, fWrapped[Index], 1, 1, 1, 1);
  // blinking cursor at the end of the text
  if (fFocus = fdfText) and (fScroll = 0) and ((SDL_GetTicks() div 500) mod 2 = 0) then
  begin
    CaretX := TextX;
    if (Length(fWrapped) > 0) then
      CaretX := TextX + glTextWidth(fWrapped[High(fWrapped)]);
    FillRect(CaretX + 1, TEXTBOX_Y + 8 + (High(fWrapped) - First) * TEXT_LINE_H, 2, TEXT_SIZE, 1, 1, 1, 0.9);
  end;
  // more text above or below
  if (First > 0) then
    Triangle(DIALOG_X + DIALOG_W - PADDING - 18, TEXTBOX_Y + 6, 10, true, ACCENT_R, ACCENT_G, ACCENT_B, 1);
  if (LastLine < High(fWrapped)) then
    Triangle(DIALOG_X + DIALOG_W - PADDING - 18, TEXTBOX_Y + TEXTBOX_H - 16, 10, false, ACCENT_R, ACCENT_G, ACCENT_B, 1);

  // buttons
  DrawButton(DIALOG_X + PADDING, BUTTON_W, fdfSave, HIT_SAVE, Language.Translate('SING_FEEDBACK_SAVE'));
  DrawButton(DIALOG_X + PADDING + BUTTON_W + 12, BUTTON_W, fdfCancel, HIT_CANCEL, Language.Translate('SING_FEEDBACK_CANCEL'));
  if (fWasMarked) then
    DrawButton(DIALOG_X + DIALOG_W - PADDING - REMOVE_BUTTON_W, REMOVE_BUTTON_W, fdfRemove, HIT_REMOVE,
        Language.Translate('SING_FEEDBACK_REMOVE'));

  // key help
  SetFont(ftNormal, HELP_SIZE);
  // Enter does what the focused button does
  case fFocus of
    fdfCancel: EnterAction := Language.Translate('SING_FEEDBACK_ENTER_CANCEL');
    fdfRemove: EnterAction := Language.Translate('SING_FEEDBACK_ENTER_REMOVE');
    else       EnterAction := Language.Translate('SING_FEEDBACK_ENTER_SAVE');
  end;
  PrintAt(DIALOG_X + PADDING, HELP_Y, FitText(Format(Language.Translate('SING_FEEDBACK_HELP_1'), [EnterAction]),
      DIALOG_W - 2 * PADDING), 0.65, 0.7, 0.8, 1);
  if (fWasMarked) then
    PrintAt(DIALOG_X + PADDING, HELP_Y + 20, FitText(Language.Translate('SING_FEEDBACK_HELP_2_MARKED'), DIALOG_W - 2 * PADDING), 0.65, 0.7, 0.8, 1)
  else
    PrintAt(DIALOG_X + PADDING, HELP_Y + 20, FitText(Language.Translate('SING_FEEDBACK_HELP_2'), DIALOG_W - 2 * PADDING), 0.65, 0.7, 0.8, 1);
end;

procedure DrawFeedbackLineInfo(const Rows: array of UTF8String; const Marked: array of boolean);
const
  INFO_SIZE = 18;
  INFO_RIGHT = 792;
  INFO_TOP = 8;
  ROW_H = 24;
var
  Index: integer;
  Width: real;
  X, Y:  real;
begin
  SetFont(ftBold, INFO_SIZE);
  for Index := 0 to High(Rows) do
  begin
    Width := glTextWidth(Rows[Index]);
    X := INFO_RIGHT - Width - 8;
    Y := INFO_TOP + Index * ROW_H;
    FillRect(X - 6, Y - 2, Width + 12, ROW_H - 2, 0, 0, 0, 0.55);
    if (Index <= High(Marked)) and Marked[Index] then
      PrintAt(X, Y, Rows[Index], 1.0, 0.65, 0.2, 1)
    else
      PrintAt(X, Y, Rows[Index], 1, 1, 1, 1);
  end;
end;

end.
