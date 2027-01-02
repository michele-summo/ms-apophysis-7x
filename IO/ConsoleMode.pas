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
  LCLIntf, LCLType, WinCompat, Classes, SysUtils, Math, Forms, Registry, Global, XFormMan, ControlPoint, RenderingCommon, RenderStore, HalfRender,
  RenderingInterface, RenderingImplementation, NoiseReduction, NoiseTuning, BackdropFilter, ToneTuning, AutoFinish, ColorReactions, varGenericPlugin, MissingPlugin, SplashForm, Main, ImageFormats, FlameImages, CpuLimit, FineTextures{$ifndef MSWINDOWS}, BaseUnix{$endif};

type
  TConsoleError = class(Exception);
  TUsageError = class(TConsoleError);
  TStoppedEarly = class(TConsoleError);    // and what was done is saved

  TConsoleJob = class
  private
    FInput, FOutput, FName, FPartial, FResume, FRaw: string;
    FDevelop: boolean;           // FResume is only developed, with the points it has
    FMemory: integer;
    FPriority: TCpuPriority;
    FCores: string;
    FSaveEvery, FStopAfter: double;      // minutes
    FStart: QWord;
    FRenderer: TBaseRenderer;
    FWidth, FHeight, FIndex, FOversample, FThreads, FCpu, FQuality: integer;
    FNotFine: boolean;
    FDensity, FFilter: double;
    FAll, FTransparent, FLossless, FQuiet, FInfo, FVariations, FPlugins, FHelp, FVersion: boolean;
    FNoise: TNoiseSettings;
    FNoiseGiven: boolean;
    // the parameters depend on the method, which can come after them
    FNoiseValues: array[TNoiseParam] of string;
    FNoiseOption: string;
    FToleranceGiven, FNoiseMethodGiven, FNoiseAuto, FValuesAuto, FAmountAuto, FAmountGiven, FRestGiven, FWhereGiven, FTonesAuto, FTonesGiven: boolean;
    FTones: TTones;
    FBackdrop: TBackdrop;
    FBackdropGiven, FBackdropAuto: boolean;
    FAuto: TAutoFinish;
    FNoiseWhere: TTuneWhere;
    FNoiseGoal: integer;           // 0: as much as it is good
    FReactions: TReactions;
    FReactionsGiven: boolean;    // instead of those of the flame
    FSettings: TRegistry;
    FLastStep: integer;
    procedure GiveBackdrop(cp: TControlPoint);
    procedure ReadOptions;
    procedure CheckOutput;
    procedure OpenSettings;
    procedure LoadProgram;
    procedure ShowProgress(prog: double);
    procedure RenderFlame(const xml, fileName: string);
    function CpuText: string;
    procedure RenderPicture(cp: TControlPoint; partial: TPartialRender; fileName: string);
    procedure ResumeRender;
    procedure ReadNoise;
    procedure ShowChoice(Sender: TObject);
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

procedure TConsoleJob.CheckOutput;
begin
  if FormatOfFile(FOutput) = ifUnknown then
    raise TUsageError.Create('the output image must be .png, .webp, .jpg or .bmp: ' + FOutput);
  if FTransparent and not FormatHasAlpha(FormatOfFile(FOutput)) then
    raise TUsageError.Create('--transparent needs a .png or .webp image');
  if FLossless and (FormatOfFile(FOutput) <> ifWebP) then raise TUsageError.Create('--lossless needs a .webp image');
  if (FormatOfFile(FOutput) = ifWebP) and not WebPAvailable then
    raise TConsoleError.Create('WebP images need ' + WebPLibraryName + ', which was not found');
end;

