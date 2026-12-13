{ lib }:

{ system, platform, username, hostname, homeDirectory, configHome, systemStateVersion, homeStateVersion, gitName, gitEmail }:

let
  settings = {
    inherit system platform username hostname homeDirectory;
  }
  // lib.optionalAttrs (configHome != "${homeDirectory}/.config") { inherit configHome; }
  // lib.optionalAttrs (systemStateVersion != "") { systemStateVersion = systemStateVersion; }
  // lib.optionalAttrs (homeStateVersion != "") { homeStateVersion = homeStateVersion; }
  // lib.optionalAttrs (gitName != "" || gitEmail != "") {
    git = lib.optionalAttrs (gitName != "") { name = gitName; }
      // lib.optionalAttrs (gitEmail != "") { email = gitEmail; };
  };
in
  ''
    # Machine-local overrides. Remove an option to inherit the repository default.
    # See lib/settings.nix in the checkout for available options.
  '' + lib.generators.toPretty { } settings + "\n"
