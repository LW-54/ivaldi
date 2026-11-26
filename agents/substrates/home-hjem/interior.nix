{
  bound,
  inputs,
  ...
}: let
  user = bound."config:primary-user".name;
in {
  nixos = {
    imports = [
      inputs.hjem.nixosModules.default
    ];
    users.users.${user} = {
      isNormalUser = true;
      home = "/home/${user}";
    };
    hjem.users.${user} = {
      enable = true;
      files.".config/verft/README".text = "Managed by Ivaldi + Verft (sealed feel-co/hjem).\n";
    };
  };
}