procedure TConsoleJob.ReadOptions;
var
  i, p: integer;
  key, value, wrong: string;
  inlineValue: boolean;
  layer: TNoiseLayer;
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
  FNoiseOption := '';
  FToleranceGiven := false;
  for param := Low(TNoiseParam) to High(TNoiseParam) do FNoiseValues[param] := '';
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
      FNoiseMethodGiven := true;
      FNoiseAuto := SameText(value, 'auto');
      if FNoiseAuto then FNoise.Method := nmNone
      else if not NoiseMethodFromName(value, FNoise.Method) then raise TUsageError.Create('unknown noise reduction: ' + value);
    end
    else if key = '--tones' then begin
      value := Next;
      FTonesAuto := SameText(value, 'auto');
      FTonesGiven := true;
      if not FTonesAuto and (not FTones.FromText(StringReplace(value, ',', ' ', [rfReplaceAll])) or not (FTones.Gamma > 0) or not (FTones.Contrast > 0)) then
        raise TUsageError.Create('--tones must be auto or BRIGHTNESS,GAMMA,CONTRAST,VIBRANCY: ' + value);
    end
    else if key = '--noise-where' then begin
      value := Next;
      FWhereGiven := true;
      if FNoise.Zone.FromText(value) then FNoiseWhere := twZone
      else if not TuneWhereFromName(value, FNoiseWhere) or (FNoiseWhere = twZone) then
        raise TUsageError.Create('--noise-where must be whole, sparse, dense or LEFT,TOP,RIGHT,BOTTOM, percentages from 0 to 100: ' + value);
    end
    else if NoiseParameter then begin FNoiseValues[param] := Next; FNoiseOption := key; end
    else if key = '--noise-space' then begin
      value := Next;
      if not NoiseSpaceFromName(value, FNoise.Space) then raise TUsageError.Create('--noise-space must be 2d or 3d: ' + value);
      FNoiseOption := key;
    end
    else if key = '--noise-tolerance' then begin
      FNoise.Tolerance := ToInt(key, Next, 1, MAX_TOLERANCE);
      FNoiseOption := key;
      FToleranceGiven := true;
    end
    else if key = '--noise-amount' then begin
      value := Next;
      FAmountGiven := true;
      FAmountAuto := SameText(value, 'auto');
      if not FAmountAuto then FNoise.Amount := ToInt(key, value, 0, MAX_AMOUNT);
    end
    else if key = '--noise-tune' then FValuesAuto := true
    else if key = '--noise-remove' then FNoiseGoal := ToInt(key, Next, 1, 99)
    else if key = '--noise-rest' then begin
      FNoise.Rest := ToInt(key, Next, 0, 100);
      FRestGiven := true;
    end
    else if key = '--noise-detail' then begin FNoise.Detail := ToInt(key, Next, 0, 100); FNoiseOption := key; end
    else if key = '--noise-balance' then begin FNoise.Balance := ToInt(key, Next, -MAX_BALANCE, MAX_BALANCE); FNoiseOption := key; end
    else if key = '--noise-layer' then begin
      value := Next;
      if not layer.FromText(value, wrong) then raise TUsageError.Create('--noise-layer: ' + wrong + ' is not known, or is out of its range');
      if FNoise.LayerCount = MAX_NOISE_LAYERS then raise TUsageError.Create(Format('--noise-layer: at most %d of them', [MAX_NOISE_LAYERS]));
      FNoise.AddLayer(layer);
    end
    else if key = '--spots' then FNoise.Spots := ToInt(key, Next, 0, 100)
    else if key = '--spot-size' then FNoise.SpotSize := ToInt(key, Next, 1, MAX_SPOT_SIZE)
    else if key = '--speckles' then FNoise.Speckles := ToInt(key, Next, 0, 100)
    else if key = '--backdrop' then begin
      value := Next;
      FBackdropGiven := true;
      FBackdropAuto := SameText(value, 'auto');
      FBackdrop := DefaultBackdrop;
      if not FBackdropAuto and not SameText(value, 'none') and not FBackdrop.FromText(value) then raise TUsageError.Create('invalid backdrop: ' + value);
    end
    else if key = '--reactions' then begin
      value := Next;
      FReactions := DefaultReactions;
      FReactionsGiven := true;
      if not SameText(value, 'none') and not FReactions.FromText(value) then raise TUsageError.Create('invalid reactions: ' + value);
    end
    else if (key = '-i') or (key = '--index') then FIndex := ToInt(key, Next, 1, MaxInt)
    else if (key = '-n') or (key = '--name') then FName := Next
    else if (key = '-j') or (key = '--threads') then FThreads := ToInt(key, Next, 1, 256)
    else if key = '--fine-textures' then begin
      value := LowerCase(Next);
      if (value <> 'on') and (value <> 'off') then raise TUsageError.Create('invalid value of --fine-textures: ' + value + ' (on, off)');
      FNotFine := value = 'off';
    end
    else if key = '--cpu' then FCpu := ToInt(key, Next, 1, 100)
    else if key = '--priority' then begin
      value := LowerCase(Next);
      FPriority := High(TCpuPriority);
      while (FPriority > Low(TCpuPriority)) and (value <> CpuPriorityNames[FPriority]) do Dec(FPriority);
      if value <> CpuPriorityNames[FPriority] then raise TUsageError.Create('invalid priority: ' + value + ' (normal, low, idle)');
    end
    else if key = '--cores' then FCores := Next
    else if key = '--memory' then FMemory := ToInt(key, Next, 1, 1 shl 30)
    else if key = '--partial' then FPartial := Next
    else if key = '--raw' then FRaw := Next
    else if (key = '--resume') or (key = '--develop') then begin
      if FResume <> '' then raise TUsageError.Create('only one of --resume and --develop can be given, once');
      FDevelop := key = '--develop';
      FResume := Next;
    end
    else if key = '--save-every' then begin
      FSaveEvery := ToFloat(key, Next);
      if FSaveEvery <= 0 then raise TUsageError.Create('--save-every must be greater than 0');
    end
    else if key = '--stop-after' then begin
      FStopAfter := ToFloat(key, Next);
      if FStopAfter <= 0 then raise TUsageError.Create('--stop-after must be greater than 0');
    end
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
  if FDevelop then begin
    if (FInput <> '') or FInfo or FAll or (FIndex > 0) or (FName <> '') or (FWidth > 0) or (FHeight > 0) or (FDensity > 0) or (FOversample > 0)
      or (FFilter > 0) or FReactionsGiven or (FPartial <> '') or (FSaveEvery > 0) or (FStopAfter > 0) or (FRaw <> '') then
      raise TUsageError.Create('with --develop nothing is calculated: only -o, -t, -j, --memory, --tones, the noise reduction, --image-quality, ' +
        '--lossless and --quiet can be given');
    if FOutput <> '' then CheckOutput;
    ReadNoise;
    exit;
  end;
  if FResume <> '' then begin
    // the picture is what it was: only how it is calculated can change
    if (FInput <> '') or FInfo or FAll or (FIndex > 0) or (FName <> '') or (FWidth > 0) or (FHeight > 0) or (FDensity > 0) or (FOversample > 0)
      or (FFilter > 0) or FReactionsGiven or FTransparent or FNoise.Active or FNoiseAuto or FValuesAuto or (FNoiseGoal > 0) or FAmountGiven or FWhereGiven or FTonesGiven or (FNoiseOption <> '') then
      raise TUsageError.Create('with --resume the flame and its settings are those of the file: only -o, -j, --memory, --partial, --raw, ' +
        '--save-every, --stop-after, --image-quality, --lossless and --quiet can be given');
    if FPartial = '' then FPartial := FResume;
    if FOutput <> '' then CheckOutput;
    exit;
  end;
  if FInput = '' then raise TUsageError.Create('no flame file given');
  if FInfo then exit;
  if FOutput = '' then raise TUsageError.Create('no output image given (-o)');
  if FPartial = '' then begin
    if FSaveEvery > 0 then raise TUsageError.Create('--save-every needs --partial');
    if FStopAfter > 0 then raise TUsageError.Create('--stop-after needs --partial');
  end
  else if FAll then raise TUsageError.Create('--partial cannot be used with --all');
  if FAll and ((FIndex > 0) or (FName <> '')) then
    raise TUsageError.Create('--all cannot be used with --index or --name');
  ReadNoise;
  CheckOutput;
