{
  lib,
  rustPlatform,
  fetchCrate,
}:
# rust-anything: port an app to Rust one unit at a time, gated against the
# original's recorded behavior. Needs rustc >= 1.97 (nixpkgs 26.05 ships 1.95),
# so tools.nix passes a rustPlatform built from the fenix stable toolchain.
# The agent skill lives outside Nix in ~/.agents/skills/rust-anything.
rustPlatform.buildRustPackage rec {
  pname = "rust-anything";
  version = "5.1.1";

  src = fetchCrate {
    inherit pname version;
    hash = "sha256-IvYIzy/tnmawRlDMIhTvMTQzGH5q14Ufgp0VlcbEGBk=";
  };

  cargoHash = "sha256-CKe70tkDxgqdUCWsE608lo9q1by83A0JVqLJXNqcE00=";

  # The test suite drives node, python, go, java, ruby, etc. toolchains and
  # records real programs; it cannot run in the sandbox.
  doCheck = false;

  meta = {
    description = "Migrate an app to Rust one piece at a time, checked against the original's recorded behavior";
    homepage = "https://rustanything.ai";
    license = with lib.licenses; [
      mit
      asl20
    ];
    mainProgram = "rust-anything";
  };
}
