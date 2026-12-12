#!/usr/bin/env bash
set -euo pipefail

repo=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
cache_home=${XDG_CACHE_HOME:-"$HOME/.cache"}
root=$(mktemp -d "${TMPDIR:-/tmp}/nix-devbox-test.XXXXXXXX")
cleanup() {
  rm -f "$root/config/nixos-wsl/settings.nix" \
    "$root/config/nix-devbox/settings.nix" "$root/config/nix-devbox/flake.nix" \
    "$root/config/nix-devbox/flake.lock" "$root/settings-before" "$root/flake-before" \
    "$root/lock-before" "$root/invalid-settings" "$root/unmanaged/nix-devbox/flake.nix" \
    "$root/unmanaged-flake"
  if ! rmdir "$root/config/nixos-wsl" "$root/config/nix-devbox" "$root/config" \
    "$root/unmanaged/nix-devbox" "$root/unmanaged" "$root/home" "$root"; then
    printf 'Could not remove all setup test files under %s\n' "$root" >&2
  fi
}
trap cleanup EXIT

mkdir -p "$root/home" "$root/config/nixos-wsl" "$root/unmanaged/nix-devbox"
system=$(nix --extra-experimental-features 'nix-command flakes' eval --impure --raw --expr builtins.currentSystem)
cat > "$root/config/nixos-wsl/settings.nix" <<EOF
{
  system = "$system";
  platform = "home";
  hostname = "fixture";
  username = "fixture";
  homeDirectory = "/home/fixture";
  homeStateVersion = "25.05";
  agents.claudeCode = false;
  git = { name = "Fixture User"; email = "fixture@example.invalid"; };
}
EOF

export HOME="$root/home"
export XDG_CONFIG_HOME="$root/config"
export XDG_CACHE_HOME="$cache_home"
settings="$root/config/nix-devbox/settings.nix"
flake="$root/config/nix-devbox/flake.nix"
lock="$root/config/nix-devbox/flake.lock"

bash "$repo/setup.sh"
cmp "$root/config/nixos-wsl/settings.nix" "$settings"
cp "$settings" "$root/settings-before"
cp "$lock" "$root/lock-before"
printf '\n# stale generated configuration\n' >> "$flake"
bash "$repo/setup.sh"
cmp "$root/settings-before" "$settings"
cmp "$root/config/nixos-wsl/settings.nix" "$settings"
if grep -q '^# stale generated configuration$' "$flake"; then
  printf 'Setup did not refresh the generated flake.\n' >&2
  exit 1
fi

git_name=$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
  "$root/config/nix-devbox#homeConfigurations.default.config.programs.git.settings.user.name")
test "$git_name" = "Fixture User"
export TEST_REPO="$repo" TEST_SETTINGS="$settings"
agents=$(nix --extra-experimental-features 'nix-command flakes' eval --impure --raw --expr '
  let
    f = builtins.getFlake (builtins.getEnv "TEST_REPO");
    settings = f.lib.resolveSettings (import (builtins.toPath (builtins.getEnv "TEST_SETTINGS")));
  in if !settings.agents.claudeCode && settings.agents.copilotCli && settings.agents.antigravityCli
     then "ok" else "unexpected"')
test "$agents" = ok

export TEST_LOCK_BEFORE="$root/lock-before" TEST_LOCK_AFTER="$lock"
pins=$(nix --extra-experimental-features 'nix-command flakes' eval --impure --raw --expr '
  let
    before = builtins.fromJSON (builtins.readFile (builtins.getEnv "TEST_LOCK_BEFORE"));
    after = builtins.fromJSON (builtins.readFile (builtins.getEnv "TEST_LOCK_AFTER"));
  in if before.nodes.nixpkgs.locked == after.nodes.nixpkgs.locked
        && before.nodes.home-manager.locked == after.nodes.home-manager.locked
     then "unchanged" else "changed"')
test "$pins" = unchanged

cp "$flake" "$root/flake-before"
cp "$lock" "$root/lock-before"
printf '\ninvalid Nix syntax\n' >> "$settings"
cp "$settings" "$root/invalid-settings"
if bash "$repo/setup.sh"; then
  printf 'Setup unexpectedly accepted invalid settings.\n' >&2
  exit 1
fi
cmp "$root/invalid-settings" "$settings"
cmp "$root/flake-before" "$flake"
cmp "$root/lock-before" "$lock"

printf '# unmanaged flake\n' > "$root/unmanaged/nix-devbox/flake.nix"
cp "$root/unmanaged/nix-devbox/flake.nix" "$root/unmanaged-flake"
if XDG_CONFIG_HOME="$root/unmanaged" bash "$repo/setup.sh"; then
  printf 'Setup unexpectedly accepted an unmanaged flake.\n' >&2
  exit 1
fi
cmp "$root/unmanaged-flake" "$root/unmanaged/nix-devbox/flake.nix"
test ! -e "$root/unmanaged/nix-devbox/settings.nix"
printf 'Setup integration tests passed.\n'