end;

procedure TConsoleJob.ReadNoise;
var
  param: TNoiseParam;
  key: string;
begin
  if FAmountAuto and FNoiseAuto then raise TUsageError.Create('--noise auto and --noise-amount auto: only one of them can choose');
  if FValuesAuto and (FNoiseAuto or (FNoise.Method = nmNone)) then raise TUsageError.Create('--noise-tune needs a method in --noise: with auto the method is chosen too');
  if FValuesAuto and FAmountGiven then raise TUsageError.Create('--noise-tune finds the values by itself: --noise-amount cannot be given');
  if (FNoiseGoal > 0) and not FNoiseAuto and not FValuesAuto then raise TUsageError.Create('--noise-remove needs --noise auto or --noise-tune');
  if (FNoiseGoal > 0) and FAmountGiven then raise TUsageError.Create('--noise-remove and --noise-amount: only one of them can say how much');
  if FAmountGiven and not FNoiseAuto and not (FNoise.OnBuckets or FNoise.OnPixels) then raise TUsageError.Create('--noise-amount needs --noise');
  if FRestGiven and not FNoise.Zone.Used then raise TUsageError.Create('--noise-rest needs a zone in --noise-where');
  FNoiseGiven := FNoise.Active or FNoiseMethodGiven or FAmountGiven;
  if FNoiseAuto and (FNoiseOption <> '') then raise TUsageError.Create('--noise auto chooses the values by itself: ' + FNoiseOption + ' cannot be given');
  if FWhereGiven and not FNoiseAuto and not FValuesAuto and not FAmountAuto and (FNoiseWhere in [twSparse, twDense]) then
    raise TUsageError.Create('--noise-where ' + TuneWhereNames[FNoiseWhere] + ' needs --noise auto, --noise-tune or --noise-amount auto: with the other methods there is --noise-balance');
  if FWhereGiven and not FNoiseAuto and not (FNoise.OnBuckets or FNoise.OnPixels) then raise TUsageError.Create('--noise-where needs --noise');
  if (FNoiseOption <> '') and (FNoise.Method = nmNone) then raise TUsageError.Create(FNoiseOption + ' needs --noise');
  for param := Low(TNoiseParam) to High(TNoiseParam) do begin
    if FNoiseValues[param] = '' then continue;
    key := '--noise-' + NoiseParamNames[param];
    if not FNoise.Has(param) then
      raise TUsageError.Create(key + ' is not a parameter of ' + NoiseMethodNames[FNoise.Method]);
    FNoise.Params[param] := ToInt(key, FNoiseValues[param], NoiseRanges[FNoise.Method, param].Low, NoiseMost[param]);
  end;
  if FNoise.Layered and (FNoiseAuto or FValuesAuto or FAmountAuto) then raise TUsageError.Create('--noise-layer: with an automatic choice the layers are found by trial');
  if FToleranceGiven and (FNoise.Space = nsFlat) then raise TUsageError.Create('--noise-tolerance needs --noise-space 3d');
