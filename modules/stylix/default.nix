{
  pkgs,
  config,
  ...
}:
{
  stylix = {
    enable = true;
    autoEnable = false;
    # nixpkgs unstable is on 27.05 but upstream Stylix master still declares
    # 26.11 (2026-12-17). Remove once Stylix bumps its release.
    enableReleaseChecks = false;
    image = config.lib.stylix.pixel "base0A";
    base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
    fonts = {
      serif.name = "Noto Serif";
      sansSerif.name = "Noto Sans";
      monospace.name = "JetBrains Mono NF";

      sizes = {
        terminal = 12;
        applications = 10;
        popups = 10;
        desktop = 10;
      };
    };
  };
}
