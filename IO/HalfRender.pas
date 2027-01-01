{ What a half-done render needs to be completed later, by the render window or by the command line. }
unit HalfRender;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, ControlPoint, RenderStore;

type
  THalfRender = record
    ImageName: string;
    Width, Height, Oversample: integer;
    Density, Filter: double;
    Transparent, Retouch: boolean;
  end;

// lines of the file: the flame alone does not say how the picture has to be written
procedure DescribeHalf(cp: TControlPoint; const imageName: string; retouch: boolean; lines: TStringList);
// the flame, ready to be rendered; it is also written in the settings how the picture was to be compressed
function FlameOfHalf(partial: TPartialRender; out half: THalfRender): TControlPoint;
function HalfNameFor(const imageName: string): string;

implementation

uses
  Math, Global, ImageFormats, Main, ToneTuning;

function HalfNameFor(const imageName: string): string;
begin
  Result := ChangeFileExt(imageName, PARTIAL_EXT);
end;

procedure DescribeHalf(cp: TControlPoint; const imageName: string; retouch: boolean; lines: TStringList);
begin
  lines.Values['image'] := ExpandFileName(imageName);
  lines.Values['width'] := IntToStr(cp.Width);
  lines.Values['height'] := IntToStr(cp.Height);
  lines.Values['oversample'] := IntToStr(cp.spatial_oversample);
  lines.Values['density'] := NumberToText(cp.sample_density);
  lines.Values['filter'] := NumberToText(cp.spatial_filter_radius);
  lines.Values['transparent'] := IntToStr(Ord(cp.Transparency));
  lines.Values['retouch'] := IntToStr(Ord(retouch));
  lines.Values['jpeg-quality'] := IntToStr(JPEGQuality);
  lines.Values['webp-quality'] := IntToStr(WebPQuality);
  lines.Values['webp-lossless'] := IntToStr(Ord(WebPLossless));
end;

function FlameOfHalf(partial: TPartialRender; out half: THalfRender): TControlPoint;
var
  tones: TTones;
begin
  half.ImageName := partial['image'];
  half.Width := partial.Int('width');
  half.Height := partial.Int('height');
  half.Oversample := partial.Int('oversample');
  half.Density := partial.Number('density');
  half.Filter := partial.Number('filter');
  half.Transparent := partial.Int('transparent') <> 0;
  half.Retouch := partial.Int('retouch') <> 0;
  if (half.Width < 1) or (half.Height < 1) or (half.Oversample < 1) or not (half.Density > 0) or not (half.Filter > 0) then
    raise EPartialRender.Create('no size');
  JPEGQuality := EnsureRange(partial.Int('jpeg-quality'), 1, 100);
  WebPQuality := EnsureRange(partial.Int('webp-quality'), 1, 100);
  WebPLossless := partial.Int('webp-lossless') <> 0;
  Result := TControlPoint.Create;
  try
    MainForm.ParseXML(Result, partial.Flame, true);
    Result.AdjustScale(half.Width, half.Height);
    Result.sample_density := half.Density;
    Result.spatial_oversample := half.Oversample;
    Result.spatial_filter_radius := half.Filter;
    Result.Transparency := half.Transparent;
    // chosen when the points were ready: a complete file has them
    if tones.FromText(partial['tones']) then tones.Give(Result);
  except
    Result.Free;
    raise;
  end;
end;

end.
