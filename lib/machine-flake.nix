{ lib }:

{ repo, settings }:

let
  escapePath = path: lib.concatMapStringsSep "/" lib.escapeURL (lib.splitString "/" path);
  repoUrl = "git+file://${escapePath repo}";
  nixpkgsBranch = if settings.nixpkgsBranch != null then settings.nixpkgsBranch
    else if lib.hasSuffix "-darwin" settings.system then "nixpkgs-${settings.release}"
    else "nixos-${settings.release}";
  nixpkgsUrl = "github:NixOS/nixpkgs/${nixpkgsBranch}";
  homeManagerUrl = "github:nix-community/home-manager/release-${settings.release}";
in
''
  # Managed by nix-devbox setup. Edit settings.nix instead.
  {
    description = "Machine-local nix-devbox configuration";

    inputs = {
      nixpkgs.url = ${lib.strings.escapeNixString nixpkgsUrl};
      nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
      home-manager = {
        url = ${lib.strings.escapeNixString homeManagerUrl};
        inputs.nixpkgs.follows = "nixpkgs";
      };
      devbox = {
        url = ${lib.strings.escapeNixString repoUrl};
        inputs.nixpkgs.follows = "nixpkgs";
        inputs.nixpkgs-unstable.follows = "nixpkgs-unstable";
        inputs.home-manager.follows = "home-manager";
      };
    };

    outputs = { devbox, home-manager, ... }:
      let
        settings = devbox.lib.resolveSettings (import ./settings.nix);
      in
      { devboxSettings = settings; } // (if settings.platform == "wsl" then {
        nixosConfigurations.default = devbox.lib.mkNixos settings;
      } else {
        homeConfigurations.default = devbox.lib.mkHome settings;
        packages.''${settings.system}.home-manager = home-manager.packages.''${settings.system}.home-manager;
      });
  }
''
