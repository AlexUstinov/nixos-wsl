{
  system = "x86_64-linux";
  hostname = "nixos";
  username = "au";
  homeDirectory = "/home/au";

  # State versions describe the initial state, not the current release.
  systemStateVersion = "26.11";
  homeStateVersion = "26.11";

  loginShell = "bash"; # "bash" or "zsh"
  dockerBackend = "local"; # "local" or "desktop"
  dockerGroupAccess = true; # Root-equivalent access to the local Docker daemon.

  agents = {
    claudeCode = true;
    copilotCli = true;
    antigravityCli = true;
  };
}
