{ config, lib, ... }:

let
  inherit (lib) mkOption types;
  nonEmpty = types.addCheck types.str (value: value != "");
  optionalString = types.nullOr nonEmpty;
  stateVersion = types.nullOr (types.strMatching "[0-9][0-9]\\.[0-9][0-9]");
in
{
  options = {
    system = mkOption { type = nonEmpty; };
    username = mkOption { type = nonEmpty; };
    hostname = mkOption { type = nonEmpty; };
    homeDirectory = mkOption { type = nonEmpty; };
    configHome = mkOption {
      type = types.addCheck nonEmpty (value: lib.hasPrefix "/" value);
      default = "${config.homeDirectory}/.config";
    };
    platform = mkOption {
      type = types.enum [ "wsl" "home" ];
      default = "wsl";
    };
    release = mkOption {
      type = types.strMatching "[0-9][0-9]\\.[0-9][0-9]";
      default = "26.11";
    };
    nixpkgsBranch = mkOption {
      type = types.nullOr (types.strMatching "[A-Za-z0-9._-]+");
      default = null;
    };
    systemStateVersion = mkOption {
      type = stateVersion;
      default = null;
    };
    homeStateVersion = mkOption {
      type = stateVersion;
      default = null;
    };
    loginShell = mkOption {
      type = types.enum [ "bash" "zsh" ];
      default = "bash";
    };
    dockerBackend = mkOption {
      type = types.enum [ "local" "desktop" ];
      default = "local";
    };
    dockerGroupAccess = mkOption {
      type = types.bool;
      default = true;
    };
    agents = {
      claudeCode = mkOption {
        type = types.bool;
        default = builtins.elem config.system [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
      };
      copilotCli = mkOption {
        type = types.bool;
        default = builtins.elem config.system [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
      };
      antigravityCli = mkOption {
        type = types.bool;
        default = builtins.elem config.system [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
      };
    };
    git = {
      name = mkOption {
        type = optionalString;
        default = null;
      };
      email = mkOption {
        type = optionalString;
        default = null;
      };
    };
  };
}
