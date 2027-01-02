{ Tutti i comandi dell'interfaccia: voci di menu, pulsanti, caselle, tendine e cursori di ogni finestra vengono usati uno per uno.
  Ognuno deve fare qualcosa che si vede (finestre, frattale, valori, messaggi, immagini) e nessuno deve dare errori. }
unit testbuttons;
{$mode delphi}{$H+}
interface
uses {$ifdef MSWINDOWS}Windows,{$else}qt5,{$endif} Classes, SysUtils, Math, TypInfo, Forms, FormLayout, Controls, StdCtrls, ComCtrls, ExtCtrls, Buttons, Menus, Graphics, Dialogs, Clipbrd, CheckLst, Grids, LCLType,
  crc, fpcunit, testregistry, WinCompat, ControlPoint, GroupXaos, Global, ScanBuf, testgui, testundo, Main, Editor, Adjust, Mutate, Options, FormRender, FormExport, formPostProcess, Curves, Browser, Save, SavePreset, Template,
  NumberBox, ValEdit, CustomDrawControl, XFormMan, BackdropForm, NoiseForm, NoiseReduction, ReactionForm, ColorReactions, LoadTracker, Fullscreen, Tracer, About, ImageColoring;
type
  TTestCommands = class(TTestCase)
  private
    FLog: TStringList;
    FTimer: TTimer;
    FEvents, FErrors, FFile, FBefore: string;
    FMuted, FUsed, FChanged: Integer;
    FSaved: TControlPoint;
    procedure Tick(Sender: TObject);
    procedure Failed(Sender: TObject; E: Exception);
    function State(all: Boolean): string;
    procedure Restore(f: FormLayout.TForm);
    procedure UseAll(f: FormLayout.TForm; part: Integer = 0; parts: Integer = 1);
    procedure StartUndo;
    function CheckUndo(const who: string): Boolean;
    procedure NothingLost;
    procedure Drag(f: FormLayout.TForm; c: TControl; const who: string; x, y, dx, dy: Integer; Shift: TShiftState = []; b: TMouseButton = mbLeft);
    procedure WriteBoxes(f: FormLayout.TForm; const skip: string);
    procedure DragNames(f: FormLayout.TForm);
    procedure DragTriangles(b: TToolButton);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure MainWindow;
    procedure EditorWindow;
    procedure EditorWindowMore;
    procedure EditorBoxes;
    procedure EditorTables;
    procedure MoveTriangles;
    procedure RotateTriangles;
    procedure ScaleTriangles;
    procedure EditorKeys;
    procedure AdjustValues;
    procedure AdjustBars;
    procedure MainPicture;
    procedure AdjustWindow;
    procedure OtherWindows;
    procedure EverythingHasACommand;
    procedure QualityBox;
    procedure ListOfAnOldFile;
    procedure Thumbnails;
    procedure XaosOfGroupsTab;
    procedure EditorResets;
    procedure NumbersNextToTheSliders;
  end;
procedure RegisterButtonTests;
implementation
type
  TOpenControl = class(TControl) public property Caption; property Text; property OnClick; property OnDblClick; property OnMouseDown; property OnMouseMove; property Color; end;
  TOpenEdit = class(TCustomEdit) public property OnExit; property OnEnter; property OnKeyPress; end;
  TOpenBox = class(TNumberBox) end;
var Current: TTestCommands;

procedure Opened(const what: string);
begin Current.FEvents := Current.FEvents + ' apre:' + what; end;

{$ifdef MSWINDOWS}
function CloseNative(w: HWND; p: LPARAM): LongBool; stdcall;
var c: array[0..63] of Char;
begin
  Result := True; GetClassNameA(w, @c[0], 63);
  if (StrPas(@c[0]) = '#32770') and IsWindowVisible(w) then begin
    Current.FEvents := Current.FEvents + ' dialogo';
    PostMessage(w, WM_COMMAND, IDNO, 0); PostMessage(w, WM_COMMAND, IDCANCEL, 0); PostMessage(w, WM_CLOSE, 0, 0);
  end;
end;
{$endif}

// chiude quello che si apre e aspetta una risposta: sempre «annulla» o «no»
procedure TTestCommands.Tick(Sender: TObject);
var i: Integer; f: TCustomForm; {$ifndef MSWINDOWS}w: QWidgetH;{$endif}
begin
  for i := 0 to Screen.CustomFormCount - 1 do begin
    f := Screen.CustomForms[i];
    if (fsModal in f.FormState) and f.Visible and (f.ModalResult = 0) then begin FEvents := FEvents + ' finestra:' + f.ClassName; f.ModalResult := mrCancel; exit; end;
  end;
  {$ifdef MSWINDOWS}
  if EndMenu then FEvents := FEvents + ' menu';
  EnumThreadWindows(GetCurrentThreadId, @CloseNative, 0);
  {$else}
  w := QApplication_activePopupWidget(); if w <> nil then begin FEvents := FEvents + ' menu'; QWidget_close(w); exit; end;
  w := QApplication_activeModalWidget();
  if (w <> nil) then begin FEvents := FEvents + ' dialogo'; QWidget_close(w); end;
  {$endif}
end;

procedure TTestCommands.Failed(Sender: TObject; E: Exception);
var i: Integer;
begin
  FErrors := FErrors + E.ClassName + ': ' + E.Message + ' ' + BackTraceStrFunc(ExceptAddr);
  for i := 0 to Min(ExceptFrameCount, 14) - 1 do FErrors := FErrors + ' <' + Trim(BackTraceStrFunc(ExceptFrames[i]));
  FErrors := FErrors + '; ';
end;

function PictureSum(g: TGraphic): string;
var s: TScanBuffer; y: Integer; c: Cardinal;
begin
  Result := '-'; if not (g is TCustomBitmap) or g.Empty then exit;
  s := TScanBuffer.CreateFrom(TCustomBitmap(g)); c := crc32(0, nil, 0);
  try for y := 0 to s.Height - 1 do if y mod 3 = 0 then c := crc32(c, PByte(s[y]), s.Width * 3); finally s.Free; end;
  Result := IntToHex(c, 8);
end;

function Checks(l: TCheckListBox): string;
var i: Integer;
begin Result := ''; for i := 0 to l.Items.Count - 1 do Result := Result + IntToStr(Ord(l.Checked[i])); end;