end;

// all the points were there, and the picture is not made yet
procedure TConsoleJob.ShowChoice(Sender: TObject);
begin
  with Sender as TAutoFinish do begin
    if Problem <> '' then Complain('The noise reduction cannot be chosen: ' + Problem);
    if FQuiet then exit;
    if ToneText <> '' then Say('Chosen: --tones ' + StringReplace(ToneText, ' ', ',', [rfReplaceAll]));
    if NoiseText <> '' then Say('Chosen: ' + NoiseText);
    if Removed < 0 then exit;
    Say(Format('It removes %d%% of the noise', [Round(100 * Removed)]));
    if Round(100 * Removed) < Goal - 1 then Say(Format('%d%% cannot be reached here without spoiling the picture', [Goal]));
  end;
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
  Say('      --fine-textures X  on or off: many points are calculated together, several times faster, for the textures which');
  Say('                         need very high qualities. The picture is the same (default: on)');
  Say('      --cpu N            greatest use of all the processors together, 1 to 100 % (default: 100)');
  Say('      --cores LIST       only on these processors, counted from 0: 0-2,4 (default: all of them)');
  Say('      --priority P       normal, low or idle: how much it gives way to the other programs (default: normal)');
  Say('      --memory MB        memory that can be used (default: what is free). If the picture needs more');
  Say('                         it is calculated in parts: slower, but it does not fail');
  Say('');
  Say('Long renders:');
  Say('      --partial FILE     with Ctrl+C, or when the system asks the program to end, what was calculated');
  Say('                         is saved there; the file is removed when the image is written');
  Say('      --save-every N     saves it every N minutes too, against sudden interruptions');
  Say('      --stop-after N     saves it and stops after N minutes');
  Say('      --resume FILE      completes that render, in more than one time if needed. It takes the place of FILE.flame,');
  Say('                         and -o can be left out; the files of the render window are good too');
  Say('      --raw FILE         writes there all the points too, compressed without losses. With --all: FILE-001...');
  Say('      --develop FILE     makes the image from that file, or from a half-done render as it is, without calculating');
  Say('                         any more points: -t and the noise reduction can be different. The file is kept');
  Say('');
  Say('Tones (by default those of the flame):');
  Say('      --tones auto       brightness, gamma, contrast and vibrancy are chosen for this flame, when the points are ready');
  Say('      --tones B,G,C,V    brightness, gamma, contrast and vibrancy: 4,4,1,1 (a fifth number is the gamma threshold)');
  Say('');
  Say('Noise reduction (nothing by default):');
  Say('      --noise METHOD     statistical   joins the parts that differ only because of the noise, which is known: the best start');
  Say('                         adaptive      spreads the points where they are few: fast');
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
  Say('      --noise auto       the method and its values are chosen by trial for this flame, when the points are ready');
  Say('      --noise-tune       the values of the given method are chosen by trial, starting from those that are given too');
  Say('      --noise-remove N   noise to remove, 1 to 99 %, with --noise auto or --noise-tune (default: as much as it is good).');
  Say('                         100 would be two renders of the same flame without any difference');
  Say('      --noise-where W    where the noise has to go away: whole, sparse or dense parts (when it is automatic), or a zone,');
  Say('                         LEFT,TOP,RIGHT,BOTTOM in percentages of the picture: 0,50,50,100 is the lower left quarter');
  Say('      --noise-amount N   how much noise reduction, %: 100 is what the values say, less is weaker, up to 500 stronger; auto:');
  Say('                         found by trial with the given method. With --noise auto: compared with what is chosen');
  Say('      --noise-rest N     out of the zone, 0 to 100 % of what is done inside it (default: 0, or chosen when it is automatic)');
  Say('      --noise-points N   points gathered in each disc: more of them, smoother picture');
  Say('      --noise-spread N   widest disc, in pixels');
  Say('      --noise-minimum N  narrowest disc, in tenths of a pixel: it softens the dense parts too');
  Say('      --noise-uniform N  how much wider the discs are where the points are few: more of it, more even background');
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
  Say(Format('      --noise-layer LIST a reduction of its own for one kind of place, above the general one; up to %d of them, the last is above:', [MAX_NOISE_LAYERS]));
  Say('                         density=0-33/shapes=0-40/soft=10/method=statistical/strength=80/points=0');
  Say('                         density: how many points there are, 50 is the middle of the picture; shapes: 0 is a flat place,');
  Say('                         much of it are lines and textures; soft: width of the borders; method: statistical, adaptive or');
  Say('                         none (as it was), with its parameters, detail and amount. --noise auto finds them by itself');
  Say('      --noise-balance N  -100 to 100: above 0 less strength where the points are many, below 0 where they are few (default: 0)');
  Say('      --speckles N       0 to 100, removal of isolated points (default: 0)');
  Say('      --spots N          0 to 100, removal of the small spots of another colour (default: 0)');
  Say(Format('      --spot-size N      the widest one that is removed, 1 to %d pixels (default: %d)', [MAX_SPOT_SIZE, DEFAULT_SPOT_SIZE]));
  Say('');
  Say('Fractal and background, only if the picture is not transparent (by default what is saved in the flame):');
  Say('      --backdrop LIST    blend=contrast/blend-strength=100/opacity=100/speed=100/light=80/light-size=25/');
  Say('                         shadow=40/shadow-size=10/shadow-distance=8/shadow-angle=45/reflection=30:');
  Say('                         what is not written is off, or usual; auto: chosen for the flame, none: nothing');
  Say('                         blend: normal, contrast, gradient and hue (angle=120), gradient-to (position=800),');
  Say('                         color (color=FF8000), opposite, exclude, saturate, gray, overlay, multiply, screen,');
  Say('                         add, difference; the lengths are in thousandths of the picture');
  Say('                         a group on its own: blend=contrast/B:opacity=50:blend=hue:angle=90');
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
  Say('Exit code: 0 done, 1 error, 2 wrong command line, 3 stopped and saved to be resumed.');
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
  if IsNan(prog) then exit;
  if (FStopAfter > 0) and (GetTickCount64 - FStart >= FStopAfter * 60000) and (prog < 1) then FRenderer.StopAndSave;
  if FQuiet then exit;
  if FRenderer.NrSlices > 1 then prog := (FRenderer.Slice + prog) / FRenderer.NrSlices;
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

