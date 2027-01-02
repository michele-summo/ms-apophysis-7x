{ Test di unita' di Apophysis per Linux. Uso: apotests [gruppo...]
  Gruppi: Adattatori, Motore, Rumore, Reazioni, Memoria, Raw, Automatico, Scelte, Obiettivi, TrameFini, Sfondo, Immagini, Plugin, Lingue, Interfaccia, Rendering, RenderingAutomatico, Finestre, Editor, Annulla, ComandiPrincipale, ComandiEditor, ComandiColori, ComandiAltre, ComandiNuovi, Misure100...Misure200 (senza argomenti: tutti). Codice d'uscita 1 se qualcosa fallisce. }
program apotests;
{$ifdef MSWINDOWS}{$APPTYPE CONSOLE}{$endif}
{$R '../../Resources/apophysis7x.res'}
uses
  {$ifdef UNIX}cthreads, cwstring,{$endif} Interfaces, Classes, SysUtils, Math, Forms, fpcunit, testregistry,
  testshims, testengine, testnoise, testreactions, testmemory, testraw, testtuning, testfine, testbackdrop, testimages, testplugins, testlang, testgui, testscale, testbuttons, Settings, Global, FormLayout, varGenericPlugin,
  varHemisphere, varLog, varPolar2, varRings2, varFan2, varCross, varWedge, varEpispiral, varBwraps, varpdj,
  varJuliaN, varJuliaScope, varJulia3Djf, varJulia3Dz, varCurl, varCurl3D, varRadialBlur, varBlurCircle, varBlurZoom,
  varBlurPixelize, varFalloff2, varRectangles, varSplits, varSeparation, varBipolar, varLoonie, varEscher, varScry,
  varNGon, varFoci, varLazysusan, varMobius, varCrop, varElliptic, varWaves2, varAuger, varPreSpherical, varPreDcImage,
  varPreSinusoidal, varPreDisc, varPreBwraps, varPreCrop, varPreFalloff2, varPostBwraps, varPostCurl, varPostCurl3D,
  varPostCrop, varPostFalloff2, varClassic;
type
  TReport = class(TInterfacedObject, ITestListener)
    Bad: Integer;
    procedure AddFailure(ATest: TTest; f: TTestFailure);
    procedure AddError(ATest: TTest; f: TTestFailure);
    procedure StartTest(ATest: TTest);
    procedure EndTest(ATest: TTest);
    procedure StartTestSuite(s: TTestSuite);
    procedure EndTestSuite(s: TTestSuite);
  end;
procedure TReport.AddFailure(ATest: TTest; f: TTestFailure);
begin Inc(Bad); WriteLn('FALLITO ', ATest.TestName, ': ', f.ExceptionMessage); end;
procedure TReport.AddError(ATest: TTest; f: TTestFailure);
begin Inc(Bad); WriteLn('ERRORE  ', ATest.TestName, ': ', f.ExceptionClassName, ': ', f.ExceptionMessage, ' ', f.LocationInfo); end;
procedure TReport.StartTest(ATest: TTest); begin if GetEnvironmentVariable('APO_VERBOSE') <> '' then begin WriteLn(ATest.TestName); Flush(Output); end; end;
procedure TReport.EndTest(ATest: TTest); begin Flush(Output); end;
procedure TReport.StartTestSuite(s: TTestSuite); begin end;
procedure TReport.EndTestSuite(s: TTestSuite); begin end;

function Wanted(const n: string): Boolean;
var i: Integer;
begin
  Result := ParamCount = 0;
  for i := 1 to ParamCount do if SameText(ParamStr(i), n) then Result := True;
end;

procedure RunOnly(s: TTestSuite; const name: string; res: TTestResult);
var i: Integer;
begin
  for i := 0 to s.ChildTestCount - 1 do
    // la finestra principale apre il flame su cui lavorano le altre prove
    if SameText(s.Test[i].TestName, name) or SameText(s.Test[i].TestName, 'TMainForm') then s.Test[i].Run(res)
    else if s.Test[i] is TTestSuite then RunOnly(TTestSuite(s.Test[i]), name, res);
end;

var r: TReport; res: TTestResult; i: Integer; t: TTest;
begin
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  FormatSettings.DecimalSeparator := '.';
  PluginErrorsToConsole := True;
  // Misure150: tutto con i caratteri al 150 %
  if (ParamCount > 0) and SameText(Copy(ParamStr(1), 1, 6), 'Misure') then TextScale := StrToIntDef(Copy(ParamStr(1), 7, 3), 100);
  Application.Initialize;
  InitializePlugins; if PluginMessages <> '' then Write(PluginMessages);
  ReadSettings; UseTestLanguage;
  RegisterPluginTests; CreateForms; RegisterGuiTests; RegisterScaleTests; RegisterButtonTests;
  r := TReport.Create; r._AddRef; res := TTestResult.Create; res.AddListener(r);
  for i := 0 to GetTestRegistry.ChildTestCount - 1 do begin
    t := GetTestRegistry.Test[i];
    if not Wanted(t.TestName) then continue;
    // APO_ONLY=nome: una prova sola del gruppo
    if (GetEnvironmentVariable('APO_ONLY') = '') or not (t is TTestSuite) then t.Run(res)
    else RunOnly(TTestSuite(t), GetEnvironmentVariable('APO_ONLY'), res);
  end;
  WriteLn('test eseguiti: ', res.RunTests, ', falliti: ', r.Bad);
  Flush(Output);
  if (r.Bad > 0) or (res.RunTests = 0) then Halt(1) else Halt(0);
end.
