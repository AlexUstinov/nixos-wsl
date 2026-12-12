{
  description = "NixOS-WSL and standalone Home Manager dev box";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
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
    { nixpkgs, nixos-wsl, home-manager, ... }:
    let
      settings = import ./tests/settings.nix;
      inherit (settings) system;
      lib = nixpkgs.lib;
      allowedUnfree = [
        "antigravity-cli"
        "claude-code"
        "github-copilot-cli"
      ];
      allowUnfreePredicate = package: builtins.elem (lib.getName package) allowedUnfree;
      mkPkgs = system: import nixpkgs {
        inherit system;
        config = { inherit allowUnfreePredicate; };
      };
      pkgs = mkPkgs system;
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
        let hostSettings = resolveSettings overrides;
        in
        assert lib.assertMsg (hostSettings.systemStateVersion != null)
          "Set systemStateVersion in your machine-local settings before building NixOS.";
        lib.nixosSystem {
          system = hostSettings.system;
          specialArgs.settings = hostSettings;
          modules = [
            nixos-wsl.nixosModules.default
            ./configuration.nix
          ];
        };
      mkHome = overrides:
        let homeSettings = resolveSettings overrides;
        in
        assert lib.assertMsg (homeSettings.homeStateVersion != null)
          "Set homeStateVersion in your machine-local settings before building Home Manager.";
        home-manager.lib.homeManagerConfiguration {
          pkgs = mkPkgs homeSettings.system;
          extraSpecialArgs.settings = homeSettings;
          modules = [ ./home.nix ];
        };
    in
    {
      lib = {
        inherit mkNixos mkHome resolveSettings renderMachineFlake initialSettings;
      };
      packages.${system}.home-manager = home-manager.packages.${system}.home-manager;
      checks.${system}.configuration = import ./tests/configuration.nix {
        inherit lib pkgs settings mkNixos mkHome resolveSettings renderMachineFlake;
      };
    };
}
