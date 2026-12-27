{ Command line use: renders flames and lists information without opening the windows.
  The main program uses it when it is started with options. }
unit ConsoleMode;

{$mode delphi}{$H+}

interface

// to be called before RunConsole (on Windows, connects the program to the console it was started from)
procedure PrepareConsole;

// runs the request; returns the exit code: 0 ok, 1 error, 2 wrong command line
function RunConsole: integer;

implementation

uses
  LCLIntf, LCLType, WinCompat, Classes, SysUtils, Math, Forms, Registry, Global, XFormMan, ControlPoint, RenderingCommon,
  RenderingInterface, RenderingImplementation, NoiseReduction, ColorReactions, varGenericPlugin, SplashForm, Main, ImageFormats;

type
  TConsoleError = class(Exception);
  TUsageError = class(TConsoleError);

  TConsoleJob = class
  private
    FInput, FOutput, FName: string;
    FWidth, FHeight, FIndex, FOversample, FThreads, FQuality: integer;
    FDensity, FFilter: double;
    FAll, FTransparent, FLossless, FQuiet, FInfo, FVariations, FPlugins, FHelp, FVersion: boolean;
    FNoise: TNoiseSettings;
    FReactions: TReactions;
    FReactionsGiven: boolean;    // instead of those of the flame
    FSettings: TRegistry;
    FLastStep: integer;
    procedure ReadOptions;
    procedure OpenSettings;
    procedure LoadProgram;
    procedure ShowProgress(prog: double);
    procedure RenderFlame(const xml, fileName: string);
    procedure ProcessFile;
    procedure ListVariations(first: integer);
    procedure ShowHelp;
    procedure EventFailed(Sender: TObject; E: Exception);
  end;

{$ifdef MSWINDOWS}
const
  STDOUT_ID = DWORD(-11);
  STDERR_ID = DWORD(-12);

var
  OpenedOutput: THandle = 0;     // the console of the caller, when Windows does not give it by itself

function AttachConsole(processId: DWORD): LongBool; stdcall; external 'kernel32.dll' name 'AttachConsole';
function ApiGetStdHandle(id: DWORD): THandle; stdcall; external 'kernel32.dll' name 'GetStdHandle';
function ApiWriteFile(h: THandle; const buf; count: DWORD; out written: DWORD; ovl: pointer): LongBool; stdcall;
  external 'kernel32.dll' name 'WriteFile';

// a windowed program has no standard streams of its own: write to those of the caller
procedure Put(id: DWORD; const s: string);
var
  h: THandle;
  n: DWORD;
  u: UTF8String;
begin
  h := ApiGetStdHandle(id);
  if (h = 0) or (h = THandle(-1)) then h := OpenedOutput;
  if (h = 0) or (h = THandle(-1)) then exit;
  u := UTF8String(s) + #13#10;
  ApiWriteFile(h, u[1], Length(u), n, nil);
end;

procedure Say(const s: string);
begin
  Put(STDOUT_ID, s);
end;

procedure Complain(const s: string);
begin
  Put(STDERR_ID, s);
end;
{$else}
procedure Say(const s: string);
begin
  WriteLn(s);
end;

procedure Complain(const s: string);
begin
  WriteLn(StdErr, s);
end;
{$endif}

function ProcessorCount: integer;
var
  si: TSystemInfo;
begin
  GetSystemInfo(si);
  Result := si.dwNumberOfProcessors;
end;

procedure PrepareConsole;
begin
  {$ifdef MSWINDOWS}
  if ApiGetStdHandle(STDOUT_ID) = 0 then begin
    AttachConsole(DWORD(-1));
    OpenedOutput := FileOpen('CONOUT$', fmOpenWrite or fmShareDenyNone);
  end;
  {$endif}
end;

function ToFloat(const option, s: string): double;
var
  code: integer;
begin
  Val(s, Result, code);
  if (code <> 0) or IsNan(Result) or IsInfinite(Result) then
    raise TUsageError.Create('invalid number for ' + option + ': ' + s);
end;

function ToInt(const option, s: string; min, max: integer): integer;
var
  code: integer;
begin
  Val(s, Result, code);
  if (code <> 0) or (Result < min) or (Result > max) then
    raise TUsageError.CreateFmt('%s must be a whole number between %d and %d: %s', [option, min, max, s]);
