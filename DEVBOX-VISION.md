# Dev box vision

Status: implementation in progress; the configuration has not been activated.
Initial target: the existing NixOS-WSL machine. Future targets: other Linux
machines and macOS; Windows uses the same Linux home configuration through WSL,
not native Windows.

## Goals

- A reliable, reproducible workstation for humans and coding agents, with a
  familiar dev-container-like shell and a small set of useful command-line tools.
- Standalone Home Manager and flakes, with host-specific settings separated
  from a portable home configuration.
- Languages, SDKs, compilers and project dependencies belong primarily in
  each project's flake, not in the global workstation.
- Prefer maintained Nix packages over imperative installers or manually
  downloaded binaries. Make exceptions explicit when an editor or agent needs
  a vendor-managed component.
- Make versions, optional features, user and host details configurable without
  hiding the actual pinned dependencies.

## What we have and what to keep

The active `/etc/nixos` flake tracks `nixos-unstable`; it enables WSL, the WSL
SSH agent, flakes and `nix-ld`. Its system state version is `26.11`. Before
this implementation, the reference repository targeted `26.11`, included a
standalone Home Manager output, and added Docker, SSH, editor support, shell
aliases and many global packages. It was a source of ideas, not a configuration
to apply unchanged.

| Area | Direction |
| --- | --- |
| WSL | Keep the working default user, systemd, Windows interoperability, SSH-agent integration and generated networking. Rely on NixOS-WSL defaults unless an explicit override is needed. |
| System | Keep flakes and `nix-ld`; make Docker backend selectable, defaulting to a local rootful daemon. Avoid unrelated services and global development runtimes. |
| Home | Adopt standalone Home Manager, with shared CLI and shell configuration plus small platform/host modules. |
| Editor | Retain `nix-ld` as the first VS Code Remote WSL compatibility approach, with `wget`; validate the other editors separately. |
| Repository extras | Do not blindly import the other user's Git identity, hard-coded paths/timezone, aliases, SSH server, Docker defaults, password policy or global `LD_LIBRARY_PATH`. |

In particular, don't disable the WSL mount guard or change DNS handling merely
because the reference configuration does so. Introduce workarounds only for a
reproducible problem on the current NixOS-WSL version.

## Releases, versions and updates

