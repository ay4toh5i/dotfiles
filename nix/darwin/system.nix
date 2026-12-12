{ config, inputs, pkgs, ... }:
{
  nixpkgs.hostPlatform = "aarch64-darwin";

  nixpkgs.overlays = [
    (import ../overlays/markraft.nix)
    # Keep TLS packages current without moving the rest of the system to master.
    (final: _:
      let
        tls = inputs.nixpkgs-tls.legacyPackages.${final.stdenv.hostPlatform.system};
      in
      {
        inherit (tls) curl cacert;
      })
  ];

  environment.systemPackages = [
    pkgs.curl
    pkgs.cacert
    pkgs.markraft
  ];
  environment.variables.CURL_CA_BUNDLE = "/etc/ssl/certs/ca-certificates.crt";

  system = {
    stateVersion = 6;
    defaults = {
      NSGlobalDomain = {
        AppleInterfaceStyle = "Dark";

        # keyboard
        KeyRepeat = 2;
        InitialKeyRepeat = 15;
        ApplePressAndHoldEnabled = false;
        NSAutomaticSpellingCorrectionEnabled = true;
        NSAutomaticCapitalizationEnabled = true;
        NSAutomaticPeriodSubstitutionEnabled = false;
        NSAutomaticDashSubstitutionEnabled = true;
        NSAutomaticQuoteSubstitutionEnabled = true;

        # trackpad
        "com.apple.mouse.tapBehavior" = 1; # Configures the trackpad tap behavior. Mode 1 enables tap to click.

        # scroll
        AppleScrollerPagingBehavior = true;
      };
      finder = {
        AppleShowAllFiles = true;
        AppleShowAllExtensions = true;
        ShowStatusBar = true;
        ShowPathbar = true;
        ShowHardDrivesOnDesktop = false;
        ShowExternalHardDrivesOnDesktop = false;
        ShowRemovableMediaOnDesktop = true;
        ShowMountedServersOnDesktop = false;
        NewWindowTarget = "Home";
      };
      dock = {
        autohide = true;
        show-recents = false;
        orientation = "left";
        magnification = true;
        showMissionControlGestureEnabled = true;
      };
      trackpad = {
        Clicking = true;
        Dragging = true;
        DragLock = false;
        TrackpadThreeFingerDrag = false; # Disable three-finger drag
        TrackpadTwoFingerDoubleTapGesture = true;
        TrackpadRightClick = true;
      };
    };
    keyboard = {
      enableKeyMapping = true;
      remapCapsLockToControl = true;
    };
  };

  services.openssh = {
    extraConfig = ''
      PermitRootLogin no
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      PubkeyAuthentication yes
      AllowUsers ${config.system.primaryUser}
    '';
  };

  users.users.${config.system.primaryUser} = {
    openssh.authorizedKeys.keys = [
      "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBPlsTDTwoXr0yRw4hoXeVgAAFQ6MN/MPUAI36gIdze10N3S5lQFa03N6SubnQAeu05sGYC53Lh1kw4XjBK1OP80="
    ];
  };
}
