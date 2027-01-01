{
  The windows follow the size of the characters: that of the screen (125 %, 150 %...) times that of the texts
  chosen in Windows. They were drawn for 96 points per inch; every window of the program is a TForm of this unit.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit FormLayout;

{$mode delphi}{$H+}

interface

uses
  Classes, Controls, Forms, Graphics, Registry;

const
  // around the pictures, dark whatever the theme (also in the form files, as 3025447)
  PICTURE_BACK = $2E2A27;

type
  // name it after Forms in the uses clause
  TForm = class(Forms.TForm)
  protected
    procedure ProcessResource; override;
  public
    procedure AfterConstruction; override;
    procedure AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
      const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: integer); override;
    // after a change of TextScale
    procedure Rescale;
    // position and size among the settings, also when they were saved with characters of another size
    procedure ReadPlace(reg: TRegistry; withSize: boolean = false);
    procedure WritePlace(reg: TRegistry; withSize: boolean = false);
    // a window larger than the screen becomes smaller
    procedure KeepOnScreen;
    // what gets a scroll bar when the characters are so large that the window does not fit in the screen
    function ScrollingPart: TWinControl; virtual;
  end;

var
  // size of the texts in percent, on top of that of the screen
  TextScale: integer = 100;

// points per inch of the windows, with the size of the texts
function WindowPPI: integer;
// a length drawn for 96 points per inch
function ScaledSize(size: integer): integer;
// in the group boxes, what is bound to the right side goes back inside when the borders are thicker
procedure KeepInside(form: TCustomForm);
// a picture drawn smaller than it is: with the mean of its pixels, and not with some of them
procedure SmoothPictures(canvas: TCanvas; smooth: boolean);

implementation

uses
  Math, SysUtils, Types, LCLType, LCLIntf, LResources, StdCtrls;

const
  MARGIN = 6;
  SCROLLING = $5C011;     // the tag of the boxes made by MakeScrollable

procedure SmoothPictures(canvas: TCanvas; smooth: boolean);
begin
  if smooth then canvas.AntialiasingMode := amOn else canvas.AntialiasingMode := amOff;
end;

function WindowPPI: integer;
begin
  Result := MulDiv(Screen.PixelsPerInch, TextScale, 100);
end;

function ScaledSize(size: integer): integer;
begin
  Result := MulDiv(size, WindowPPI, 96);
end;

// The sizes grow in the description of the window, before it is made: so at every scale it is the same as at 100 %.
// (Lazarus enlarges it afterwards, and loses what is bound to the borders of the hidden tabs.)
procedure ScaleDescription(lines: TStrings; ppi: integer);
const
  SIZES = '|Left|Top|Width|Height|ClientWidth|ClientHeight|ItemHeight|ItemWidth|MinWidth|MinHeight|MinSize|ButtonWidth|' +
    'ButtonHeight|TabWidth|TabHeight|DefaultColWidth|DefaultRowHeight|Font.Height|Constraints.MinWidth|' +
    'Constraints.MinHeight|Constraints.MaxWidth|Constraints.MaxHeight|HorzScrollBar.Range|VertScrollBar.Range|';
var
  i, p, value, code, hidden: integer;
  line, name: string;
begin
  hidden := 0;
  for i := 0 to lines.Count - 1 do begin
    line := Trim(lines[i]);
    // the lists of pictures have the sizes of the pictures
    if (Copy(line, 1, 7) = 'object ') and (Pos(': TImageList', line) > 0) then hidden := 1
    else if line = 'end' then hidden := 0;
    if hidden > 0 then continue;
    p := Pos(' = ', line);
    if p = 0 then continue;
    name := Copy(line, 1, p - 1);
    if Pos('|' + name + '|', SIZES) = 0 then continue;
    Val(Copy(line, p + 3, 20), value, code);
    if (code <> 0) or ((value < 0) and (name <> 'Font.Height')) then continue;
    lines[i] := name + ' = ' + IntToStr(MulDiv(value, ppi, 96));
  end;
  // the window is already of its size: Lazarus must not enlarge it again
  lines.Insert(1, 'DesignTimePPI = ' + IntToStr(ppi));
