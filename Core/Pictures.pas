{
  The splash and the logo of the About window: a drawing for each scale of the screen, made by Resources/splash/genera.py.
}
unit Pictures;

interface

uses
  ExtCtrls;

// name is SPLASH or LOGO; the drawing is the smallest that is not narrower than the place it goes to
procedure LoadDrawing(image: TImage; const name: string; designWidth: integer);

implementation

uses
  Classes, SysUtils, LCLType, Graphics;

{$R '../Resources/splash.res'}

const
  SCALES: array[0..6] of integer = (100, 125, 150, 175, 200, 250, 300);

procedure LoadDrawing(image: TImage; const name: string; designWidth: integer);
var
  i: integer;
  jpeg: TJPEGImage;
  data: TResourceStream;
begin
  i := 0;
  while (i < High(SCALES)) and (Round(designWidth * SCALES[i] / 100) < image.Width - 1) do inc(i);
  data := TResourceStream.Create(HInstance, name + '_' + IntToStr(SCALES[i]), RT_RCDATA);
  jpeg := TJPEGImage.Create;
  try
    jpeg.LoadFromStream(data);
    image.Picture.Bitmap.Assign(jpeg);
  finally
    jpeg.Free;
    data.Free;
  end;
  // for the scales in between: reduced a little, and smoothly
  image.AntialiasingMode := amOn;
  image.Stretch := true;
end;

end.
