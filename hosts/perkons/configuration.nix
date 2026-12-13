{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  user,
  ...
}:

let
  # Use Google's Linux release for agy until the pinned nixpkgs catches up.
  antigravityCli = pkgs-unstable.antigravity-cli.overrideAttrs (
    final: previous: {
      version = "1.5.30";
      passthru = previous.passthru // {
        wholeVersion = "${final.version}-6546581994995712";
      };
      src = pkgs-unstable.fetchurl {
        url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${final.passthru.wholeVersion}/linux-x64/cli_linux_x64.tar.gz";
        hash = "sha512-3lKllDd3gQBc+W4oc24V+eGYq+xsRzo2ato8lgcnmNN6YyfIr05il+m62l86FBnGhliNhdCaxZo4M1Ul2Z3IaA==";
      };
    }
  );
in
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/common.nix
    ../../modules/desktop-wayland.nix
    ../../modules/desktop-hyprland.nix
    ../../modules/nvidia.nix
    ../../modules/ollama.nix
    ../../modules/opencode-companion.nix
    ../../modules/llama-heavy.nix
    ../../modules/audio.nix
    ../../modules/bluetooth.nix
    ../../modules/printing.nix
    ../../modules/networking.nix
    ../../modules/dictation.nix
    ../../modules/dev.nix
    ../../modules/media.nix
    ../../modules/apps.nix
    ../../modules/oom-protection.nix
    ../../modules/wagerbabe-a02c-runtime.nix
    ../../modules/wagerbabe-lab-limits.nix
  ];

  home-manager.users.${user} = {
    # Zen through its home-manager module so Stylix themes it; the module pins
    # this host's existing profile path, so it stays a perkons choice.
    imports = [
      ../../home/zen.nix
      ../../home/acira.nix
    ];
    home.packages = [
      pkgs-unstable.antigravity-ide
      antigravityCli
      pkgs.libsecret
      pkgs.glib.bin
    ];
  };

  networking.hostName = "perkons";

  services.usbmuxd.enable = true;

  # Larger console font for the high-resolution display and fallback TTYs.
  console = {
    font = "ter-v24n";
    packages = [ pkgs.terminus_font ];
    earlySetup = true;
  };

  # perkons's greeter runs Ly's colour-mixing shader (cobalt, deep navy, black),
  # as it did before the monogram; usins keeps the monogram. See
  # local.ly.animation in modules/desktop-wayland.nix.
  local.ly.animation = "colormix";

  # The monitors are external, so brightnessctl has nothing to drive: drop
  # Ly's brightness keys rather than show dead hints. usins keeps them.
  services.displayManager.ly.settings = {
    brightness_down_key = "null";
    brightness_up_key = "null";
  };

  # Ollama — high tier: RTX 5070 (12GB VRAM) + 64GB RAM (see modules/ollama.nix)
  local.ollamaTier = "high";

  system.stateVersion = "25.11";
}
