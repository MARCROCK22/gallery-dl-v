{
  description = "Port of gallery-dl to the V programming language";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # the commits of tools/build-v.sh
    v-src = {
      url = "github:vlang/v/732691ad59be03097649fb7a51339b3002931119";
      flake = false;
    };
    vc-src = {
      url = "github:vlang/vc/d0261b688ac09f1c0782c66c2060bdec1b54de68";
      flake = false;
    };
  };

  outputs =
    {
      nixpkgs,
      v-src,
      vc-src,
      ...
    }:
    let
      inherit (nixpkgs) lib;
      script = builtins.readFile ./tools/build-v.sh;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
    in
    assert lib.assertMsg (
      lib.hasInfix "v_commit=${v-src.rev}\n" script && lib.hasInfix "vc_commit=${vc-src.rev}\n" script
    ) "flake.nix does not have the commits of tools/build-v.sh";
    {
      packages = lib.genAttrs systems (
        system:
        let
          inherit (nixpkgs.legacyPackages.${system}) callPackage;
          v = callPackage ./nix/v.nix { inherit v-src vc-src; };
        in
        {
          default = callPackage ./nix/package.nix { inherit v; };
          inherit v;
        }
      );
    };
}
