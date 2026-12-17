{
  description = "NixOS-WSL and cross-platform Home Manager dev box";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    nixos-wsl = {
      url = "github:nix-community/nixos-wsl";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, nixpkgs-unstable, nixos-wsl, home-manager, ... }:
    let
      lib = nixpkgs.lib;
      allowedUnfree = [
        "antigravity-cli"
        "claude-code"
        "github-copilot-cli"
      ];
      allowUnfreePredicate = package: builtins.elem (lib.getName package) allowedUnfree;
      mkPkgs = input: system: import input {
        inherit system;
        config = { inherit allowUnfreePredicate; };
      };
      resolveSettings = overrides:
        (lib.evalModules {
          modules = [
            ./lib/settings.nix
            { config = overrides; }
          ];
        }).config;
      renderMachineFlake = import ./lib/machine-flake.nix { inherit lib; };
      initialSettings = import ./lib/initial-settings.nix { inherit lib; };
      mkNixos = overrides:
        let
          hostSettings = resolveSettings overrides;
          pkgsUnstable = mkPkgs nixpkgs-unstable hostSettings.system;
        in
        assert lib.assertMsg (hostSettings.systemStateVersion != null)
          "Set systemStateVersion in your machine-local settings before building NixOS.";
        assert lib.assertMsg (hostSettings.homeStateVersion != null)
          "Set homeStateVersion in your machine-local settings before building NixOS.";
        lib.nixosSystem {
          system = hostSettings.system;
          specialArgs.settings = hostSettings;
          modules = [
            nixos-wsl.nixosModules.default
            home-manager.nixosModules.home-manager
            {
              nixpkgs.config = { inherit allowUnfreePredicate; };
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = {
                  settings = hostSettings;
                  inherit pkgsUnstable;
                };
                users.${hostSettings.username} = import ./home.nix;
              };
            }
            ./configuration.nix
          ];
        };
      mkHome = overrides:
        let
          homeSettings = resolveSettings overrides;
          pkgsUnstable = mkPkgs nixpkgs-unstable homeSettings.system;
        in
        assert lib.assertMsg (homeSettings.homeStateVersion != null)
          "Set homeStateVersion in your machine-local settings before building Home Manager.";
        home-manager.lib.homeManagerConfiguration {
          pkgs = mkPkgs nixpkgs homeSettings.system;
          extraSpecialArgs = {
            settings = homeSettings;
            inherit pkgsUnstable;
          };
          modules = [ ./home.nix ];
        };
    in
    {
      lib = {
        inherit mkNixos mkHome resolveSettings renderMachineFlake initialSettings;
      };
      checks.x86_64-linux.configuration = import ./tests/configuration.nix {
        inherit lib mkNixos mkHome resolveSettings renderMachineFlake initialSettings;
        pkgs = mkPkgs nixpkgs "x86_64-linux";
        pkgsUnstable = mkPkgs nixpkgs-unstable "x86_64-linux";
      };
    };
}