// tutto quello che un comando può cambiare; con all anche le immagini, che cambiano da sole durante i calcoli
function TTestCommands.State(all: Boolean): string;
var i, k: Integer; f: TCustomForm; c: TComponent; s: TStringList;
begin
  s := TStringList.Create;
  try
    s.Add('flame=' + MainForm.RetrieveXML(MainCp)); s.Add(Format('annulla=%d %d', [MainForm.UndoIndex, MainForm.UndoMax])); s.Add('solo=' + IntToStr(MainCp.soloXform));
    s.Add('cursore=' + IntToStr(Screen.Cursor) + ' ' + IntToStr(MainForm.Image.Cursor));
    if all then s.Add('immagine=' + PictureSum(MainForm.Image.Picture.Graphic));
    if Clipboard.HasFormat(CF_TEXT) then s.Add('appunti=' + Clipboard.AsText);
    for i := 0 to Screen.CustomFormCount - 1 do begin
      f := Screen.CustomForms[i]; s.Add(f.ClassName + Format(' %d %d %d %d %d', [Ord(f.Visible), Ord(f.WindowState), f.Width, f.Height, f.ModalResult]));
      for k := 0 to f.ComponentCount - 1 do begin
        c := f.Components[k];
        if (c is TStatusBar) or (c is TProgressBar) then continue;
        if c is TMenuItem then s.Add(Format('%s %d %d %d %d', [c.Name, Ord(TMenuItem(c).Checked), Ord(TMenuItem(c).Enabled), Ord(TMenuItem(c).Visible), TMenuItem(c).Count]))
        else if c is TControl then begin
          s.Add(Format('%s %d %d %d %s', [c.Name, Ord(TControl(c).Visible), Ord(TControl(c).Enabled), TControl(c).Width, TOpenControl(c).Text]));
          if c is TCustomCheckBox then s.Add(IntToStr(Ord(TCheckBox(c).State)));
          if c is TCheckListBox then s.Add(Checks(TCheckListBox(c)));
          if c is TCustomComboBox then s.Add(IntToStr(TCustomComboBox(c).ItemIndex));
          if c is TToolButton then s.Add(IntToStr(Ord(TToolButton(c).Down)));
          if c is TSpeedButton then s.Add(IntToStr(Ord(TSpeedButton(c).Down)));
          if c is TCustomTrackBar then s.Add(IntToStr(TTrackBar(c).Position));
          if c is TCustomScrollBar then s.Add(IntToStr(TScrollBar(c).Position));
          if c is TPageControl then s.Add(IntToStr(TPageControl(c).ActivePageIndex));
          if c is TCustomListView then s.Add(Format('%d %d %d', [TListView(c).Items.Count, TListView(c).ItemIndex, Ord(TListView(c).ViewStyle)]));
          if c is TCustomStringGrid then with TStringGrid(c) do if ColCount > 1 then s.Add(Format('%d %d %d %s', [ColCount, RowCount, Row, Cells[1, 1]])) else s.Add(Format('%d %d', [ColCount, RowCount]));
          if (c is TPanel) then s.Add(ColorToString(TPanel(c).Color));
          if (c is TShape) then s.Add(ColorToString(TShape(c).Brush.Color));
          if (c is TMemo) then s.Add(TMemo(c).Text);
          if (c is TImage) and (all or (f <> MainForm)) then s.Add(PictureSum(TImage(c).Picture.Graphic));
        end;
      end;
    end;
    Result := s.Text;
  finally s.Free; end;
end;

procedure TTestCommands.SetUp;
begin
  Current := Self; FLog := TStringList.Create; FEvents := ''; FErrors := ''; OpenInstead := Opened; Application.OnException := Failed;
  FTimer := TTimer.Create(nil); FTimer.Interval := 60; FTimer.OnTimer := Tick; FTimer.Enabled := True;
  MainForm.Show; Pump(500); FSaved := MainCp.Clone;
  // niente al valore di partenza: così si vede anche chi azzera
  with FSaved.xform[0] do begin c[0][0] := 0.8; c[0][1] := 0.2; c[1][0] := -0.3; c[1][1] := 0.7; c[2][0] := 0.4; c[2][1] := -0.2; p[0][0] := 0.9; p[0][1] := 0.1; p[1][0] := 0.2; p[1][1] := 1.1; p[2][0] := 0.1; p[2][1] := 0.3; modWeights[0] := 0.5; modWeights[1] := 0.7; end; FSaved.spatial_filter_radius := defFilterRadius; FFile := OpenFile;
end;

procedure TTestCommands.TearDown;
begin
  FTimer.Free; OpenInstead := nil; MainForm.StopThread; MainCp.Copy(FSaved); FSaved.Free; FLog.Free;
end;

procedure TTestCommands.Restore(f: FormLayout.TForm);
var i: Integer; c: TCustomForm;
begin
  MainForm.StopThread;
  for i := Screen.CustomFormCount - 1 downto 0 do begin
    c := Screen.CustomForms[i];
    if (c <> MainForm) and (c <> f) and c.Visible and not (c is TfrmImageColoring) then c.Close;
  end;
  MainCp.Copy(FSaved);
  if not f.Visible then f.Show;
  if EditForm.Visible then EditForm.UpdateDisplay; if AdjustForm.Visible then AdjustForm.UpdateDisplay; if MutateForm.Visible then MutateForm.UpdateDisplay;
end;

function MenuPath(m: TMenuItem): string;
begin Result := m.Name; if (m.Parent <> nil) and (m.Parent.Name <> '') then Result := MenuPath(m.Parent) + '/' + Result; end;

function Reachable(m: TMenuItem): Boolean;
begin
  Result := m.Visible; if Result and (m.Parent <> nil) and (m.Parent.Parent <> nil) then Result := Reachable(m.Parent);
end;

function OnShownPage(c: TControl): Boolean;
begin
  while c <> nil do begin
    if (c is TTabSheet) then begin if not TTabSheet(c).TabVisible then exit(False); end
    else if not c.Visible then exit(False);
    c := c.Parent; if c is TCustomForm then exit(True);
  end;
  Result := False;
end;

procedure ShowPageOf(c: TControl);
begin
  while c <> nil do begin if c is TTabSheet then TTabSheet(c).PageControl.ActivePage := TTabSheet(c); c := c.Parent; end;
end;

function FirstChange(const a, b: string): string;
var i: Integer;
begin
  i := 1; while (i <= Length(a)) and (i <= Length(b)) and (a[i] = b[i]) do Inc(i); i := Max(1, i - 40);
  Result := '«' + StringReplace(Copy(a, i, 110), LineEnding, ' ', [rfReplaceAll]) + '» ora «' + StringReplace(Copy(b, i, 110), LineEnding, ' ', [rfReplaceAll]) + '»';
end;