end;

procedure TForm.ProcessResource;
var
  res: TResourceStream;
  binary, text: TMemoryStream;
  lines: TStringList;
  reader: TReader;
  driver: TAbstractObjectReader;
  ownDriver: boolean;
begin
  if (WindowPPI = 96) or (FindResource(HInstance, PChar(string(ClassName)), RT_RCDATA) = 0) then begin
    inherited ProcessResource;
    exit;
  end;
  res := TResourceStream.Create(HInstance, ClassName, RT_RCDATA);
  binary := TMemoryStream.Create;
  text := TMemoryStream.Create;
  lines := TStringList.Create;
  try
    LRSObjectBinaryToText(res, text);
    text.Position := 0;
    lines.LoadFromStream(text);
    ScaleDescription(lines, WindowPPI);
    text.Clear;
    lines.SaveToStream(text);
    text.Position := 0;
    LRSObjectTextToBinary(text, binary);
    binary.Position := 0;
    ownDriver := false;
    reader := CreateLRSReader(binary, ownDriver);
    try
      reader.ReadRootComponent(self);
    finally
      driver := reader.Driver;
      reader.Free;
      if ownDriver then driver.Free;
    end;
  finally
    lines.Free;
    text.Free;
    binary.Free;
    res.Free;
  end;
end;

procedure TForm.AfterConstruction;
begin
  inherited AfterConstruction;
  Rescale;
  KeepOnScreen;
end;

procedure TForm.AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
  const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: integer);
var
  ppi: integer;
begin
  ppi := AToPPI;
  if AMode = lapAutoAdjustForDPI then ppi := MulDiv(AToPPI, TextScale, 100);
  inherited AutoAdjustLayout(AMode, AFromPPI, ppi, AOldFormWidth, ANewFormWidth);
end;

procedure TForm.Rescale;
begin
  AutoAdjustLayout(lapAutoAdjustForDPI, PixelsPerInch, Screen.PixelsPerInch, Width,
    MulDiv(Width, WindowPPI, PixelsPerInch));
end;

procedure TForm.ReadPlace(reg: TRegistry; withSize: boolean);
var
  sizePPI, screenPPI: integer;

  function Value(const name: string; now, fromPPI, toPPI: integer): integer;
  begin
    Result := now;
    if reg.ValueExists(name) then Result := MulDiv(reg.ReadInteger(name), toPPI, fromPPI);
  end;

begin
  // up to version 1.5 everything was at 96
  sizePPI := 96; screenPPI := 96;
  if reg.ValueExists('SizePPI') then sizePPI := Max(48, reg.ReadInteger('SizePPI'));
  if reg.ValueExists('ScreenPPI') then screenPPI := Max(48, reg.ReadInteger('ScreenPPI'));
  Left := Value('Left', Left, screenPPI, Screen.PixelsPerInch);
  Top := Value('Top', Top, screenPPI, Screen.PixelsPerInch);
  if withSize then begin
    Width := Value('Width', Width, sizePPI, PixelsPerInch);
    Height := Value('Height', Height, sizePPI, PixelsPerInch);
  end;
  KeepOnScreen;
end;

procedure TForm.WritePlace(reg: TRegistry; withSize: boolean);
begin
  reg.WriteInteger('Left', Left);
  reg.WriteInteger('Top', Top);
  if withSize then begin
    reg.WriteInteger('Width', Width);
    reg.WriteInteger('Height', Height);
  end;
  reg.WriteInteger('SizePPI', PixelsPerInch);
  reg.WriteInteger('ScreenPPI', Screen.PixelsPerInch);
end;

function TForm.ScrollingPart: TWinControl;
begin
  Result := nil;
end;

// everything that is in it goes into a box with a scroll bar, with the places it has now
procedure MakeScrollable(part: TWinControl);
var
  box: TScrollBox;
  i, bottom: integer;
  c: TControl;
