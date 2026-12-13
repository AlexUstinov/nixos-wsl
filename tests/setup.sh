#!/usr/bin/env bash
set -euo pipefail

repo=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd -P)
cache_home=${XDG_CACHE_HOME:-"$HOME/.cache"}
root=$(mktemp -d "${TMPDIR:-/tmp}/nix-devbox-test.XXXXXXXX")
cleanup() {
  rm -f "$root/home/config/nix-devbox/settings.nix" "$root/home/config/nix-devbox/git-name.txt" \
    "$root/home/config/nix-devbox/flake.nix" \
    "$root/home/config/nix-devbox/flake.lock" "$root/settings-before" "$root/flake-before" \
    "$root/lock-before" "$root/invalid-settings" "$root/unmanaged/nix-devbox/flake.nix" \
    "$root/unmanaged-flake" "$root/checkout/setup.sh" "$root/checkout-link" \
    "$root/home-output" "$root/wsl-output" "$root/staged-drv" "$root/home/wsl/nix-devbox/settings.nix" \
    "$root/home/wsl/nix-devbox/flake.nix" "$root/home/wsl/nix-devbox/flake.lock" \
    "$root/state-output" "$root/dependency-output" "$root/bin/nix" "$root/bin/systemctl" \
    "$root/bin/systemd-escape" "$root/home/detection/config/nix-devbox/settings.nix" \
    "$root/home/detection/state/nix/profiles/home-manager" \
    "$root/home/detection/state/home-manager/profiles/home-manager" \
    "$root/home/detection/state/home-manager/gcroots/current-home" \
    "$root/home/detection/nix-state/profiles/per-user/$(id -un)/home-manager" \
    "$root/home/detection/nix-state/gcroots/per-user/$(id -un)/current-home"
  if ! rmdir "$root/home/config/nix-devbox" "$root/home/config" \
    "$root/unmanaged/nix-devbox" "$root/unmanaged" "$root/checkout/nix-devbox" \
    "$root/checkout" "$root/home/wsl/nix-devbox" "$root/home/wsl" \
    "$root/home/detection/config/nix-devbox" "$root/home/detection/config" \
    "$root/home/detection/state/nix/profiles" "$root/home/detection/state/nix" \
    "$root/home/detection/state/home-manager/profiles" "$root/home/detection/state/home-manager/gcroots" \
    "$root/home/detection/state/home-manager" "$root/home/detection/state" \
    "$root/home/detection/nix-state/profiles/per-user/$(id -un)" \
    "$root/home/detection/nix-state/profiles/per-user" "$root/home/detection/nix-state/profiles" \
    "$root/home/detection/nix-state/gcroots/per-user/$(id -un)" \
    "$root/home/detection/nix-state/gcroots/per-user" "$root/home/detection/nix-state/gcroots" \
    "$root/home/detection/nix-state" "$root/home/detection" "$root/bin" "$root/home" "$root"; then
    printf 'Could not remove all setup test files under %s\n' "$root" >&2
  fi
}
trap cleanup EXIT

mkdir -p "$root/home/config/nix-devbox" \
  "$root/unmanaged/nix-devbox" "$root/checkout/nix-devbox" "$root/home/wsl/nix-devbox"
mkdir -p "$root/home/detection/config/nix-devbox" "$root/home/detection/state/nix/profiles" \
  "$root/home/detection/state/home-manager/profiles" "$root/home/detection/state/home-manager/gcroots" \
  "$root/home/detection/nix-state/profiles/per-user/$(id -un)" \
  "$root/home/detection/nix-state/gcroots/per-user/$(id -un)"
mkdir -p "$root/bin"
export TEST_REAL_NIX
TEST_REAL_NIX=$(command -v nix)
cat > "$root/bin/nix" <<'EOF'
#!/usr/bin/env bash
set -e
unset NIX_STATE_DIR
if [ -n "${TEST_STAGED_DRV:-}" ] && [ "${3:-}" = build ]; then
  "$TEST_REAL_NIX" --extra-experimental-features 'nix-command flakes' eval --raw \
    "$5.drvPath" > "$TEST_STAGED_DRV"
fi
if [ "${TEST_MUTATE_DEPENDENCY:-}" = yes ] && [ "${3:-}" = build ]; then
  "$TEST_REAL_NIX" "$@" || exit
  printf 'Changed User' > "$TEST_DEPENDENCY"
  exit
fi
if [ "${TEST_STOP_BEFORE_BUILD:-}" = yes ] && [ "${3:-}" = flake ] && [ "${4:-}" = check ]; then
  printf 'Stopped before build for service detection test.\n' >&2
  exit 1