// un passo gia' fatto, diverso: cosi' si distingue chi ricomincia da capo da chi si dimentica di annullare
procedure TTestCommands.StartUndo;
begin
  MainCp.name := 'prima di tutto'; MainForm.UndoIndex := 0; MainForm.UndoMax := 0; MainForm.UpdateUndo; MainCp.name := FSaved.name; FBefore := WholeFlame;
end;

// un comando che ha cambiato il frattale si annulla con un passo solo, e si ripete. Dice se e' cambiato
function TTestCommands.CheckUndo(const who: string): Boolean;
var now_, back: string; steps: Integer;
begin
  now_ := WholeFlame; steps := MainForm.UndoIndex - 1; Result := now_ <> FBefore;
  if steps < 0 then exit;         // un altro frattale: ricomincia
  if not Result then begin
    // non ha cambiato nulla: annulla torna direttamente a prima
    if steps = 0 then exit; MainForm.Undo; if MainForm.UndoIndex <> 0 then FLog.Add('ANNULLA-A-VUOTO ' + who); exit;
  end;
  if steps = 0 then begin FLog.Add('ANNULLA-MANCA ' + who + ': ' + FirstChange(FBefore, now_)); exit; end;
  steps := 0; while MainForm.UndoIndex > 1 do begin MainForm.Undo; Inc(steps); end; Pump(1); back := WholeFlame; if back <> FBefore then FLog.Add('ANNULLA-DIVERSO ' + who + ': ' + FirstChange(FBefore, back));
  if steps > 1 then FLog.Add(Format('ANNULLA-IN-%d-PASSI %s', [steps, who]));
  if MainForm.UndoMax <> steps + 1 then begin FLog.Add(Format('RIPETI-PERSO %s: %d', [who, MainForm.UndoMax])); exit; end;
  while MainForm.UndoIndex < MainForm.UndoMax do MainForm.Redo; Pump(1); back := WholeFlame; if back <> now_ then FLog.Add('RIPETI-DIVERSO ' + who + ': ' + FirstChange(now_, back));
end;

procedure TTestCommands.NothingLost;
begin Write(FLog.Text); AssertEquals('errori', 0, Pos('ERRORE', FLog.Text)); AssertEquals('annulla', 0, Pos('ANNULLA-', FLog.Text)); AssertEquals('ripeti', 0, Pos('RIPETI-', FLog.Text)); end;

// da (x, y) a (x + dx, y + dy), come col mouse
procedure TTestCommands.Drag(f: FormLayout.TForm; c: TControl; const who: string; x, y, dx, dy: Integer; Shift: TShiftState = []; b: TMouseButton = mbLeft);
begin
  StartUndo; FErrors := '';
  try
    TOpenControl(c).MouseDown(b, Shift + [ssLeft], x, y); TOpenControl(c).MouseMove(Shift + [ssLeft], x + dx, y + dy); Pump(1); TOpenControl(c).MouseUp(b, Shift, x + dx, y + dy); Pump(1);
  except on E: Exception do Failed(c, E); end;
  if FErrors <> '' then FLog.Add('ERRORE ' + who + ': ' + FErrors);
  Inc(FUsed); if CheckUndo(who) then Inc(FChanged);
end;

// quello che si scrive nelle caselle, col tasto invio
procedure TTestCommands.WriteBoxes(f: FormLayout.TForm; const skip: string);
var i, turn, wasMax: Integer; c: TComponent; e: TCustomEdit; key: Char; who: string; v: Double; done: Boolean;
begin
  for i := 0 to f.ComponentCount - 1 do begin
    c := f.Components[i]; if not (c is TCustomEdit) or (Pos(' ' + c.Name + ' ', ' ' + skip + ' ') > 0) or not OnShownPage(TControl(c)) then continue; e := TCustomEdit(c);
    if not (Assigned(TOpenEdit(e).OnExit) or Assigned(TOpenEdit(e).OnKeyPress)) then continue;
    who := f.ClassName + ' scritta ' + c.Name; done := False;
    for turn := 0 to 1 do begin
      Restore(f); ShowPageOf(e); Pump(5); if not e.IsEnabled then break; StartUndo; FErrors := '';
      try
        if e.CanFocus then e.SetFocus; if Assigned(TOpenEdit(e).OnEnter) then TOpenEdit(e).OnEnter(e);
        if c.Name = 'txtName' then e.Text := 'un nome' else begin v := StrToFloatDef(e.Text, 0); e.Text := FloatToStr(v + IfThen(turn = 0, 0.25, -0.25)); end;
        key := #13; if Assigned(TOpenEdit(e).OnKeyPress) then TOpenEdit(e).OnKeyPress(e, key); if Assigned(TOpenEdit(e).OnExit) then TOpenEdit(e).OnExit(e);
      except on Ex: Exception do Failed(e, Ex); end;
      Pump(5); if FErrors <> '' then FLog.Add('ERRORE ' + who + ': ' + FErrors); Inc(FUsed); if CheckUndo(who) then begin
        done := True; Inc(FChanged); MainForm.Undo; Pump(5); wasMax := MainForm.UndoMax; if Assigned(TOpenEdit(e).OnExit) then TOpenEdit(e).OnExit(e); if Assigned(TOpenEdit(e).OnEnter) then TOpenEdit(e).OnEnter(e); key := #13; if Assigned(TOpenEdit(e).OnKeyPress) then TOpenEdit(e).OnKeyPress(e, key); if Assigned(TOpenEdit(e).OnExit) then TOpenEdit(e).OnExit(e);
        if (MainForm.UndoMax <> wasMax) or (MainForm.UndoIndex <> wasMax - 1) then FLog.Add('RIPETI-PERSO passando da ' + who); if WholeFlame <> FBefore then FLog.Add('ANNULLA-CAMBIA passando da ' + who + ': ' + FirstChange(FBefore, WholeFlame)); break;
      end;
    end;
    if not done then FLog.Add('FERMA ' + who);
  end;
end;

