{
  bound,
  pkgs,
  lib,
  ...
}: let
  targets = lib.sort builtins.lessThan (lib.mapAttrsToList (_: v: v.path) bound."state:backup");
  repos = lib.sort builtins.lessThan (lib.attrNames bound."backup:offhost");
  keepDaily = 21;
  wormLockDays = 14;
in
  assert keepDaily > wormLockDays; {
    nixos = {
      environment.systemPackages = [pkgs.restic];
      environment.etc."verft/restic-plan.json".text = builtins.toJSON {
        inherit keepDaily wormLockDays repos;
        paths = targets;
      };
    };
  }