end;

{ TConsoleJob }

procedure TConsoleJob.ReadOptions;
var
  i, p: integer;
  key, value, noiseOption: string;
  inlineValue, toleranceGiven: boolean;
  // the parameters depend on the method, which can come after them
  noiseGiven: array[TNoiseParam] of string;
  param: TNoiseParam;

  function NoiseParameter: boolean;
  var
    n: TNoiseParam;
  begin
    Result := true;
    for n := Low(TNoiseParam) to High(TNoiseParam) do
      if key = '--noise-' + NoiseParamNames[n] then begin
        param := n;
        exit;
      end;
    Result := false;
  end;

  function Next: string;
  begin
    if inlineValue then
      Result := value
    else begin
      inc(i);
      if i > ParamCount then raise TUsageError.Create('missing value after ' + key);
      Result := ParamStr(i);
    end;
    if Result = '' then raise TUsageError.Create('empty value for ' + key);
    inlineValue := false;
  end;

begin
  FIndex := 0;
  FNoise := DefaultNoise;
  noiseOption := '';
  toleranceGiven := false;
  for param := Low(TNoiseParam) to High(TNoiseParam) do noiseGiven[param] := '';
  i := 1;
  while i <= ParamCount do begin
    key := ParamStr(i);
    value := '';
    p := Pos('=', key);
    inlineValue := (p > 0) and (Copy(key, 1, 2) = '--');
    if inlineValue then begin
      value := Copy(key, p + 1, MaxInt);
      key := Copy(key, 1, p - 1);
    end;
    if (key = '-o') or (key = '--output') then FOutput := Next
    else if (key = '-w') or (key = '--width') then FWidth := ToInt(key, Next, 1, 65535)
    else if (key = '-H') or (key = '--height') then FHeight := ToInt(key, Next, 1, 65535)
    else if (key = '-q') or (key = '--quality') then begin
      FDensity := ToFloat(key, Next);
      if FDensity <= 0 then raise TUsageError.Create('the quality must be greater than 0');
    end
    else if (key = '-s') or (key = '--oversample') then FOversample := ToInt(key, Next, 1, 16)
    else if (key = '-f') or (key = '--filter') then begin
      FFilter := ToFloat(key, Next);
      if FFilter <= 0 then raise TUsageError.Create('the filter radius must be greater than 0');
    end
    else if key = '--noise' then begin
      value := Next;
      if not NoiseMethodFromName(value, FNoise.Method) then raise TUsageError.Create('unknown noise reduction: ' + value);
    end
    else if NoiseParameter then begin noiseGiven[param] := Next; noiseOption := key; end
    else if key = '--noise-space' then begin
      value := Next;
      if not NoiseSpaceFromName(value, FNoise.Space) then raise TUsageError.Create('--noise-space must be 2d or 3d: ' + value);
      noiseOption := key;
    end
    else if key = '--noise-tolerance' then begin
      FNoise.Tolerance := ToInt(key, Next, 1, MAX_TOLERANCE);
      noiseOption := key;
      toleranceGiven := true;
    end
    else if key = '--noise-detail' then begin FNoise.Detail := ToInt(key, Next, 0, 100); noiseOption := key; end
    else if key = '--noise-balance' then begin FNoise.Balance := ToInt(key, Next, -MAX_BALANCE, MAX_BALANCE); noiseOption := key; end
    else if key = '--spots' then FNoise.Spots := ToInt(key, Next, 0, 100)
    else if key = '--spot-size' then FNoise.SpotSize := ToInt(key, Next, 1, MAX_SPOT_SIZE)
    else if key = '--speckles' then FNoise.Speckles := ToInt(key, Next, 0, 100)
    else if key = '--reactions' then begin
      value := Next;
      FReactions := DefaultReactions;
      FReactionsGiven := true;
      if not SameText(value, 'none') and not FReactions.FromText(value) then raise TUsageError.Create('invalid reactions: ' + value);
    end
    else if (key = '-i') or (key = '--index') then FIndex := ToInt(key, Next, 1, MaxInt)
    else if (key = '-n') or (key = '--name') then FName := Next
    else if (key = '-j') or (key = '--threads') then FThreads := ToInt(key, Next, 1, 256)
    else if (key = '--image-quality') or (key = '--jpeg-quality') then FQuality := ToInt(key, Next, 1, 100)
    else if key = '--lossless' then FLossless := true
    else if (key = '-a') or (key = '--all') then FAll := true
    else if (key = '-t') or (key = '--transparent') then FTransparent := true
    else if key = '--quiet' then FQuiet := true
    else if key = '--info' then FInfo := true
    else if key = '--variations' then FVariations := true
    else if key = '--plugins' then FPlugins := true
    else if (key = '-h') or (key = '--help') then FHelp := true
    else if key = '--version' then FVersion := true
    else if (Copy(key, 1, 1) = '-') and (key <> '-') then raise TUsageError.Create('unknown option: ' + key)
    else if FInput = '' then FInput := ParamStr(i)
    else raise TUsageError.Create('more than one input file: ' + ParamStr(i));
    if inlineValue then raise TUsageError.Create(key + ' takes no value');
    inc(i);
  end;

  if FHelp or FVersion or FVariations or FPlugins then exit;
  if FInput = '' then raise TUsageError.Create('no flame file given');
  if FInfo then exit;
  if FOutput = '' then raise TUsageError.Create('no output image given (-o)');
  if FAll and ((FIndex > 0) or (FName <> '')) then
    raise TUsageError.Create('--all cannot be used with --index or --name');
  if (noiseOption <> '') and (FNoise.Method = nmNone) then raise TUsageError.Create(noiseOption + ' needs --noise');
  for param := Low(TNoiseParam) to High(TNoiseParam) do begin
    if noiseGiven[param] = '' then continue;
    key := '--noise-' + NoiseParamNames[param];
    if not FNoise.Has(param) then
      raise TUsageError.Create(key + ' is not a parameter of ' + NoiseMethodNames[FNoise.Method]);
    FNoise.Params[param] := ToInt(key, noiseGiven[param], NoiseRanges[FNoise.Method, param].Low, NoiseMost[param]);
  end;
  if toleranceGiven and (FNoise.Space = nsFlat) then raise TUsageError.Create('--noise-tolerance needs --noise-space 3d');
  if FormatOfFile(FOutput) = ifUnknown then
    raise TUsageError.Create('the output image must be .png, .webp, .jpg or .bmp: ' + FOutput);
  if FTransparent and not FormatHasAlpha(FormatOfFile(FOutput)) then
    raise TUsageError.Create('--transparent needs a .png or .webp image');
  if FLossless and (FormatOfFile(FOutput) <> ifWebP) then raise TUsageError.Create('--lossless needs a .webp image');
  if (FormatOfFile(FOutput) = ifWebP) and not WebPAvailable then
    raise TConsoleError.Create('WebP images need ' + WebPLibraryName + ', which was not found');