// i pannelli coi nomi: si trascinano, e il doppio clic riporta al valore di partenza; i cursori lasciati andare
procedure TTestCommands.DragNames(f: FormLayout.TForm);
var i, pos: Integer; c: TComponent; p: TOpenControl;
begin
  for i := 0 to f.ComponentCount - 1 do begin
    c := f.Components[i]; if not (c is TControl) or not OnShownPage(TControl(c)) then continue;
    if ((c is TCustomPanel) or (c is TCustomLabel)) and Assigned(TOpenControl(c).OnMouseDown) and Assigned(TOpenControl(c).OnMouseMove) then begin
      p := TOpenControl(c); Restore(f); ShowPageOf(p); Pump(5); Drag(f, p, f.ClassName + ' trascina ' + c.Name, 5, 5, -40, 0);
      if Assigned(p.OnDblClick) then begin Restore(f); StartUndo; p.OnDblClick(p); Pump(5); Inc(FUsed); if CheckUndo(f.ClassName + ' doppio clic ' + c.Name) then Inc(FChanged); end;
    end
    else if (c is TScrollBar) and Assigned(TScrollBar(c).OnScroll) and TScrollBar(c).IsEnabled then begin
      Restore(f); ShowPageOf(TScrollBar(c)); Pump(5); StartUndo; with TScrollBar(c) do if Position < Max - PageSize - 5 then Position := Position + 5 else Position := Position - 5; pos := TScrollBar(c).Position;
      TScrollBar(c).OnScroll(c, scEndScroll, pos); Pump(5); Inc(FUsed); if CheckUndo(f.ClassName + ' cursore ' + c.Name) then Inc(FChanged) else FLog.Add('FERMA cursore ' + c.Name);
    end;
  end;
end;

function DrawnIn(c: TComponent): TControl;
var i: Integer;
begin Result := nil; for i := 0 to c.ComponentCount - 1 do begin if c.Components[i] is TCustomDrawControl then exit(TControl(c.Components[i])); Result := DrawnIn(c.Components[i]); if Result <> nil then exit; end; end;

// triangoli: angoli, lati e interni
procedure TTestCommands.DragTriangles(b: TToolButton);
var view: TControl; i: Integer;
begin
  Restore(EditForm); Pump(200); view := DrawnIn(EditForm); AssertTrue('disegno', view <> nil); b.Click; if not EditForm.tbSelect.Down then EditForm.tbSelect.Click;
  for i := 0 to 48 do begin Restore(EditForm); Drag(EditForm, view, Format('triangoli %s %d', [b.Name, i]), view.Width * (1 + i mod 7) div 8, view.Height * (1 + i div 7) div 8, 23, 14); end;
  FLog.Add(Format('%d azioni, %d cambiano', [FUsed, FChanged])); AssertTrue(Format('%s: %d', [b.Name, FChanged]), FChanged >= 3); NothingLost;
end;
procedure TTestCommands.MoveTriangles; begin DragTriangles(EditForm.tbMove); end;
procedure TTestCommands.RotateTriangles; begin DragTriangles(EditForm.tbRotate); end;
procedure TTestCommands.ScaleTriangles; begin DragTriangles(EditForm.tbScale); end;

procedure TTestCommands.EditorKeys;
const Keys: array[0..11] of Word = (VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_ADD, VK_SUBTRACT, VK_DELETE, VK_INSERT, VK_PRIOR, VK_NEXT, VK_ESCAPE, VK_SPACE);
var view: TControl; i: Integer; key: Word; Shift: TShiftState;
begin
  Restore(EditForm); Pump(200); view := DrawnIn(EditForm);
  for i := 0 to 2 * High(Keys) + 1 do begin
    Restore(EditForm); EditForm.SelectedTriangle := 0; Pump(5); StartUndo; key := Keys[i div 2]; if odd(i) then Shift := [ssCtrl] else Shift := []; FErrors := '';
    try EditForm.TriangleViewKeyDown(view, key, Shift); EditForm.TriangleViewKeyUp(view, key, Shift); except on E: Exception do Failed(view, E); end;
    Pump(5); if FErrors <> '' then FLog.Add(Format('ERRORE tasto %d: %s', [Keys[i div 2], FErrors])); Inc(FUsed); if CheckUndo(Format('tasto %d %d', [Keys[i div 2], i mod 2])) then Inc(FChanged);
  end;
  FLog.Add(Format('%d azioni, %d cambiano', [FUsed, FChanged])); AssertTrue(IntToStr(FChanged), FChanged >= 4); NothingLost;
end;

procedure TTestCommands.EditorBoxes;
begin WriteBoxes(EditForm, 'txtSearchBox editPivotX editPivotY'); DragNames(EditForm); FLog.Add(Format('%d azioni, %d cambiano', [FUsed, FChanged])); NothingLost; end;

// le tabelle: variazioni, variabili, xaos; e la barra dei colori
procedure TTestCommands.EditorTables;
var g: TValueListEditor; row, turn, n: Integer; r: TRect; key: Char;
begin
  for turn := 0 to 1 do begin
    if turn = 0 then g := EditForm.VEVars else g := EditForm.vleVariables; n := 0;
    MainCp.Copy(FSaved); FSaved.xform[0].SetVariation(GetVariationIndex('julian'), 0.5); FSaved.xform[0].SetVariation(GetVariationIndex('spherical'), 0.25);
    for row := 1 to g.RowCount - 1 do begin
      if n = 4 then break; if (g.RowHeights[row] <= 0) or (StrToFloatDef(g.Cells[1, row], 1e9) = 1e9) then continue; Inc(n);
      Restore(EditForm); EditForm.SelectedTriangle := 0; EditForm.UpdateDisplay; ShowPageOf(g); g.TopRow := row; Pump(20); StartUndo; g.Row := row; g.Col := 1; g.Cells[1, row] := FloatToStr(StrToFloatDef(g.Cells[1, row], 0) + 1); key := #13; g.OnKeyPress(g, key); Pump(5);
      Inc(FUsed); if CheckUndo(Format('%s scritta %s', [g.Name, g.Cells[0, row]])) then Inc(FChanged) else FLog.Add('FERMA ' + g.Name + ' ' + g.Cells[0, row]);
      Restore(EditForm); EditForm.SelectedTriangle := 0; EditForm.UpdateDisplay; g.TopRow := row; Pump(20); r := g.CellRect(0, row); Drag(EditForm, g, g.Name + ' trascina ' + g.Cells[0, row], r.Left + 5, r.Top + 5, 40, 0);
    end;
    AssertTrue(Format('%s: %d righe', [g.Name, n]), n > 0);
  end;
  Restore(EditForm); ShowPageOf(EditForm.gridXaos); Pump(50);
  for turn := 1 to 2 do begin
    r := EditForm.gridXaos.CellRect(turn, 2); Drag(EditForm, EditForm.gridXaos, 'xaos trascina', r.Left + 20, r.Top + 5, 40, 0); Restore(EditForm); Pump(5);
    StartUndo; EditForm.gridXaos.Col := turn; EditForm.gridXaos.Row := 1; EditForm.gridXaos.Cells[turn, 1] := FloatToStr(0.125); EditForm.ValidateChaos; Inc(FUsed); if CheckUndo('xaos scritto') then Inc(FChanged) else FLog.Add('FERMA xaos'); Restore(EditForm); Pump(5);
  end;
  StartUndo; EditForm.gridXaos.Col := 0; EditForm.gridXaos.Row := 2; EditForm.gridXaosDblClick(EditForm.gridXaos); CheckUndo('xaos doppio clic');
  Restore(EditForm); ShowPageOf(EditForm.ColorBar); Pump(5); StartUndo; EditForm.ColorBarMouseUp(EditForm.ColorBar, mbLeft, [], EditForm.ColorBar.Width * 2 div 3, 3); CheckUndo('barra dei colori');
  Restore(EditForm); StartUndo; EditForm.shColorMouseDown(nil, mbLeft, [], 5, 5); EditForm.shColorMouseMove(nil, [], 60, 5); EditForm.shColorMouseUp(nil, mbLeft, [], 60, 5); CheckUndo('colore');
  FLog.Add(Format('%d azioni, %d cambiano', [FUsed, FChanged])); NothingLost;
