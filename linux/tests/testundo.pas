{ Annulla e ripeti: ogni passo riporta il frattale com'era, intero; la conferma di "nuovo frattale". }
unit testundo;
{$mode delphi}{$H+}
interface
uses fpcunit, testregistry, Classes;
type
  TTestUndo = class(TTestCase)
  private
    Old: string; OldName: string; Steps: TStringList;
    procedure Same(const what: string; i: Integer);
    procedure Start(const xml: string);
    procedure Note;
    procedure BackAndForth;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure EveryValueComesBack;
    procedure NamesComeBack;
    procedure NamesInTheFile;
    procedure ManySteps;
    procedure ANewChangeForgetsWhatWasUndone;
    procedure ButtonsAndMenus;
    procedure AnotherFlameStartsAgain;
    procedure InTheEditor;
    procedure SavedListOpens;
    procedure NewFlameAsks;
  end;
// tutto quello che un annulla deve riportare com'era
function WholeFlame: string;
implementation
uses SysUtils, Math, Forms, Controls, ControlPoint, XForm, XFormMan, Global, Main, Editor, Adjust, Translation, ColorReactions, BackdropFilter, testengine, testgui;

const ALFA = '<flame name="Alfa" size="320 200" center="0.123456789 -0.25" scale="61.2345678" oversample="2" filter="0.4567" quality="50" background="0.1 0.2 0.3" brightness="3.45678" gamma="2.34567" vibrancy="0.87654" gamma_threshold="0.0123" estimator_radius="7.5" cam_pitch="0.3" cam_yaw="0.2" cam_zpos="0.1" cam_perspective="0.15" cam_dof="0.05" >'#10 +
  '<xform weight="0.5" color="0.123456" symmetry="0.25" linear="0.3" julian="0.7" coefs="0.123456789 0.2 -0.3 0.4 0.5 0.6" post="1 0.1 0 1 0 0.2" julian_power="3" julian_dist="1.5" opacity="0.75" name="primo"/>'#10 +
  '<xform weight="1.5" color="1" spherical="1" coefs="0.5 0 0 0.5 -0.4 0.1" chaos="1 0.5" var_color="0.5"/>'#10 + '<finalxform color="0" symmetry="1" linear="1" bubble="0.2" coefs="1 0 0 1 0 0"/>'#10;

procedure TTestUndo.Start(const xml: string);
var cp: TControlPoint;
begin
  cp := ParseFlame(xml); try MainCp.Copy(cp); MainCp.name := cp.name; finally cp.Free; end; MainCp.sample_density := defSampleDensity; Transforms := MainCp.TrianglesFromCP(MainTriangles); MainForm.UndoIndex := 0; MainForm.UndoMax := 0; Steps.Clear; MainForm.UpdateWindows; Pump(20); Note;
end;
procedure TTestUndo.SetUp; begin Steps := TStringList.Create; Old := MainForm.RetrieveXML(MainCp); OldName := MainCp.name; end;
procedure TTestUndo.TearDown; begin Start(Old); MainCp.name := OldName; Steps.Free; EditForm.Close; AdjustForm.Close; end;

function WholeFlame: string;
var d: Extended; old: Boolean;
begin
  // la qualita' e' quella dell'anteprima, non del frattale
  d := MainCp.sample_density; MainCp.sample_density := 1; old := OldPaletteFormat; OldPaletteFormat := False; MainCp.FillUsedPlugins;
  Result := MainCp.name + LineEnding + Format('contrasto %g trasparente %d finale %d', [MainCp.contrast, Ord(MainCp.Transparency), Ord(MainCp.FinalXformEnabled)]) + LineEnding + MainForm.RetrieveXML(MainCp); MainCp.sample_density := d; OldPaletteFormat := old;
end;
procedure TTestUndo.Note; begin while Steps.Count > MainForm.UndoIndex do Steps.Delete(Steps.Count - 1); Steps.Add(WholeFlame); end;
procedure TTestUndo.Same(const what: string; i: Integer);
var a, b: TStringList; k: Integer;
begin
  AssertEquals(what, i, MainForm.UndoIndex); a := TStringList.Create; b := TStringList.Create;
  try a.Text := Steps[i]; b.Text := WholeFlame; for k := 0 to Min(a.Count, b.Count) - 1 do AssertEquals(Format('%s, passo %d', [what, i]), a[k], b[k]); AssertEquals(what, a.Count, b.Count); finally a.Free; b.Free; end;
end;
procedure TTestUndo.BackAndForth;
var i, n, turn: Integer;
begin
  n := MainForm.UndoIndex; AssertEquals(n, MainForm.UndoMax);
  for turn := 1 to 2 do begin
    for i := n - 1 downto 0 do begin MainForm.Undo; Same('annulla', i); end;
    for i := 1 to n do begin MainForm.Redo; Same('ripeti', i); end;
  end;
end;

// una modifica per volta, ognuna a qualcosa di diverso
procedure TTestUndo.EveryValueComesBack;
var k: Integer; v: Double;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>');
  for k := 0 to 33 do begin
    MainForm.UpdateUndo;
    with MainCp do case k of
      0: brightness := 4.56789; 1: gamma := 1.23456; 2: vibrancy := 0.34567; 3: contrast := 1.5678; 4: gamma_threshold := 0.00123; 5: background[1] := 77; 6: center[0] := 1.23456789; 7: pixels_per_unit := 33.3333333; 8: FAngle := 0.7654321;
      9: cameraPitch := 0.9; 10: cameraDOF := 0.123; 11: zoom := 0.54321; 12: begin width := 640; height := 361; end; 13: spatial_filter_radius := 0.789; 14: spatial_oversample := 3; 15: cmap[17][1] := 99; 16: estimator := 3.25; 17: estimator_min := 1.5;
      18: xform[0].c[0, 0] := 0.987654321; 19: xform[0].p[1, 1] := 0.3333333333; 20: xform[0].density := 0.3333333333; 21: xform[1].color := 0.7777777; 22: xform[1].symmetry := -0.3; 23: xform[0].SetVariation(GetVariationIndex('blur'), 0.0123456); 24: begin v := 5; xform[0].SetVariable('julian_power', v); end;
      25: xform[0].modWeights[1] := 0.25; 26: xform[1].transOpacity := 0.1; 27: xform[1].pluginColor := 0.9; 28: xform[1].TransformName := 'secondo {nome} 1 time 7, "x"'; 29: xform[1].group := 2; 30: curvePoints[1][1].x := 0.3; 31: invert_luminance := not invert_luminance; 32: Transparency := not Transparency; 33: FinalXformEnabled := not FinalXformEnabled;
    end;
    Note; AssertTrue('e'' cambiato ' + IntToStr(k), Steps[k] <> Steps[k + 1]);
  end;
  BackAndForth;
end;

// il nome di una trasformazione, com'e' scritto, resta anche nel file
procedure TTestUndo.NamesInTheFile;
const Name = 'a "b" <c> & d';
var cp: TControlPoint;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); MainCp.xform[0].TransformName := Name; MainCp.xform[0].pluginColor := 0.25; MainCp.xform[1].TransformName := ''; cp := ParseFlame(MainForm.RetrieveXML(MainCp));
  try AssertEquals(Name, cp.xform[0].TransformName); AssertEquals(0.25, cp.xform[0].pluginColor, 1e-9); AssertEquals('', cp.xform[1].TransformName); finally cp.Free; end;
