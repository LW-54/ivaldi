{
  bound,
  inputs,
  pkgs,
  lib,
  ...
}: let
  cdns = lib.sort builtins.lessThan (lib.mapAttrsToList (_: c: c.url) bound."cache:cdn");
  hasVerft = inputs ? verft;
  verftPullPkg =
    if hasVerft
    then [inputs.verft.packages.${pkgs.stdenv.hostPlatform.system}.verft-pull]
    else [];
in {
  nixos = {
    environment.systemPackages = verftPullPkg;
    nix.settings = {
      extra-substituters = cdns;
      fallback = true;
      connect-timeout = 5;
    };
    systemd.tmpfiles.rules = [
      "d /var/lib/verft-pull 0750 root root -"
    ];
    environment.etc."verft/pull-rollback-probes.json".text =
      builtins.toJSON (lib.sort builtins.lessThan (lib.attrNames bound."critical-probes"));
  };
}