end;

// regolazioni: caselle, pannelli, cursori, anteprima, sfumatura
procedure TTestCommands.AdjustValues;
begin
  FSaved.gamma := 2.345678; FSaved.vibrancy := 0.876543; FSaved.brightness := 3.456789; FSaved.center[0] := 0.1234567; FSaved.center[1] := 2000.5; FSaved.zoom := 0.3456789; FSaved.FAngle := 0.7654321; Restore(AdjustForm); Pump(20); AdjustForm.chkInvertLuminance.Checked := not AdjustForm.chkInvertLuminance.Checked; Pump(20); MainCp.invert_luminance := FSaved.invert_luminance; FBefore := WholeFlame; MainCp.Copy(FSaved); AssertEquals('il resto non si arrotonda', WholeFlame, FBefore); FSaved.center[1] := 0.25;
  // il cursore resta dov'e', ma la casella mostra il valore tornato
  Restore(AdjustForm); Pump(20); StartUndo; MainForm.UpdateUndo; MainCp.gamma := 2.341; AdjustForm.UpdateDisplay; AssertEquals(FloatToStr(2.341), AdjustForm.txtGamma.Text); MainForm.Undo; AssertEquals('casella dopo un annulla', FloatToStr(2.345678), AdjustForm.txtGamma.Text); MainForm.Redo; AssertEquals('dopo un ripeti', FloatToStr(2.341), AdjustForm.txtGamma.Text);
  WriteBoxes(AdjustForm, 'txtVal'); FLog.Add(Format('%d azioni, %d cambiano', [FUsed, FChanged])); NothingLost;
end;

procedure TTestCommands.AdjustBars;
var i: Integer; Shift: TShiftState;
begin
  DragNames(AdjustForm); Restore(AdjustForm); Pump(50);
  Drag(AdjustForm, AdjustForm.PreviewImage, 'camera', 30, 30, 25, 12); AssertTrue('camera', MainCp.cameraPitch <> FSaved.cameraPitch);
  for i := 0 to 1 do begin Restore(AdjustForm); ShowPageOf(AdjustForm.GradientImage); Pump(20); StartUndo; if i = 0 then Shift := [] else Shift := [ssCtrl]; AdjustForm.GradImageMouseDown(AdjustForm.GradientImage, mbLeft, Shift, 60, 5); AdjustForm.GradImageMouseMove(AdjustForm.GradientImage, [], 110, 5); AdjustForm.GradImageMouseUp(AdjustForm.GradientImage, mbLeft, [], 110, 5); Inc(FUsed); if CheckUndo('sfumatura trascinata') then Inc(FChanged) else FLog.Add('FERMA sfumatura'); end;
  FLog.Add(Format('%d azioni, %d cambiano', [FUsed, FChanged])); NothingLost;
end;

// l'immagine grande, le curve, le mutazioni
procedure TTestCommands.MainPicture;
const Modes: array[0..3] of string = ('ingrandisci', 'rimpicciolisci', 'sposta', 'ruota');
var i, k0: Integer; frame: TControl; im: TImage;
begin
  for i := 0 to 3 do begin
        Restore(MainForm); MainForm.ResizeImage; case i of 0: MainForm.tbzoomwindowClick(nil); 1: MainForm.tbzoomoutwindowClick(nil); 2: MainForm.tbDragClick(nil); else MainForm.tbRotateClick(nil); end; k0 := FChanged; StartUndo; MainForm.RedrawTimer.Enabled := True; Pump(700); FBefore := WholeFlame;
    Drag(MainForm, MainForm.Image, Modes[i], 40, 40, 60, 45); if FChanged = k0 then FLog.Add('FERMA ' + Modes[i]);
  end;
  MainForm.tbDragClick(nil); Restore(MainForm); StartUndo; MainForm.ImageDblClick(MainForm.Image); Pump(5); CheckUndo('doppio clic sull''immagine');
  Restore(CurvesForm); Pump(100); frame := DrawnIn(CurvesForm); AssertTrue('curve', frame <> nil);
  for i := 0 to 24 do begin Restore(CurvesForm); Drag(CurvesForm, frame, Format('curve %d', [i]), frame.Width * (i mod 5) div 4, frame.Height * (i div 5) div 4, 20, 11); end;
  for i := 1 to 8 do begin Restore(MutateForm); Pump(50); StartUndo; im := MutateForm.FindComponent('Image' + IntToStr(i)) as TImage; MutateForm.MutantClick(im); Pump(5); Inc(FUsed); if CheckUndo('mutazione ' + IntToStr(i)) then Inc(FChanged) else FLog.Add('FERMA mutazione'); end;
  FLog.Add(Format('%d azioni, %d cambiano', [FUsed, FChanged])); NothingLost;
end;

