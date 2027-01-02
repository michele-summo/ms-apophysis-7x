{
  The formats of the final images: PNG, WebP, JPEG and BMP.

  WebP is written and read by libwebp, loaded only when it is needed: on Linux the one of the system, on Windows
  libwebp.dll next to the program.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit ImageFormats;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes;

type
  // the numbers are those kept in the settings
  TImageFormat = (ifUnknown = 0, ifBMP = 1, ifPNG = 2, ifJPEG = 3, ifWebP = 4);

const
  ImageFormatNames: array[ifBMP..ifWebP] of string = ('BMP', 'PNG', 'JPEG', 'WebP');
  ImageFormatExt: array[ifBMP..ifWebP] of string = ('.bmp', '.png', '.jpg', '.webp');
  WEBP_MAX_SIDE = 16383;

type
  // a row of the picture (blue, green, red) or of its opacity
  TRowSource = function(y: integer): pointer of object;

function FormatOfFile(const fileName: string): TImageFormat;
function FormatExt(format: integer): string;      // PNG if the number is not valid
function FormatHasAlpha(format: TImageFormat): boolean;
function FormatHasQuality(format: TImageFormat): boolean;

function WebPAvailable: boolean;
function WebPLibraryName: string;
// alpha can be nil. Raises an exception if the picture cannot be written
procedure SaveWebP(const fileName: string; width, height: integer; color, alpha: TRowSource; quality: integer; lossless: boolean);

// reading: the rows are red, green, blue and opacity, one after the other
function WebPCanRead: boolean;
function WebPSize(data: pointer; size: PtrUInt; out width, height: integer): boolean;
function ReadWebPPixels(data: pointer; size: PtrUInt; pixels: pointer; width, height: integer): boolean;

implementation

uses
  dynlibs;

type
  TEncode = function(pixels: pointer; width, height, stride: integer; quality: single; out data: pointer): PtrUInt; cdecl;
  TEncodeLossless = function(pixels: pointer; width, height, stride: integer; out data: pointer): PtrUInt; cdecl;
  TGetInfo = function(data: pointer; size: PtrUInt; out width, height: longint): longint; cdecl;
  TDecodeInto = function(data: pointer; size: PtrUInt; pixels: pointer; room: PtrUInt; stride: longint): pointer; cdecl;
  TWebPFree = procedure(data: pointer); cdecl;

var
  Lib: TLibHandle = NilHandle;
  EncodeBGR, EncodeBGRA: TEncode;
  EncodeLosslessBGR, EncodeLosslessBGRA: TEncodeLossless;
  FreeData: TWebPFree;
  GetInfo: TGetInfo;
  DecodeRGBA: TDecodeInto;

function FormatOfFile(const fileName: string): TImageFormat;
var
  ext: string;
begin
  ext := LowerCase(ExtractFileExt(fileName));
  if (ext = '.bmp') or (ext = '.dib') then Result := ifBMP
  else if ext = '.png' then Result := ifPNG
  else if (ext = '.jpg') or (ext = '.jpeg') then Result := ifJPEG
  else if ext = '.webp' then Result := ifWebP
  else Result := ifUnknown;
end;

function FormatExt(format: integer): string;
begin
  if (format < Ord(ifBMP)) or (format > Ord(ifWebP)) then format := Ord(ifPNG);
  Result := ImageFormatExt[TImageFormat(format)];
end;

function FormatHasAlpha(format: TImageFormat): boolean;
begin
  Result := format in [ifPNG, ifWebP];
end;

function FormatHasQuality(format: TImageFormat): boolean;
begin
  Result := format in [ifJPEG, ifWebP];
end;

function WebPLibraryName: string;
begin
  {$ifdef MSWINDOWS}Result := 'libwebp.dll'{$else}Result := 'libwebp.so.7'{$endif};
end;

function WebPAvailable: boolean;
begin
  if Lib = NilHandle then begin
    // the one next to the program first
    Lib := LoadLibrary(ExtractFilePath(ParamStr(0)) + WebPLibraryName);
    {$ifndef MSWINDOWS}
    if Lib = NilHandle then Lib := LoadLibrary(ExtractFilePath(ParamStr(0)) + 'lib/' + WebPLibraryName);
    if Lib = NilHandle then Lib := LoadLibrary(WebPLibraryName);
    {$endif}
    if Lib <> NilHandle then begin
      EncodeBGR := TEncode(GetProcAddress(Lib, 'WebPEncodeBGR'));
      EncodeBGRA := TEncode(GetProcAddress(Lib, 'WebPEncodeBGRA'));
      EncodeLosslessBGR := TEncodeLossless(GetProcAddress(Lib, 'WebPEncodeLosslessBGR'));
      EncodeLosslessBGRA := TEncodeLossless(GetProcAddress(Lib, 'WebPEncodeLosslessBGRA'));
      FreeData := TWebPFree(GetProcAddress(Lib, 'WebPFree'));
      GetInfo := TGetInfo(GetProcAddress(Lib, 'WebPGetInfo'));
      DecodeRGBA := TDecodeInto(GetProcAddress(Lib, 'WebPDecodeRGBAInto'));
    end;
  end;
  Result := (Lib <> NilHandle) and Assigned(EncodeBGR) and Assigned(EncodeBGRA) and Assigned(EncodeLosslessBGR)
    and Assigned(EncodeLosslessBGRA) and Assigned(FreeData);
end;

function WebPCanRead: boolean;
begin
  WebPAvailable;
  Result := (Lib <> NilHandle) and Assigned(GetInfo) and Assigned(DecodeRGBA);
end;

function WebPSize(data: pointer; size: PtrUInt; out width, height: integer): boolean;
begin
  Result := GetInfo(data, size, width, height) <> 0;
end;

function ReadWebPPixels(data: pointer; size: PtrUInt; pixels: pointer; width, height: integer): boolean;
begin
  Result := DecodeRGBA(data, size, pixels, PtrUInt(width) * height * 4, width * 4) <> nil;
end;

procedure SaveWebP(const fileName: string; width, height: integer; color, alpha: TRowSource; quality: integer; lossless: boolean);
var
  pixels: array of byte;
  source, opacity, target: PByte;
  data: pointer;
  size: PtrUInt;
  x, y, step: integer;
  f: TFileStream;
begin
  if not WebPAvailable then raise Exception.Create('WebP: ' + WebPLibraryName + ' not found');
  if (width > WEBP_MAX_SIDE) or (height > WEBP_MAX_SIDE) then
    raise Exception.CreateFmt('WebP: the sides cannot be longer than %d pixels', [WEBP_MAX_SIDE]);
  if Assigned(alpha) then step := 4 else step := 3;
  SetLength(pixels, PtrInt(width) * height * step);
  for y := 0 to height - 1 do begin
    source := color(y);
    target := @pixels[PtrInt(y) * width * step];
    if step = 3 then Move(source^, target^, width * 3)
    else begin
      opacity := alpha(y);
      for x := 0 to width - 1 do begin
        target[0] := source[0];
        target[1] := source[1];
        target[2] := source[2];
        target[3] := opacity[x];
        inc(source, 3);
        inc(target, 4);
      end;
    end;
  end;
  data := nil;
  if lossless and (step = 4) then size := EncodeLosslessBGRA(@pixels[0], width, height, width * 4, data)
  else if lossless then size := EncodeLosslessBGR(@pixels[0], width, height, width * 3, data)
  else if step = 4 then size := EncodeBGRA(@pixels[0], width, height, width * 4, quality, data)
  else size := EncodeBGR(@pixels[0], width, height, width * 3, quality, data);
  if (size = 0) or (data = nil) then raise Exception.Create('WebP: the picture could not be compressed');
  try
    f := TFileStream.Create(fileName, fmCreate);
    try
      f.WriteBuffer(data^, size);
    finally
      f.Free;
    end;
  finally
    FreeData(data);
  end;
end;

end.
