{ lib, buildDotnetModule, fetchFromGitHub, dotnet-sdk_11, dotnet-runtime_11 }:

buildDotnetModule {
  pname = "thediscdb-scan";
  version = "0-unstable-2026-12-05";

  src = fetchFromGitHub {
    owner = "TheDiscDb";
    repo = "web";
    rev = "ac1a1d83325ac1000a51c967e2bd404f2b3be9f7";
    sha256 = "0fjcw6j1fsa20y8qlf45dy5hnqpck7i4fnyng7gamn4yq6pr9d63";
  };

  projectFile = "code/TheDiscDb.DiscScan.Cli/TheDiscDb.DiscScan.Cli.csproj";
  testProjectFile = "code/TheDiscDb.DiscScan.Cli.Tests/TheDiscDb.DiscScan.Cli.Tests.csproj";
  nugetDeps = ./deps.json;
  dotnet-sdk = dotnet-sdk_11;
  dotnet-runtime = dotnet-runtime_11;
  executables = [ "thediscdb-scan" ];
  doCheck = true;
  # Upstream uses the Microsoft.Testing.Platform executable runner. Nixpkgs'
  # default dotnet test hook passes legacy VSTest arguments instead.
  checkPhase = ''
    runHook preCheck
    for assembly in code/TheDiscDb.DiscScan.Cli.Tests/bin/Release/net11.0/*/TheDiscDb.DiscScan.Cli.Tests.dll; do
      dotnet "$assembly"
    done
    runHook postCheck
  '';

  meta = {
    description = "Generate TheDiscDB optical disc manifests from mounted discs";
    homepage = "https://github.com/TheDiscDb/web/tree/main/code/TheDiscDb.DiscScan.Cli";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux;
    mainProgram = "thediscdb-scan";
  };
}
