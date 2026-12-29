{
  The icons of the program. The drawings are the SVG files in Resources/icons; linux/icons.sh turns them into
  one picture for each size, which this unit cuts and puts into the lists of menus, toolbars and buttons.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit Icons;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Graphics, ImgList, Buttons;

const
  // names in the order of the image indexes used by the forms
  MainIcons: array[0..75] of string = ('new', 'open', 'save-gradient', 'save', 'undo', 'redo', 'cut', 'copy', 'paste',
    'delete', 'gradient-file', 'gradient', 'home', 'options', 'windows', 'list', 'window', 'mutate', 'adjust', 'editor',
    'file', 'files', 'gradient-browser', 'reactions', 'gradient-file', 'variables', 'function', 'files', 'zoom',
    'gradient-browser', 'fit', 'picker', 'transparency', 'nodes', 'gradient-image', 'render', 'stop', 'variables',
    'messages', 'file', 'aspect', 'rotate', 'messages', 'play', 'arrow-right', 'send', 'files', 'info', 'move',
    'zoom-out', 'zoom-in', 'image-size', 'fullscreen', 'transparency', 'list', 'thumbnails', 'options', 'copy', 'paste',
    'thumbnails', 'adjust', 'save', 'function', 'messages', 'render-all', 'new', 'send', 'files', 'guides', 'curves',
    'reactions', 'noise', 'exit', 'flame', 'camera', 'backdrop');
  EditorIcons: array[0..31] of string = ('new', 'add', 'duplicate', 'delete', 'undo', 'redo', 'select', 'move', 'rotate',
    'scale', 'flip-h', 'flip-v', 'flip-all-h', 'flip-all-v', 'preview', 'pivot', 'lock', 'rotate-ccw', 'rotate-cw', 'fit',
    'reset', 'reset-position', 'reset-rotation', 'reset-scale', 'final', 'extended', 'copy', 'paste', 'balance', 'post',
    'variables', 'link');

function IconNames: TStrings;
// all of them, in the order of IconNames
function AppIcons: TCustomImageList;
function IconIndex(const name: string): integer;
// replaces the contents of the list; it keeps its size
procedure FillIcons(list: TCustomImageList; const names: array of string);
procedure SetIcon(button: TSpeedButton; const name: string);

implementation

uses
  LCLType, Controls, IntfGraphics, FPImage, GraphType;

{$R '../Resources/icons.res'}

const
  Sizes: array[0..7] of integer = (16, 20, 24, 28, 32, 40, 48, 64);

type
  // on a screen at 125 %, 150 %... the drawing of the right size is used, never a stretched one
  TIconWidth = class
    class procedure Choose(Sender: TCustomImageList; AImageWidth, APPI: integer; var AResultWidth: integer);
  end;

var
  Names: TStringList;
  Sheets: array[0..High(Sizes)] of TLazIntfImage;
  All: TImageList;

class procedure TIconWidth.Choose(Sender: TCustomImageList; AImageWidth, APPI: integer; var AResultWidth: integer);
var
  i: integer;
begin
  AResultWidth := Sizes[0];
  for i := 0 to High(Sizes) do
    if Sizes[i] * 96 <= AImageWidth * APPI + 48 then AResultWidth := Sizes[i];
end;

// the grey lines of the drawings, on a dark window, become light
function Lighter(const c: TFPColor): TFPColor;
begin
  Result := c;
  if (c.Red > $7000) or (Abs(integer(c.Green) - c.Red) > $2800) or (Abs(integer(c.Blue) - c.Green) > $2800) then exit;
  Result.Red := $FFFF - (($FFFF - c.Red) * 2 div 5);
  Result.Green := $FFFF - (($FFFF - c.Green) * 2 div 5);
  Result.Blue := $FFFF - (($FFFF - c.Blue) * 2 div 5);
end;

procedure Load;
var
  res: TResourceStream;
  png: TPortableNetworkGraphic;
  i, x, y: integer;
  back: longint;
begin
  if Names <> nil then exit;
  Names := TStringList.Create;
  res := TResourceStream.Create(HInstance, 'ICONS', RT_RCDATA);
  try
    Names.LoadFromStream(res);
  finally
    res.Free;
  end;
  back := ColorToRGB(clBtnFace);
  for i := 0 to High(Sizes) do begin
    res := TResourceStream.Create(HInstance, 'ICONS_' + IntToStr(Sizes[i]), RT_RCDATA);
    png := TPortableNetworkGraphic.Create;
    try
      png.LoadFromStream(res);
      Sheets[i] := png.CreateIntfImage;
    finally
      png.Free;
      res.Free;
    end;
    if Red(back) + Green(back) + Blue(back) < 3 * 110 then
      for y := 0 to Sheets[i].Height - 1 do
        for x := 0 to Sheets[i].Width - 1 do Sheets[i].Colors[x, y] := Lighter(Sheets[i].Colors[x, y]);
  end;
end;

function Cut(size, index: integer): TCustomBitmap;
var
  img: TLazIntfImage;
  y, w, bytes: integer;
begin
  w := Sizes[size];
  img := TLazIntfImage.Create(0, 0);
  try
    img.DataDescription := Sheets[size].DataDescription;
    img.SetSize(w, w);
    bytes := img.DataDescription.BitsPerPixel div 8;
    for y := 0 to w - 1 do
      Move((PByte(Sheets[size].GetDataLineStart(y)) + index * w * bytes)^, img.GetDataLineStart(y)^, w * bytes);
    Result := TPortableNetworkGraphic.Create;
    Result.LoadFromIntfImage(img);
  finally
    img.Free;
  end;
end;

function IconNames: TStrings;
begin
  Load;
  Result := Names;
end;

function IconIndex(const name: string): integer;
begin
  Load;
  Result := Names.IndexOf(name);
  if Result < 0 then raise Exception.Create('No such icon: ' + name);
end;

procedure Fill(list: TCustomImageList; const indexes: array of integer);
var
  i, k: integer;
  pictures: array[0..High(Sizes)] of TCustomBitmap;
begin
  list.BeginUpdate;
  try
    list.Clear;
    list.Masked := false;
    list.Scaled := true;
    list.OnGetWidthForPPI := TIconWidth.Choose;
    list.RegisterResolutions(Sizes);
    for i := 0 to High(indexes) do begin
      for k := 0 to High(Sizes) do pictures[k] := Cut(k, indexes[i]);
      try
        list.AddMultipleResolutions(pictures);
      finally
        for k := 0 to High(Sizes) do pictures[k].Free;
      end;
    end;
  finally
    list.EndUpdate;
  end;
end;

procedure FillIcons(list: TCustomImageList; const names: array of string);
var
  i: integer;
  indexes: array of integer;
begin
  SetLength(indexes, Length(names));
  for i := 0 to High(names) do indexes[i] := IconIndex(names[i]);
  Fill(list, indexes);
end;

function AppIcons: TCustomImageList;
var
  i: integer;
  indexes: array of integer;
begin
  Load;
  if All = nil then begin
    All := TImageList.Create(nil);
    SetLength(indexes, Names.Count);
    for i := 0 to High(indexes) do indexes[i] := i;
    Fill(All, indexes);
  end;
  Result := All;
end;

procedure SetIcon(button: TSpeedButton; const name: string);
begin
  button.Images := AppIcons;
  button.ImageIndex := IconIndex(name);
end;

procedure FreeAll;
var
  i: integer;
begin
  All.Free;
  Names.Free;
  for i := 0 to High(Sheets) do Sheets[i].Free;
end;

finalization
  FreeAll;
end.
