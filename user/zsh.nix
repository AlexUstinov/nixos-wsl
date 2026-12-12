{ ... }:

{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    history = {
      ignoreDups = true;
      ignoreSpace = true;
    };
  };
}
