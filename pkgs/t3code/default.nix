{
  lib,
  t3code,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpm_12,
  stdenv,
}:
let
  sources = lib.importJSON ./sources.json;
  # Upstream v0.1.16 has apps/server/package.json referencing "undici": "catalog:"
  # while pnpm-lock.yaml pins 8.12.4 directly.
  fixLockfile = ''
    substituteInPlace apps/server/package.json \
      --replace-quiet '"undici": "catalog:"' '"undici": "8.12.4"'
  '';
  unwrapped = t3code.unwrapped.overrideAttrs (old: rec {
    inherit (sources) version;
    src = fetchFromGitHub {
      owner = "pingdotgg";
      repo = "t3code";
      tag = "v${version}";
      hash = sources.srcHash;
    };
    postPatch =
      builtins.replaceStrings [ "--replace-fail" ] [ "--replace-quiet" ] (old.postPatch or "")
      + "\n"
      + fixLockfile;
    pnpmDeps = fetchPnpmDeps {
      inherit (old) pname pnpmWorkspaces;
      inherit version src;
      postPatch = fixLockfile;
      pnpm = pnpm_12;
      fetcherVersion = 4;
      hash = sources.pnpmHash;
    };
  });
  base = t3code.override { t3code-unwrapped = unwrapped; };
  resourceMonitor = base.resourceMonitor.overrideAttrs {
    cargoHash = sources.resourceMonitorCargoHash;
  };
in
(base.override { t3code-resource-monitor = resourceMonitor; }).overrideAttrs (old: {
  # Electron does not load libstdc++ before node-pty's native addon.
  buildCommand = old.buildCommand + ''
    wrapProgram "$out/bin/t3code-desktop" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ stdenv.cc.cc.lib ]}"

    # Native Wayland windows use this app ID. Match it in the desktop entry
    # so Pond/Quickshell can associate the window with the installed icon.
    # Replace symlinkJoin's link before editing; the unwrapped output is immutable.
    desktopFile="$out/share/applications/t3code.desktop"
    rm "$desktopFile"
    cp "${unwrapped}/share/applications/t3code.desktop" "$desktopFile"
    chmod u+w "$desktopFile"
    substituteInPlace "$desktopFile" \
      --replace-fail 'StartupWMClass=t3code' 'StartupWMClass=com.t3tools.T3Code'
  '';
})
