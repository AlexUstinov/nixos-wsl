{ pkgs, settings, ... }:

{
  imports = [
    ./system/docker.nix
    ./system/wsl.nix
  ];

  system.stateVersion = settings.systemStateVersion;
  networking.hostName = settings.hostname;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  programs.nix-ld.enable = true;
  security.sudo.wheelNeedsPassword = true;

  programs.zsh.enable = settings.loginShell == "zsh";
  users.users.${settings.username} = {
    home = settings.homeDirectory;
    shell = if settings.loginShell == "zsh" then pkgs.zsh else pkgs.bashInteractive;
  };

  environment.systemPackages = with pkgs; [
    git
    wget
  ];
}
