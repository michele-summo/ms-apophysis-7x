{ What a render can decide by itself when its points are ready, before it makes the picture: the tones, then the noise
  reduction, which depends on them. Used by the render window, by the retouch and by the command line. }
unit AutoFinish;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, RenderingInterface, NoiseReduction, NoiseTuning, ToneTuning;

type
  TAutoMode = (amNone, amNoise, amAll, amValues, amAmount);
    // amValues: those of the method that was given; amAmount: only how much, with the method and the values that were given

  TAutoFinish = class
  private
    FRenderer: TBaseRenderer;
    FTuner: TNoiseTuner;
    procedure Watch(prog: double);
  public
    Mode: TAutoMode;
    Tones: boolean;               // with amNone: these alone
    KeepRest: boolean;            // what is done out of the zone was given, even if it is nothing
    Where: TTuneWhere;            // the zone is that of the noise settings
    Goal: integer;                // noise to remove, %; 0: as much as it is good
    Removed: double;              // how much of it goes away, 0 to 1; below 0 it is not known
    Threads: integer;
    NoMethod: boolean;            // nothing to have more or less of
    ToneText, NoiseText, Problem: string;    // what was chosen
    OnChosen: TNotifyEvent;       // the texts are there; from the thread that renders
    procedure Go(Sender: TObject);
    function Used: boolean;
  end;

const
  AutoModeNames: array[TAutoMode] of string = ('none', 'noise', 'all', 'values', 'amount');

function AutoModeFromName(const s: string): TAutoMode;
// as it can be written in the command line
function NoiseToOptions(const noise: TNoiseSettings): string;

implementation

uses
  Math;

function AutoModeFromName(const s: string): TAutoMode;
begin
  for Result := High(TAutoMode) downto Low(TAutoMode) do
    if SameText(s, AutoModeNames[Result]) then exit;
  Result := amNone;
end;

function NoiseToOptions(const noise: TNoiseSettings): string;
var
  i: integer;
  p: TNoiseParam;
begin
  Result := '--noise ' + NoiseMethodNames[noise.Method];
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if noise.Has(p) then Result := Result + Format(' --noise-%s %d', [NoiseParamNames[p], noise.Params[p]]);
  if noise.Method <> nmNone then begin
    if noise.Detail > 0 then Result := Result + Format(' --noise-detail %d', [noise.Detail]);
    if noise.Balance <> 0 then Result := Result + Format(' --noise-balance %d', [noise.Balance]);
    if noise.Space = nsDepth then Result := Result + Format(' --noise-space 3d --noise-tolerance %d', [noise.Tolerance]);
  end;
  if noise.Speckles > 0 then Result := Result + Format(' --speckles %d', [noise.Speckles]);
  if noise.Spots > 0 then Result := Result + Format(' --spots %d --spot-size %d', [noise.Spots, noise.SpotSize]);
  if noise.Amount <> 100 then Result := Result + Format(' --noise-amount %d', [noise.Amount]);
  if noise.Zone.Used and noise.Active then Result := Result + ' --noise-where ' + noise.Zone.Text;
  if noise.Zone.Used and noise.Active and (noise.Rest > 0) then Result := Result + Format(' --noise-rest %d', [noise.Rest]);
  for i := 0 to noise.LayerCount - 1 do Result := Result + ' --noise-layer ' + noise.Layers[i].Text;
end;

function TAutoFinish.Used: boolean;
begin
  Result := (Mode <> amNone) or Tones;
end;

procedure TAutoFinish.Watch(prog: double);
begin
  if FRenderer.StopAsked then FTuner.Stopped := true;
end;

procedure TAutoFinish.Go(Sender: TObject);
var
  noise, wanted: TNoiseSettings;
  chosen: TTones;
  found: boolean;
begin
  FRenderer := Sender as TBaseRenderer;
  ToneText := '';
  NoiseText := '';
  Problem := '';
  NoMethod := false;
  Removed := -1;
  if Tones or (Mode = amAll) then
    if ChooseTones(FRenderer, chosen) then begin
      chosen.Give(FRenderer.Flame);
      FRenderer.ChangeExtra('tones', chosen.Text);     // the flame in the file has those that it had
      ToneText := chosen.Text;
    end;
  noise := FRenderer.Noise;
  wanted := noise;
  if ((Mode = amValues) and (noise.Method = nmNone)) or ((Mode = amAmount) and not (noise.OnBuckets or noise.OnPixels)) then NoMethod := true
  else if Mode <> amNone then begin
    FTuner := TNoiseTuner.Create(FRenderer, Where, noise.Zone, Threads);
    try
      FTuner.OnProgress := Watch;
      FTuner.Goal := Goal;
      FTuner.KeepMethod := Mode = amValues;
      if Mode = amAmount then found := FTuner.RunAmount(noise)
      else found := FTuner.Run(noise);
      if found then begin
        // the values are the best ones, and the user can want more or less than that
        if (Mode in [amNoise, amAll]) and (Goal = 0) then noise.Amount := EnsureRange(Round(noise.Amount * wanted.Amount / 100), 0, MAX_AMOUNT);
        if wanted.Zone.Used and (KeepRest or (wanted.Rest > 0)) then noise.Rest := wanted.Rest;
        FRenderer.ChangeNoise(noise);
        NoiseText := NoiseToOptions(noise);
        Removed := FTuner.Removed;
      end
      else if FTuner.Stopped then exit
      else begin
        Problem := FTuner.Problem;
        if Problem = '' then Problem := 'too few points';
      end;
    finally
      FreeAndNil(FTuner);
    end;
  end;
  if Assigned(OnChosen) then OnChosen(self);
end;

end.