end;

procedure TConsoleJob.ShowHelp;
var
  m: TNoiseMethod;
  p: TNoiseParam;
  line: string;
  mode: TReactionMode;
  reaction: TReaction;
  rp: TReactionParam;
begin
  Say(APP_NAME + ' ' + APP_VERSION + ' ' + APP_BUILD + ' - fractal flame renderer');
  Say('');
  Say('Usage:');
  Say('  ' + ChangeFileExt(ExtractFileName(ParamStr(0)), '') + ' FILE.flame -o IMAGE [options]');
  Say('  ' + ChangeFileExt(ExtractFileName(ParamStr(0)), '') + ' --info FILE.flame | --variations | --plugins');
  Say('');
  Say('Rendering:');
  Say('  -o, --output IMAGE     image to write: .png, .webp, .jpg or .bmp');
  Say('  -w, --width N          width in pixels (default: from the flame)');
  Say('  -H, --height N         height in pixels (default: keeps the proportions)');
  Say('  -q, --quality N        sample density (default: from the flame)');
  Say('  -s, --oversample N     oversampling, 1 to 16 (default: from the flame)');
  Say('  -f, --filter N         filter radius (default: from the flame)');
  Say('  -t, --transparent      transparent background (.png and .webp only)');
  Say('      --image-quality N  of .jpg and .webp, 1 to 100 (default: from the settings)');
  Say('      --lossless         .webp without any loss');
  Say('  -j, --threads N        threads (default: one for each processor)');
  Say('');
  Say('Noise reduction (nothing by default):');
  Say('      --noise METHOD     adaptive      spreads the points where they are few: the best start');
  Say('                         nlm           averages the parts that look alike');
  Say('                         adaptive+nlm  both, the smoothest');
  Say('                         bilateral     averages near pixels with similar colours');
  Say('                         median        middle value of the near pixels');
  Say('  Parameters of each method, with the default value:');
  for m := Succ(nmNone) to High(TNoiseMethod) do begin
    line := '';
    for p := Low(TNoiseParam) to High(TNoiseParam) do
      with NoiseRanges[m, p] do
        if High > 0 then begin
          if line <> '' then line := line + ', ';
          line := line + Format('%s %d-%d (%d)', [NoiseParamNames[p], Low, High, Default]);
        end;
    Say(Format('    %-14s%s', [NoiseMethodNames[m], line]));
  end;
  Say('      --noise-points N   points gathered in each disc: more of them, smoother picture');
  Say('      --noise-spread N   widest disc, in pixels');
  Say('      --noise-minimum N  narrowest disc, in tenths of a pixel: it softens the dense parts too');
  Say('      --noise-strength N how different the pixels averaged together can be');
  Say('      --noise-radius N   how far the pixels are searched, in pixels');
  Say('      --noise-patch N    pixels compared on each side: 1 for grain, 3 for regular textures');
  Say('      --noise-falloff N  weight of the far pixels, % of the radius');
  Say('      --noise-threshold N  smaller differences are left as they are');
  Say('  These are the usual ranges: higher values are accepted too, up to a limit.');
  Say('  For every method:');
  Say('      --noise-space S    2d: near points are treated alike (default)');
  Say('                         3d: what is in front or behind is kept apart, for flames with depth');
  Say(Format('      --noise-tolerance N  3d: distance that separates two parts, 1 to 100 %% of the depth (default: %d)', [DEFAULT_TOLERANCE]));
  Say('      --noise-detail N   0 to 100, percentage of the original left (default: 0)');
  Say('      --noise-balance N  -100 to 100: above 0 less strength where the points are many, below 0 where they are few (default: 0)');
  Say('      --speckles N       0 to 100, removal of isolated points (default: 0)');
  Say('      --spots N          0 to 100, removal of the small spots of another colour (default: 0)');
  Say(Format('      --spot-size N      the widest one that is removed, 1 to %d pixels (default: %d)', [MAX_SPOT_SIZE, DEFAULT_SPOT_SIZE]));
  Say('');
  Say('Colour reactions between the groups of transforms (by default those saved in the flame):');
  Say('      --reactions LIST   the groups from the lowest, each with what it does where it overlaps those below:');
  Say('                         A/B:screen:speed=300/C:gradient-color:color=FF8000   (none: no reactions)');
  Say('                         with :inside after the reaction, also between the transforms of the group: A:add:inside');
  Say('  Reactions, with their parameters besides strength 0-100 (100) and speed 5-10000 (100):');
  reaction := DefaultReactions.Groups[0];
  for mode := Succ(rmOriginal) to High(TReactionMode) do begin
    reaction.Mode := mode;
    line := '';
    for rp := rpAngle to High(TReactionParam) do
      if reaction.Has(rp) then begin
        if line <> '' then line := line + ', ';
        if rp = rpColor then line := line + 'color RRGGBB (FFFFFF)'
        else line := line + Format('%s %d-%d (%d)', [ReactionParamNames[rp], ReactionRanges[rp].Low, ReactionRanges[rp].High, reaction.Params[rp]]);
      end;
    Say(TrimRight(Format('    %-16s%s', [ReactionModeNames[reaction.Mode], line])));
  end;
  Say('');
  Say('Choosing the flame in a file with more than one:');
  Say('  -i, --index N          the N-th flame, from 1 (default: 1)');
  Say('  -n, --name NAME        the flame with this name');
  Say('  -a, --all              all of them, as IMAGE-001.png, IMAGE-002.png...');
  Say('');
  Say('Information:');
  Say('      --info             list the flames in the file');
  Say('      --variations       list all the variations');
  Say('      --plugins          list the variations that come from plugins');
  Say('      --quiet            print only errors');
  Say('      --version, -h, --help');
  Say('');
  Say('Exit code: 0 done, 1 error, 2 wrong command line.');