As of 2026-12-12, [NixOS 26.11](https://nixos.org/blog/announcements/2026/nixos-2611/)
is the latest stable release. Start with `nixos-26.11` and the matching Home
Manager `release-26.11`, plus a pinned, compatible NixOS-WSL input. The system
and standalone home should use the same pinned nixpkgs by default. Keep the
flake lock in version control.

- Make the intended release and all input references easy to find and update
  together. Nix flake input URLs are declared in `flake.nix`; a version
  variable in the output function alone cannot select those inputs.
- Stable refers to the NixOS/nixpkgs release stream, not necessarily the newest
  upstream version of every CLI. Refresh the lock deliberately for security
  fixes and new package versions; review release notes and verify before
  switching. Where a newer agent is essential, allow a narrowly scoped,
  separately pinned package source after verifying availability and licensing.
- Keep `system.stateVersion` at the existing `26.11` during this migration. Set
  the initial Home Manager `home.stateVersion` deliberately when creating the
  home configuration, normally `26.11` for this new home. Neither state version
  is the package release selector or should automatically track upgrades.
- The live system is newer unstable, so switching to 26.11 can be a downgrade,
  not a normal upgrade. First check package/service compatibility and persistent
  state, build without activation, preserve a known-good generation and back up
  important data. Test activation and rollback; do not assume that rolling back
  a generation also reverses stateful data migrations. If the downgrade is not
  safe, retain the pinned unstable system temporarily and choose a tested
  migration path.

## Configuration boundaries

The version-controlled flake exposes reusable system and home builders. Setup
generates a machine-local flake outside the checkout, with a separate persistent
settings file. It exposes the WSL system and standalone home configurations
under `default`. They are built and activated independently; Home Manager is
not imported as a NixOS module. The local flake provides a pinned Home Manager
CLI for bootstrap.

Suggested logical layout, with actual names kept simple:

```text
flake.nix / flake.lock    pinned inputs, host and home outputs
hosts/wsl/                NixOS-WSL, user, Docker, system settings
home/common/              portable shell, Git and common CLI tools
home/linux/               Linux-specific tools and integration
home/darwin/              future macOS-specific additions
```

Keep username, home directory, hostname, platform, Git identity and optional
overrides in machine-local settings, outside the repository. Unspecified
options inherit repository defaults, including changes to those defaults; the
state versions are recorded once instead. Setup never rewrites local settings
on rerun. These values may still be visible in the Nix store and must not
contain secrets. On macOS,
supply the appropriate home path and architecture rather than assuming
`/home/<user>` or Linux packages. Evaluate platform-specific packages and
options only on supported platforms. The same shared modules should be
reusable; identical package availability and OS services across platforms are
not assumed.

System configuration owns systemd services, WSL integration, daemon and user
membership. Home Manager owns user shell, Git configuration and user-facing
CLI packages. Project flakes own language and project toolchains. Avoid
installing the same tool in multiple layers without a reason; document PATH
precedence when a project supplies its own version.

## Shell and command-line baseline

Use the [dev containers common-utils feature](https://github.com/devcontainers/features/tree/main/src/common-utils)
as a behavioral and utility baseline, not a byte-for-byte copy of a
Debian-specific installer. Its defaults install zsh and Oh My Zsh but do not
make zsh the default shell. Use Bash as the initial system and login default,
and install and configure zsh for interactive project work. Make the default
shell easy to change per host/user without changing shared configuration.
Configure both shells declaratively; do not fetch shell plugins at login.

Enter project environments explicitly, for example with `nix develop -c zsh`
when a project provides a flake, or by selecting zsh as the editor's project
terminal profile. `nix develop` alone does not select zsh. Avoid automatically
changing shells on `cd`, which can create nested shells and surprise scripts.
Dev containers are separate environments: their images or features must provide
and configure zsh independently.

Provide, subject to platform availability:

- Bash completion, Git, OpenSSH client, CA certificates, `curl`, `wget`,
  `rsync`, `jq`, `less`, `tree`, `zip`, `unzip`, `xz`, and `bzip2`.
- Common inspection tools such as `procps`, `htop`, `lsof`, `strace` on Linux,
  and networking utilities where useful. Use platform equivalents where needed.
- Agent-friendly search and file navigation: `ripgrep` and `fd`; `gh` for
  GitHub workflows. Preserve standard commands and semantics rather than
  replacing `find`, `grep`, or `cat` with incompatible aliases.
- A minimal editor for recovery, and a consistent UTF-8 locale, prompt,
  completion and history. No welcome text, directory changes, network calls,
  interactive prompts or agent startup in non-interactive shells: these can
  break remote editors and automated commands.

Use declarative configuration for portable shell behavior. Avoid the reference
aliases that shadow privileged commands or start an SSH agent per invocation.
Retain WSL's existing SSH-agent integration instead. Git identity is supplied
in machine-local settings; project-local Git configuration can override it.
Keep tokens, private keys and other secrets out of the repository and Nix store.
Home Manager should manage only files the user intends it to own, with existing
files inspected and backed up before activation.

## Containers and agents

Provide one explicit Docker backend choice:

- **Default: rootful Docker inside WSL**, using the NixOS Docker service.
- **Alternative: Docker Desktop integration**, using NixOS-WSL's integration
  and Docker Desktop's WSL integration on Windows.

Install the necessary CLI and Compose support for the selected backend. Only
enable one backend at a time; do not also enable the reference rootless
daemon. Switching backends may expose different images, containers, volumes
and Docker contexts; it must not delete or silently migrate either backend's
data. Validate startup, the selected socket/context, Compose, bind mounts and
dev-container builds for each backend that is configured.

Access to a local rootful Docker socket effectively grants root-equivalent
access on the WSL machine. Choose explicitly between convenient CLI use via
the `docker` group and requiring `sudo`; do not grant it silently. NixOS-WSL's
Docker Desktop integration currently adds the default WSL user to that group,
so review and disclose the effective permissions when selecting that backend.
This is especially important for coding agents: Docker socket access, bind
mounts and host credentials can defeat an apparent container boundary. Agent
tool approvals and isolated project environments should remain deliberate
rather than assumed safe.

Make agent CLIs such as Claude Code and GitHub Copilot CLI opt-in or individually
selectable, installed as Nix packages where maintained and functional. Verify
the exact package, platform, licensing, authentication and runtime behavior at
the chosen pin. If an official tool is not packaged or is too stale, document
and explicitly approve its alternative installation and update method rather
than silently running a download script. Authentication remains per-user and
outside declarative store contents. Avoid global language SDKs solely for
agents when a packaged CLI supplies its own runtime.

## Windows editors and remote access

- **VS Code Remote WSL:** keep the existing `nix-ld` approach and install
  `wget`, following the [NixOS-WSL guidance](https://nix-community.github.io/NixOS-WSL/how-to/vscode.html).
  Verify connection, terminals, extensions and debugging on real projects.
  Add targeted libraries only when a failure demonstrates the need; avoid a
  global `LD_LIBRARY_PATH` and do not enable a second VS Code server workaround
  by default.
- **Zed:** [Zed documents native WSL folders and SSH remote development](https://zed.dev/docs/remote-development).
  Test native WSL access and its remote server on this NixOS machine. Do not
  assume VS Code's workaround also handles Zed; record any necessary exception.
- **Antigravity:** investigate and test the actual Windows-to-WSL workflow and
  NixOS compatibility before prescribing an integration. Its
  [remote documentation](https://antigravity.google/docs/learn/working-remotely/)
  describes SSH, but that alone does not establish native WSL support.

Remote editors may download and manage their own server binaries even when
their clients run on Windows. Treat these as explicit compatibility
exceptions to the package preference, not as evidence the entire setup is
declarative. Do not enable an incoming SSH server unless a chosen workflow
actually needs one; if needed, scope its exposure and authentication explicitly.
Keep projects in the WSL Linux filesystem for normal development performance;
Windows filesystem interoperability remains available.

### VS Code compatibility alternatives

- **`nix-ld` (preferred starting point):** provides the conventional Linux
  dynamic-loader path and library lookup for unpatched executables across the
  system. VS Code's downloaded server can run without rewriting its Node
  binary. It also helps other foreign binaries, but its wider effect can impact
  other programs and it does not fix every native extension or missing library.
- **Reference repository's
  [`nixos-vscode-server`](https://github.com/nix-community/nixos-vscode-server):**
  uses a user service to monitor and modify VS Code server installations.
  At the revision pinned by this repository, its default mode wraps the server
  Node executable and patches server ELF binaries; the default still uses
  VS Code's downloaded Node rather than necessarily replacing it with a Nix
  package. It can instead use a specified Nix Node package, or an optional FHS
  environment for more extensions. The FHS mode has trade-offs, including
  different terminal behavior and problematic setuid support.

The module is more targeted but adds a watcher, installation-layout and
update dependencies, and can race with server installation. Its upstream
documentation describes support as experimental and says WSL is not yet
working out of the box. The reference repository also enables `nix-ld`, so it
does not actually demonstrate the module as an independent replacement.
NixOS-WSL recommends `nix-ld` as its more robust option, although its alternative
patching module is not the same module used by this repository. Compare the
approaches with real VS Code Remote WSL connections and extensions before
switching; use the community module only if a specific problem justifies it.

## Delivery and acceptance

1. Inventory the live machine, confirm the release migration is safe and back
   up the existing `/etc/nixos` configuration and important user data. Preserve
   the working NixOS generation.
2. Introduce the host and standalone home outputs incrementally, with pinned
   inputs and explicit host/user parameters. Build both before activation.
   Bootstrap Home Manager from the pinned flake, not a global channel.
3. Activate the system and home separately, with a documented recovery path
   for each. Check the home activation for conflicting existing files first.
4. Verify after a fresh WSL restart: default user, systemd, DNS, Windows
   interoperability and SSH agent; the selected Docker backend and Compose;
   Bash login, zsh project environments and non-interactive shells; Git/`gh`
   and the selected agent CLIs; and opening a project in VS Code Remote WSL.
   Test Zed and Antigravity separately and record whether they work or what
   remains unresolved. Test the alternative Docker backend when available,
   including safe switching without loss of backend data.
5. Test a representative project's flake without globally installing its
   language SDK. Check that the selected package versions correspond to the
   committed lock and that system and home rollbacks are usable. Future
   macOS support should have at least evaluation/build checks on the target
   architecture before it is claimed to work.

### Decisions to make during implementation

- Desired prompt/history preferences and how each editor selects a project
  zsh terminal.
- Whether Zed or Antigravity actually requires an incoming SSH service after
  testing their native WSL workflows.
