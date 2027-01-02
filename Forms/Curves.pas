unit Curves;

interface

uses LCLIntf, LCLType, WinCompat, Classes, Graphics, Forms, FormLayout, Controls, CurvesControl, ExtCtrls,
  StdCtrls, ComCtrls, ControlPoint, Registry, Global;

type
  TCurvesForm = class(TForm)
    CurvesPanel: TPanel;
    cbChannel: TComboBox;
    tbWeightLeft: TScrollBar;
    tbWeightRight: TScrollBar;
    Panel2: TLabel;
    Panel1: TLabel;
    Label1: TLabel;
    procedure FormShow(Sender: TObject);
    procedure cbChannelChange(Sender: TObject);
    procedure tbWeightChange(Sender: TObject);
    procedure tbWeightScroll(Sender: TObject; ScrollCode: TScrollCode;
      var ScrollPos: Integer);
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
  private
    { Private declarations }
  published
    CurvesControl: TCurvesControl;
  public
    procedure SetCp(cp: TControlPoint);
  end;

var
  CurvesForm: TCurvesForm;

implementation

uses Main, Translation;

{$R *.lfm}

procedure TCurvesForm.tbWeightScroll(Sender: TObject; ScrollCode: TScrollCode;
  var ScrollPos: Integer);
begin
  if ScrollCode = scEndScroll then
    CurvesControl.UpdateFlame;
end;

procedure TCurvesForm.SetCp(cp: TControlPoint);
begin
  if CurvesControl = nil then Exit;
  CurvesControl.SetCp(cp);
  tbWeightLeft.Position := Round(CurvesControl.WeightLeft * 10);
  tbWeightRight.Position := Round(CurvesControl.WeightRight * 10);
end;

procedure TCurvesForm.cbChannelChange(Sender: TObject);
begin
  if CurvesControl = nil then Exit;
  CurvesControl.ActiveChannel := TCurvesChannel(cbChannel.ItemIndex);
  tbWeightLeft.Position := Round(CurvesControl.WeightLeft * 10);
  tbWeightRight.Position := Round(CurvesControl.WeightRight * 10);
end;

procedure TCurvesForm.FormClose(Sender: TObject; var Action: TCloseAction);
var
  Registry: TRegistry;
begin
  { Write position to registry }
  Registry := TRegistry.Create;
  try
    Registry.RootKey := HKEY_CURRENT_USER;
    if Registry.OpenKey('\Software\' + APP_REGKEY + '\Forms\Curves', True) then
    begin
      WritePlace(Registry);
    end;
  finally
    Registry.Free;
  end;
//  bStop := True;
end;

procedure TCurvesForm.FormCreate(Sender: TObject);
var selected: integer;
begin
  selected := cbChannel.ItemIndex;
  cbChannel.Items[0] := TextByKey('adjustment-tab-curves-overall');
  cbChannel.Items[1] := TextByKey('adjustment-tab-curves-red');
  cbChannel.Items[2] := TextByKey('adjustment-tab-curves-green');
  cbChannel.Items[3] := TextByKey('adjustment-tab-curves-blue');
  cbChannel.ItemIndex := selected;
end;

procedure TCurvesForm.FormShow(Sender: TObject);
var Registry: TRegistry;
begin
  if not (assigned(curvesControl)) then
  begin
    CurvesControl := TCurvesControl.Create(self);
    CurvesControl.Align := alClient;
    CurvesControl.Parent := CurvesPanel;
  end;

  Registry := TRegistry.Create;
  try
    Registry.RootKey := HKEY_CURRENT_USER;
    if Registry.OpenKey('Software\' + APP_REGKEY + '\Forms\Curves', False) then
    begin
      ReadPlace(Registry);
      Registry.CloseKey;
    end;
  finally
    Registry.Free;
  end;

  tbWeightLeft.Position := Round(CurvesControl.WeightLeft * 10);
  tbWeightRight.Position := Round(CurvesControl.WeightRight * 10);

  SetCp(MainCp);
end;

procedure TCurvesForm.tbWeightChange(Sender: TObject);
begin
  // only the one that was moved, and not when it only shows a weight that has more digits
  if Sender = tbWeightLeft then begin
    if Round(CurvesControl.WeightLeft * 10) <> tbWeightLeft.Position then CurvesControl.WeightLeft := tbWeightLeft.Position / 10.0;
  end
  else if Round(CurvesControl.WeightRight * 10) <> tbWeightRight.Position then CurvesControl.WeightRight := tbWeightRight.Position / 10.0;
end;

end.
