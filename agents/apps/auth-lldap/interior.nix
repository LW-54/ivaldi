{...}: {
  nixos = {
    services.lldap = {
      enable = true;
      silenceForceUserPassResetWarning = true;
      settings = {
        ldap_host = "127.0.0.1";
        ldap_port = 3890;
        http_host = "127.0.0.1";
        http_port = 17170;
      };
    };
    environment.etc."verft/auth-lldap.json".text = builtins.toJSON {
      ldapListen = "127.0.0.1:3890";
      encapsulatedIn = "auth-stack";
    };
  };
}
