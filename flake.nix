{
  description = "sandbox-images: the microVM images for tunneld.it's sandboxes";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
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
            actionlint
            shellcheck
          ];
        };
      });

      formatter = forEachSystem (pkgs: pkgs.nixfmt);
    };
}
