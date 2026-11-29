{
  description = "zig flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    zig-flake.url = "github:mikastiv/zig-flake";
    zig-flake.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    inputs@{
      self,
      flake-parts,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      perSystem =
        {
          pkgs,
          system,
          inputs',
          ...
        }:

        let
          lib = pkgs.lib;
          fs = lib.fileset;
          zig = pkgs.zig_0_17;
          zls = pkgs.zls_0_17;
          zigPkgs = inputs'.zig-flake.packages.zig_0_17_1;
          runtimeLibs = with pkgs; [
            libusb1
          ];
        in
        {
          devShells.default = pkgs.mkShell {
            buildInputs = runtimeLibs;
            nativeBuildInputs = [
              zig
              zls
            ];

            LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath (runtimeLibs);
          };

          packages.default = zigPkgs.makePackage {
            pname = "flux-pro-display";
            version = "0.1.0";
            meta.mainProgram = "flux-pro-display";
            src = fs.toSource {
              root = ./.;
              fileset = fs.unions [
                ./src
                ./build.zig
                ./build.zig.zon
                ./pci.ids
              ];
            };

            zigReleaseMode = "safe";
            zigFlags = [
              "-Dtarget=${system}-gnu"
              "-Dlibusb-lib=${pkgs.libusb1}/lib"
              "-Dlibusb-include=${lib.getDev pkgs.libusb1}/include"
            ];

            depsHash = "sha256-2kmYOdyKaloSWmsaQgGwQ46VqcoGWuiRj4mdURqxcwY=";
            strictDeps = true;

            buildInputs = runtimeLibs;
            nativeBuildInputs = [ pkgs.autoPatchelfHook ];
          };
        };

      flake = {
        nixosModules.default =
          {
            config,
            lib,
            pkgs,
            ...
          }:
          let
            cfg = config.services.flux-pro-display;
            package = self.packages.${pkgs.stdenv.hostPlatform.system}.default;

            configFile = pkgs.writeText "flux-pro-display.conf" ''
              cpu_vid ${toString cfg.cpu_vid}
              cpu_pid ${toString cfg.cpu_pid}
              gpu_vid ${toString cfg.gpu_vid}
              gpu_pid ${toString cfg.gpu_pid}
            '';
          in
          {
            options.services.flux-pro-display = {
              enable = lib.mkEnableOption "Flux Pro Display";

              cpu_vid = lib.mkOption {
                type = lib.types.ints.unsigned;
                description = "CPU PCI vendor ID.";
              };

              cpu_pid = lib.mkOption {
                type = lib.types.ints.unsigned;
                description = "CPU PCI product ID.";
              };

              gpu_vid = lib.mkOption {
                type = lib.types.ints.unsigned;
                description = "GPU PCI vendor ID.";
              };

              gpu_pid = lib.mkOption {
                type = lib.types.ints.unsigned;
                description = "GPU PCI product ID.";
              };

            };

            config = lib.mkIf cfg.enable {
              environment.systemPackages = [ package ];
              environment.etc."flux-pro-display/config".source = configFile;

              systemd.services.flux-pro-display = {
                description = "Antec Flux Pro Display Service";
                wantedBy = [ "multi-user.target" ];
                startLimitIntervalSec = 0;

                serviceConfig = {
                  Type = "simple";
                  ExecStart = lib.getExe package;
                  Restart = "always";
                  RestartSec = 5;
                  ProtectSystem = "strict";
                  ProtectHome = false;
                  PrivateTmp = true;
                  NoNewPrivileges = true;
                };
              };
            };
          };
      };
    };
}
