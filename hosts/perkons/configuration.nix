{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  user,
  ...
}:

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
      pkgs-unstable.antigravity-cli # `agy` terminal agent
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
