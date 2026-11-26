{bound, ...}: let
  domain = bound."config:domain".value;
in {
  nixos = {
    services.ntfy-sh = {
      enable = true;
      settings = {
        base-url = "https://ntfy.${domain}";
        listen-http = "127.0.0.1:2586";
      };
    };
    environment.etc."verft/notify-ntfy.json".text = builtins.toJSON {
      baseUrl = "https://ntfy.${domain}";
      listen = "127.0.0.1:2586";
    };
  };
}