fi
exec "$TEST_REAL_NIX" "$@"
EOF
chmod +x "$root/bin/nix"
system=$(nix --extra-experimental-features 'nix-command flakes' eval --impure --raw --expr builtins.currentSystem)
cat > "$root/home/config/nix-devbox/settings.nix" <<EOF
{
  system = "$system";
  platform = "home";
  hostname = "fixture";
  username = "fixture";
  homeDirectory = "$root/home";
  configHome = "$root/home/config";
  homeStateVersion = "25.05";
  agents.claudeCode = false;
  git = { name = builtins.readFile ./git-name.txt; email = "fixture@example.invalid"; };
}
EOF
printf 'Fixture User' > "$root/home/config/nix-devbox/git-name.txt"

export HOME="$root/home"
export XDG_CONFIG_HOME="$root/home/config"
export XDG_CACHE_HOME="$cache_home"
settings="$root/home/config/nix-devbox/settings.nix"
flake="$root/home/config/nix-devbox/flake.nix"
lock="$root/home/config/nix-devbox/flake.lock"

cp "$settings" "$root/settings-before"

TEST_STAGED_DRV="$root/staged-drv" PATH="$root/bin:$PATH" bash "$repo/setup.sh" | tee "$root/home-output"
grep -q 'Switch the home configuration' "$root/home-output"
if grep -q 'nixos-rebuild switch' "$root/home-output"; then
  printf 'Standalone setup printed a NixOS switch command.\n' >&2
  exit 1
fi
export TEST_FLAKE="$root/home/config/nix-devbox"
outputs=$(nix --extra-experimental-features 'nix-command flakes' eval --impure --raw --expr '
  let f = builtins.getFlake (builtins.getEnv "TEST_FLAKE");
  in if f ? homeConfigurations && f ? packages && !(f ? nixosConfigurations)
     then "ok" else "unexpected"')
test "$outputs" = ok
published_drv=$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
  "$root/home/config/nix-devbox#homeConfigurations.default.activationPackage.drvPath")
if [ "$(cat "$root/staged-drv")" != "$published_drv" ]; then
  printf 'Staged derivation %s differs from published %s\n' "$(cat "$root/staged-drv")" "$published_drv" >&2
  exit 1
fi
cmp "$root/settings-before" "$settings"
cp "$lock" "$root/lock-before"
printf '\n# stale generated configuration\n' >> "$flake"
bash "$repo/setup.sh"
cmp "$root/settings-before" "$settings"
if grep -q '^# stale generated configuration$' "$flake"; then
  printf 'Setup did not refresh the generated flake.\n' >&2
  exit 1
fi

git_name=$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
  "$root/home/config/nix-devbox#homeConfigurations.default.config.programs.git.settings.user.name")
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
export TEST_DEPENDENCY="$root/home/config/nix-devbox/git-name.txt"
if TEST_MUTATE_DEPENDENCY=yes PATH="$root/bin:$PATH" \
  bash "$repo/setup.sh" > "$root/dependency-output" 2>&1; then
  printf 'Setup unexpectedly accepted a changing settings dependency.\n' >&2
  exit 1
fi
if ! grep -q 'Settings or their dependencies changed during setup' "$root/dependency-output"; then
  cat "$root/dependency-output" >&2
  exit 1
fi
cmp "$root/settings-before" "$settings"
cmp "$root/flake-before" "$flake"
cmp "$root/lock-before" "$lock"
printf 'Fixture User' > "$TEST_DEPENDENCY"

sed 's@builtins.readFile ./git-name.txt@builtins.getEnv "TEST_REVIEW_GIT_NAME"@' \
  "$root/settings-before" > "$settings"
if TEST_REVIEW_GIT_NAME='Fixture User' bash "$repo/setup.sh" > "$root/dependency-output" 2>&1; then
  printf 'Setup unexpectedly accepted impure settings.\n' >&2
  exit 1
fi
if ! grep -q 'pure flake evaluation' "$root/dependency-output"; then
  cat "$root/dependency-output" >&2
  exit 1
fi
cmp "$root/flake-before" "$flake"
cmp "$root/lock-before" "$lock"
cp "$root/settings-before" "$settings"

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

cp "$repo/setup.sh" "$root/checkout/setup.sh"
if XDG_CONFIG_HOME="$root/checkout" bash "$root/checkout/setup.sh"; then
  printf 'Setup unexpectedly allowed settings inside the checkout.\n' >&2
  exit 1
fi
test ! -e "$root/checkout/nix-devbox/settings.nix"
ln -s "$root/checkout" "$root/checkout-link"
if XDG_CONFIG_HOME="$root/checkout-link" bash "$root/checkout/setup.sh"; then
  printf 'Setup unexpectedly allowed a symlink into the checkout.\n' >&2
  exit 1
fi
test ! -e "$root/checkout/nix-devbox/settings.nix"

