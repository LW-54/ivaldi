{pkgs, ...}: {
  nixos = {
    environment.systemPackages = [pkgs.git-annex];
    environment.etc."verft/git-annex.json".text = builtins.toJSON {
      idleRamMib = 0;
      calmMonotonic = true;
    };
  };
}