end;

procedure TTestUndo.NamesComeBack;
const Names: array[0..8] of string = ('Alfa', 'alfa', 'due parole', 'con {graffe} e }', '0001-numero', ' spazio', 'città è "qui"', '12-palette:', '');
var k: Integer;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); for k := 1 to High(Names) do begin MainForm.UpdateUndo; MainCp.name := Names[k]; MainCp.xform[0].color := k / 10; Note; end; BackAndForth;
  // il nome cambia dopo un annulla: lo stesso passo ha un altro nome, e resta l'ultimo
  for k := 1 to 4 do MainForm.Undo; MainForm.UpdateUndo; MainCp.name := 'ALFA'; Note; MainForm.Undo; MainCp.name := 'poi'; Steps.Delete(Steps.Count - 1); Steps[MainForm.UndoIndex] := WholeFlame; MainForm.UpdateUndo; MainCp.name := 'fine'; Note; BackAndForth;
end;

procedure TTestUndo.ManySteps;
var k: Integer; t: QWord;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); t := GetTickCount64; for k := 1 to 300 do begin MainForm.UpdateUndo; MainCp.xform[0].c[2, 0] := k / 7; Note; end; AssertTrue(Format('%d ms', [GetTickCount64 - t]), GetTickCount64 - t < 15000);
  for k := 299 downto 250 do begin MainForm.Undo; Same('annulla', k); end; for k := 251 to 300 do begin MainForm.Redo; Same('ripeti', k); end;
