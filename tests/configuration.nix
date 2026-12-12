{ lib, pkgs, settings, mkNixos, mkHome }:

let
  local = (mkNixos (settings // {
    dockerBackend = "local";
    dockerGroupAccess = true;
    loginShell = "bash";
  })).config;
  restricted = (mkNixos (settings // {
    dockerBackend = "local";
    dockerGroupAccess = false;
  })).config;
  desktop = (mkNixos (settings // {
    dockerBackend = "desktop";
    dockerGroupAccess = false;
  })).config;
  zsh = (mkNixos (settings // { loginShell = "zsh"; })).config;
  home = (mkHome (settings // {
    agents = {
      claudeCode = true;
      copilotCli = true;
      antigravityCli = true;
    };
  })).config;
  withoutAgents = (mkHome (settings // {
    agents = {
      claudeCode = false;
      copilotCli = false;
      antigravityCli = false;
    };
  })).config;
  packageNames = config: map lib.getName config.home.packages;
  agents = [ "claude-code" "github-copilot-cli" "antigravity-cli" ];
in
assert local.wsl.enable && local.wsl.ssh-agent.enable;
assert local.wsl.defaultUser == settings.username;
assert local.users.users.${settings.username}.home == settings.homeDirectory;
assert local.virtualisation.docker.enable && !local.wsl.docker-desktop.enable;
assert builtins.elem "docker" local.users.users.${settings.username}.extraGroups;
assert !(builtins.elem "docker" restricted.users.users.${settings.username}.extraGroups);
assert desktop.wsl.docker-desktop.enable && !desktop.virtualisation.docker.enable;
assert builtins.elem settings.username desktop.users.groups.docker.members;
assert local.users.users.${settings.username}.shell == pkgs.bashInteractive;
assert zsh.users.users.${settings.username}.shell == pkgs.zsh;
assert home.programs.bash.enable && home.programs.zsh.enable;
assert lib.all (name: builtins.elem name (packageNames home)) agents;
assert lib.all (name: !(builtins.elem name (packageNames withoutAgents))) agents;
pkgs.runCommand "devbox-configuration-check" { } "touch $out"
