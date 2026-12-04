{
  description = "GitHub CLI extension to generate a daily report (nippou)";

  nixConfig = {
    extra-substituters = [ "https://ryoppippi.cachix.org" ];
    extra-trusted-public-keys = [
      "ryoppippi.cachix.org-1:b2LbtWNvJeL/qb1B6TYOMK+apaCps4SCbzlPRfSQIms="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # No nixpkgs follows: on its own nixpkgs, repo-hooks' hk matches the build on ryoppippi.cachix.org instead of compiling locally.
    repo-hooks.url = "github:x-ryoppippi/repo-hooks.nix";
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      flake-parts,
      treefmt-nix,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ inputs.repo-hooks.flakeModules.default ];

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      flake = {
        overlays.default = final: prev: {
          gh-nippou = final.callPackage (
            { buildGoModule }:
            buildGoModule {
              pname = "gh-nippou";
              version = if self ? shortRev then self.shortRev else "dev";

              src = self;

              subPackages = [ "." ];

              vendorHash = "sha256-opwkvZURynI5iWAOX5TyHMt2oTqWZ+OeYcXqI+7owZk=";

              ldflags = [
                "-s"
                "-w"
                "-X main.version=${if self ? shortRev then self.shortRev else "dev"}"
              ];

              meta = with final.lib; {
                description = "GitHub CLI extension to generate a daily report (nippou)";
                homepage = "https://github.com/ryoppippi/gh-nippou";
                license = licenses.mit;
                maintainers = with maintainers; [ ryoppippi ];
              };
            }
          ) { };
        };
      };

      perSystem =
        { config, pkgs, ... }:
        let
          treefmtEval = treefmt-nix.lib.evalModule pkgs ./treefmt.nix;
          treefmt = pkgs.lib.getExe treefmtEval.config.build.wrapper;
        in
        {
          formatter = treefmtEval.config.build.wrapper;

          checks.formatting = treefmtEval.config.build.check self;

          repo-hooks.settings.hooks.pre-commit = {
            fix = true;
            stash = "git";
            steps.treefmt = {
              glob = "**/*";
              check = "${treefmt} --fail-on-change --no-cache {{files}}";
              fix = "${treefmt} {{files}}";
            };
          };

          packages.default = (pkgs.extend self.overlays.default).gh-nippou;

          apps.update-vendor-hash = {
            type = "app";
            program = pkgs.lib.getExe (
              pkgs.writeShellApplication {
                name = "update-vendor-hash";
                runtimeInputs = [ pkgs.nix-update ];
                text = ''
                  nix-update --flake --version=skip default
                '';
              }
            );
          };

          devShells.default = pkgs.mkShell {
            buildInputs = with pkgs; [
              go
              gopls
              gotools
              go-tools
              just
              config.repo-hooks.runner
            ];
            inherit (config.repo-hooks) shellHook;
          };
        };
    };
}
