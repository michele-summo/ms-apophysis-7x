{
  The layers of the noise reduction as a table: a column for each of them, a line for each value.

  The window that has it gives the settings and is told when one of them was changed.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit LayerGrid;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, Grids, NoiseReduction;

type
  TLayerLine = (llPointsFrom, llPointsTo, llShapesFrom, llShapesTo, llSoft, llMethod, llPoints, llStrength, llRadius, llPatch, llScales,
    llSpread, llMinimum, llUniform, llDetail, llAmount);

  TLayerGrid = class(TStringGrid)
  private
    FNoise, FMarked: TNoiseSettings;
    FMarking: boolean;
    procedure ChooseEditor(Sender: TObject; aCol, aRow: Integer; var Editor: TWinControl);
    procedure Edited(Sender: TObject);
    procedure Prepare(Sender: TObject; aCol, aRow: Integer; aState: TGridDrawState);
    function MethodName(m: TNoiseMethod): string;
    function TextOf(const noise: TNoiseSettings; column: integer; line: TLayerLine): string;
    procedure Fill;
  protected
    function SelectCell(aCol, aRow: Integer): boolean; override;
  public
    MarkColor: TColor;
    OnChanged: TNotifyEvent;          // by the user
    constructor Create(AOwner: TComponent); override;
    // "before": what differs from it is marked
    procedure Show(const noise: TNoiseSettings); overload;
    procedure Show(const noise, before: TNoiseSettings); overload;
    // a value written in a cell. False if it is not one: the cell comes back as it was
    function Put(column: integer; line: TLayerLine; const text: string): boolean;
    function Current: integer;        // the layer of the selected column, -1 if there are none
    procedure AddOne;
    procedure RemoveOne;
    property Noise: TNoiseSettings read FNoise;
  end;

implementation

uses
  Math, Translation;

const
  LineKeys: array[TLayerLine] of string = ('noise-layer-density-from', 'noise-layer-density-to', 'noise-layer-shapes-from', 'noise-layer-shapes-to',
    'noise-layer-soft', 'noise-method', 'noise-param-points', 'noise-param-strength', 'noise-param-radius', 'noise-param-patch', 'noise-param-scales',
    'noise-param-spread', 'noise-param-minimum', 'noise-param-uniform', 'noise-detail', 'noise-amount');
  ParamOf: array[llPoints..llUniform] of TNoiseParam = (npPoints, npStrength, npRadius, npPatch, npScales, npSpread, npMinimum, npUniform);
  Usable: array[0..2] of TNoiseMethod = (nmNone, nmStatistical, nmAdaptive);
  NOTHING = '–';

constructor TLayerGrid.Create(AOwner: TComponent);
var
  l: TLayerLine;
begin
  inherited Create(AOwner);
  FNoise := DefaultNoise;
  MarkColor := clHighlight;
  RowCount := 1 + Ord(High(TLayerLine)) + 1;
  ColCount := 1;
  FixedRows := 1;
  Options := Options + [goEditing, goAlwaysShowEditor, goThumbTracking, goTabs] - [goRangeSelect];
  Flat := true;
  OnSelectEditor := ChooseEditor;
  OnEditingDone := Edited;
  OnPrepareCanvas := Prepare;
  for l := Low(TLayerLine) to High(TLayerLine) do Cells[0, 1 + Ord(l)] := TextByKey(LineKeys[l]);
end;

function TLayerGrid.MethodName(m: TNoiseMethod): string;
begin
  Result := TextByKey('noise-layer-' + NoiseMethodNames[m]);
end;

function TLayerGrid.TextOf(const noise: TNoiseSettings; column: integer; line: TLayerLine): string;
begin
  Result := '';
  if (column < 1) or (column > noise.LayerCount) then exit;
  with noise.Layers[column - 1] do
    case line of
      llPointsFrom: Result := IntToStr(PointsFrom);
      llPointsTo: Result := IntToStr(PointsTo);
      llShapesFrom: Result := IntToStr(ShapesFrom);
      llShapesTo: Result := IntToStr(ShapesTo);
      llSoft: Result := IntToStr(Soft);
      llMethod: Result := MethodName(Method);
      llDetail: if Method = nmNone then Result := NOTHING else Result := IntToStr(Detail);
      llAmount: if Method = nmNone then Result := NOTHING else Result := IntToStr(Amount);
    else
      if Has(ParamOf[line]) then Result := IntToStr(Values[ParamOf[line]]) else Result := NOTHING;
    end;
end;

procedure TLayerGrid.Fill;
var
  i: integer;
  l: TLayerLine;
begin
  EditorMode := false;
  BeginUpdate;
  try
    ColCount := 1 + FNoise.LayerCount;
    if FNoise.LayerCount > 0 then FixedCols := 1;
    for i := 1 to FNoise.LayerCount do begin
      Cells[i, 0] := IntToStr(i);
      for l := Low(TLayerLine) to High(TLayerLine) do Cells[i, 1 + Ord(l)] := TextOf(FNoise, i, l);
    end;
  finally
    EndUpdate;
  end;
  Invalidate;
end;

procedure TLayerGrid.Show(const noise: TNoiseSettings);
begin
  FNoise := noise;
  FMarking := false;
  Fill;
end;

procedure TLayerGrid.Show(const noise, before: TNoiseSettings);
begin
  FNoise := noise;
  FMarked := before;
  FMarking := true;
  Fill;
end;

procedure TLayerGrid.Prepare(Sender: TObject; aCol, aRow: Integer; aState: TGridDrawState);
begin
  if not FMarking or (aCol < 1) or (aRow < 1) or (aRow >= RowCount) then exit;
  if TextOf(FNoise, aCol, TLayerLine(aRow - 1)) = TextOf(FMarked, aCol, TLayerLine(aRow - 1)) then exit;
  Canvas.Font.Color := MarkColor;
  Canvas.Font.Style := [fsBold];
end;

function TLayerGrid.SelectCell(aCol, aRow: Integer): boolean;
begin
  Result := inherited SelectCell(aCol, aRow) and (aCol >= 1) and (aRow >= 1) and (aCol <= FNoise.LayerCount);
end;

procedure TLayerGrid.ChooseEditor(Sender: TObject; aCol, aRow: Integer; var Editor: TWinControl);
var
  m: TNoiseMethod;
  list: TPickListCellEditor;
begin
  if TLayerLine(aRow - 1) = llMethod then begin
    list := TPickListCellEditor(EditorByStyle(cbsPickList));
    list.Items.Clear;
    for m in Usable do list.Items.Add(MethodName(m));
    Editor := list;
  end
  else if TextOf(FNoise, aCol, TLayerLine(aRow - 1)) = NOTHING then Editor := nil
  else Editor := EditorByStyle(cbsAuto);
end;

procedure TLayerGrid.Edited(Sender: TObject);
begin
  // it comes also when the window takes the focus away, and there may be no layers
  if (Col < 1) or (Row < 1) or (Col >= ColCount) or (Row >= RowCount) then exit;
  if Cells[Col, Row] <> TextOf(FNoise, Col, TLayerLine(Row - 1)) then Put(Col, TLayerLine(Row - 1), Cells[Col, Row]);
end;

function TLayerGrid.Put(column: integer; line: TLayerLine; const text: string): boolean;
var
  value: integer;
  layer: TNoiseLayer;
  m: TNoiseMethod;
begin
  Result := false;
  if (column < 1) or (column > FNoise.LayerCount) then exit;
  layer := FNoise.Layers[column - 1];
  if line = llMethod then begin
    for m in Usable do
      if text = MethodName(m) then begin
        if m <> layer.Method then layer.Reset(m);
        Result := true;
      end;
  end
  else if TryStrToInt(Trim(text), value) then begin
    Result := true;
    case line of
      llPointsFrom: layer.PointsFrom := EnsureRange(value, 0, 99);
      llPointsTo: layer.PointsTo := value;
      llShapesFrom: layer.ShapesFrom := EnsureRange(value, 0, 99);
      llShapesTo: layer.ShapesTo := value;
      llSoft: layer.Soft := value;
      llDetail: layer.Detail := value;
      llAmount: layer.Amount := value;
    else
      Result := layer.Has(ParamOf[line]);
      if Result then layer.Values[ParamOf[line]] := value;
    end;
    // the other end gives way
    if line = llPointsFrom then layer.PointsTo := Max(layer.PointsTo, layer.PointsFrom + 1);
    if line = llPointsTo then layer.PointsFrom := EnsureRange(layer.PointsFrom, 0, Max(0, layer.PointsTo - 1));
    if line = llShapesFrom then layer.ShapesTo := Max(layer.ShapesTo, layer.ShapesFrom + 1);
    if line = llShapesTo then layer.ShapesFrom := EnsureRange(layer.ShapesFrom, 0, Max(0, layer.ShapesTo - 1));
  end;
  layer.Limit;
  if Result then FNoise.Layers[column - 1] := layer;
  FMarking := false;
  Fill;
  if Result and Assigned(OnChanged) then OnChanged(self);
end;

function TLayerGrid.Current: integer;
begin
  Result := Min(Col, FNoise.LayerCount) - 1;
end;

// where the points are few: it is what is wanted most often
procedure TLayerGrid.AddOne;
var
  layer: TNoiseLayer;
begin
  if FNoise.LayerCount = MAX_NOISE_LAYERS then exit;
  layer := Default(TNoiseLayer);
  layer.Reset(nmStatistical);
  layer.PointsTo := 30;
  layer.ShapesTo := 100;
  layer.Soft := DEFAULT_SOFT;
  FNoise.AddLayer(layer);
  FMarking := false;
  Fill;
  Col := FNoise.LayerCount;
  Row := 1;
  if Assigned(OnChanged) then OnChanged(self);
end;

procedure TLayerGrid.RemoveOne;
begin
  if Current < 0 then exit;
  FNoise.RemoveLayer(Current);
  FMarking := false;
  Fill;
  if Assigned(OnChanged) then OnChanged(self);
end;

end.
