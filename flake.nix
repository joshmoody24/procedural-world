{
  description = "Wildlife Preserve - Godot + Rust (godot-rust) dev environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, rust-overlay }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ rust-overlay.overlays.default ];
      };
      rustToolchain = pkgs.rust-bin.stable.latest.default.override {
        extensions = [ "rust-src" "rust-analyzer" ];
      };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = [
          rustToolchain
          pkgs.godot
          pkgs.pkg-config
          pkgs.clang
          pkgs.cargo-watch
        ];

        shellHook = ''
          echo "Wildlife Preserve dev shell"
          echo "  Rust: $(rustc --version)"
          echo "  Cargo: $(cargo --version)"
        '';
      };
    };
}