procedure TTestCommands.UseAll(f: FormLayout.TForm; part: Integer = 0; parts: Integer = 1);
var i, n, muted, off: Integer; c: TComponent; before, after, name, what: string; t, took: QWord; shot: Boolean; wasChecked: Boolean;
begin
  n := 0; muted := 0; off := 0; Restore(f); Pump(300);
  for i := 0 to f.ComponentCount - 1 do if i * parts div f.ComponentCount = part then begin
    c := f.Components[i]; what := '';
    if c is TMenuItem then begin
      if (TMenuItem(c).Count > 0) or (TMenuItem(c).Caption = '-') or not Reachable(TMenuItem(c)) then continue;
      if c.Name = 'mnuExit' then continue;       // chiude il programma
      if (Pos('mnuVar/', MenuPath(TMenuItem(c))) = 1) and (i mod 25 <> 0) then continue;    // una ogni 25: fanno tutte la stessa cosa
      name := MenuPath(TMenuItem(c)); what := 'menu';
    end
    else if (c is TToolButton) then begin if TToolButton(c).Style in [tbsSeparator, tbsDivider] then continue; what := 'pulsante'; end
    else if (c is TCustomButton) or (c is TCustomSpeedButton) then what := 'pulsante'
    else if (c is TCustomCheckBox) then what := 'casella'
    else if (c is TCustomComboBox) then what := 'tendina'
    else if (c is TCustomScrollBar) or (c is TCustomTrackBar) then what := 'cursore'
    else continue;
    if c is TControl then begin name := c.Name; if not OnShownPage(TControl(c)) then continue; end;
    Restore(f); if c is TControl then ShowPageOf(TControl(c));
    if f = EditForm then begin if c.Name = 'tbMove' then EditForm.tbRotate.Click; if (c.Name = 'tbPasteTriangle') or (c.Name = 'ToolButton10') or (c.Name = 'mnuPasteTriangle') then begin EditForm.SelectedTriangle := 1; EditForm.tbCopyTriangle.Click; EditForm.SelectedTriangle := 0; end; end;
    f.ModalResult := 0; FErrors := ''; FEvents := ''; Pump(30);
    if (c is TMenuItem) and not TMenuItem(c).Enabled or (c is TControl) and not TControl(c).IsEnabled then begin Inc(off); FLog.Add('SPENTO ' + f.ClassName + ' ' + what + ' ' + name); continue; end;
    Inc(n); StartUndo; before := State(True); FEvents := ''; t := GetTickCount64;
    try
      if c is TMenuItem then TMenuItem(c).Click
      else if c is TToolButton then begin if TToolButton(c).Style = tbsCheck then TToolButton(c).Down := not TToolButton(c).Down; TToolButton(c).Click; end
      else if c is TCustomSpeedButton then begin if TSpeedButton(c).GroupIndex <> 0 then TSpeedButton(c).Down := not TSpeedButton(c).Down or not TSpeedButton(c).AllowAllUp; TSpeedButton(c).Click; end
      else if c is TRadioButton then begin wasChecked := TRadioButton(c).Checked; if wasChecked then FEvents := ' già-scelto'; TRadioButton(c).Checked := True; end
      else if c is TCustomCheckBox then TCheckBox(c).Checked := not TCheckBox(c).Checked
      else if c is TCustomButton then TButton(c).Click
      else if c is TCustomComboBox then with TComboBox(c) do begin
        if Items.Count < 2 then FEvents := ' vuota' else begin ItemIndex := (ItemIndex + 1) mod Items.Count; if Assigned(OnSelect) then OnSelect(c); if Assigned(OnChange) then OnChange(c); end; end
      else if c is TCustomTrackBar then with TTrackBar(c) do if Position < Max then Position := Position + 1 else Position := Position - 1
      else if c is TCustomScrollBar then with TScrollBar(c) do if Position < Max - PageSize then Position := Position + 1 else Position := Position - 1;
    except on E: Exception do Failed(c, E); end;
    Pump(50); after := State(True); if (after = before) and (FEvents = '') then begin Pump(600); after := State(True); end;
    took := GetTickCount64 - t; if Pos('|' + c.Name + '|', '|mnuUndo|mnuRedo|mnuPopUndo|mnuPopRedo|btnUndo|btnRedo|tbUndo|tbRedo|') = 0 then CheckUndo(f.ClassName + ' ' + what + ' ' + name);
    if FErrors <> '' then FLog.Add('ERRORE ' + f.ClassName + ' ' + what + ' ' + name + ': ' + FErrors);
    if (after = before) and (FEvents = '') then begin Inc(muted); FLog.Add('MUTO ' + f.ClassName + ' ' + what + ' ' + name); end;
    if took > 4000 then FLog.Add(Format('LENTO %s %s %s: %d ms', [f.ClassName, what, name, took]));
    if GetEnvironmentVariable('APO_VERBOSE') <> '' then begin WriteLn(Format('  %s %s %s %d ms%s', [f.ClassName, what, name, took, FEvents])); Flush(Output); end;
  end;
  FMuted := FMuted + muted; FLog.Add(Format('%s: %d usati, %d muti, %d spenti', [f.ClassName, n, muted, off]));
  Restore(f); if f <> MainForm then f.Close;
end;

procedure TTestCommands.MainWindow;
begin UseAll(MainForm); NothingLost; end;
procedure TTestCommands.EditorWindow;
begin UseAll(EditForm, 0, 2); NothingLost; end;
procedure TTestCommands.EditorWindowMore;
begin UseAll(EditForm, 1, 2); NothingLost; end;
procedure TTestCommands.AdjustWindow;
begin UseAll(AdjustForm); NothingLost; end;
procedure TTestCommands.OtherWindows;
begin
  UseAll(MutateForm); UseAll(CurvesForm); UseAll(OptionsForm); UseAll(RenderForm); UseAll(ExportDialog); UseAll(frmPostProcess); UseAll(GradientBrowser); UseAll(SaveForm); UseAll(SavePresetForm);
  UseAll(TemplateForm); UseAll(LoadForm); UseAll(FullscreenForm); UseAll(TraceForm); UseAll(AboutForm); BackdropWindow.UseFlame(MainCp); UseAll(BackdropWindow); NothingLost;
end;

// senza nessuna azione collegata non può funzionare
procedure TTestCommands.EverythingHasACommand;
var i, k, n: Integer; f: TCustomForm; c: TComponent;
  function Has(const e: string): Boolean;
  begin Result := IsPublishedProp(c, e) and (GetMethodProp(c, e).Code <> nil); end;
begin
  n := 0;
  for i := 0 to Screen.CustomFormCount - 1 do begin
    f := Screen.CustomForms[i];
    for k := 0 to f.ComponentCount - 1 do begin
      c := f.Components[k];
      if c is TMenuItem then begin if (TMenuItem(c).Count > 0) or (TMenuItem(c).Caption = '-') or not Reachable(TMenuItem(c)) or Has('OnClick') then continue; end
      else if c is TToolButton then begin if (TToolButton(c).Style in [tbsSeparator, tbsDivider]) or not OnShownPage(TControl(c)) or Has('OnClick') or (TToolButton(c).DropdownMenu <> nil) then continue; end
      else if (c is TCustomButton) or (c is TCustomSpeedButton) then begin if not OnShownPage(TControl(c)) or Has('OnClick') then continue; if (c is TButton) and (TButton(c).ModalResult <> 0) then continue; end
      else continue;
      Inc(n); WriteLn('SENZA AZIONE ', f.ClassName, ' ', c.Name);
    end;
  end;
  AssertEquals('comandi senza azione', 0, n);
