{
  description = "Build and run trans_bf";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    { nixpkgs, flake-utils, ... }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
      in
      {
        packages.default = pkgs.stdenvNoCC.mkDerivation {
          pname = "trans_bf";
          version = "0.0.0";
          src = pkgs.lib.sourceFilesBySuffices ./. [
            ".b"
            ".zig"
            ".zon"
          ];

          nativeBuildInputs = [ pkgs.zig_0_17 ];
          meta.mainProgram = "trans_bf";
        };
      }
    );
}