end;

procedure TTestUndo.ANewChangeForgetsWhatWasUndone;
var k: Integer;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); for k := 1 to 6 do begin MainForm.UpdateUndo; MainCp.xform[0].color := k / 10; Note; end;
  for k := 1 to 4 do MainForm.Undo; AssertTrue(MainForm.mnuRedo.Enabled); MainForm.UpdateUndo; MainCp.xform[0].color := 0.9; Note; AssertFalse('niente da ripetere', MainForm.mnuRedo.Enabled); AssertEquals(3, MainForm.UndoMax);
  MainForm.Redo; Same('in cima non fa nulla', 3); BackAndForth; for k := 1 to 3 do MainForm.Undo; MainForm.Undo; Same('in fondo non fa nulla', 0);
end;

procedure TTestUndo.ButtonsAndMenus;
  procedure Look(const what: string; undo, redo: Boolean);
  var e: TControl;
  begin
    AssertEquals(what, undo, MainForm.mnuUndo.Enabled); AssertEquals(what, redo, MainForm.mnuRedo.Enabled); AssertEquals(what, undo, MainForm.mnuPopUndo.Enabled); AssertEquals(what, redo, MainForm.mnuPopRedo.Enabled);
    for e in TArray<TControl>.Create(MainForm.btnUndo, EditForm.tbUndo, AdjustForm.btnUndo) do AssertEquals(what + ' ' + e.Name, undo, e.Enabled); for e in TArray<TControl>.Create(MainForm.btnRedo, EditForm.tbRedo, AdjustForm.btnRedo) do AssertEquals(what + ' ' + e.Name, redo, e.Enabled);
    AssertEquals(what, undo, EditForm.mnuUndo.Enabled); AssertEquals(what, redo, EditForm.mnuRedo.Enabled);
  end;
var k: Integer;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); for k := 1 to 4 do begin MainForm.UpdateUndo; MainCp.xform[0].color := k / 10; Note; end; Look('in cima', True, False);
  MainForm.mnuUndo.Click; Look('uno', True, True); Same('menu', 3); MainForm.btnUndo.Click; Same('pulsante', 2); EditForm.tbUndo.Click; Same('editor', 1); AdjustForm.btnUndo.Click; Same('regolazioni', 0); Look('in fondo', False, True);
  MainForm.mnuRedo.Click; Same('menu', 1); MainForm.btnRedo.Click; Same('pulsante', 2); EditForm.tbRedo.Click; Same('editor', 3); AdjustForm.btnRedo.Click; Same('regolazioni', 4); Look('in cima', True, False);
  AssertTrue('con un nome', (MainForm.mnuUndo.Caption <> '') and (MainForm.mnuRedo.Caption <> '') and (MainForm.btnUndo.Hint <> '') and (MainForm.btnRedo.Hint <> '') and (EditForm.tbUndo.Hint <> '') and (EditForm.tbRedo.Hint <> ''));
  AssertEquals('le stesse parole', TextByKey('common-undo'), StringReplace(MainForm.mnuUndo.Caption, '&', '', [])); AssertEquals(TextByKey('common-redo'), StringReplace(MainForm.mnuRedo.Caption, '&', '', []));
end;

