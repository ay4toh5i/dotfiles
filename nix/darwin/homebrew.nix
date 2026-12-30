{ ... }:
{
  homebrew = {
    enable = true;

    onActivation = {
      cleanup = "zap";
      autoUpdate = true;
      upgrade = true;
    };

    taps = [
      "homebrew/bundle"
      "hiro-o918/tap"
      "largemodgames/spotatui"
      {
        name = "sanemat/font";
        trusted = true;
      }
      {
        name = "arto-app/tap";
        trusted = true;
      }
      {
        name = "yksr-melt/meltype";
        clone_target = "https://github.com/yksr-melt/Meltype.git";
        trusted = true;
      }
    ];

    brews = [
      "crit"
      "duckdb"
      "herdr"
      "hiro-o918/tap/rinkaku"
      "ollama"
      "largemodgames/spotatui/spotatui"
      "mise"
    ];

    casks = [
      "alt-tab"
      "android-studio"
      "arto"
      "chatgpt"
      "cleanshot"
      "claude"
      "font-0xproto-nerd-font"
      "font-hackgen-nerd"
      "font-plemol-jp-nf"
      "font-udev-gothic-nf"
      "font-moralerspace"
      "font-symbols-only-nerd-font"
      "gitify"
      "ghostty"
      "google-chrome"
      "homerow"
      "karabiner-elements"
      "keycastr"
      "ladybird"
      "lm-studio"
      "macskk"
      "omlx"
      "openframeworks"
      "postman"
      "raycast"
      "rectangle-pro"
      "secretive"
      "spotify"
      "tableplus"
      "thaw@beta"
      "thebrowsercompany-dia"
      "tinycast"
      "yksr-melt/meltype/meltype"
      "zoom"
    ];
  };
}
