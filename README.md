# Nix dev box

A flake-based NixOS-WSL system with Home Manager integrated into the system.
The same home configuration runs standalone on other Linux systems and macOS;
Windows uses WSL. Native Windows is not supported.

## First-time setup on NixOS-WSL

1. **Install NixOS-WSL** using the [official installation guide](https://nix-community.github.io/NixOS-WSL/install.html).
   Open the distribution from PowerShell (replace `NixOS` if you chose another name):

   ```powershell
   wsl -d NixOS
   ```

2. **Set your Linux user's password** in the WSL shell. You will need it for
   `sudo`; never put it in a Nix file.

   ```bash
   passwd
   ```

3. **Start a shell with Git and an editor**, then clone into your Linux home
   directory:

   ```bash
   nix --extra-experimental-features 'nix-command flakes' shell \
     'github:NixOS/nixpkgs/nixos-26.11#git' \
     'github:NixOS/nixpkgs/nixos-26.11#nano'
   ```

   In the new shell:

   ```bash
   cd "$HOME"
   git clone https://github.com/AlexUstinov/nixos-wsl.git
   cd nixos-wsl
   ```

4. **Create and build the configuration:**

   ```bash
   bash ./setup.sh
   ```

   Setup creates machine-local settings, checks the repository and builds the
   system with Home Manager. It does **not** activate anything. If it cannot
   determine an existing state version, it creates the settings file and stops;
   enter the original version in the next step before rerunning setup.

5. **Review and edit your settings:**

   ```bash
   nano "${XDG_CONFIG_HOME:-$HOME/.config}/nix-devbox/settings.nix"
   ```

   Set `git.name` and `git.email` if setup could not detect them, and add any
   overrides you want. Keep the detected machine values and state versions; see
   [Settings](#settings) for examples. If a state version is missing, find the
   original value in your existing NixOS or Home Manager configuration; do not
   guess. In nano, save with Ctrl+O, Enter, then exit with Ctrl+X.

6. **Rebuild with your selections:**

   ```bash
   bash ./setup.sh
   ```

   Resolve any errors and review warnings before proceeding. In particular,
   switching from unstable to stable can be a downgrade. Back up important
   data and preserve a working system generation.

7. **Switch system and home together.** First inspect existing home files for
   conflicts (for example shell and Git configuration) and back them up.
   Run the switch command printed by setup, or:

   ```bash
   sudo nixos-rebuild switch --option experimental-features 'nix-command flakes' \
     --flake "${XDG_CONFIG_HOME:-$HOME/.config}/nix-devbox#default"
   ```

8. **Verify the result.** Check that the Home Manager service succeeded and
   that Git uses the intended identity:

   ```bash
   systemctl status "home-manager-$(systemd-escape "$(id -un)").service" --no-pager
   git config --show-origin --get user.name
   git config --show-origin --get user.email
   ```

   Check Docker with `docker version` if using the default local backend.
   New group membership requires a new login; restart WSL if needed.

On other Linux systems and Apple Silicon macOS, install Nix, clone the
repository and run `bash ./setup.sh`. Follow the printed standalone Home Manager
switch command instead. macOS has not been tested on an actual device. Nixpkgs
26.11 does not support Intel macOS; it requires a compatible release.

## Settings

Settings live in `${XDG_CONFIG_HOME:-$HOME/.config}/nix-devbox/settings.nix`,
outside the checkout. Setup creates the file only if absent; reruns never
overwrite it. Setup refuses a config directory inside the checkout, including
through a symlink.
Set `configHome` to the same absolute path as `XDG_CONFIG_HOME` if using a
nondefault config directory. Keep that environment variable consistent when
running setup; Home Manager exports the selected path in its sessions.
Home Manager-managed config files must be inside the home directory.

The file contains machine-specific values and any overrides you choose.
Everything else inherits the current defaults in [lib/settings.nix](lib/settings.nix),
including options added in future updates. A changed repository default affects
machines that have not overridden it. Remove an override to inherit its default.
For a new Home Manager environment, setup records the selected
release as its initial state version. On NixOS-WSL, it attempts to read the
existing system state version. These versions are stored locally and must not
automatically change on upgrades. If an existing version cannot be determined,
setup stops and asks you to enter it in the settings file. Detection is
best-effort: if you have used Home Manager before, verify `homeStateVersion`
against your original configuration even if setup detects no existing profile.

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
Git LFS is installed with Git filters configured. LFS normally installs a
pre-push hook when processing LFS files. If the hook is missing, run
`git lfs install --local` inside the repository.

Settings and files in their directory may be copied into the readable Nix
store. Do not put passwords, tokens or private keys there. Back up the local
settings separately. Settings must evaluate the same under pure flake
evaluation; environment-dependent values and files outside the flake directory
are not supported.

## Shell, containers and agents

Bash is the default login shell; zsh with Oh My Zsh, the Git plugin and the
`robbyrussell` theme is available for projects. Use `nix develop -c zsh` for
a project flake or select zsh as the editor's terminal. Dev containers need
their own shell configuration.

`direnv` is enabled with `nix-direnv` for both Bash and Zsh. [home.nix](home.nix)
temporarily patches `nix-direnv` 3.2.0 so `_nix_refresh_gcroots` only touches
symlinks and does not trigger reload loops with VS Code's `mkhl.direnv`
extension. Remove that override (and its test in
[tests/configuration.nix](tests/configuration.nix)) once `nixpkgs` includes a
`nix-direnv` release containing `nix-community/nix-direnv#790`.

The default WSL Docker backend is a local rootful daemon. Membership in the
`docker` group provides **root-equivalent access**, including to coding agents;
set `dockerGroupAccess = false` to require `sudo`. Set `dockerBackend = "desktop"`
for Docker Desktop integration instead, and enable its WSL integration on
Windows. NixOS-WSL adds the default user to the Docker group for that backend
regardless of `dockerGroupAccess`. The two backends have separate images,
containers and volumes; switching does not migrate or remove data.
Sudo requires the user's password regardless of the Docker backend.

Claude Code, GitHub Copilot CLI and Antigravity CLI are enabled by default on
supported platforms as individually configurable unfree Nix packages pulled from
a dedicated `nixpkgs-unstable` input (while the rest of the system stays on the
configured stable release). Sign in separately. On other platforms their
defaults are disabled; enabling an unsupported package fails during the build
rather than silently skipping it.

On Linux, enabling Antigravity CLI also adds read-file sandbox grants for
`/nix/store` and `/run/current-system/sw` to `~/.gemini/config/config.json`
during Home Manager activation. Existing settings and grants are preserved.
This workaround can be removed once `google-antigravity/antigravity-cli#1753`
is fixed upstream.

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

To test setup reruns and failure handling without activating a
configuration, run `bash tests/setup.sh`. This builds in the Nix store.

The `release` setting defaults to `26.11` and selects matching Nixpkgs and
Home Manager release branches. `nixpkgsBranch` optionally overrides the
Nixpkgs branch for a platform or release. Changing these settings updates the
corresponding inputs on the next setup. To refresh existing package pins
without changing release, run the following and then rerun setup (or pass only
`nixpkgs-unstable` to refresh just the coding agents):

```bash
nix --extra-experimental-features 'nix-command flakes' flake update nixpkgs nixpkgs-unstable home-manager \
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
