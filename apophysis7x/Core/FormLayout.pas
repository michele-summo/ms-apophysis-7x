{
  Small corrections to the layout of the windows, which was drawn for the borders of an old Windows.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit FormLayout;

{$mode delphi}{$H+}

interface

uses
  Classes, Controls, Forms;

const
  // around the pictures, dark whatever the theme (also in the form files, as 3025447)
  PICTURE_BACK = $2E2A27;

// in the group boxes, what is bound to the right side goes back inside when the borders are thicker
procedure KeepInside(form: TCustomForm);

implementation

uses
  Math, StdCtrls;

const
  MARGIN = 6;

procedure KeepInside(form: TCustomForm);
var
  i, k, excess: integer;
  box: TGroupBox;
  c: TControl;
begin
  for i := 0 to form.ComponentCount - 1 do begin
    if not (form.Components[i] is TGroupBox) then continue;
    box := TGroupBox(form.Components[i]);
    box.HandleNeeded;
    excess := 0;
    for k := 0 to box.ControlCount - 1 do
      if akRight in box.Controls[k].Anchors then
        excess := Max(excess, box.Controls[k].Left + box.Controls[k].Width + MARGIN - box.ClientWidth);
    if (excess <= 0) or (excess > 40) then continue;
    for k := 0 to box.ControlCount - 1 do begin
      c := box.Controls[k];
      if not (akRight in c.Anchors) then continue;
      if akLeft in c.Anchors then c.Width := c.Width - excess
      else c.Left := c.Left - excess;
    end;
  end;
end;

end.
