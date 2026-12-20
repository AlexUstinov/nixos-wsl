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

  # TODO: Remove once google-antigravity/antigravity-cli#1753 is fixed upstream
  # (sbox does not bind-mount /nix on NixOS, breaking both the Nix-packaged CLI
  # and the VS Code extension's ~/.gemini/bin/agy).
  home.activation.antigravityNixSandboxGrants =
    lib.mkIf (pkgs.stdenv.hostPlatform.isLinux && settings.agents.antigravityCli) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        (
          cfg="$HOME/.gemini/config/config.json"
          if [[ -v DRY_RUN ]]; then
            echo "Would ensure /nix/store and /run/current-system/sw read_file grants in $cfg"
          else
            mkdir -p "$(dirname "$cfg")"
            if [ ! -f "$cfg" ]; then
              (umask 077; printf '{}\n' > "$cfg")
            fi
            tmp="$(mktemp "$(dirname "$cfg")/.config.json.XXXXXX")"
            trap 'rm -f "$tmp"' EXIT
            chmod 600 "$tmp"
            ${pkgs.jq}/bin/jq '
              .userSettings.globalPermissionGrants.allow = (
                ((.userSettings.globalPermissionGrants.allow // []) + [
                  "read_file(/nix/store)",
                  "read_file(/run/current-system/sw)"
                ]) | unique
              )
            ' "$cfg" > "$tmp"
            if ! cmp -s "$cfg" "$tmp"; then
              mv "$tmp" "$cfg"
            fi
          fi
        )
      ''
    );
}
