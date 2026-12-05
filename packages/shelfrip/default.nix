{ lib, stdenvNoCC, fetchFromGitHub, python3, nodejs, makeWrapper }:

stdenvNoCC.mkDerivation {
  pname = "shelfrip";
  version = "1.2.0-unstable-2026-12-05";

  src = fetchFromGitHub {
    owner = "Shelfrip";
    repo = "ShelfRip";
    rev = "c5f9c23d04a13c1d4071fc244564452fd6666fb9";
    sha256 = "0477sx5w9svgpnr5qdlhc2sc4kaak8l1s7mkgs3wq3mmwddk0ib3";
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