end;

// la qualità scelta nella barra vale subito: numero, calcolo, avanzamento, immagine più fine
// l'elenco può mostrare ancora i nomi di un file già riscritto
procedure TTestCommands.ListOfAnOldFile;
var before: string;
begin
  before := MainCp.name; AssertEquals('', LoadXMLFlameText(OpenFile, 'non c''è')); MainForm.LoadXMLFlame(OpenFile, 'non c''è'); AssertEquals(before, MainCp.name);
end;

procedure TTestCommands.QualityBox;
var b: TComboBox; i, moved: Integer; t: QWord; old: Double;
  procedure WaitRender(limit: Integer);
  begin
    t := GetTickCount64;
    repeat if MainForm.LoadSaveProgress.Position in [1..99] then Inc(moved); Pump(20);
    until (GetTickCount64 - t > QWord(limit)) or (moved > 0) and (MainForm.LoadSaveProgress.Position = 0);
  end;
begin
  old := defSampleDensity; b := MainForm.tbQualityBox;
  try
    AssertEquals('la casella mostra il valore in uso', FloatToStr(defSampleDensity), b.Text);
    AssertTrue('le voci ci sono', b.Items.Count > 5);
    i := b.Items.IndexOf('500'); AssertTrue('500 nella lista', i >= 0);
    b.ItemIndex := i; b.OnSelect(b); AssertEquals('scelta dalla lista', 500, defSampleDensity, 1e-6); moved := 0; WaitRender(20000);
    AssertTrue('il progresso si vede', moved > 0); AssertFalse('riquadri della barra di stato', MainForm.StatusBar.SimplePanel); AssertTrue('tempo', Pos(':', MainForm.StatusBar.Panels[1].Text) > 0);
    b.Text := '35'; b.OnExit(b); AssertEquals('scritta', 35, defSampleDensity, 1e-6);
    b.Text := 'abc'; b.OnExit(b); AssertEquals('non valida', 35, defSampleDensity, 1e-6); AssertEquals('torna com''era', '35', b.Text);
  finally defSampleDensity := old; b.Text := FloatToStr(old); MainForm.StopThread; end;
end;

procedure TTestCommands.Thumbnails;
var i: Integer; h: Integer;
begin
  MainForm.btnViewIcons.Click; Pump(2500); AssertTrue('miniature', MainForm.ListView1.ViewStyle = vsIcon); h := MainForm.UsedThumbnails.Height;
  AssertTrue(Format('alte quanto l''immagine: %d di %d', [h, MainForm.UsedThumbnails.Width]), (h > 0) and (h <= MainForm.UsedThumbnails.Width));
  for i := 0 to MainForm.ListView1.Items.Count - 1 do AssertTrue('ogni frattale ha la sua', (MainForm.ListView1.Items[i].ImageIndex >= 0) and (MainForm.ListView1.Items[i].ImageIndex < MainForm.UsedThumbnails.Count));
  if GetEnvironmentVariable('APO_VERBOSE') <> '' then for i := 0 to MainForm.ListView1.Items.Count - 1 do with MainForm.ListView1.Items[i].DisplayRect(drBounds) do WriteLn(Format('  %d: %d %d %d %d in %d', [i, Left, Top, Right, Bottom, MainForm.ListView1.ClientWidth]));
  for i := 1 to MainForm.ListView1.Items.Count - 1 do AssertTrue('una sotto l''altra', (MainForm.ListView1.Items[i].DisplayRect(drBounds).Top > MainForm.ListView1.Items[0].DisplayRect(drBounds).Bottom - 3) and (MainForm.ListView1.Items[i].DisplayRect(drBounds).Right <= MainForm.ListView1.ClientWidth));
  Photograph(MainForm, '-miniature'); MainForm.btnViewList.Click; Pump(200);
end;

procedure TTestCommands.XaosOfGroupsTab;
var g: TGroupXaos; e: TEditForm; n: Integer;
  procedure Write(col, row: Integer; const t: string);
  begin e.gridXaos.Col := col; e.gridXaos.Row := row; e.gridXaos.Cells[col, row] := t; e.ValidateChaos; end;
begin
  e := EditForm; MainCp.xform[0].group := 0; MainCp.xform[1].group := 1; e.Show; e.UpdateDisplay; ShowPageOf(e.gridXaos); Pump(200);
  // «da» e «a» insieme, ciascuno nella sua colonna
  n := e.SelectedTriangle; AssertEquals('una riga per trasformazione', MainCp.NumXForms + 1, e.gridXaos.RowCount); AssertEquals(3, e.gridXaos.ColCount);
  Write(1, 2 - n, FloatToStr(0.5)); Write(2, 2 - n, FloatToStr(0.25));
  AssertEquals('da', 0.5, MainCp.xform[1 - n].modWeights[n], 1e-9); AssertEquals('a', 0.25, MainCp.xform[n].modWeights[1 - n], 1e-9); Photograph(e, '-xaos');
  Write(1, 2 - n, '-3'); AssertEquals('non valido', 0.5, MainCp.xform[1 - n].modWeights[n], 1e-9);
  e.gridXaos.Col := 1; e.mnuChaosSetAll.Click; AssertEquals('solo la sua colonna', 0.25, MainCp.xform[n].modWeights[1 - n], 1e-9); AssertEquals(1.0, MainCp.xform[1 - n].modWeights[n], 1e-9);
  e.gridXaos.Col := 2; e.mnuChaosSetAll.Click; AssertEquals(1.0, MainCp.xform[n].modWeights[1 - n], 1e-9);
  AssertTrue('si vede tutta', e.gridXaos.ColWidths[0] + e.gridXaos.ColWidths[1] + e.gridXaos.ColWidths[2] <= e.gridXaos.ClientWidth);
  e.cbXaosOf.ItemIndex := 1; e.cbXaosOfChange(nil); Pump(100); AssertEquals('una riga per gruppo', 3, e.gridXaos.RowCount);
  Write(2, 2, FloatToStr(0.25)); Write(1, 2, FloatToStr(0.75)); g := MainCp.groupXaos; n := e.cp.xform[e.SelectedTriangle].group;
  AssertEquals(IfThen(n = 1, 0.75, 0.25), g.Weights[n, 1], 1e-9); if n = 0 then AssertEquals(0.75, g.Weights[1, 0], 1e-9);
  AssertTrue('nel file', Pos('group_chaos=', MainForm.RetrieveXML(MainCp)) > 0); Photograph(e, '-gruppi');
  e.cbXaosOf.ItemIndex := 0; e.cbXaosOfChange(nil); e.Close; MainCp.groupXaos := DefaultGroupXaos;