function FlameNumber(const xml, name: string; usual: double): double;
begin
  Result := StrToFloatDef(FlameAttribute(xml, name), 0);
  if Result <= 0 then Result := usual;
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

var
  Stopping: TBaseRenderer = nil;     // the one that has to be saved when the program is asked to end

{$ifdef MSWINDOWS}
function SetConsoleCtrlHandler(handler: pointer; add: LongBool): LongBool; stdcall; external 'kernel32.dll' name 'SetConsoleCtrlHandler';

function EndAsked(kind: DWORD): LongBool; stdcall;
begin
  Result := Stopping <> nil;
  if Result then Stopping.StopAndSave;
end;
{$else}
procedure EndAsked(signal: longint); cdecl;
begin
  if Stopping <> nil then Stopping.StopAndSave;
end;
{$endif}

procedure CatchEnd(renderer: TBaseRenderer);
begin
  Stopping := renderer;
  {$ifdef MSWINDOWS}
  SetConsoleCtrlHandler(@EndAsked, renderer <> nil);
  {$else}
  if renderer <> nil then begin
    fpSignal(SIGINT, EndAsked);
    fpSignal(SIGTERM, EndAsked);
    fpSignal(SIGHUP, EndAsked);
  end
  else begin
    fpSignal(SIGINT, signalhandler(SIG_DFL));
    fpSignal(SIGTERM, signalhandler(SIG_DFL));
    fpSignal(SIGHUP, signalhandler(SIG_DFL));
  end;
  {$endif}
