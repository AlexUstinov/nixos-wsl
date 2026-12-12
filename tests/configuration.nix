{ lib, pkgs, settings, mkNixos, mkHome, resolveSettings, renderMachineFlake }:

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
  withoutGit = (mkHome (settings // { git = { }; })).config;
  partial = resolveSettings (settings // { agents.claudeCode = false; });
  invalid = builtins.tryEval (builtins.deepSeq (resolveSettings (settings // { unknownOption = true; })) true);
  linuxFlake = renderMachineFlake { repo = "/tmp/dev box"; settings = resolveSettings settings; };
  macFlake = renderMachineFlake {
    repo = "/tmp/devbox";
    settings = resolveSettings (settings // { system = "aarch64-darwin"; platform = "home"; });
  };
  customFlake = renderMachineFlake {
    repo = "/tmp/devbox";
    settings = resolveSettings (settings // { release = "26.05"; nixpkgsBranch = "nixpkgs-26.05-darwin"; });
  };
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
assert !partial.agents.claudeCode && partial.agents.copilotCli && partial.agents.antigravityCli;
assert !invalid.success;
assert lib.hasInfix "git+file:///tmp/dev%20box" linuxFlake;
assert lib.hasInfix "nixos-26.11" linuxFlake;
assert lib.hasInfix "nixpkgs-26.11" macFlake;
assert lib.hasInfix "nixpkgs-26.05-darwin" customFlake;
assert withoutGit.programs.git.settings.user.useConfigOnly;
assert !(withoutGit.programs.git.settings.user ? name);
assert !(withoutGit.programs.git.settings.user ? email);
assert lib.all (name: builtins.elem name (packageNames home)) agents;
assert lib.all (name: !(builtins.elem name (packageNames withoutAgents))) agents;
pkgs.runCommand "devbox-configuration-check" { nativeBuildInputs = [ pkgs.git ]; } ''
  export HOME="$TMPDIR"
  export GIT_CONFIG_GLOBAL=${home.home.activationPackage}/home-files/.config/git/config

  test "$(git config --global user.name)" = ${lib.escapeShellArg settings.git.name}
  test "$(git config --global user.email)" = ${lib.escapeShellArg settings.git.email}

  git init -q project
  git -C project config --local user.name "Project Author"
  git -C project config --local user.email "project@example.invalid"
  test "$(git -C project config user.name)" = "Project Author"
  test "$(git -C project config user.email)" = "project@example.invalid"

  touch "$out"
''