end;

// il numero accanto a ogni cursore si può scrivere: vale subito, fuori misura torna nei limiti
procedure TTestCommands.NumbersNextToTheSliders;
var w: TNoiseWindow; r: TReactionWindow; n: TNoiseSettings; b: TNumberBox; i, k, v, beyond: Integer; key: Char;
begin
  FTimer.Enabled := False;     // non deve chiudere queste due
  w := TNoiseWindow.Create(nil);
  try
    n := DefaultNoise; n.Method := nmAdaptive; n.Spots := 20; w.Noise := n; MainCp.sample_density := 5; w.StartPreview(MainCp, 160, 120); w.Show; Pump(500); k := 0; beyond := 0;
    for i := 0 to w.ComponentCount - 1 do if (w.Components[i] is TNumberBox) and TNumberBox(w.Components[i]).Visible then begin
      b := TNumberBox(w.Components[i]); Inc(k); AssertEquals('valore', IntToStr(TTrackBar(b.Tag).Position), b.Text); AssertTrue('a sinistra del cursore', b.Left + b.Width <= TTrackBar(b.Tag).Left);
      b.SetFocus; b.Text := '7'; if TTrackBar(b.Tag).Max >= 7 then AssertEquals('scritto', 7, TTrackBar(b.Tag).Position);
      b.Text := '99999'; key := #13; b.OnExit := nil; TOpenBox(b).KeyPress(key); AssertEquals('il cursore è alla fine', TTrackBar(b.Tag).Max, TTrackBar(b.Tag).Position); AssertTrue('oltre il cursore', b.Number >= TTrackBar(b.Tag).Max); if b.Number > TTrackBar(b.Tag).Max then Inc(beyond); AssertEquals(IntToStr(b.Number), b.Text); v := b.Number;
      b.Text := 'boh'; key := #13; TOpenBox(b).KeyPress(key); AssertEquals('non valido', IntToStr(v), b.Text);
      b.Text := IntToStr(TTrackBar(b.Tag).Min + 3); AssertEquals(TTrackBar(b.Tag).Min + 3, TTrackBar(b.Tag).Position);
    end;
    AssertEquals('caselle', 9, k); AssertEquals(-97, w.Noise.Balance); AssertEquals(3, w.Noise.Spots); AssertEquals(4, w.Noise.SpotSize); AssertEquals('oltre i cursori', 5, beyond);
    // un disco più largo del margine: i punti si ricalcolano e il valore resta
    for i := 0 to w.ComponentCount - 1 do if (w.Components[i] is TNumberBox) and (TNumberBox(w.Components[i]).Tag = PtrInt(w.Sliders[npSpread])) then TNumberBox(w.Components[i]).Text := '45';
    k := 0; Pump(800); while (k < 100) and ((w.Ready = nil) or (w.Ready.Noise.Params[npSpread] <> 45)) do begin Pump(200); Inc(k); end; AssertEquals(45, w.Noise.Params[npSpread]); AssertTrue('ricalcolata', w.Ready <> nil); AssertEquals(45, w.Ready.Noise.Params[npSpread]); w.tbSpeckles.Position := 9; AssertEquals('gli altri restano', 45, w.Noise.Params[npSpread]);
    Photograph(w, '-caselle');
  finally w.Free; end;
  MainCp.xform[0].group := 0; MainCp.xform[1].group := 1; MainCp.reactions.FromText('A/B:screen:strength=50:speed=300'); r := TReactionWindow.Create(nil);
  try
    r.StartPreview(MainCp, 160, 120); r.Show; Pump(500); k := 0;
    for i := 0 to r.ComponentCount - 1 do if (r.Components[i] is TNumberBox) and TNumberBox(r.Components[i]).Visible then begin b := TNumberBox(r.Components[i]); Inc(k);
      if b.Tag = Ord(rpSpeed) then begin b.SetFocus; b.Text := '1,37'; Pump(50); AssertEquals('velocità scritta, non arrotondata al cursore', 137, b.Number); AssertEquals('1,37', b.Text); end; end;
    AssertTrue('forza e velocità', k >= 2); Photograph(r, '-caselle');
  finally r.Free; end;
end;

// i comandi che azzerano, uno per volta e con l'effetto atteso
procedure TTestCommands.EditorResets;
  procedure Check(m: TMenuItem; const want: string);
  begin
    Restore(EditForm); EditForm.SelectedTriangle := 0; EditForm.UpdateDisplay; Pump(100); m.Click; Pump(50);
    with MainCp.xform[0] do AssertEquals(m.Name, want, StringReplace(Format('%.2f %.2f %.2f %.2f %.2f %.2f', [c[0][0], c[0][1], c[1][0], c[1][1], c[2][0], c[2][1]]), ',', '.', [rfReplaceAll]));
  end;
begin
  Check(EditForm.mnuReset, '1.00 0.00 0.00 1.00 0.00 0.00'); Check(EditForm.mnuResetTrgPosition, '0.80 0.20 -0.30 0.70 0.00 0.00');
end;

procedure RegisterButtonTests;
  // un gruppo per finestra: si possono provare insieme
  procedure Group(const name: string; const tests: array of string);
  var s: TTestSuite; i: Integer;
  begin s := TTestSuite.Create(name); for i := 0 to High(tests) do s.AddTest(TTestCommands.CreateWithName(tests[i])); GetTestRegistry.AddTest(s); end;
begin
  Group('ComandiPrincipale', ['MainWindow', 'EverythingHasACommand']); Group('ComandiEditor', ['EditorWindow']); Group('ComandiEditorAltri', ['EditorWindowMore']); Group('ComandiNuovi', ['QualityBox', 'ListOfAnOldFile', 'Thumbnails', 'XaosOfGroupsTab', 'EditorResets', 'NumbersNextToTheSliders']); Group('ComandiColori', ['AdjustWindow']); Group('ComandiAltre', ['OtherWindows']); Group('AnnullaCaselle', ['EditorBoxes']); Group('AnnullaTabelle', ['EditorTables', 'EditorKeys']); Group('AnnullaSposta', ['MoveTriangles']); Group('AnnullaRuota', ['RotateTriangles']); Group('AnnullaScala', ['ScaleTriangles']); Group('AnnullaRegolazioni', ['AdjustValues']); Group('AnnullaCursori', ['AdjustBars']); Group('AnnullaImmagine', ['MainPicture']);
end;
end.