end;

procedure TConsoleJob.RenderFlame(const xml, fileName: string);
var
  cp: TControlPoint;
  w, h: integer;
begin
  WarnMissingPlugins(xml);
  cp := TControlPoint.Create;
  try
    MainForm.ParseXML(cp, xml, true);
    if cp.PictureProblems <> '' then
      Complain('warning: ' + StringReplace(cp.PictureProblems, LineEnding, '; ', [rfReplaceAll]));
    if MissingNames <> '' then
      Complain(Format('warning: not known, some plugin is missing: %s (%d plugins found in %s)', [MissingNames, NrVar - NumBuiltinVars, PluginPath]));
    // the window has its own settings for these, and does not read them with the flame
    cp.sample_density := FlameNumber(xml, 'quality', cp.sample_density);
    cp.spatial_oversample := EnsureRange(Round(FlameNumber(xml, 'oversample', cp.spatial_oversample)), 1, 16);
    cp.spatial_filter_radius := FlameNumber(xml, 'filter', cp.spatial_filter_radius);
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
    RenderPicture(cp, nil, fileName);
  finally
    cp.Free;
  end;
end;

procedure TConsoleJob.GiveBackdrop(cp: TControlPoint);
begin
  if not FBackdropGiven then exit;
  if FBackdropAuto and ChooseBackdrop(cp, FBackdrop) and not FQuiet then begin
    if FBackdrop.Active then Say('Chosen: --backdrop ' + FBackdrop.AsText) else Say('Chosen: --backdrop none');
  end;
  cp.backdrop := FBackdrop;
end;

function SameFile(const a, b: string): boolean;
begin
  Result := (a <> '') and (b <> '') and (ExpandFileName(a) = ExpandFileName(b));
end;

procedure TConsoleJob.ResumeRender;
var
  partial: TPartialRender;
  half: THalfRender;
  cp: TControlPoint;
