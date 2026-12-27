{ Accesso alle righe di un bitmap con formato fisso (24 bit BGR o 8 bit), come
  TBitmap.ScanLine in Delphi. Nella LCL il formato interno dipende dal widgetset,
  quindi si lavora su un buffer proprio e poi si copia nel bitmap con Commit. }
unit ScanBuf;
{$mode delphi}{$H+}
interface
uses SysUtils, Classes, Graphics, GraphType, IntfGraphics, FPImage, LCLType;
type
  TScanBuffer = class
  private
    FData: array of Byte;
    FWidth, FHeight, FBpp, FStride: Integer;
    function GetRow(y: Integer): Pointer;
  public
    constructor Create(w, h: Integer; bpp: Integer = 24);
    constructor CreateFrom(bmp: TCustomBitmap);         // copia i pixel in BGR a 24 bit
    procedure CopyFrom(other: TScanBuffer);             // della stessa misura
    procedure Commit(bmp: TCustomBitmap; alpha: TScanBuffer = nil);
    function ToIntf(alpha: TScanBuffer = nil): TLazIntfImage;
    property Row[y: Integer]: Pointer read GetRow; default;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
  end;

procedure BlendBitmap(bmp: TCustomBitmap; back: TColor; alpha: Byte);   // sfuma il bitmap verso un colore

implementation

procedure BlendBitmap(bmp: TCustomBitmap; back: TColor; alpha: Byte);
var s: TScanBuffer; x, y, c: Integer; p: PByte; k: array[0..2] of Integer;
begin
  back := ColorToRGB(back);
  k[2] := back and $ff; k[1] := (back shr 8) and $ff; k[0] := (back shr 16) and $ff;
  s := TScanBuffer.CreateFrom(bmp);
  try
    for y := 0 to s.Height - 1 do begin
      p := s[y];
      for x := 0 to s.Width - 1 do for c := 0 to 2 do begin
        p^ := (p^ * alpha + k[c] * (255 - alpha)) div 255; Inc(p);
      end;
    end;
    s.Commit(bmp);
  finally s.Free; end;
end;

constructor TScanBuffer.Create(w, h: Integer; bpp: Integer);
begin
  FWidth := w; FHeight := h; FBpp := bpp div 8; FStride := w * FBpp;
  SetLength(FData, FStride * h + 16);
end;

constructor TScanBuffer.CreateFrom(bmp: TCustomBitmap);
var img: TLazIntfImage; x, y: Integer; p: PByte; c: TFPColor;
begin
  Create(bmp.Width, bmp.Height, 24);
  img := bmp.CreateIntfImage;
  try
    for y := 0 to FHeight - 1 do begin
      p := Row[y];
      for x := 0 to FWidth - 1 do begin
        c := img.Colors[x, y];
        p[0] := c.blue shr 8; p[1] := c.green shr 8; p[2] := c.red shr 8; Inc(p, 3);
      end;
    end;
  finally img.Free; end;
end;

procedure TScanBuffer.CopyFrom(other: TScanBuffer);
begin
  if Length(other.FData) = Length(FData) then Move(other.FData[0], FData[0], Length(FData));
end;

function TScanBuffer.GetRow(y: Integer): Pointer;
begin
  if (y < 0) or (y >= FHeight) then raise EInvalidGraphic.CreateFmt('Riga %d fuori dal bitmap', [y]);
  Result := @FData[y * FStride];
end;

function TScanBuffer.ToIntf(alpha: TScanBuffer): TLazIntfImage;
var d: TRawImageDescription; x, y: Integer; s, q, a: PByte;
begin
  d.Init_BPP32_B8G8R8A8_BIO_TTB(FWidth, FHeight);
  Result := TLazIntfImage.Create(0, 0);
  Result.DataDescription := d;
  for y := 0 to FHeight - 1 do begin
    s := Row[y]; q := Result.GetDataLineStart(y);
    if alpha <> nil then a := alpha.Row[y] else a := nil;
    for x := 0 to FWidth - 1 do begin
      if FBpp = 1 then begin q[0] := s[0]; q[1] := s[0]; q[2] := s[0]; end
      else begin q[0] := s[0]; q[1] := s[1]; q[2] := s[2]; end;
      if a <> nil then q[3] := a[x] else q[3] := 255;
      Inc(s, FBpp); Inc(q, 4);
    end;
  end;
end;

procedure TScanBuffer.Commit(bmp: TCustomBitmap; alpha: TScanBuffer);
var img: TLazIntfImage;
begin
  if (FWidth < 1) or (FHeight < 1) then Exit;
  img := ToIntf(alpha);
  try bmp.LoadFromIntfImage(img); finally img.Free; end;
end;
end.
