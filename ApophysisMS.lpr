{ Apophysis MS: progetto per Free Pascal/Lazarus (Linux e Windows).
  Stessa licenza GPL v2+ e stessi autori del programma originale. }
program ApophysisMS;

// without this Windows opens a black console window next to the program
{$ifdef MSWINDOWS}{$apptype GUI}{$endif}

{$R 'Resources/apophysis7x.res'}

uses
  {$ifdef UNIX}cthreads, cwstring, DebugTrace,{$endif} ConsoleArgs, Interfaces, Classes, SysUtils, Forms, Dialogs,
  Binary, Base64, CustomDrawControl, LibXmlComps, LibXmlParser, RegexHelper,
  CurvesControl, Global, CommandLine, ConsoleMode, MissingPlugin, Settings, Translation, ParameterIO,
  Bezier, VariationDictionary, RndFlame, ControlPoint, cmapdata, cmap, GradientHlpr,
  XFormMan, XForm, BaseVariation, RenderingCommon, RenderingInterface, RenderingImplementation, BucketFillerThread,
  RenderThread, ImageMaker, varHemisphere, varLog, varPolar2, varRings2, varFan2,
  varCross, varWedge, varEpispiral, varBwraps, varpdj, varJuliaN, varJuliaScope,
  varJulia3Djf, varJulia3Dz, varCurl, varCurl3D, varRadialBlur, varBlurCircle, varBlurZoom,
  varBlurPixelize, varFalloff2, varRectangles, varSplits, varSeparation, varBipolar, varLoonie,
  varEscher, varScry, varNGon, varFoci, varLazysusan, varMobius, varCrop,
  varElliptic, varWaves2, varAuger, varPreSpherical, varPreDcImage, varPreSinusoidal, varPreDisc, varPreBwraps,
  varPreCrop, varPreFalloff2, varPostBwraps, varPostCurl, varPostCurl3D, varPostCrop, varPostFalloff2, varClassic,
  varGenericPlugin, Main, Tracer, About, Adjust, Browser, Editor,
  FormExport, formPostProcess, NoiseForm, ReactionForm, BackdropPanel, BackdropForm, FormRender, Fullscreen, ImageColoring, LoadTracker, Mutate,
  Options, Save, SavePreset, SplashForm, Template, Curves;

begin
  FormatSettings.DecimalSeparator := '.';
  if ConsoleRequested then begin
    PrepareConsole;
    Application.Initialize;
    Halt(RunConsole);
  end;

  Application.Initialize;
{$ifdef MSWINDOWS}
  // a change of the Windows settings must not bring back the decimal comma; the property only works there
  {$warn SYMBOL_PLATFORM off}
  Application.UpdateFormatSettings := False;
  {$warn SYMBOL_PLATFORM on}
{$endif}
  Application.Title := APP_NAME + ' ' + APP_VERSION;
  ReadLanguageSetting;
  LoadLanguage(LanguageFile);

  SplashWindow := TSplashWindow.Create(Application);
  SplashWindow.Show;
  SplashWindow.Update;

  PluginProgress := SplashPluginProgress;
  InitializePlugins;
  PluginProgress := nil;

  Application.CreateForm(TMainForm, MainForm);
  Application.CreateForm(TTraceForm, TraceForm);
  Application.CreateForm(TAboutForm, AboutForm);
  Application.CreateForm(TAdjustForm, AdjustForm);
  Application.CreateForm(TGradientBrowser, GradientBrowser);
  Application.CreateForm(TEditForm, EditForm);
  Application.CreateForm(TExportDialog, ExportDialog);
  Application.CreateForm(TfrmPostProcess, frmPostProcess);
  Application.CreateForm(TRenderForm, RenderForm);
  Application.CreateForm(TFullscreenForm, FullscreenForm);
  Application.CreateForm(TfrmImageColoring, frmImageColoring);
  Application.CreateForm(TLoadForm, LoadForm);
  Application.CreateForm(TMutateForm, MutateForm);
  Application.CreateForm(TOptionsForm, OptionsForm);
  Application.CreateForm(TSaveForm, SaveForm);
  Application.CreateForm(TSavePresetForm, SavePresetForm);
  Application.CreateForm(TTemplateForm, TemplateForm);
  Application.CreateForm(TCurvesForm, CurvesForm);
  Application.CreateForm(TBackdropWindow, BackdropWindow);


  Application.Run;
end.