end;

// an error in an event would open a message that nobody can see or close
procedure TConsoleJob.EventFailed(Sender: TObject; E: Exception);
begin
  Complain('error: ' + E.ClassName + ': ' + E.Message);
  DumpExceptionBackTrace(StdErr);
  Halt(1);
end;

// On Linux the settings are a file, which two copies of the program cannot open in the same instant.
// While one object exists the others use the copy already in memory: it is enough to open it once.
procedure TConsoleJob.OpenSettings;
var
  attempt: integer;
begin
  for attempt := 1 to 200 do
    try
      FSettings := TRegistry.Create;
      exit;
    except
      SysUtils.Sleep(5 + (GetProcessID + attempt) mod 20);
    end;
end;

procedure TConsoleJob.LoadProgram;
begin
  OpenSettings;
  FormatSettings.DecimalSeparator := '.';
  PluginErrorsToConsole := true;
  InitializePlugins;
  if PluginMessages <> '' then Complain(Trim(PluginMessages));
end;

procedure TConsoleJob.ListVariations(first: integer);
var
  i: integer;
begin
  for i := first to NrVar - 1 do Say(VarNames(i));
end;

procedure TConsoleJob.ShowProgress(prog: double);
var
  step: integer;
begin
  if FQuiet or IsNan(prog) then exit;
  step := Trunc(prog * 10);
  if (step <= FLastStep) or (step > 10) then exit;
  FLastStep := step;
  Complain(Format('%d%%', [step * 10]));
