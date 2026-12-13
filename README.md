# Nix dev box

A flake-based NixOS-WSL system with Home Manager integrated into the system.
The same home configuration runs standalone on other Linux systems and macOS;
Windows uses WSL. Native Windows is not supported.

## Get started

Install Nix first. On a fresh NixOS-WSL install, start a shell with Git and
flake support, then clone and run setup:

```bash
nix --extra-experimental-features 'nix-command flakes' shell 'github:NixOS/nixpkgs/nixos-26.11#git'
git clone https://github.com/AlexUstinov/nixos-wsl.git
cd nixos-wsl
bash ./setup.sh
```

The same commands work on supported Linux and Apple Silicon macOS systems
with Nix installed. Nixpkgs 26.11 no longer supports Intel macOS; that platform
requires a separately selected compatible release and has not been validated
here.

Setup creates machine-local settings, checks the repository, locks inputs and
builds the configuration. On NixOS-WSL, one system build includes Home Manager;
elsewhere, setup builds standalone Home Manager. Setup **does not activate**
the configuration: review the printed switch command and warnings first.
Existing home files may conflict; inspect and back them up before switching.

## Settings

Settings live in `${XDG_CONFIG_HOME:-$HOME/.config}/nix-devbox/settings.nix`,
outside the checkout. Setup creates the file only if absent; reruns never
overwrite it. It copies settings from the previous `nixos-wsl` config directory
if present, leaving the old file untouched. Setup refuses a config directory
inside the checkout, including through a symlink.

The file contains machine-specific values and any overrides you choose.
Everything else inherits the current defaults in [lib/settings.nix](lib/settings.nix),
including options added in future updates. A changed repository default affects
machines that have not overridden it. Remove an override to inherit its default.
For a new Home Manager environment, setup records the selected
release as its initial state version. On NixOS-WSL, it attempts to read the
existing system state version. These versions are stored locally and must not
automatically change on upgrades. If an existing version cannot be determined,
setup stops and asks you to enter it in the settings file.

For example:

```nix
{
  loginShell = "bash";
  dockerBackend = "local";
  agents.claudeCode = false;
  git = {
    name = "Example User";
    email = "user@example.invalid";
  };
}
```

Add these entries to the existing settings rather than replacing detected
values. Setup imports an existing global Git identity when creating settings.
If either value is missing it warns; Git requires an explicit identity rather
than inventing one. Repository-local Git configuration overrides the global
identity. A project flake may instead set `GIT_AUTHOR_NAME`,
`GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME` and `GIT_COMMITTER_EMAIL` in its
development shell; these environment variables take precedence while active.
An existing `~/.gitconfig` can override Home Manager's XDG Git configuration:
use `git config --show-origin --get user.name` (and `user.email`) to inspect it.

Settings are not committed to this repository, but can be readable in the
Nix store. Do not put passwords, tokens or private keys in them. Back up the
local settings separately.

## Shell, containers and agents

Bash is the default login shell; zsh with Oh My Zsh, the Git plugin and the
`robbyrussell` theme is available for projects. Use `nix develop -c zsh` for
a project flake or select zsh as the editor's terminal. Dev containers need
their own shell configuration.

The default WSL Docker backend is a local rootful daemon. Membership in the
`docker` group provides **root-equivalent access**, including to coding agents;
set `dockerGroupAccess = false` to require `sudo`. Set `dockerBackend = "desktop"`
for Docker Desktop integration instead, and enable its WSL integration on
Windows. NixOS-WSL adds the default user to the Docker group for that backend
regardless of `dockerGroupAccess`. The two backends have separate images,
containers and volumes; switching does not migrate or remove data.

Claude Code, GitHub Copilot CLI and Antigravity CLI are enabled by default on
supported platforms as individually configurable unfree Nix packages. Sign in
separately. On other platforms their defaults are disabled; enabling an
unsupported package fails during the build rather than silently skipping it.

## Updates and switching

After updating the checkout, run `bash ./setup.sh` again. It refreshes the
managed machine flake and its checkout input, then checks and builds before
replacing the generated files. It does not update unchanged package inputs
or alter your settings. An uncommitted checkout produces a non-reproducible
lock; commit the changes and rerun setup to pin the commit.

On NixOS-WSL, the printed `nixos-rebuild switch` command activates both system
and home and requires administrator privileges. Home-only changes also use
this command; Nix reuses unchanged build results. Roll back using a system
generation. Home Manager activates through a system service; check its status
if home activation fails, as switching is not transactional. On other
platforms, the printed Home Manager command switches only the home configuration.

To test setup migration, reruns and failure handling without activating a
configuration, run `bash tests/setup.sh`. This builds in the Nix store.

The `release` setting defaults to `26.11` and selects matching Nixpkgs and
Home Manager release branches. `nixpkgsBranch` optionally overrides the
Nixpkgs branch for a platform or release. Changing these settings updates the
corresponding inputs on the next setup. To refresh existing package pins
without changing release, run the following and then rerun setup:

```bash
nix --extra-experimental-features 'nix-command flakes' flake update nixpkgs home-manager \
  --flake "${XDG_CONFIG_HOME:-$HOME/.config}/nix-devbox"
bash ./setup.sh
```

Review release notes and generated lock changes before switching. Moving from
unstable to stable can be a downgrade; back up data and preserve a known-good
system generation. Rollbacks do not undo data migrations. Setup warns about a
detected system downgrade but cannot establish that it is safe.

VS Code Remote WSL uses `nix-ld` and `wget`. Test your editor extensions and
project workflows after activation; Zed, Antigravity editor integration and
macOS have not yet been validated on actual devices.
