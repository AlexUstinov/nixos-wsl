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
      settings = import ./settings.nix;
      inherit (settings) system hostname username;
      lib = nixpkgs.lib;
      allowedUnfree = [
        "antigravity-cli"
        "claude-code"
        "github-copilot-cli"
      ];
      allowUnfreePredicate = package: builtins.elem (lib.getName package) allowedUnfree;
      pkgs = import nixpkgs {
        inherit system;
        config = { inherit allowUnfreePredicate; };
      };
      mkNixos = hostSettings: lib.nixosSystem {
        system = hostSettings.system;
        specialArgs.settings = hostSettings;
        modules = [
          nixos-wsl.nixosModules.default
          ./configuration.nix
        ];
      };
      mkHome = homeSettings: home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs.settings = homeSettings;
        modules = [ ./home.nix ];
      };
    in
    assert builtins.elem settings.loginShell [ "bash" "zsh" ];
    assert builtins.elem settings.dockerBackend [ "local" "desktop" ];
    {
      nixosConfigurations.${hostname} = mkNixos settings;

      homeConfigurations."${username}@${hostname}" = mkHome settings;

      packages.${system}.home-manager = home-manager.packages.${system}.home-manager;
      checks.${system}.configuration = import ./tests/configuration.nix {
        inherit lib pkgs settings mkNixos mkHome;
      };
    };
}
