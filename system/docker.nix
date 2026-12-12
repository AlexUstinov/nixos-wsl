{ lib, pkgs, settings, ... }:

{
  virtualisation.docker.enable = settings.dockerBackend == "local";
  wsl.docker-desktop.enable = settings.dockerBackend == "desktop";

  users.users.${settings.username}.extraGroups =
    lib.optional (settings.dockerBackend == "local" && settings.dockerGroupAccess) "docker";

  environment.systemPackages = [ pkgs.docker-compose ]
    ++ lib.optional (settings.dockerBackend == "desktop") pkgs.docker-client;
}
