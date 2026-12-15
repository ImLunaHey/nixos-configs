# Only digits and erase accept input here. PINs never belong in this file.
let
  keys = [ "1" "2" "3" "4" "5" "6" "7" "8" "9" null "0" "erase" ];
  key = i:
    let
      value = builtins.elemAt keys i;
      row = builtins.div i 3;
      column = i - row * 3;
    in if value == null then [] else [ {
      kind = value;
      bounds = [ (135 + column * 280) (1050 + row * 285) 250 250 ];
      radius = 125;
      size = if value == "erase" then 38 else 64;
      bg = if value == "erase" then "432D38" else "223D40";
      fg = if value == "erase" then "FFC6B4" else "D5F7E9";
    } ];
in {
  background = "0A191D";
  widgets = [
    { kind = "battery"; bounds = [ 60 80 960 80 ]; fg = "A5D5C2"; }
    { kind = "clock"; bounds = [ 60 245 960 160 ]; size = 108; }
    { kind = "date"; bounds = [ 60 425 960 80 ]; size = 38; fg = "BBDACB"; }
    { kind = "prompt"; bounds = [ 40 670 1000 100 ]; size = 38; fg = "FBC794"; }
    { kind = "dots"; bounds = [ 120 795 840 105 ]; fg = "B8ECD4"; }
  ] ++ builtins.concatLists (builtins.genList key (builtins.length keys));
}
