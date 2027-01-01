{
  The value of a slider, that can be typed too, even beyond the ends of the slider. What is typed counts at once if it is in the range; when the box is
  left, or with Enter, the rest is brought into the range, or goes back to what it was. Up and Down change it by one step.
}
unit NumberBox;

{$mode delphi}{$H+}

interface

uses
  Classes, Controls, StdCtrls, LCLType;

type
  TNumberBox = class(TEdit)
  private
    FValue, FLow, FHigh: integer;
    FDivisor: integer;
    FDecimals: integer;
    FStep: integer;
    FOnNumber: TNotifyEvent;
    FTyping, FShowing: boolean;
    function AsText(value: integer): string;
    function Read(out value: integer): boolean;
    procedure SetNumber(value: integer);
    procedure Choose(value: integer);
  protected
    procedure Change; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Finish;           // what is written is brought into the range: when the box is left
    // divisor and decimals: how the number is shown, 350 as 3.50 with 100 and 2; below 0, only the decimals that it has
    procedure SetRange(ALow, AHigh: integer; ADivisor: integer = 1; ADecimals: integer = 0);
    property Number: integer read FValue write SetNumber;       // it does not call OnNumber
    property Step: integer read FStep write FStep;              // of the arrows
    property OnNumber: TNotifyEvent read FOnNumber write FOnNumber;
  end;

implementation

uses
  SysUtils, Math;

constructor TNumberBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FHigh := 100;
  FDivisor := 1;
  FStep := 1;
  FShowing := true;
  Alignment := taRightJustify;
  Text := '0';
  FShowing := false;
end;

procedure TNumberBox.SetRange(ALow, AHigh: integer; ADivisor: integer; ADecimals: integer);
begin
  FLow := ALow;
  FHigh := AHigh;
  FDivisor := ADivisor;
  FDecimals := ADecimals;
end;

function TNumberBox.AsText(value: integer): string;
begin
  if FDivisor = 1 then Result := IntToStr(value)
  else if FDecimals < 0 then Result := FloatToStr(value / FDivisor)
  else Result := FloatToStrF(value / FDivisor, ffFixed, 15, FDecimals);
end;

// with the comma or with the point, whatever the system wants
function TNumberBox.Read(out value: integer): boolean;
var
  neutral: TFormatSettings;
  v: double;
begin
  neutral := DefaultFormatSettings;
  neutral.DecimalSeparator := '.';
  neutral.ThousandSeparator := #0;
  Result := TryStrToFloat(StringReplace(Trim(Text), ',', '.', []), v, neutral) and (Abs(v) < 1e6);
  if Result then value := Round(v * FDivisor)
  else value := FValue;
end;

procedure TNumberBox.SetNumber(value: integer);
var
  typed: integer;
begin
  FValue := value;
  // not under the hands of who is typing it
  if (Focused or FTyping) and Read(typed) and (typed = value) then exit;
  FShowing := true;
  Text := AsText(value);
  FShowing := false;
end;

procedure TNumberBox.Choose(value: integer);
begin
  if value = FValue then exit;
  FValue := value;
  if Assigned(FOnNumber) then FOnNumber(self);
end;

procedure TNumberBox.Change;
var
  value: integer;
begin
  inherited Change;
  if FShowing then exit;
  FTyping := true;
  if Read(value) and (value >= FLow) and (value <= FHigh) then Choose(value);
  FTyping := false;
end;

procedure TNumberBox.Finish;
var
  value: integer;
begin
  Read(value);
  Choose(EnsureRange(value, FLow, FHigh));
  FShowing := true;
  Text := AsText(FValue);
  FShowing := false;
end;

procedure TNumberBox.DoExit;
begin
  Finish;
  inherited DoExit;
end;

procedure TNumberBox.KeyDown(var Key: Word; Shift: TShiftState);
var
  step: integer;
begin
  if (Key = VK_UP) or (Key = VK_DOWN) then begin
    step := FStep;
    if ssShift in Shift then step := 10 * FStep;
    if Key = VK_DOWN then step := -step;
    Choose(EnsureRange(FValue + step, FLow, FHigh));
    FShowing := true;
    Text := AsText(FValue);
    FShowing := false;
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TNumberBox.KeyPress(var Key: Char);
begin
  // Enter must not close the window with OK
  if Key = #13 then begin
    Finish;
    SelectAll;
    Key := #0;
  end;
  inherited KeyPress(Key);
end;

end.
