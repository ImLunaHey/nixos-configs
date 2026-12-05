{
  description = "Luna's Nix configurations (NixOS servers + macOS/nix-darwin)";
  inputs = {
    fleet-monitor = {
      url = "github:ImLunaHey/fleet-monitor/v0.5.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # NixOS servers track nixos-unstable.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Toolchain for T3 Code and its coding providers.
    nixpkgs-t3code.url = "github:NixOS/nixpkgs/f4a03c008967841f2a0b3cb7c436fc6fc31671f6";

    # TheDiscDB requires stable .NET 11; the host pin still supplies its RC.
    nixpkgs-discscan.url = "github:NixOS/nixpkgs/c555305170f8bdcc9d420912c04cdf3d6d61d08c";

    # macOS tracks nixpkgs-unstable, which is what nix-darwin's master branch
    # requires (their release numbers must match). Kept separate so the servers'
    # channel is unaffected.
    nixpkgs-darwin.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-minecraft = {
      url = "github:Infinidoge/nix-minecraft";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    cache-domains = {
      url = "github:uklans/cache-domains";
      flake = false;
    };

    # Pulsar dogfood advances independently so Nova, Gilbert, and Void are never
    # changed merely to update the control-plane host.
    anvil-dogfood = {
      url = "git+http://100.117.220.119:3001/git/luna/anvil?ref=main";
      inputs.nixpkgs.follows = "nixpkgs-darwin";
    };

    # Lake runs Anvil on NixOS while Pulsar keeps its independent Darwin input.
    anvil-lake = {
      url = "git+ssh://git@100.94.132.48:2222/luna/anvil.git?ref=main";
    };
  };

  outputs = inputs@{ self, nixpkgs, nixpkgs-t3code, nixpkgs-darwin, sops-nix, nix-minecraft, disko, nix-darwin, home-manager, anvil-dogfood, anvil-lake, cache-domains, ... }: {
    packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-darwin" ] (system:
      let pkgs = nixpkgs.legacyPackages.${system};
      in {
        board = pkgs.callPackage ./packages/board { };
        board-t3-bridge = pkgs.callPackage ./packages/board-bridge { };
      } // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
        shelfrip = pkgs.callPackage ./packages/shelfrip { };
        thediscdb-scan = pkgs.callPackage ./packages/thediscdb-scan {
          inherit (inputs.nixpkgs-discscan.legacyPackages.${system}) dotnet-sdk_11 dotnet-runtime_11;
        };
      });

    nixosModules = {
      default = ./profiles/base.nix;
      base = ./profiles/base.nix;
      board = ./modules/board.nix;
    };

    templates.default = {
      path = ./templates/default;
      description = "A reusable NixOS server configuration";
    };

    nixosConfigurations = {
      tower = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs.t3codePkgs = nixpkgs-t3code.legacyPackages.x86_64-linux;
        modules = [
          inputs.fleet-monitor.nixosModules.default ./profiles/base.nix ./machines/tower
        ];
      };

      nova = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit cache-domains; };
        modules = [
          inputs.fleet-monitor.nixosModules.default
          ./common.nix
          ./machines/nova
          sops-nix.nixosModules.sops
        ];
      };

      gilbert = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          inputs.fleet-monitor.nixosModules.default
          ./common.nix
          ./machines/gilbert
          sops-nix.nixosModules.sops
          nix-minecraft.nixosModules.minecraft-servers
        ];
      };

      void = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          inputs.fleet-monitor.nixosModules.default
          ./common.nix
          ./machines/void
          sops-nix.nixosModules.sops
          disko.nixosModules.disko
        ];
      };

      lake = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs.t3codePkgs = nixpkgs-t3code.legacyPackages.x86_64-linux;
        specialArgs.thediscdbScan = self.packages.x86_64-linux.thediscdb-scan;
        modules = [
          inputs.fleet-monitor.nixosModules.default
          ./common.nix
          ./machines/lake
          sops-nix.nixosModules.sops
          disko.nixosModules.disko
          anvil-lake.nixosModules.default
        ];
      };
    };

    # macOS hosts, managed with nix-darwin + home-manager.
    # Rebuild with: darwin-rebuild switch --flake .#pulsar
    darwinConfigurations = {
      # Mac mini
      pulsar = nix-darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        modules = [
          inputs.fleet-monitor.darwinModules.default
          ./darwin/common.nix
          ./darwin/pulsar
          home-manager.darwinModules.home-manager
          anvil-dogfood.darwinModules.default
        ];
      };

      # MacBook Pro (not yet adopted — see darwin/README.md)
      comet = nix-darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        modules = [
          inputs.fleet-monitor.darwinModules.default
          ./darwin/common.nix
          ./darwin/comet
          home-manager.darwinModules.home-manager
        ];
      };
    };
  };
}
