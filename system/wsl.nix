{ settings, ... }:

{
  wsl = {
    enable = true;
    defaultUser = settings.username;
    ssh-agent.enable = true;
  };
}
