{ TPngObject (sottoinsieme usato da Apophysis) sopra il PNG della LCL. }
unit PngImage;
{$mode delphi}{$H+}
interface
uses SysUtils, Classes, Types, Graphics, IntfGraphics, FPImage, ScanBuf;
type
  TPngObject = class(TPortableNetworkGraphic)
  private
    FAlpha: TScanBuffer;
    function GetAlphaRow(y: Integer): Pointer;
  public
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
    destructor Destroy; override;
    procedure CreateAlpha;
    procedure ApplyAlpha;                // fonde la maschera scritta tramite AlphaScanline
    procedure SaveToStream(AStream: TStream); override;
    property AlphaScanline[y: Integer]: Pointer read GetAlphaRow;
  end;
implementation

destructor TPngObject.Destroy;
begin FAlpha.Free; inherited; end;

procedure TPngObject.CreateAlpha;
begin FreeAndNil(FAlpha); FAlpha := TScanBuffer.Create(Width, Height, 8); end;

function TPngObject.GetAlphaRow(y: Integer): Pointer;
begin if FAlpha = nil then Result := nil else Result := FAlpha.Row[y]; end;

procedure TPngObject.ApplyAlpha;
var b, a: TScanBuffer;
begin
  if FAlpha = nil then Exit;
  a := FAlpha; FAlpha := nil;
  b := TScanBuffer.CreateFrom(Self);
  try b.Commit(Self, a); finally b.Free; a.Free; end;
end;

procedure TPngObject.Draw(ACanvas: TCanvas; const ARect: TRect);
begin ApplyAlpha; inherited; end;

procedure TPngObject.SaveToStream(AStream: TStream);
begin ApplyAlpha; inherited; end;
end.
