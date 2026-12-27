{ Test delle finestre con caratteri di ogni grandezza: al 100, 125, 150, 175 e 200 % (un avvio per ogni misura) niente esce dal suo posto,
  niente copre altro, le scritte ci stanno e le icone sono disegnate apposta per quella misura. }
unit testscale;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Math, Types, Forms, FormLayout, Controls, StdCtrls, ComCtrls, ExtCtrls, Buttons, Grids, Graphics, LCLType, ImgList, IntfGraphics, fpcunit, testregistry,
  testgui, Main, Adjust, Editor, Icons, Global;
type
  TScaleCase = class(TTestCase)
  private FForm: FormLayout.TForm; FBad: TStringList;
    procedure Check(p: TWinControl; const path: string);
  protected procedure RunTest; override;
  public constructor CreateFor(f: FormLayout.TForm);
  end;
  TTestScale = class(TTestCase)
  published
    procedure IconsHaveTheirOwnDrawing;
    procedure TextsAreAsLargeAsAsked;
  end;
procedure RegisterScaleTests;
implementation
type TOpen = class(TControl) public property Font; property Caption; end;

constructor TScaleCase.CreateFor(f: FormLayout.TForm);
begin inherited CreateWith('RunTest', f.ClassName); FForm := f; TestName := 'Misure di ' + f.ClassName; end;

function TextRoom(c: TControl; b: TBitmap; out needed: Integer): Integer;
var s: string;
begin
  Result := 0; needed := 0; s := StringReplace(TOpen(c).Caption, '&', '', [rfReplaceAll]); if s = '' then exit;
  b.Canvas.Font.Assign(TOpen(c).Font);
  if (c is TLabel) and not TLabel(c).WordWrap and not TLabel(c).AutoSize then Result := c.Width
  else if (c is TCheckBox) or (c is TRadioButton) then Result := c.Width - MulDiv(16, WindowPPI, 96)
  else if (c is TButton) then Result := c.Width - 6
  else exit;
  needed := b.Canvas.TextWidth(s);
end;

// sfondi, e cose che possono stare sopra o sotto alle altre
function Loose(c: TControl): Boolean;
begin Result := (c is TSplitter) or (c is TBevel) or (c is TShape) or (c is TImage) or (c is TProgressBar) or (c is TToolBar) or (c.Parent is TToolBar)
  or (c.Name = 'cbTraceLevel'); end; // l'elenco accanto alle linguette

procedure TScaleCase.Check(p: TWinControl; const path: string);
var i, k, need, room: Integer; a, c: TControl; r: TRect; b: TBitmap; name: string;
begin
  b := TBitmap.Create;
  try
    for i := 0 to p.ControlCount - 1 do begin
      c := p.Controls[i]; name := path + '.' + c.Name;
      if not c.Visible or Loose(c) then continue;
      if (c is TPageControl) then begin
        for k := 0 to TPageControl(c).PageCount - 1 do if TPageControl(c).Pages[k].TabVisible then begin
          TPageControl(c).ActivePageIndex := k; Pump(20); Check(TPageControl(c).Pages[k], name + '.' + TPageControl(c).Pages[k].Name);
        end;
        continue;
      end;
      if not (p is TScrollingWinControl) or (p is TCustomForm) then begin
        if c.Left + c.Width > p.ClientWidth + 2 then FBad.Add(Format('%s esce a destra: %d di %d', [name, c.Left + c.Width, p.ClientWidth]));
        if c.Top + c.Height > p.ClientHeight + 2 then FBad.Add(Format('%s esce sotto: %d di %d', [name, c.Top + c.Height, p.ClientHeight]));
      end;
      if (c.Width < 4) or (c.Height < 4) then FBad.Add(name + ' è sparito');
      room := TextRoom(c, b, need);
      if need > room then FBad.Add(Format('%s: «%s» larga %d in %d', [name, TOpen(c).Caption, need, room]));
      if (room > 0) and (c.Height < b.Canvas.TextHeight('Xg') - 2) then FBad.Add(Format('%s: scritta alta %d in %d', [name, b.Canvas.TextHeight('Xg'), c.Height]));
      for k := 0 to i - 1 do begin
        a := p.Controls[k]; if not a.Visible or Loose(a) then continue;
        if IntersectRect(r, a.BoundsRect, c.BoundsRect) and (r.Right - r.Left > 3) and (r.Bottom - r.Top > 3) then
          FBad.Add(Format('%s copre %s: %dx%d', [name, a.Name, r.Right - r.Left, r.Bottom - r.Top]));
      end;
      if (c is TWinControl) and not (c is TCustomGrid) then Check(TWinControl(c), name);
    end;
  finally b.Free; end;
