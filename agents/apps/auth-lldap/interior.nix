{
  bound,
  lib,
  ...
}: let
  domain = bound."config:domain".value;
  baseDn = lib.concatMapStringsSep "," (part: "dc=${part}") (lib.splitString "." domain);
in {
  nixos = {
    services.lldap = {
      enable = true;
      silenceForceUserPassResetWarning = true;
      environment = {
        LLDAP_JWT_SECRET_FILE = "/run/secrets/lldap-jwt";
      };
      settings = {
        ldap_host = "127.0.0.1";
        ldap_port = 3890;
        ldap_base_dn = baseDn;
        ldap_user_pass_file = "/run/secrets/lldap-admin-pass";
        http_host = "127.0.0.1";
        http_port = 17170;
        http_url = "https://auth.${domain}";
      };
    };
    environment.etc."verft/auth-lldap.json".text = builtins.toJSON {
      ldapListen = "127.0.0.1:3890";
      ldapBaseDn = baseDn;
      encapsulatedIn = "auth-stack";
    };
  };
}