end;

// value of an attribute of the <flame> tag
function FlameAttribute(const xml, name: string): string;
var
  tag: string;
  p: integer;
begin
  Result := '';
  tag := Copy(xml, 1, Pos('>', xml));
  p := Pos(' ' + name + '="', tag);
  if p = 0 then exit;
  tag := Copy(tag, p + Length(name) + 3, MaxInt);
  Result := Copy(tag, 1, Pos('"', tag) - 1);
end;

procedure SplitFlames(text: string; list: TStrings);
var
  p, q: integer;
const
  CloseTag = '</flame>';
begin
  repeat
    p := Pos('<flame ', text);
    if p = 0 then exit;
    Delete(text, 1, p - 1);
    q := Pos(CloseTag, text);
    if q = 0 then raise TConsoleError.Create('damaged file: a flame is not closed');
    list.Add(Copy(text, 1, q + Length(CloseTag) - 1));
    Delete(text, 1, q + Length(CloseTag) - 1);
  until false;
end;

procedure WarnMissingPlugins(const xml: string);
var
  names: TStringList;
  i: integer;
begin
  names := TStringList.Create;
  try
    names.Delimiter := ' ';
    names.DelimitedText := FlameAttribute(xml, 'plugins');
    for i := 0 to names.Count - 1 do
      if (names[i] <> '') and (GetVariationIndex(names[i]) < 0) then
        Complain('warning: plugin not found: ' + names[i]);
  finally
    names.Free;
  end;
end;

procedure TConsoleJob.RenderFlame(const xml, fileName: string);
var
  cp: TControlPoint;
  renderer: TBaseRenderer;
  w, h: integer;
  start: TDateTime;
