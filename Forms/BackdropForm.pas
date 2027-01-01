{
  Fractal and background: the settings of the Adjust window, next to a finished render that is being retouched. Who
  opened it is told when they change. }
unit BackdropForm;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ControlPoint, BackdropFilter, BackdropPanel, FormLayout;

type
  TBackdropWindow = class(TForm)
    btnClose: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure btnCloseClick(Sender: TObject);
  private
    FPanel: TBackdropPanel;
    function GetSettings: TBackdrop;
    procedure PanelChange(Sender: TObject);
  public
    OnChange: TNotifyEvent;
    procedure UseFlame(cp: TControlPoint);
    property Settings: TBackdrop read GetSettings;
    property Panel: TBackdropPanel read FPanel;
  end;

var
  BackdropWindow: TBackdropWindow;

implementation

uses
  Translation;

{$R *.lfm}

procedure TBackdropWindow.FormCreate(Sender: TObject);
begin
  Caption := TextByKey('backdrop-title');
  btnClose.Caption := TextByKey('common-close');
  FPanel := TBackdropPanel.Create(self);
  FPanel.Parent := self;
  FPanel.SetBounds(Scale96ToForm(4), Scale96ToForm(4), Scale96ToForm(BACKDROP_WIDTH), Scale96ToForm(BACKDROP_HEIGHT));
  FPanel.Build;
  // whether that picture is transparent was decided when it was made
  FPanel.chkTransparent.Visible := false;
  FPanel.OnChange := PanelChange;
end;

function TBackdropWindow.GetSettings: TBackdrop;
begin
  Result := FPanel.Settings;
end;

procedure TBackdropWindow.PanelChange(Sender: TObject);
begin
  if Assigned(OnChange) then OnChange(self);
end;

procedure TBackdropWindow.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  FPanel.Finish;
end;

procedure TBackdropWindow.UseFlame(cp: TControlPoint);
begin
  FPanel.UseFlame(cp, cp.Transparency);
end;

procedure TBackdropWindow.btnCloseClick(Sender: TObject);
begin
  Close;
end;

end.
