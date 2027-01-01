{
  Xaos between the groups of transforms (the same A-H of the color reactions): how likely it is that a transform of
  one group is followed by one of another. It multiplies the xaos between the single transforms, that stays as it is.

  All the weights are 1 at the beginning, and then nothing changes and nothing is written in the files.
}
unit GroupXaos;

interface

uses
  ColorReactions;

type
  TGroupXaos = record
    Weights: array[0..MAX_GROUPS - 1, 0..MAX_GROUPS - 1] of double;   // [from, to]
    // A-B:0/B-A:2.5   without those that are 1, and without spaces: the undo file separates the words with them
    function AsText: string;
    function FromText(const text: string): boolean;                    // unchanged if the text is not valid
  end;

function DefaultGroupXaos: TGroupXaos;

implementation

uses
  SysUtils;

function DefaultGroupXaos: TGroupXaos;
var
  i, j: integer;
begin
  for i := 0 to MAX_GROUPS - 1 do
    for j := 0 to MAX_GROUPS - 1 do Result.Weights[i, j] := 1;
end;

function Neutral: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
end;

function TGroupXaos.AsText: string;
var
  i, j: integer;
begin
  Result := '';
  for i := 0 to MAX_GROUPS - 1 do
    for j := 0 to MAX_GROUPS - 1 do begin
      if Weights[i, j] = 1 then continue;
      if Result <> '' then Result := Result + '/';
      Result := Result + GroupName(i) + '-' + GroupName(j) + ':' + FloatToStr(Weights[i, j], Neutral);
    end;
end;

function TGroupXaos.FromText(const text: string): boolean;
var
  new: TGroupXaos;
  rest, entry: string;
  p, i, j: integer;
  v: double;
begin
  Result := false;
  new := DefaultGroupXaos;
  rest := Trim(text);
  while rest <> '' do begin
    p := Pos('/', rest);
    if p = 0 then p := Length(rest) + 1;
    entry := Copy(rest, 1, p - 1);
    Delete(rest, 1, p);
    if (Length(entry) < 5) or (entry[2] <> '-') or (entry[4] <> ':') then exit;
    i := GroupFromName(entry[1]);
    j := GroupFromName(entry[3]);
    if (i < 0) or (j < 0) or not TryStrToFloat(Copy(entry, 5, 40), v, Neutral) then exit;
    if not (v >= 0) or (v > 1e9) then exit;
    new.Weights[i, j] := v;
  end;
  self := new;
  Result := true;
end;

end.
