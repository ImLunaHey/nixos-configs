{
  description = "Luna's Nix configurations (NixOS servers + macOS/nix-darwin)";
  inputs = {
    terranix = {
      url = "github:terranix/terranix/2.9.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    fleet-monitor = {
      url = "github:ImLunaHey/fleet-monitor/90c4dca75ae9877558b2a626fff932c9a0b46acb";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # NixOS servers track nixos-unstable.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Update Home Assistant independently of the fleet-wide system pin.
    nixpkgs-home-assistant.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Toolchain for T3 Code and its coding providers.
    nixpkgs-t3code.url = "github:NixOS/nixpkgs/a349d4b3ce421fa2a68b233bf13609665ebf0884";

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
  };

  outputs = inputs@{ self, nixpkgs, nixpkgs-t3code, nixpkgs-darwin, sops-nix, disko, nix-darwin, home-manager, cache-domains, ... }: {
    packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-darwin" ] (system:
      let pkgs = nixpkgs.legacyPackages.${system};
          provisioning = import ./infrastructure/provisioning { inherit pkgs; terranix = inputs.terranix; };
      in provisioning.packages // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
        shelfrip = pkgs.callPackage ./packages/shelfrip { };
        thediscdb-scan = pkgs.callPackage ./packages/thediscdb-scan {
          inherit (inputs.nixpkgs-discscan.legacyPackages.${system}) dotnet-sdk_11 dotnet-runtime_11;
        };
      });

    apps = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-darwin" ] (system:
      (import ./infrastructure/provisioning {
        pkgs = nixpkgs.legacyPackages.${system};
        terranix = inputs.terranix;
      }).apps);

    checks.x86_64-linux.infrastructure = import ./tests/infrastructure.nix {
      inherit self;
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    };

    nixosModules = {
      default = ./profiles/base.nix;
      base = ./profiles/base.nix;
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
          # Use the per-core dashboard until the next published release includes it.
          { services.fleet-monitor.dashboardPackage = inputs.fleet-monitor.packages.x86_64-linux.dashboard-source; }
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

      lake = nixpkgs.lib.nixosSystem {
        specialArgs.homeAssistantPkgs = inputs.nixpkgs-home-assistant.legacyPackages.x86_64-linux;
        system = "x86_64-linux";
        specialArgs.t3codePkgs = nixpkgs-t3code.legacyPackages.x86_64-linux;
        specialArgs.thediscdbScan = self.packages.x86_64-linux.thediscdb-scan;
        modules = [
          inputs.fleet-monitor.nixosModules.default
          ./common.nix
          ./machines/lake
          sops-nix.nixosModules.sops
          disko.nixosModules.disko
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
