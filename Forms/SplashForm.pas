unit SplashForm;

interface

uses
  LCLIntf, LCLType, WinCompat, LMessages, SysUtils, Variants, Classes, Graphics, Controls, Forms, FormLayout,
  Dialogs, StdCtrls, ExtCtrls, Global;

type
  TSplashWindow = class(TForm)
    BackgroundImage: TImage;
    lblVersion: TLabel;
    lblInfo: TLabel;
    shpTrack: TShape;
    shpBar: TShape;
    procedure FormCreate(Sender: TObject);
  private
    { Private declarations }
  public
    procedure AfterConstruction; override;
    procedure SetInfo(info:string; percent:integer = -1);
    procedure SetProgress(percent:integer);
  end;

var
  SplashWindow: TSplashWindow;

procedure SplashPluginProgress(done, total: integer);

implementation

uses
  Pictures;

{$R *.lfm}

procedure TSplashWindow.FormCreate(Sender: TObject);
begin
  lblVersion.Caption := APP_VERSION + ' - ' + APP_BUILD;
end;

procedure TSplashWindow.AfterConstruction;
begin
  inherited AfterConstruction;
  // now the window has its final size
  LoadDrawing(BackgroundImage, 'SPLASH', 560);
end;

procedure TSplashWindow.SetProgress(percent:integer);
var
  w: integer;
begin
  if percent < 0 then percent := 0;
  if percent > 100 then percent := 100;
  w := shpTrack.Width * percent div 100;
  if w = shpBar.Width then exit;
  shpBar.Width := w;
  Repaint;
end;

procedure SplashPluginProgress(done, total: integer);
begin
  if assigned(SplashWindow) then SplashWindow.SetProgress(18 * done div total);
end;

procedure TSplashWindow.SetInfo(info:string; percent:integer = -1);
begin
  lblInfo.Caption := info;
  if percent >= 0 then SetProgress(percent);
  Repaint;
  //Application.ProcessMessages;
end;

end.