begin
  if not FileExists(FResume) then raise TConsoleError.Create('file not found: ' + FResume);
  LoadProgram;
  SplashWindow := TSplashWindow.Create(Application);
  Application.CreateForm(TMainForm, MainForm);
  cp := nil;
  partial := TPartialRender.Create(FResume);
  try
    WarnMissingPlugins(partial.Flame);
    cp := FlameOfHalf(partial, half);
    if FOutput = '' then FOutput := half.ImageName;
    if FormatOfFile(FOutput) = ifUnknown then CheckOutput;
    if FDevelop then begin
      if not partial.Even then
        raise TConsoleError.Create('some parts of this render were not calculated yet: complete it with --resume');
      cp.Transparency := (FTransparent or half.Transparent) and FormatHasAlpha(FormatOfFile(FOutput));
    end
    else if half.Transparent and not FormatHasAlpha(FormatOfFile(FOutput)) then
      raise TConsoleError.Create('the picture is transparent: it needs a .png or .webp image');
    if not FQuiet then Say(Format('%s: %d%% done', [FResume, Round(100 * partial.Number('done'))]));
  except
    partial.Free;
    cp.Free;
    raise;
  end;
  try
    RenderPicture(cp, partial, FOutput);
  finally
    cp.Free;
  end;
end;

// what is not the usual use of the processors
function TConsoleJob.CpuText: string;
begin
  Result := '';
  if FCpu < 100 then Result := Result + Format(', at most %d %% of the CPU', [FCpu]);
  if FCores <> '' then Result := Result + ', processors ' + FCores;
  if FPriority <> cpNormal then Result := Result + ', ' + CpuPriorityNames[FPriority] + ' priority';
end;

// "partial" is freed by the renderer
procedure TConsoleJob.RenderPicture(cp: TControlPoint; partial: TPartialRender; fileName: string);
var
  renderer: TBaseRenderer;
  start: TDateTime;
  slices, cores: integer;
  memory: int64;
  rawName: string;
  whole: boolean;