end;

procedure TScaleCase.RunTest;
var n: Integer;
begin
  FBad := TStringList.Create;
  FForm.Show; if FForm = AdjustForm then AdjustForm.UpdateDisplay; Pump(100);
  if FForm.PixelsPerInch <> WindowPPI then FBad.Add(Format('la finestra è rimasta a %d', [FForm.PixelsPerInch]));
  Check(FForm, Format('%d%% %s', [TextScale, FForm.Name]));
  Photograph(FForm, '-' + IntToStr(TextScale));
  if FForm <> MainForm then FForm.Close;
  n := FBad.Count; if n > 0 then Write(FBad.Text); FBad.Free;
  AssertEquals('difetti', 0, n);
end;

// a ogni grandezza c'è un disegno fatto apposta: nessuna icona viene allargata
procedure TTestScale.IconsHaveTheirOwnDrawing;
const Real: array[0..7] of Integer = (16, 20, 24, 28, 32, 40, 48, 64);
var s, w, k, i, side: Integer; list: TCustomImageList; known: Boolean; b: TPortableNetworkGraphic;
begin
  s := WindowPPI * 100 div 96; for k := 0 to 1 do begin
    if k = 0 then begin list := MainForm.Buttons; w := 20; end else begin list := EditForm.EditorTB; w := 16; end;
    side := list.ResolutionForPPI[w, 96 * s div 100, 1].Width;
    known := False; for i in Real do if i = side then known := True;
    AssertTrue(Format('%d%%: icone da %d', [s, side]), known);
    AssertTrue(Format('%d%%: %d per %d', [s, side, w * s div 100]), (side <= w * s div 100 + 1) and (side >= w * s div 100 - Max(4, w * s div 700)));
    b := TPortableNetworkGraphic.Create; list.Resolution[side].GetBitmap(3, b); AssertEquals(side, b.Width);
    b.Free;
    known := False; for i := 0 to list.ResolutionCount - 1 do if list.ResolutionByIndex[i].Width = side then known := True;
    AssertTrue(Format('%d%%: disegno da %d non preparato', [s, side]), known);
  end;
end;

procedure TTestScale.TextsAreAsLargeAsAsked;
begin
  AssertEquals(MulDiv(-11, WindowPPI, 96), EditForm.Font.Height); AssertEquals(EditForm.Font.Height, TOpen(EditForm.chkCollapseVariations).Font.Height);
  AssertTrue(EditForm.VEVars.DefaultRowHeight >= -EditForm.Font.Height + 2);
  AssertEquals(MulDiv(IfThen(UseSmallThumbnails, 96, 128), WindowPPI, 96), MainForm.UsedThumbnails.Width);
end;

procedure RegisterScaleTests;
var s: TTestSuite; i: Integer;
begin
  s := TTestSuite.Create('Misure' + IntToStr(TextScale)); s.AddTestSuiteFromClass(TTestScale);
  for i := 0 to Screen.CustomFormCount - 1 do
    if (Screen.CustomForms[i] is FormLayout.TForm) and (Screen.CustomForms[i].ClassName <> 'TFullscreenForm') then
      s.AddTest(TScaleCase.CreateFor(FormLayout.TForm(Screen.CustomForms[i])));
  GetTestRegistry.AddTest(s);
end;
end.
