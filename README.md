# NixOS-WSL dev box

A flake for a NixOS-WSL system and a **standalone** Home Manager configuration.
The initial target is `au@nixos`; shared home modules are intended to be reused
on Linux and macOS. See [the dev box vision](DEVBOX-VISION.md) for the design
and deferred editor/platform validation.

## Configuration

Edit [settings.nix](settings.nix) to select the user, host, architecture, home
directory, login shell, Docker backend and agent CLIs. Bash is the default
login shell; zsh with Oh My Zsh is also configured for projects, using the
Git plugin and `robbyrussell` theme. For a project with a flake, run
`nix develop -c zsh`, or select zsh as the editor's project terminal.
Changing the home directory setting does not move an existing user's files.

The `local` backend runs rootful Docker inside WSL. The default adds the user to
the `docker` group, which grants **root-equivalent access** to that machine,
including to any agent able to use the socket. Set `dockerGroupAccess = false`
to use `sudo` instead.

The `desktop` backend enables NixOS-WSL's Docker Desktop integration instead.
Install and enable Docker Desktop and its WSL integration on Windows separately.
NixOS-WSL adds the default user to the `docker` group in this mode regardless of
`dockerGroupAccess`. The two backends have separate images, containers and
volumes; switching does not migrate or remove data. Check the active Docker
context/socket after switching.

The selected Claude Code, GitHub Copilot CLI and Antigravity CLI packages are
unfree; only these package names are allowed by the home package set. Disable
individual agents in [settings.nix](settings.nix) if not needed. Sign in
separately; do not put credentials, private keys or other secrets in this
repository or the Nix store. Configure your own Git identity separately.

## Releases and updates

The flake uses the NixOS 26.11 and matching Home Manager release branches;
`flake.lock` pins exact revisions. To change releases, update **both** input
URLs in [flake.nix](flake.nix), review release notes, and update the lock.
To refresh the currently selected inputs:

```bash
nix flake update
```

Review the resulting lock changes and build before switching. The
`systemStateVersion` and `homeStateVersion` settings are compatibility
baselines, not package versions: do not automatically bump them during an
upgrade. Newer upstream versions of individual packages may not yet be in the
stable branch.

## Build and activate

Run these commands from the repository. If user or hostname settings change,
substitute the corresponding output names.

```bash
nix flake check
nix build .#nixosConfigurations.nixos.config.system.build.toplevel --no-link
nix build '.#homeConfigurations."au@nixos".activationPackage' --no-link
```

**The current machine tracks unstable. Moving it to stable 26.11 is a
downgrade.** Before activation, review compatibility and stateful data, back up
important files and `/etc/nixos`, and ensure a known-good system generation can
be selected from WSL recovery. A system rollback does not undo data migrations.
Do not activate until the downgrade is judged safe.

To activate the system and home separately:

```bash
sudo nixos-rebuild switch --flake .#nixos
nix run .#home-manager -- switch --flake '.#au@nixos'
```

The Home Manager command uses the pinned flake input and requires no channel
or prior Home Manager installation. Inspect existing shell and Git files for
conflicts first and back them up; Home Manager will not overwrite conflicting
unmanaged files by default. Keep authentication outside managed files.

After activation, restart WSL and verify networking, Windows interoperability,
SSH agent, Docker and Compose, interactive and non-interactive shells, agent
CLIs and VS Code Remote WSL. VS Code uses `nix-ld` and `wget`; Zed and
Antigravity editor integration still require real-world validation.
