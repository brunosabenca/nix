{
  username,
  ...
}:
{
  config.home-manager.users.${username} =
    {
      pkgs,
      config,
      ...
    }:
    let
      # Clone of https://github.com/boot-industries/claudezilla (managed by hand).
      repo = "${config.home.homeDirectory}/git/claudezilla";

      # Replaces the installer's host/run.sh. node comes from nixpkgs, so the
      # path stays valid across rebuilds.
      host = pkgs.writeShellScript "claudezilla-host" ''
        exec ${pkgs.nodejs_22}/bin/node ${repo}/host/index.js "$@"
      '';
    in
    {
      # The extension itself is installed from AMO (not in rycee's firefox-addons).
      # The MCP server is registered imperatively:
      #   claude mcp add --scope user claudezilla -- node ~/git/claudezilla/mcp/server.js
      home.file.".mozilla/native-messaging-hosts/claudezilla.json".text = builtins.toJSON {
        name = "claudezilla";
        description = "Claude Code Firefox browser automation bridge";
        path = "${host}";
        type = "stdio";
        allowed_extensions = [ "claudezilla@boot.industries" ];
      };
    };
}