// i passi dell'altro frattale non c'entrano piu'
procedure TTestUndo.AnotherFlameStartsAgain;
var k: Integer;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); for k := 1 to 5 do begin MainForm.UpdateUndo; MainCp.xform[0].color := k / 10; Note; end;
  Start(StringReplace(ALFA, '"Alfa"', '"B"', []) + Palette(1, 2, 3) + '</flame>'); for k := 1 to 3 do begin MainForm.UpdateUndo; MainCp.xform[1].color := k / 10; Note; end; BackAndForth;
end;

// le azioni vere dell'editor
procedure TTestUndo.InTheEditor;
var k: Integer;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); EditForm.Show; EditForm.UpdateDisplay; Pump(100); EditForm.SelectedTriangle := 0;
  for k := 0 to 9 do begin
    case k of 0: EditForm.tbAdd.Click; 1: EditForm.tbDuplicate.Click; 2: EditForm.mnuFlipVertical.Click; 3: begin EditForm.SelectedTriangle := 1; EditForm.tbDelete.Click; end; 4: EditForm.btnXcoefs.Click; 5: EditForm.btnYpost.Click; 6: EditForm.tbFlipHorz.Click; 7: EditForm.tbEnableFinalXform.Click; 8: EditForm.bClear.Click; 9: EditForm.tbRotate90CW.Click; end;
    Pump(30); if MainForm.UndoIndex >= Steps.Count then Note else Steps[MainForm.UndoIndex] := WholeFlame;
  end;
  AssertTrue(IntToStr(MainForm.UndoIndex), MainForm.UndoIndex >= 7); BackAndForth; AssertEquals('l''editor mostra questo', MainCp.NumXForms, EditForm.cp.NumXForms);
end;

// "Salva le modifiche": il file si apre come gli altri
procedure TTestUndo.SavedListOpens;
var s: TStringList; i, n: Integer; f: string;
begin
  Start(ALFA + Palette(10, 200, 30) + '</flame>'); for i := 1 to 5 do begin MainForm.UpdateUndo; MainCp.xform[0].color := i / 10; Note; end; MainForm.Undo; MainForm.Undo; MainForm.UpdateUndo; MainCp.xform[0].color := 0.77; Note; MainForm.Undo;
  f := UndoFile; AssertTrue(f, FileExists(f)); s := TStringList.Create;
  try s.LoadFromFile(f); n := 0; for i := 0 to s.Count - 1 do if Pos(' {', s[i]) > 0 then begin AssertEquals('uno per passo, in ordine', Format('%.4d-Alfa {', [n]), s[i]); Inc(n); end; AssertEquals(5, n); finally s.Free; end;
end;

// "nuovo frattale" chiede prima; con No non cambia nulla, con Si' si puo' tornare indietro
procedure TTestUndo.NewFlameAsks;
var p: TSavePresser; way: Integer; blank: Boolean;
begin
  blank := AlwaysCreateBlankFlame; AlwaysCreateBlankFlame := True; p := TSavePresser.Create(nil);
  try for way := 0 to 2 do begin
    Start(ALFA + Palette(10, 200, 30) + '</flame>'); EditForm.Show; EditForm.UpdateDisplay; Pump(100); p.Questions := 0; p.Yes := False;
    case way of 0: EditForm.tbResetAll.Click; 1: MainForm.New1.Click; 2: MainForm.ToolButton8.Click; end; Pump(50); AssertEquals('chiede', 1, p.Questions); Same('no', 0);
    p.Yes := True; case way of 0: EditForm.tbResetAll.Click; 1: MainForm.New1.Click; 2: MainForm.ToolButton8.Click; end; Pump(50); AssertEquals('chiede ancora', 2, p.Questions); AssertEquals(1, MainForm.UndoIndex); AssertEquals('vuoto', 1, MainCp.NumXForms); AssertEquals(1, MainCp.xform[0].GetVariation(0), 0); Note; BackAndForth;
  end; finally p.Free; AlwaysCreateBlankFlame := blank; end;
  AssertTrue('il testo', TextByKey('main-confirmnew') <> '');
end;
end.
