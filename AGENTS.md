# nix-config — NixOS flake

Flake-parts layout. This repo defines the entire system (perkons, plus the usins laptop) + home-manager config.

## Layout

- `flake.nix` / `parts/` — flake outputs (hosts in `parts/hosts.nix`, templates in `parts/templates.nix`)
- `hosts/` — per-machine config
- `modules/` — NixOS system modules (desktop, nvidia, ollama, oom-protection, ...)
- `home/` — home-manager modules (tools, shell, neovim, tmux, niri, hyprland, ...)
- `templates/` — `nix flake init -t ~/nix-config#<lang>` dev-shell templates
- `scripts/`, `home/scripts/`, `config/`, `wallpaper/` — non-Nix assets referenced by modules

## Validation and activation

Validate the checkout you edited. From its root, `nix flake check .` checks the flake. For a system build, use `nh os build --hostname perkons .` or `nh os build --hostname usins .` for the affected output in `parts/hosts.nix`. An implicit hostname selects the build machine. Shared modules can affect both outputs.

Validation needs no sudo. Leave activation to the user. The `nrs` alias in `home/shell.nix` switches from `~/nix-config`, which may differ from the worktree you tested. Identify the tested host and revision in the handoff.

## Conventions

- Format Nix files with `nixfmt` (`nixfmt <file>`; `nixfmt-rfc-style` is its pre-26.05 name).
- New home packages go in `home/tools.nix`; system build deps in `modules/dev.nix`.
- Shell aliases/functions live in `home/shell.nix` — keep `~/.claude/rules/nix-environment.md` in sync when they change.
- Never commit `result` symlinks.
- For package or option questions, check the pinned nixpkgs revision. Use nixos-mcp for discovery and validate against the flake.

## Gotchas

- Desktop sessions: perkons has three Hyprland tiles built from `mkHyprlandLua` in `home/hyprland/compositor.nix`: "Hyprland" (the Waybar daily driver, `hypr/hyprland.lua`), "Hyprland (Caelestia)" (`hypr/hyprland-caelestia.lua`), and "Hyprland (Pond)" (`hypr/hyprland-pond.lua`). The shared compositor config selects shell-specific startup, actions and layer rules; changes outside those selections affect all three. `home/hyprland/` is a directory, not one module. Niri/Noctalia remains on usins only, so its flake inputs are still needed. Ly stays the login manager: colormix on perkons, monogram on usins.
- awww (swww, renamed in nixpkgs 26.05) owns wallpaper in Waybar, Caelestia and usins's Noctalia session. Those sessions retain the `~/wallpaper.png` contract and disable their shells' own wallpaper modules. Pond instead owns its live daylight sky and custom wallpaper state; do not start awww in Pond or overwrite the other sessions' wallpaper when its selection changes. `~/wallpapers` is a managed combined directory, not a runtime-writable folder.
- Pond is pinned and packaged under `pkgs/pond-interface/`; `overlay/` mirrors modified upstream files. Its private Quickshell and native plugins must use one compatible Qt closure. Session helpers live in `home/scripts/pond-session.sh`; never use unscoped process-name kills to stop Pond. See `docs/pond-hyprland.md` and the package README for verification and the explicit Gramercy font fallback.
- Audio: the Arya EQ is a PipeWire filter-chain sink declared in `modules/audio.nix`, not EasyEffects (removed). Sinks are ranked by `priority.session` there, but a `default.configured.audio.sink` entry in `~/.local/state/wireplumber/default-nodes` — written by `wpctl set-default`, pavucontrol, or `hypr-audio-sink` — **overrides that ranking permanently**. If the default sink looks wrong, check that file before touching the priorities.
- Big generated blobs live as real files under `config/`, not inline strings: `config/hyprland/*.css` (waybar + swaync, with the palette emitted alongside as `_auseklis.css` and pulled in via `@import`) and `config/audio/` (the EasyEffects presets the EQ curve was ported from). `hyprland.lua` stays inline — it interpolates ~40 Nix values and templating it would relocate the complexity, not remove it.
- First rebuild after adding a cachix substituter may prompt for trust — expected.
- uv-tool installs are NOT in this flake; manage them with `uv tool upgrade <name>`.
- The ChatGPT/Codex desktop app (`home/codex-desktop.nix`) now uses the pinned `codex-desktop-linux` Nix input plus local preservation patches in `pkgs/codex-desktop/`. Keep Codex Micro, composer dictation, bounded watchers, the native Codex profile, and scope limits intact when updating. The old `~/projects/input-linux/codex-desktop-overlay/` remains as rollback material; do not overwrite it. See `docs/codex-desktop.md` for update verification, the Watchbound post-patchelf metadata repair, and the upstream wrapper diagnostic trap.
