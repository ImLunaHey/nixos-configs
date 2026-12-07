{ lib, stdenvNoCC, fetchFromGitHub, python3, nodejs, makeWrapper }:

stdenvNoCC.mkDerivation {
  pname = "shelfrip";
  version = "1.2.0-unstable-2026-12-07";

  src = fetchFromGitHub {
    owner = "Shelfrip";
    repo = "ShelfRip";
    rev = "473fabde10fa9ce32058a9d0a36abe48badb2a20";
    sha256 = "0g0jsv9amzwqpi1lrbj0zylp6s1gia3z3f5l908n05y7vnriiabq";
  };

  nativeBuildInputs = [ python3 makeWrapper ];
  nativeCheckInputs = [ nodejs ];
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    export HOME=$(mktemp -d)
    python tests/run_all.py
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    python build_linux.py dist
    mkdir -p "$out/lib" "$out/bin"
    tar -xzf dist/Shelfrip-*-linux.tar.gz -C "$out/lib"
    makeWrapper ${python3}/bin/python "$out/bin/shelfrip" \
      --add-flags "$out/lib/shelfrip/app.py" \
      --set PYTHONDONTWRITEBYTECODE 1
    runHook postInstall
  '';

  meta = {
    description = "Disc ripping and media library management";
    homepage = "https://github.com/Shelfrip/ShelfRip";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "shelfrip";
  };
}
