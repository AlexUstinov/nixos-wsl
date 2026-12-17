{ lib, pkgs, pkgsUnstable, settings, ... }:

{
  imports = [
    ./user/bash.nix
    ./user/git.nix
    ./user/zsh.nix
  ];

  home.username = settings.username;
  home.homeDirectory = settings.homeDirectory;
  home.stateVersion = settings.homeStateVersion;
  xdg.configHome = settings.configHome;
  home.sessionVariables.XDG_CONFIG_HOME = settings.configHome;

  home.packages =
    (with pkgs; [
      bzip2
      curl
      fd
      gnupg
      htop
      jq
      less
      lsof
      nano
      openssh
      ripgrep
      rsync
      tree
      unzip
      wget
      xz
      zip
    ])
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux (with pkgs; [
      iproute2
      nettools
      procps
      strace
    ])
    ++ lib.optional settings.agents.claudeCode pkgsUnstable.claude-code
    ++ lib.optional settings.agents.copilotCli pkgsUnstable.github-copilot-cli
    ++ lib.optional settings.agents.antigravityCli pkgsUnstable.antigravity-cli;

  programs.direnv = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;
    nix-direnv = {
      enable = true;
      # TODO: Remove this override once nixpkgs ships a nix-direnv release newer
      # than 3.2.0 containing nix-community/nix-direnv#790 (the --replace-fail
      # below will also flag it at build time).
      # Workaround for nix-direnv 3.2.0: _nix_refresh_gcroots touches *.rc cache
      # files in addition to symlinks, causing reload loops with VS Code mkhl.direnv.
      package = pkgs.nix-direnv.overrideAttrs (old: {
        src = old.src.overrideAttrs (srcOld: {
          postPatch = (srcOld.postPatch or "") + ''
            substituteInPlace direnvrc \
              --replace-fail \
                'if ! touch -h "''${layout_dir}"/flake-profile-* "''${layout_dir}"/flake-inputs/* "''${layout_dir}"/nix-profile-* 2>/dev/null; then' \
                'local f; local -a gcroots=()
  for f in "''${layout_dir}"/flake-profile-* "''${layout_dir}"/flake-inputs/* "''${layout_dir}"/nix-profile-*; do
    if [[ -L $f ]]; then
      gcroots+=("$f")
    fi
  done
  if (( ''${#gcroots[@]} > 0 )) && ! touch -h "''${gcroots[@]}" 2>/dev/null; then'
          '';
        });
      });
    };
  };
  programs.gh.enable = true;
  programs.home-manager.enable = settings.platform == "home";
}
