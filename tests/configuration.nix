{ lib, pkgs, pkgsUnstable, mkNixos, mkHome, resolveSettings, renderMachineFlake, initialSettings }:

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
  antigravityActivation = home.home.activation.antigravityNixSandboxGrants.data;
  packageNames = config: map lib.getName config.home.packages;
  agents = [ "claude-code" "github-copilot-cli" "antigravity-cli" ];
  unstableAgents = [
    pkgsUnstable.claude-code
    pkgsUnstable.github-copilot-cli
    pkgsUnstable.antigravity-cli
  ];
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
assert lib.all (pkg: builtins.elem pkg integratedHome.home.packages) unstableAgents;
assert !partial.agents.claudeCode && partial.agents.copilotCli && partial.agents.antigravityCli;
assert !invalid.success;
assert lib.hasInfix "git+file:///tmp/dev%20box" linuxFlake;
assert lib.hasInfix "nixos-26.11" linuxFlake;
assert lib.hasInfix "nixpkgs-unstable" linuxFlake;
assert lib.hasInfix ''inputs.nixpkgs-unstable.follows = "nixpkgs-unstable";'' linuxFlake;
assert lib.hasInfix "nixpkgs-26.11" macFlake;
assert lib.hasInfix "nixpkgs-26.05-darwin" customFlake;
assert withoutGit.programs.git.settings.user.useConfigOnly;
assert !(withoutGit.programs.git.settings.user ? name);
assert !(withoutGit.programs.git.settings.user ? email);
assert customConfig.xdg.configHome == "${settings.homeDirectory}/.custom-config";
assert customConfig.home.sessionVariables.XDG_CONFIG_HOME == customConfig.xdg.configHome;
assert lib.hasInfix ''configHome = "/home/example/.custom-config";'' initial;
assert lib.all (name: builtins.elem name (packageNames home)) agents;
assert lib.all (pkg: builtins.elem pkg home.home.packages) unstableAgents;
assert lib.all (name: !(builtins.elem name (packageNames withoutAgents))) agents;
assert !(withoutAgents.home.activation ? antigravityNixSandboxGrants);
assert integratedHome.home.activation ? antigravityNixSandboxGrants;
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

  test_layout_dir="$TMPDIR/direnv-layout"
  mkdir -p "$test_layout_dir/flake-inputs"
  ln -s /dev/null "$test_layout_dir/flake-profile-abc"
  printf 'cached flake env\n' > "$test_layout_dir/flake-profile-abc.rc"
  ln -s /dev/null "$test_layout_dir/flake-inputs/input1"
  ln -s /dev/null "$test_layout_dir/nix-profile-def"
  printf 'cached nix env\n' > "$test_layout_dir/nix-profile-def.rc"
  touch -h -d '2020-01-01T00:00:00Z' \
    "$test_layout_dir/flake-profile-abc" \
    "$test_layout_dir/flake-profile-abc.rc" \
    "$test_layout_dir/flake-inputs/input1" \
    "$test_layout_dir/nix-profile-def" \
    "$test_layout_dir/nix-profile-def.rc"
  old_mtime=$(stat -c %Y "$test_layout_dir/flake-profile-abc.rc")

  (
    log_status() { printf '%s\n' "$*"; }
    direnv_layout_dir() { printf '%s\n' "$test_layout_dir"; }
    source ${home.programs.direnv.nix-direnv.package}/share/nix-direnv/direnvrc
    _nix_refresh_gcroots
  )

  test "$(stat -c %Y "$test_layout_dir/flake-profile-abc.rc")" = "$old_mtime"
  test "$(stat -c %Y "$test_layout_dir/nix-profile-def.rc")" = "$old_mtime"
  test "$(stat -c %Y "$test_layout_dir/flake-profile-abc")" -gt "$old_mtime"
  test "$(stat -c %Y "$test_layout_dir/flake-inputs/input1")" -gt "$old_mtime"
  test "$(stat -c %Y "$test_layout_dir/nix-profile-def")" -gt "$old_mtime"

  empty_layout="$TMPDIR/direnv-empty"
  mkdir -p "$empty_layout"
  empty_out=$(
    log_status() { printf '%s\n' "$*"; }
    direnv_layout_dir() { printf '%s\n' "$empty_layout"; }
    source ${home.programs.direnv.nix-direnv.package}/share/nix-direnv/direnvrc
    _nix_refresh_gcroots
  )
  test -z "$empty_out"

  (
    export HOME="$TMPDIR/antigravity-home"
    cfg="$HOME/.gemini/config/config.json"
    mkdir -p "$HOME"
    DRY_RUN= bash -eu -o pipefail -c ${lib.escapeShellArg antigravityActivation}
    test ! -e "$cfg"
    bash -eu -o pipefail -c ${lib.escapeShellArg antigravityActivation}
    test "$(stat -c %a "$cfg")" = 600
    ${pkgs.jq}/bin/jq -e '
      .userSettings.globalPermissionGrants.allow == [
        "read_file(/nix/store)", "read_file(/run/current-system/sw)"
      ]
    ' "$cfg" >/dev/null
    printf '%s\n' '{"unrelated":true,"userSettings":{"globalPermissionGrants":{"allow":["read_file(/nix/store)","command(example)"],"deny":["read_file(/private)"]}}}' > "$cfg"
    bash -eu -o pipefail -c ${lib.escapeShellArg antigravityActivation}
    ${pkgs.jq}/bin/jq -e '
      .unrelated and .userSettings.globalPermissionGrants == {
        allow: ["command(example)", "read_file(/nix/store)", "read_file(/run/current-system/sw)"],
        deny: ["read_file(/private)"]
      }
    ' "$cfg" >/dev/null
    before=$(stat -c %i "$cfg")
    bash -eu -o pipefail -c ${lib.escapeShellArg antigravityActivation}
    test "$(stat -c %i "$cfg")" = "$before"
    printf '%s\n' '{invalid' > "$cfg"
    if bash -eu -o pipefail -c ${lib.escapeShellArg antigravityActivation} 2>/dev/null; then
      exit 1
    fi
    test "$(cat "$cfg")" = '{invalid'
    test -z "$(find "$(dirname "$cfg")" -name '.config.json.*' -print)"
  )

  touch "$out"
''
