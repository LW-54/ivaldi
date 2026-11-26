{
  bound,
  pkgs,
  lib,
  ...
}: let
  tailnet = bound."config:tailnet".value;
  routes = bound."http:route";
  caddyfileText = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (_k: route: ''
      ${route.subdomain}.${tailnet} {
        reverse_proxy 127.0.0.1:${toString route.port}
      }
    '')
    routes
  );
  caddyfile = pkgs.writeText "caddy-mesh.Caddyfile" ''
    {
      admin off
    }
    ${caddyfileText}
  '';
in {
  nixos = {
    environment.etc."verft/caddy-mesh-routes.json".text = builtins.toJSON (
      lib.mapAttrs (_k: route: {
        fqdn = "${route.subdomain}.${tailnet}";
        upstream = "127.0.0.1:${toString route.port}";
        tls = "tailscale-get-certificate";
        zone = "mesh";
      })
      routes
    );
    systemd.services.caddy-mesh = {
      description = "Private Tailnet Reverse Proxy (caddy-mesh)";
      after = ["network-online.target" "tailscaled.service"];
      wants = ["tailscaled.service"];
      serviceConfig = {
        ExecStart = "${pkgs.caddy}/bin/caddy run --config ${caddyfile} --adapter caddyfile";
        DynamicUser = true;
        Restart = "on-failure";
        MemoryMax = "96M";
        ProtectSystem = "strict";
        PrivateTmp = true;
      };
    };
  };
}