for marker in \
  "$root/home/detection/state/nix/profiles/home-manager" \
  "$root/home/detection/state/home-manager/profiles/home-manager" \
  "$root/home/detection/state/home-manager/gcroots/current-home" \
  "$root/home/detection/nix-state/profiles/per-user/$(id -un)/home-manager" \
  "$root/home/detection/nix-state/gcroots/per-user/$(id -un)/current-home"; do
  touch "$marker"
  if XDG_CONFIG_HOME="$root/home/detection/config" \
     XDG_STATE_HOME="$root/home/detection/state" \
     NIX_STATE_DIR="$root/home/detection/nix-state" \
     PATH="$root/bin:$PATH" \
     bash "$repo/setup.sh" > "$root/state-output" 2>&1; then
    printf 'Setup unexpectedly accepted an unknown existing home state version.\n' >&2
    exit 1
  fi
  if ! grep -q 'Set the original homeStateVersion' "$root/state-output"; then
    cat "$root/state-output" >&2
    exit 1
  fi
  test -f "$root/home/detection/config/nix-devbox/settings.nix"
  grep -Fq "configHome = \"$root/home/detection/config\";" \
    "$root/home/detection/config/nix-devbox/settings.nix"
  if grep -q 'homeStateVersion' "$root/home/detection/config/nix-devbox/settings.nix"; then
    printf 'Setup invented a state version for an existing home.\n' >&2
    exit 1
  fi
  rm "$marker" "$root/home/detection/config/nix-devbox/settings.nix"
done

cat > "$root/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = --user ] && [ "$2" = show ]; then
  if [ "${TEST_USER_SERVICE:-}" = managed ]; then
    printf 'ExecStart=home-manager-activation\n'
  fi
  exit 0
fi
if [ "$1" = --user ] && [ "$2" = --quiet ]; then
  exit 0
fi
exit 1
EOF
cat > "$root/bin/systemd-escape" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$1"
EOF
chmod +x "$root/bin/systemctl" "$root/bin/systemd-escape"
if [ "$(uname -s)" = Linux ]; then
  for service in static managed; do
    if XDG_CONFIG_HOME="$root/home/detection/config" \
       XDG_STATE_HOME="$root/home/detection/state" \
       NIX_STATE_DIR="$root/home/detection/nix-state" \
       TEST_USER_SERVICE="$service" TEST_STOP_BEFORE_BUILD=yes \
       PATH="$root/bin:$PATH" \
       bash "$repo/setup.sh" > "$root/state-output" 2>&1; then
      printf 'Service detection test unexpectedly completed setup.\n' >&2
      exit 1
    fi
    if [ "$service" = static ]; then
      grep -q 'Stopped before build for service detection test' "$root/state-output"
      grep -q 'homeStateVersion' "$root/home/detection/config/nix-devbox/settings.nix"
    else
      grep -q 'Set the original homeStateVersion' "$root/state-output"
      if grep -q 'homeStateVersion' "$root/home/detection/config/nix-devbox/settings.nix"; then
        printf 'Setup invented a state version for a managed user service.\n' >&2
        exit 1
      fi
    fi
    rm "$root/home/detection/config/nix-devbox/settings.nix"
  done
fi

if [ "$(uname -s)" = Linux ] && [ -e /run/WSL ] && [ -e /etc/NIXOS ]; then
  cat > "$root/home/wsl/nix-devbox/settings.nix" <<EOF
{
  system = "$system";
  platform = "wsl";
  hostname = "fixture";
  username = "fixture";
  homeDirectory = "$root/home";
  configHome = "$root/home/wsl";
  systemStateVersion = "26.11";
  homeStateVersion = "25.05";
  git = { name = "Fixture User"; email = "fixture@example.invalid"; };
}
EOF
  XDG_CONFIG_HOME="$root/home/wsl" TEST_STAGED_DRV="$root/staged-drv" \
    PATH="$root/bin:$PATH" bash "$repo/setup.sh" | tee "$root/wsl-output"
  grep -q 'nixos-rebuild switch' "$root/wsl-output"
  if grep -q 'Switch the home configuration' "$root/wsl-output"; then
    printf 'WSL setup printed a standalone home switch command.\n' >&2
    exit 1
  fi
  export TEST_FLAKE="$root/home/wsl/nix-devbox"
  outputs=$(nix --extra-experimental-features 'nix-command flakes' eval --impure --raw --expr '
    let f = builtins.getFlake (builtins.getEnv "TEST_FLAKE");
    in if f ? nixosConfigurations && !(f ? homeConfigurations) && !(f ? packages)
       then "ok" else "unexpected"')
  test "$outputs" = ok
  published_drv=$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
    "$root/home/wsl/nix-devbox#nixosConfigurations.default.config.system.build.toplevel.drvPath")
  if [ "$(cat "$root/staged-drv")" != "$published_drv" ]; then
    printf 'Staged derivation %s differs from published %s\n' "$(cat "$root/staged-drv")" "$published_drv" >&2
    exit 1
  fi
  git_name=$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
    "$root/home/wsl/nix-devbox#nixosConfigurations.default.config.home-manager.users.fixture.programs.git.settings.user.name")
  test "$git_name" = "Fixture User"
fi
printf 'Setup integration tests passed.\n'
