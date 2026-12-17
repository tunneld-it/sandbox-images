{
  description = "sandbox-images: the microVM images for tunneld.it's sandboxes";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # sandbox:nix's tunneld, built from its flake.
    tunneld = {
      url = "github:tunneld-it/tunneld";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      tunneld,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forEachSystem =
        buildOutputs: nixpkgs.lib.genAttrs systems (system: buildOutputs nixpkgs.legacyPackages.${system});
    in
    {
      # sandbox:nix, an OCI image: nix build .#sandbox-nix, then docker load < result.
      packages = forEachSystem (
        pkgs:
        nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          sandbox-nix = pkgs.callPackage ./sandbox/nix {
            tunneld = tunneld.packages.${pkgs.stdenv.hostPlatform.system}.default;
            nixpkgsRev = nixpkgs.rev;
          };
        }
      );

      checks = forEachSystem (pkgs: {
        # check.yml's actionlint, with shellcheck for its run: scripts.
        actionlint =
          pkgs.runCommand "sandbox-images-actionlint"
            {
              nativeBuildInputs = with pkgs; [
                actionlint
                shellcheck
              ];
            }
            ''
              cd ${self}
              actionlint -color .github/workflows/*.yml
              touch $out
            '';
      });

      devShells = forEachSystem (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            podman
            # Prebuild pushes sandbox:nix with it.
            skopeo
            actionlint
            shellcheck
          ];
        };
      });

      formatter = forEachSystem (pkgs: pkgs.nixfmt);
    };
}
