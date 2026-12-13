# Dev box vision

Build a reproducible development environment for NixOS-WSL, with a shared Home
Manager configuration that also runs standalone on Linux and macOS. Windows is
supported through WSL, not natively. The [README](README.md) describes the setup.

## Principles

- Keep machine settings outside the checkout; let unspecified settings inherit
  repository defaults. Never store secrets in Nix settings or the Nix store.
- Use flakes and a configurable stable release. Pin inputs and update them
  deliberately. State versions record the original installations and must not
  follow package upgrades.
- Prefer maintained Nix packages. Project flakes, rather than the machine,
  should provide language runtimes and project-specific dependencies.
- Build before switching. On WSL, activate system and home together; elsewhere,
  activate standalone Home Manager. Check warnings and file conflicts first.
- Keep the working WSL defaults unless a reproducible issue requires a change.

## Environment

- **Shell:** Bash by default, with zsh, Oh My Zsh, the Git plugin and the
  `robbyrussell` theme available for project work. Project shells are entered
  explicitly; dev containers configure their own shells.
- **Tools:** Git, GitHub CLI, common file and network utilities, and separately
  configurable agent CLIs. Git identity is machine-local and can be overridden
  by project Git settings or shell environment variables.
- **Containers:** rootful Docker inside WSL by default, with Docker Desktop
  integration as an alternative. Docker group access is root-equivalent.
  Switching backends does not migrate or delete images and volumes.
- **Editors:** use `nix-ld` and `wget` as the starting point for VS Code Remote
  WSL. Its remote server may be downloaded by VS Code rather than installed
  from Nix. Add compatibility workarounds only for demonstrated failures.

## Migration and validation

Switching from unstable to stable can be a downgrade. Back up important data,
preserve a known-good system generation, review release notes and verify that
stateful services can be migrated safely. A generation rollback does not undo
data migrations.

After activation, verify WSL networking, Windows interoperability and the SSH
agent; Docker and Compose; shell startup and Git; and the chosen agent and
editor workflows. Test a representative project flake. Verify the system
rollback procedure on WSL and Home Manager rollback on standalone platforms.

VS Code extensions, Zed, Antigravity editor integration, Docker Desktop
switching and macOS have not been validated on actual devices. Investigate
their requirements before adding services or compatibility modules.
