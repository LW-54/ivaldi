{pkgs, ...}: {
  nixos = {
    environment.systemPackages = [pkgs.niks3];
    services.postgresql = {
      enable = true;
      ensureDatabases = ["niks3"];
      ensureUsers = [
        {
          name = "niks3";
          ensureDBOwnership = true;
        }
      ];
    };
    environment.etc."verft/niks3.json".text = builtins.toJSON {
      listen = "127.0.0.1:5751";
      oidcIssuer = "https://token.actions.githubusercontent.com";
      readPath = "direct-r2-cdn";
    };
  };
}
