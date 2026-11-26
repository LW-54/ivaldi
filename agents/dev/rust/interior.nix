{pkgs, ...}: {
  devPackages = [pkgs.cargo pkgs.rustc pkgs.clippy pkgs.rustfmt pkgs.cargo-deny];
}
