{ What a render can decide by itself when its points are ready, before it makes the picture: the tones, then the noise
  reduction, which depends on them. Used by the render window, by the retouch and by the command line. }
unit AutoFinish;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, RenderingInterface, NoiseReduction, NoiseTuning, ToneTuning;

type
  TAutoMode = (amNone, amNoise, amAll);

  TAutoFinish = class
  private
    FRenderer: TBaseRenderer;
    FTuner: TNoiseTuner;
    procedure Watch(prog: double);
  public
    Mode: TAutoMode;
    Tones: boolean;               // with amNone: these alone
    Where: TTuneWhere;            // the zone is that of the noise settings
    Threads: integer;
    ToneText, NoiseText, Problem: string;    // what was chosen
    OnChosen: TNotifyEvent;       // the texts are there; from the thread that renders
    procedure Go(Sender: TObject);
    function Used: boolean;
  end;

const
  AutoModeNames: array[TAutoMode] of string = ('none', 'noise', 'all');

function AutoModeFromName(const s: string): TAutoMode;
// as it can be written in the command line
function NoiseToOptions(const noise: TNoiseSettings): string;

implementation

function AutoModeFromName(const s: string): TAutoMode;
begin
  for Result := High(TAutoMode) downto Low(TAutoMode) do
    if SameText(s, AutoModeNames[Result]) then exit;
  Result := amNone;
end;

function NoiseToOptions(const noise: TNoiseSettings): string;
var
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
  if noise.Zone.Used and noise.Active then Result := Result + ' --noise-where ' + noise.Zone.Text;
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
  noise: TNoiseSettings;
  chosen: TTones;
begin
  FRenderer := Sender as TBaseRenderer;
  ToneText := '';
  NoiseText := '';
  Problem := '';
  if Tones or (Mode = amAll) then
    if ChooseTones(FRenderer, chosen) then begin
      chosen.Give(FRenderer.Flame);
      FRenderer.ChangeExtra('tones', chosen.Text);     // the flame in the file has those that it had
      ToneText := chosen.Text;
    end;
  if Mode <> amNone then begin
    noise := FRenderer.Noise;
    FTuner := TNoiseTuner.Create(FRenderer, Where, noise.Zone, Threads);
    try
      FTuner.OnProgress := Watch;
      if FTuner.Run(noise) then begin
        FRenderer.ChangeNoise(noise);
        NoiseText := NoiseToOptions(noise);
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
