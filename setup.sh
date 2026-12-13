#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 0 ]; then
  printf 'Usage: bash ./setup.sh\n' >&2
  exit 2
fi

for command in nix git; do
  if ! command -v "$command" >/dev/null 2>&1; then
    printf 'Missing required command: %s\n' "$command" >&2
    exit 1
  fi
done

repo=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
config_root=${XDG_CONFIG_HOME:-"$HOME/.config"}
case "$config_root" in
  /*) ;;
  *) printf 'XDG_CONFIG_HOME must be an absolute path.\n' >&2; exit 1 ;;
esac
config_dir="$config_root/nix-devbox"
legacy_settings="$config_root/nixos-wsl/settings.nix"
nix_cmd=(nix --extra-experimental-features 'nix-command flakes')

mkdir -p "$config_dir"
config_root=$(CDPATH= cd -P "$config_root" && pwd -P)
config_dir=$(CDPATH= cd -P "$config_dir" && pwd -P)
case "$config_dir/" in
  "$repo/"*)
    printf 'Refusing to store machine settings inside the checkout: %s\n' "$config_dir" >&2
    exit 1
    ;;
esac
settings_file="$config_dir/settings.nix"
if [ -e "$config_dir/flake.nix" ] &&
   ! grep -q '^# Managed by nix-devbox setup\. Edit settings\.nix instead\.$' "$config_dir/flake.nix"; then
  printf 'Refusing to overwrite an unmanaged flake: %s\n' "$config_dir/flake.nix" >&2
  exit 1
fi
if [ ! -e "$config_dir/flake.nix" ] && [ -e "$config_dir/flake.lock" ]; then
  printf 'Refusing to overwrite an unmanaged lock file: %s\n' "$config_dir/flake.lock" >&2
  exit 1
fi

stage=$(mktemp -d "$config_dir/.setup.XXXXXXXX")
cleanup() {
  rm -f "$stage/new-settings.nix" "$stage/settings-source.nix" "$stage/settings.nix" \
    "$stage/settings.json" "$stage/current-settings.json" "$stage/flake.nix" "$stage/flake.lock"
  rmdir "$stage"
}
trap cleanup EXIT

export NIX_DEVBOX_REPO="$repo"
if [ ! -e "$settings_file" ]; then
  if [ -f "$legacy_settings" ]; then
    cp -p "$legacy_settings" "$stage/new-settings.nix"
    printf 'Preserving settings from %s\n' "$legacy_settings"
  else
    export NIX_DEVBOX_USERNAME
    NIX_DEVBOX_USERNAME=$(id -un)
    export NIX_DEVBOX_HOSTNAME
    NIX_DEVBOX_HOSTNAME=$(hostname -s)
    export NIX_DEVBOX_HOME="$HOME"
    export NIX_DEVBOX_CONFIG_HOME="$config_root"
    export NIX_DEVBOX_SYSTEM
    NIX_DEVBOX_SYSTEM=$("${nix_cmd[@]}" eval --impure --raw --expr builtins.currentSystem)
    export NIX_DEVBOX_PLATFORM=home
    export NIX_DEVBOX_SYSTEM_STATE=
    if [ "$(uname -s)" = Linux ] && [ -e /run/WSL ] && [ -e /etc/NIXOS ]; then
      NIX_DEVBOX_PLATFORM=wsl
      if [ -f /etc/nixos/flake.nix ]; then
        if NIX_DEVBOX_SYSTEM_STATE=$("${nix_cmd[@]}" eval --offline --no-write-lock-file --raw \
          "/etc/nixos#nixosConfigurations.\"$NIX_DEVBOX_HOSTNAME\".config.system.stateVersion" 2>/dev/null); then
          :
        else
          NIX_DEVBOX_SYSTEM_STATE=
        fi
      fi
      if [ -z "$NIX_DEVBOX_SYSTEM_STATE" ] && command -v nixos-option >/dev/null 2>&1; then
        if state_output=$(nixos-option --extra-experimental-features 'nix-command flakes' system.stateVersion 2>/dev/null); then
          NIX_DEVBOX_SYSTEM_STATE=$(printf '%s\n' "$state_output" | awk '/^Value:/{getline; gsub(/[ "]/, ""); print; exit}')
        fi
      fi
      if ! [[ "$NIX_DEVBOX_SYSTEM_STATE" =~ ^[0-9][0-9]\.[0-9][0-9]$ ]]; then
        NIX_DEVBOX_SYSTEM_STATE=
        printf 'Could not detect system.stateVersion; set systemStateVersion in %s before building.\n' "$settings_file" >&2
      fi
    fi

    export NIX_DEVBOX_HOME_STATE=
    state_home=${XDG_STATE_HOME:-"$HOME/.local/state"}
    nix_state_dir=${NIX_STATE_DIR:-/nix/var/nix}
    existing_home_manager=false
    for marker in \
      "$state_home/nix/profiles/home-manager" \
      "$state_home/home-manager/profiles/home-manager" \
      "$state_home/home-manager/gcroots/current-home" \
      "$nix_state_dir/profiles/per-user/$NIX_DEVBOX_USERNAME/home-manager" \
      "$nix_state_dir/gcroots/per-user/$NIX_DEVBOX_USERNAME/current-home" \
      "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh" \
      "/etc/profiles/per-user/$NIX_DEVBOX_USERNAME/etc/profile.d/hm-session-vars.sh" \
      "$config_root/home-manager/home.nix"; do
      if [ -e "$marker" ] || [ -L "$marker" ]; then
        existing_home_manager=true
        break
      fi
    done
    if [ "$existing_home_manager" = false ] && command -v home-manager >/dev/null 2>&1; then
      existing_home_manager=true
    fi
    if [ "$existing_home_manager" = false ] && [ "$(uname -s)" = Linux ] &&
       command -v systemctl >/dev/null 2>&1 && command -v systemd-escape >/dev/null 2>&1; then
      service_user=$(systemd-escape "$NIX_DEVBOX_USERNAME")
      if systemctl --quiet is-enabled "home-manager-$service_user.service" 2>/dev/null ||
         systemctl --user --quiet is-enabled home-manager.service 2>/dev/null; then
        existing_home_manager=true
      fi
    fi
    if [ "$existing_home_manager" = true ]; then
      printf 'Existing Home Manager profile detected; set its homeStateVersion in %s.\n' "$settings_file" >&2
    else
      NIX_DEVBOX_HOME_STATE=$("${nix_cmd[@]}" eval --impure --raw --expr '
        let
          devbox = builtins.getFlake (builtins.getEnv "NIX_DEVBOX_REPO");
          settings = devbox.lib.resolveSettings {
            system = builtins.getEnv "NIX_DEVBOX_SYSTEM";
            platform = builtins.getEnv "NIX_DEVBOX_PLATFORM";
            username = builtins.getEnv "NIX_DEVBOX_USERNAME";
            hostname = builtins.getEnv "NIX_DEVBOX_HOSTNAME";
            homeDirectory = builtins.getEnv "NIX_DEVBOX_HOME";
          };
        in settings.release')
    fi

    git_global_value() {
      local value status
      if value=$(git config --global --get "$1"); then
        printf '%s' "$value"
      else
        status=$?
        if [ "$status" -ne 1 ]; then return "$status"; fi
      fi
    }
    export NIX_DEVBOX_GIT_NAME
    NIX_DEVBOX_GIT_NAME=$(git_global_value user.name)
    export NIX_DEVBOX_GIT_EMAIL
    NIX_DEVBOX_GIT_EMAIL=$(git_global_value user.email)

    "${nix_cmd[@]}" eval --impure --raw --expr '
      let devbox = builtins.getFlake (builtins.getEnv "NIX_DEVBOX_REPO");
      in devbox.lib.initialSettings {
        system = builtins.getEnv "NIX_DEVBOX_SYSTEM";
        platform = builtins.getEnv "NIX_DEVBOX_PLATFORM";
        username = builtins.getEnv "NIX_DEVBOX_USERNAME";
        hostname = builtins.getEnv "NIX_DEVBOX_HOSTNAME";
        homeDirectory = builtins.getEnv "NIX_DEVBOX_HOME";
        configHome = builtins.getEnv "NIX_DEVBOX_CONFIG_HOME";
        systemStateVersion = builtins.getEnv "NIX_DEVBOX_SYSTEM_STATE";
        homeStateVersion = builtins.getEnv "NIX_DEVBOX_HOME_STATE";
        gitName = builtins.getEnv "NIX_DEVBOX_GIT_NAME";
        gitEmail = builtins.getEnv "NIX_DEVBOX_GIT_EMAIL";
      }' > "$stage/new-settings.nix"
  fi
  if ! ln "$stage/new-settings.nix" "$settings_file"; then
    printf 'Could not create %s; it may already exist.\n' "$settings_file" >&2
    exit 1
  fi
  printf 'Created %s. Edit it to override repository defaults.\n' "$settings_file"
elif [ -f "$legacy_settings" ]; then
  printf 'Keeping %s; the older settings at %s were not changed.\n' "$settings_file" "$legacy_settings"
fi

cp "$settings_file" "$stage/settings-source.nix"
export NIX_DEVBOX_SETTINGS="$settings_file"
settings_expr='
  let devbox = builtins.getFlake (builtins.getEnv "NIX_DEVBOX_REPO");
  in devbox.lib.resolveSettings (import (builtins.toPath (builtins.getEnv "NIX_DEVBOX_SETTINGS")))'
"${nix_cmd[@]}" eval --impure --json --expr "$settings_expr" > "$stage/settings.json"
printf 'builtins.fromJSON (builtins.readFile ./settings.json)\n' > "$stage/settings.nix"
export NIX_DEVBOX_SETTINGS="$stage/settings.nix"

platform=$("${nix_cmd[@]}" eval --impure --raw --expr "($settings_expr).platform")
system=$("${nix_cmd[@]}" eval --impure --raw --expr "($settings_expr).system")
config_home=$("${nix_cmd[@]}" eval --impure --raw --expr "($settings_expr).configHome")
if [ ! -d "$config_home" ] || [ "$(CDPATH= cd -P "$config_home" && pwd -P)" != "$config_root" ]; then
  printf 'Set configHome in %s to the current config directory: %s\n' "$settings_file" "$config_root" >&2
  exit 1
fi
home_state=$("${nix_cmd[@]}" eval --impure --raw --expr \
  "let s = ($settings_expr); in if s.homeStateVersion == null then \"\" else s.homeStateVersion")
system_state=$("${nix_cmd[@]}" eval --impure --raw --expr \
  "let s = ($settings_expr); in if s.systemStateVersion == null then \"\" else s.systemStateVersion")
identity=$("${nix_cmd[@]}" eval --impure --raw --expr \
  "let s = ($settings_expr); in if s.git.name == null || s.git.email == null then \"missing\" else \"configured\"")

if [ -z "$home_state" ]; then
  printf 'Set the original homeStateVersion in %s before continuing.\n' "$settings_file" >&2
  exit 1
fi
if [ "$platform" = wsl ] &&
   { [ "$(uname -s)" != Linux ] || [ ! -e /run/WSL ] || [ ! -e /etc/NIXOS ]; }; then
  printf 'The wsl platform requires NixOS-WSL; use platform = "home" for standalone Home Manager.\n' >&2
  exit 1
fi
if [ "$platform" = wsl ] && [ -z "$system_state" ]; then
  printf 'Set the original systemStateVersion in %s before continuing.\n' "$settings_file" >&2
  exit 1
fi
if [ "$system" = x86_64-darwin ]; then
  intel_unsupported=$("${nix_cmd[@]}" eval --impure --raw --expr \
    "let s = ($settings_expr); in if builtins.compareVersions s.release \"26.11\" >= 0 then \"yes\" else \"no\"")
  if [ "$intel_unsupported" = yes ]; then
    printf 'Nixpkgs 26.11 dropped Intel macOS support. Select a supported release and branch in %s before continuing.\n' "$settings_file" >&2
    exit 1
  fi
fi
if [ "$identity" = missing ]; then
  printf 'Git identity is incomplete. Set git.name and git.email in %s before committing.\n' "$settings_file" >&2
fi

"${nix_cmd[@]}" eval --impure --raw --expr '
  let
    devbox = builtins.getFlake (builtins.getEnv "NIX_DEVBOX_REPO");
    settings = devbox.lib.resolveSettings (import (builtins.toPath (builtins.getEnv "NIX_DEVBOX_SETTINGS")));
  in devbox.lib.renderMachineFlake { repo = builtins.getEnv "NIX_DEVBOX_REPO"; inherit settings; }' > "$stage/flake.nix"

if [ -f "$config_dir/flake.lock" ]; then
  cp "$config_dir/flake.lock" "$stage/flake.lock"
fi

dirty=$(git -C "$repo" status --porcelain --untracked-files=no)
if [ -n "$dirty" ]; then
  printf 'Warning: the checkout has uncommitted changes; its local lock will not be reproducible.\n' >&2
fi

printf 'Checking the repository configuration...\n'
"${nix_cmd[@]}" flake check "$repo"
printf 'Updating the machine flake and building configurations...\n'
if [ -n "$dirty" ]; then
  "${nix_cmd[@]}" flake update --allow-dirty-locks devbox --flake "$stage"
else
  "${nix_cmd[@]}" flake update devbox --flake "$stage"
fi
if [ "$platform" = wsl ]; then
  "${nix_cmd[@]}" build --no-link "$stage#nixosConfigurations.default.config.system.build.toplevel"
else
  "${nix_cmd[@]}" build --no-link "$stage#homeConfigurations.default.activationPackage"
fi

if ! cmp -s "$settings_file" "$stage/settings-source.nix"; then
  printf 'Settings changed during setup; rerun setup to validate the new values.\n' >&2
  exit 1
fi
if ! NIX_DEVBOX_SETTINGS="$settings_file" "${nix_cmd[@]}" eval --impure --json \
  --expr "$settings_expr" > "$stage/current-settings.json"; then
  printf 'Could not re-evaluate settings after the build; rerun setup.\n' >&2
  exit 1
fi
if ! cmp -s "$stage/settings.json" "$stage/current-settings.json"; then
  printf 'Settings or their dependencies changed during setup; rerun setup.\n' >&2
  exit 1
fi

mv "$stage/flake.nix" "$config_dir/flake.nix"
mv "$stage/flake.lock" "$config_dir/flake.lock"

if [ "$platform" = wsl ] && command -v nixos-version >/dev/null 2>&1; then
  current_release=$(nixos-version | sed -n 's/^\([0-9][0-9]\.[0-9][0-9]\).*/\1/p')
  if [ -n "$current_release" ]; then
    export NIX_DEVBOX_CURRENT_RELEASE="$current_release"
    downgrade=$("${nix_cmd[@]}" eval --impure --raw --expr "
      let s = ($settings_expr);
      in if builtins.compareVersions s.release (builtins.getEnv \"NIX_DEVBOX_CURRENT_RELEASE\") < 0
         then \"yes\" else \"no\"")
    if [ "$downgrade" = yes ]; then
      printf 'Warning: the selected NixOS release is older than the running system. Review downgrade and rollback risks before switching.\n' >&2
    fi
  fi
fi

printf '\nConfiguration built successfully. Settings: %s\n' "$settings_file"
if [ "$platform" = wsl ]; then
  printf 'Switch the system and home after reviewing the migration and checking for file conflicts:\n  sudo nixos-rebuild switch --option experimental-features %q --flake %q\n' \
    'nix-command flakes' "$config_dir#default"
else
  printf 'Switch the home configuration after checking for file conflicts:\n  nix --extra-experimental-features %q run %q -- switch --flake %q\n' \
    'nix-command flakes' "$config_dir#home-manager" "$config_dir#default"
fi
