# 1080 x 2400. Each rectangle is [ left top width height ] in pixels.
let
  tile = kind: text: x: y: bg: {
    inherit kind text bg;
    bounds = [ x y 449 300 ];
    radius = 65;
    size = 44;
    fg = "102422";
  };
in {
  background = "0D201F";
  widgets = [
    { kind = "battery"; bounds = [ 60 80 960 80 ]; fg = "A5D5C2"; }
    { kind = "text"; text = "ORIOLE   /   NIXOS"; bounds = [ 60 245 960 80 ]; fg = "F6C98A"; }
    { kind = "clock"; bounds = [ 60 350 960 160 ]; size = 108; }
    { kind = "date"; bounds = [ 60 520 960 80 ]; size = 38; fg = "BBDACB"; }
    (tile "sketch" "Sketch" 70 770 "FBC794")
    (tile "watch" "Stopwatch" 561 770 "B9D8FB")
    (tile "wifi" "Wi-Fi" 70 1110 "A6E7C6")
    (tile "batteryApp" "Battery" 561 1110 "E0CDF9")
    (tile "system" "System" 70 1450 "ACCAD1")
    (tile "power" "Power" 561 1450 "F8AFA1")
    { kind = "lock"; text = "Lock now"; bounds = [ 70 1820 940 160 ]; bg = "23423D"; radius = 80; size = 38; }
    { kind = "slot"; bounds = [ 60 2090 960 88 ]; fg = "BDEAD8"; }
    { kind = "storage"; bounds = [ 60 2190 960 88 ]; fg = "BDEAD8"; }
  ];
}
