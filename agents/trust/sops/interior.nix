{
  bound,
  inputs,
  pkgs,
  lib,
  ...
}: let
  claims = lib.sort builtins.lessThan (lib.attrNames bound."secret:claim");
  hasSopsNix = inputs ? sops-nix;
in {
  nixos =
    {
      environment.systemPackages = [pkgs.sops pkgs.age];
      environment.etc."verft/trust-sops.json".text = builtins.toJSON {
        keyPath = "/persist/var/lib/sops-nix/key.txt";
        policyEngine = "cedar-l3plus";
        materializedSecrets = claims;
      };
    }
    // lib.optionalAttrs hasSopsNix {
      imports = [inputs.sops-nix.nixosModules.sops];
      sops.age.keyFile = lib.mkDefault "/persist/var/lib/sops-nix/key.txt";
    };
}
