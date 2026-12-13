{ lib, settings, ... }:

{
  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      user = { useConfigOnly = true; }
        // lib.optionalAttrs (settings.git.name != null) { inherit (settings.git) name; }
        // lib.optionalAttrs (settings.git.email != null) { inherit (settings.git) email; };
      init.defaultBranch = "main";
      push.autoSetupRemote = true;
    };
  };
}