begin
  if (part.ControlCount > 0) and (part.Controls[0] is TScrollBox) and (part.Controls[0].Tag = SCROLLING) then exit;
  box := TScrollBox.Create(part.Owner);
  box.Tag := SCROLLING;
  box.BorderStyle := bsNone;
  box.HorzScrollBar.Visible := false;
  box.SetBounds(0, 0, part.ClientWidth, part.ClientHeight);
  bottom := 0;
  for i := part.ControlCount - 1 downto 0 do begin
    c := part.Controls[i];
    c.Anchors := c.Anchors - [akBottom] + [akTop];
    bottom := Max(bottom, c.Top + c.Height);
  end;
  while part.ControlCount > 0 do part.Controls[0].Parent := box;
  box.Parent := part;
  box.Align := alClient;
  box.VertScrollBar.Range := bottom + ScaledSize(4);
  box.VertScrollBar.Smooth := false;
  box.VertScrollBar.Tracking := true;
end;

procedure TForm.KeepOnScreen;
var
  area: TRect;
  w, h, frame: integer;
begin
  if WindowState <> wsNormal then exit;
  area := Screen.DesktopRect;
  if Monitor <> nil then area := Monitor.WorkareaRect;
  if (area.Right <= area.Left) or (area.Bottom <= area.Top) then exit;
  // the title, the menu and the borders are not in Width and Height
  frame := ScaledSize(40);
  if Menu <> nil then frame := ScaledSize(62);
  w := area.Right - area.Left - ScaledSize(16);
  h := area.Bottom - area.Top - frame;
  if (Height > h) and (ScrollingPart <> nil) then begin
    MakeScrollable(ScrollingPart);
    // the bar needs its own room
    Width := Min(w, Width + GetSystemMetrics(SM_CXVSCROLL));
    Constraints.MinHeight := 0;
    Constraints.MaxHeight := 0;
    Height := h;
  end;
  if BorderStyle in [bsSizeable, bsSizeToolWin] then begin
    if Constraints.MinHeight > h then Constraints.MinHeight := h;
    if Constraints.MinWidth > w then Constraints.MinWidth := w;
    if Width > w then Width := w;
    if Height > h then Height := h;
  end;
  if Left + Width > area.Right then Left := Max(area.Left, area.Right - Width - ScaledSize(16));
  if Top + Height + frame > area.Bottom then Top := Max(area.Top, area.Bottom - Height - frame);
end;

procedure KeepInside(form: TCustomForm);
var
  i, k, excess, gap: integer;
  box: TGroupBox;
  c: TControl;
begin
  gap := ScaledSize(MARGIN);
  for i := 0 to form.ComponentCount - 1 do begin
    if not (form.Components[i] is TGroupBox) then continue;
    box := TGroupBox(form.Components[i]);
    box.HandleNeeded;
    excess := 0;
    for k := 0 to box.ControlCount - 1 do
      if akRight in box.Controls[k].Anchors then
        excess := Max(excess, box.Controls[k].Left + box.Controls[k].Width + gap - box.ClientWidth);
    if (excess <= 0) or (excess > ScaledSize(40)) then continue;
    for k := 0 to box.ControlCount - 1 do begin
      c := box.Controls[k];
      if not (akRight in c.Anchors) then continue;
      if akLeft in c.Anchors then c.Width := c.Width - excess
      else c.Left := c.Left - excess;
    end;
  end;
end;

// Settings > Accessibility > Text size; on Linux it is already in the points per inch
procedure ReadTextScale;
{$ifdef MSWINDOWS}
var
  reg: TRegistry;
begin
  reg := TRegistry.Create(KEY_READ);
  try
    try
      reg.RootKey := HKEY_CURRENT_USER;
      if reg.OpenKeyReadOnly('Software\Microsoft\Accessibility') and reg.ValueExists('TextScaleFactor') then
        TextScale := EnsureRange(reg.ReadInteger('TextScaleFactor'), 100, 225);
    except
      on Exception do TextScale := 100;
    end;
  finally
    reg.Free;
  end;
end;
{$else}
begin
end;
{$endif}

initialization
  Application.Scaled := true;
  ReadTextScale;
end.
