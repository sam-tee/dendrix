{
  inputs = {
    cliproxy-usage-ntfy = {
      url = "git+https://git.samtee.uk/Cuppa/cliproxy-usage-ntfy.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    comin = {
      url = "github:nlewo/comin";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
      };
    };
    copyparty = {
      url = "github:9001/copyparty";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deploy-py = {
      url = "git+https://git.samtee.uk/Cuppa/deploy-py.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    helium = {
      url = "github:amaanq/helium-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    iio-hyprland = {
      url = "github:ThorTuwy/lua-iio-hyprland";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nhw = {
      url = "git+https://git.samtee.uk/Cuppa/nhw.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    nixpkgs-pr-tracker = {
      url = "git+https://git.samtee.uk/Cuppa/nixpkgs-pr-tracker.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nura-nix = {
      url = "git+https://git.samtee.uk/Cuppa/nura-nix.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    phonecam = {
      url = "git+https://git.samtee.uk/Cuppa/phonecamd.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    searchix = {
      url = "git+https://git.samtee.uk/Cuppa/searchix.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sports-ntfy = {
      url = "git+https://git.samtee.uk/Cuppa/sports-ntfy.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Both pinned: modules/ai/agent-screens.nix imports files from inside them,
    # so an unattended update could break the nightly build.
    t3os = {
      url = "github:pingdotgg/t3os/v0.0.6";
      flake = false;
    };
    t3os-nix = {
      url = "github:HaukeSchnau/t3os-nix/59f7e7c548b9adb9289edf275beb7f17e8c8f1e7";
      flake = false;
    };
    teacup = {
      url = "git+https://git.samtee.uk/Cuppa/teacup.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: let
    inherit (import ./lib/importTree.nix {}) importTree;
    lib = inputs.nixpkgs.lib.extend (final: _:
      importTree ./lib
      |> map (file:
        import file {
          lib = final;
          inherit inputs;
          inherit (inputs) self;
        })
      |> builtins.foldl' (acc: helpers: acc // helpers) {});
  in
    inputs.flake-parts.lib.mkFlake {
      inherit inputs;
      specialArgs = {inherit lib;};
    } {
      imports = importTree [./hosts ./modules ./options ./vars];
    };
}
