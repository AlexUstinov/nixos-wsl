{ lib, pkgs, mkNixos, mkHome, resolveSettings, renderMachineFlake, initialSettings }:

let
  settings = {
    system = "x86_64-linux";
    platform = "wsl";
    hostname = "nixos";
    username = "example";
    homeDirectory = "/home/example";
    systemStateVersion = "26.11";
    homeStateVersion = "26.11";
    git = {
      name = "Example User";
      email = "user@example.invalid";
    };
  };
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
    platform = "home";
    agents = {
      claudeCode = true;
      copilotCli = true;
      antigravityCli = true;
    };
  })).config;
  integratedHome = local.home-manager.users.${settings.username};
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
  customConfig = (mkHome (settings // {
    platform = "home";
    configHome = "${settings.homeDirectory}/.custom-config";
  })).config;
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
  initial = initialSettings {
    inherit (settings) system platform username hostname homeDirectory;
    configHome = "${settings.homeDirectory}/.custom-config";
    systemStateVersion = "26.11";
    homeStateVersion = "26.11";
    gitName = "";
    gitEmail = "";
  };
in
assert local.wsl.enable && local.wsl.ssh-agent.enable;
assert local.nix.gc.automatic && local.nix.gc.dates == [ "weekly" ] && local.nix.gc.options == "--delete-older-than 14d";
assert local.nix.settings.auto-optimise-store;
assert local.wsl.defaultUser == settings.username;
assert local.users.users.${settings.username}.home == settings.homeDirectory;
assert restricted.security.sudo.wheelNeedsPassword;
assert lib.all (rule: !(builtins.elem "wheel" rule.groups)
  || lib.all (command: !(builtins.elem "NOPASSWD" command.options)) rule.commands)
  restricted.security.sudo.extraRules;
assert local.virtualisation.docker.enable && !local.wsl.docker-desktop.enable;
assert builtins.elem "docker" local.users.users.${settings.username}.extraGroups;
assert !(builtins.elem "docker" restricted.users.users.${settings.username}.extraGroups);
assert desktop.wsl.docker-desktop.enable && !desktop.virtualisation.docker.enable;
assert builtins.elem settings.username desktop.users.groups.docker.members;
assert local.users.users.${settings.username}.shell == pkgs.bashInteractive;
assert zsh.users.users.${settings.username}.shell == pkgs.zsh;
assert home.programs.bash.enable && home.programs.zsh.enable;
assert integratedHome.programs.direnv.enable && home.programs.direnv.enable;
assert integratedHome.programs.direnv.nix-direnv.enable && home.programs.direnv.nix-direnv.enable;
assert integratedHome.programs.direnv.enableBashIntegration && integratedHome.programs.direnv.enableZshIntegration;
assert local.home-manager.useGlobalPkgs && local.home-manager.useUserPackages;
assert !integratedHome.programs.home-manager.enable && home.programs.home-manager.enable;
assert integratedHome.home.stateVersion == settings.homeStateVersion;
assert integratedHome.home.homeDirectory == home.home.homeDirectory;
assert integratedHome.programs.git.settings == home.programs.git.settings;
assert builtins.elem "git-lfs" (packageNames integratedHome);
assert builtins.elem "git-lfs" (packageNames home);
assert integratedHome.programs.zsh.oh-my-zsh == home.programs.zsh.oh-my-zsh;
assert lib.all (name: builtins.elem name (packageNames integratedHome)) agents;
assert !partial.agents.claudeCode && partial.agents.copilotCli && partial.agents.antigravityCli;
assert !invalid.success;
assert lib.hasInfix "git+file:///tmp/dev%20box" linuxFlake;
assert lib.hasInfix "nixos-26.11" linuxFlake;
assert lib.hasInfix "nixpkgs-26.11" macFlake;
assert lib.hasInfix "nixpkgs-26.05-darwin" customFlake;
assert withoutGit.programs.git.settings.user.useConfigOnly;
assert !(withoutGit.programs.git.settings.user ? name);
assert !(withoutGit.programs.git.settings.user ? email);
assert customConfig.xdg.configHome == "${settings.homeDirectory}/.custom-config";
assert customConfig.home.sessionVariables.XDG_CONFIG_HOME == customConfig.xdg.configHome;
assert lib.hasInfix ''configHome = "/home/example/.custom-config";'' initial;
assert lib.all (name: builtins.elem name (packageNames home)) agents;
assert lib.all (name: !(builtins.elem name (packageNames withoutAgents))) agents;
pkgs.runCommand "devbox-configuration-check" { nativeBuildInputs = [ pkgs.git pkgs.git-lfs ]; } ''
  export HOME="$TMPDIR"
  export GIT_CONFIG_GLOBAL=${home.home.activationPackage}/home-files/.config/git/config

  test "$(git config --global user.name)" = ${lib.escapeShellArg settings.git.name}
  test "$(git config --global user.email)" = ${lib.escapeShellArg settings.git.email}

  git init -q project
  test "$(git config --global filter.lfs.required)" = true
  git -C project lfs track '*.bin'
  printf 'LFS fixture\n' > project/test.bin
  git -C project add .gitattributes test.bin
  test -x project/.git/hooks/pre-push
  git -C project show :test.bin | grep -q '^version https://git-lfs.github.com/spec/v1$'
  git -C project config --local user.name "Project Author"
  git -C project config --local user.email "project@example.invalid"
  test "$(git -C project config user.name)" = "Project Author"
  test "$(git -C project config user.email)" = "project@example.invalid"
  git -C project commit -qm fixture
  git clone -q project cloned
  test -x cloned/.git/hooks/pre-push
  test "$(cat cloned/test.bin)" = "LFS fixture"
  export GIT_AUTHOR_NAME="Shell Author" GIT_AUTHOR_EMAIL="shell@example.invalid"
  case "$(git -C project var GIT_AUTHOR_IDENT)" in
    "Shell Author <shell@example.invalid> "*) ;;
    *) exit 1 ;;
  esac
  mkdir -p "$HOME/.custom-config/git"
  cp ${customConfig.home.activationPackage}/home-files/.custom-config/git/config "$HOME/.custom-config/git/config"
  unset GIT_CONFIG_GLOBAL
  export XDG_CONFIG_HOME="$HOME/.custom-config"
  test "$(git config --global user.name)" = ${lib.escapeShellArg settings.git.name}
  test "$(git config --global user.useConfigOnly)" = true

  touch "$out"
''