begin
  WarnMissingPlugins(xml);
  if (ExtractFilePath(fileName) <> '') and not DirectoryExists(ExtractFilePath(fileName)) then
    raise TConsoleError.Create('folder not found: ' + ExtractFilePath(fileName));
  cp := TControlPoint.Create;
  renderer := nil;
  try
    MainForm.ParseXML(cp, xml, true);
    w := cp.Width;
    h := cp.Height;
    if (w < 1) or (h < 1) then raise TConsoleError.Create('the flame has no valid size');
    if (FWidth > 0) and (FHeight > 0) then begin
      w := FWidth; h := FHeight;
    end else if FWidth > 0 then begin
      h := Max(1, Round(FWidth * h / w)); w := FWidth;
    end else if FHeight > 0 then begin
      w := Max(1, Round(FHeight * w / h)); h := FHeight;
    end;
    cp.AdjustScale(w, h);
    if FDensity > 0 then cp.sample_density := FDensity;
    if FOversample > 0 then cp.spatial_oversample := FOversample;
    if FFilter > 0 then cp.spatial_filter_radius := FFilter;
    if FReactionsGiven then cp.reactions := FReactions;
    cp.Transparency := FTransparent;
    if FQuality > 0 then begin
      JPEGQuality := FQuality;
      WebPQuality := FQuality;
      WebPLossless := false;
    end;
    if FLossless then WebPLossless := true;

    if not FQuiet then
      Say(Format('"%s" %dx%d, quality %g, %d transforms', [cp.name, w, h, cp.sample_density, cp.NumXForms]));
    if FileExists(fileName) and not SysUtils.DeleteFile(fileName) then
      raise TConsoleError.Create('cannot overwrite ' + fileName);

    FLastStep := 0;
    start := Now;
    // with only one thread there is nothing to share
    if FThreads > 1 then begin
      renderer := TRenderWorkerMT.Create;
      renderer.NumThreads := FThreads;
    end
    else
      renderer := TRenderWorkerST.Create;
    renderer.OnProgress := ShowProgress;
    renderer.Noise := FNoise;
    renderer.SetCP(cp);
    renderer.Render;
    if renderer.Failed then raise TConsoleError.Create('rendering failed');
    if PluginFailures > 0 then begin
      // some variations would be missing from the picture
      Complain(Trim(PluginMessages));
      raise TConsoleError.Create('a plugin of the flame cannot be loaded');
    end;
    renderer.SaveImage(fileName);
    if not FileExists(fileName) then raise TConsoleError.Create('cannot write ' + fileName);
    if not FQuiet then
      Say(Format('%s written in %.1f s', [fileName, (Now - start) * 86400]));
  finally
    renderer.Free;
    cp.Free;
  end;
end;

procedure TConsoleJob.ProcessFile;
var
  text, flames: TStringList;
  i, found: integer;
begin
  if not FileExists(FInput) then raise TConsoleError.Create('file not found: ' + FInput);
  text := TStringList.Create;
  flames := TStringList.Create;
  try
    text.LoadFromFile(FInput);
    SplitFlames(text.Text, flames);
    if flames.Count = 0 then raise TConsoleError.Create('no flame in ' + FInput);

    if FInfo then begin
      for i := 0 to flames.Count - 1 do
        Say(Format('%d'#9'%s'#9'%s', [i + 1, FlameAttribute(flames[i], 'name'), FlameAttribute(flames[i], 'size')]));
      exit;
    end;

    LoadProgram;
    // the flame reader belongs to the main window, which is created but never shown
    SplashWindow := TSplashWindow.Create(Application);
    Application.CreateForm(TMainForm, MainForm);
    if FThreads = 0 then FThreads := Max(1, ProcessorCount);

    if FAll then begin
      for i := 0 to flames.Count - 1 do
        RenderFlame(flames[i], Format('%s-%.3d%s', [ChangeFileExt(FOutput, ''), i + 1, ExtractFileExt(FOutput)]));
      exit;
    end;

    found := FIndex - 1;
    if FName <> '' then begin
      found := -1;
      for i := flames.Count - 1 downto 0 do
        if FlameAttribute(flames[i], 'name') = FName then found := i;
      if found < 0 then raise TConsoleError.Create('no flame named "' + FName + '"');
    end;
    if found < 0 then found := 0;
    if found >= flames.Count then
      raise TConsoleError.CreateFmt('the file has only %d flames', [flames.Count]);
    RenderFlame(flames[found], FOutput);
  finally
    flames.Free;
    text.Free;
  end;
end;

function RunConsole: integer;
var
  job: TConsoleJob;
begin
  Result := 0;
  job := TConsoleJob.Create;
  Application.OnException := job.EventFailed;
  try
    try
      job.ReadOptions;
      if job.FHelp then job.ShowHelp
      else if job.FVersion then Say(APP_NAME + ' ' + APP_VERSION + ' ' + APP_BUILD)
      else if job.FVariations or job.FPlugins then begin
        job.LoadProgram;
        if job.FPlugins then job.ListVariations(NumBuiltinVars) else job.ListVariations(0);
      end
      else job.ProcessFile;
    except
      on E: TUsageError do begin
        Complain('error: ' + E.Message);
        Complain('Try --help.');
        Result := 2;
      end;
      on E: Exception do begin
        Complain('error: ' + E.Message);
        Result := 1;
      end;
    end;
  finally
    job.FSettings.Free;
    job.Free;
  end;
end;

end.