begin
  renderer := nil;
  whole := false;
  rawName := FRaw;
  if FAll then rawName := ChangeFileExt(FRaw, '') + Copy(ChangeFileExt(fileName, ''), Length(ChangeFileExt(FOutput, '')) + 1, 99) + ExtractFileExt(FRaw);
  try
    // before any thread is made
    cores := ProcessorCount;
    if FCores <> '' then
      try
        cores := UseProcessors(FCores);
      except
        on E: EConvertError do raise TUsageError.Create(E.Message);
      end;
    SetCpuPriority(FPriority);
    if FThreads = 0 then FThreads := cores;
    LimitMainThread := true;       // there is no window that must answer
    if FCpu = 0 then FCpu := 100;
    SetMaxCpu(FCpu);
    FineTexturesOn := not FNotFine;
    // with only one thread there is nothing to share
    if FThreads > 1 then begin
      renderer := TRenderWorkerMT.Create;
      renderer.NumThreads := FThreads;
    end
    else
      renderer := TRenderWorkerST.Create;
    FRenderer := renderer;
    renderer.MaxMem := FMemory;
    renderer.Noise := FNoise;
    if FNoiseAuto or FValuesAuto or FAmountAuto then begin
      renderer.ReserveMargin := MAX_NOISE_MARGIN;
      renderer.KeepDepths := true;
    end;
    if FRaw <> '' then begin
      renderer.RawFile := rawName;
      renderer.SaveRaw := true;
      renderer.KeepLayers := true;
      // for the noise settings that will be chosen later
      renderer.ReserveMargin := MAX_NOISE_MARGIN;
      renderer.KeepDepths := true;
    end;
    if FTonesGiven and not FTonesAuto then FTones.Give(cp);
    GiveBackdrop(cp);
    renderer.SetCP(cp);
    if partial <> nil then begin
      whole := partial.Whole;
      if not FDevelop and not whole and TuneWhereFromName(partial['noise-auto'], FNoiseWhere) then begin
        FAmountAuto := partial.Int('amount-auto') = 1;
        FValuesAuto := partial.Int('values-auto') = 1;
        FNoiseAuto := not FAmountAuto and not FValuesAuto;
        FNoiseGoal := EnsureRange(partial.Int('noise-goal'), 0, 99);
        FRestGiven := partial.Int('rest-given') = 1;
        NoiseFromText(partial['noise'], FNoise);
      end;
      if not FDevelop and not whole and (partial.Int('tones-auto') = 1) then FTonesAuto := true;
      renderer.ResumeFrom(partial);
      partial := nil;
      renderer.AsItIs := FDevelop;
      if FDevelop and FNoiseGiven then renderer.Noise := FNoise;
    end;
    if FNoiseAuto or FValuesAuto or FAmountAuto or FTonesAuto then begin
      FAuto := TAutoFinish.Create;
      if FNoiseAuto then FAuto.Mode := amNoise;
      if FValuesAuto then FAuto.Mode := amValues;
      FAuto.Goal := FNoiseGoal;
      if FAmountAuto then FAuto.Mode := amAmount;
      FAuto.KeepRest := FRestGiven;
      FAuto.Tones := FTonesAuto;
      FAuto.Where := FNoiseWhere;
      FAuto.Threads := FThreads;
      FAuto.OnChosen := ShowChoice;
      renderer.OnAllPoints := FAuto.Go;
    end;

    if (ExtractFilePath(fileName) <> '') and not DirectoryExists(ExtractFilePath(fileName)) then
      raise TConsoleError.Create('folder not found: ' + ExtractFilePath(fileName));
    if FQuality > 0 then begin
      JPEGQuality := FQuality;
      WebPQuality := FQuality;
      WebPLossless := false;
    end;
    if FLossless then WebPLossless := true;
    if not FQuiet then begin
      Say(Format('"%s" %dx%d, quality %g, %d transforms, %d threads', [cp.name, cp.Width, cp.Height, cp.sample_density, cp.NumXForms, FThreads]) + CpuText);
      renderer.Foresee(slices, memory);
      if slices > 1 then Say(Format('%d MB are needed and %d can be used: calculated in %d parts, which takes longer',
        [memory shr 20, IfThen(FMemory > 0, FMemory, UsableMemory shr 20), slices]));
    end;
    if FileExists(fileName) and not SysUtils.DeleteFile(fileName) then
      raise TConsoleError.Create('cannot overwrite ' + fileName);

    FLastStep := 0;
    start := Now;
    FStart := GetTickCount64;
    renderer.OnProgress := ShowProgress;
    if (FPartial <> '') or (FRaw <> '') then begin
      renderer.FlameText := MainForm.RetrieveXML(cp);
      DescribeHalf(cp, fileName, false, renderer.Extra);
      // whoever completes it has to choose
      if FNoiseAuto or FValuesAuto or FAmountAuto then renderer.Extra.Values['noise-auto'] := TuneWhereNames[FNoiseWhere];
      if FAmountAuto then renderer.Extra.Values['amount-auto'] := '1';
      if FValuesAuto then renderer.Extra.Values['values-auto'] := '1';
      if FNoiseGoal > 0 then renderer.Extra.Values['noise-goal'] := IntToStr(FNoiseGoal);
      if FRestGiven then renderer.Extra.Values['rest-given'] := '1';
      if FTonesAuto then renderer.Extra.Values['tones-auto'] := '1';
    end;
    if FPartial <> '' then begin
      renderer.PartialFile := FPartial;
      renderer.SaveEvery := Ceil(FSaveEvery * 60);
      CatchEnd(renderer);
    end;
    try
      renderer.Render;
    finally
      if FPartial <> '' then CatchEnd(nil);
    end;
    if renderer.Hibernated then
      raise TStoppedEarly.Create(Format('stopped: what was done is in %s, complete it with --resume', [FPartial]));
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
    if FRaw <> '' then begin
      if not renderer.RawSaved then raise TConsoleError.Create('the image is ready, but the RAW could not be written: ' + rawName);
      if not FQuiet then Say(rawName + ' written');
    end;
    // It is of no use any more. A RAW is never removed: it is not something that was left half done
    if FDevelop or whole then exit;
    if (FPartial <> '') and not SameFile(FPartial, rawName) then SysUtils.DeleteFile(FPartial);
    if (FResume <> '') and (FResume <> FPartial) and not SameFile(FResume, rawName) then SysUtils.DeleteFile(FResume);
  finally
    partial.Free;
    renderer.Free;
    FRenderer := nil;
    FreeAndNil(FAuto);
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
    PictureFolder := ExtractFilePath(ExpandFileName(FInput));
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
      else if job.FResume <> '' then job.ResumeRender
      else job.ProcessFile;
    except
      on E: TUsageError do begin
        Complain('error: ' + E.Message);
        Complain('Try --help.');
        Result := 2;
      end;
      on E: TStoppedEarly do begin
        Complain(E.Message);
        Result := 3;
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
