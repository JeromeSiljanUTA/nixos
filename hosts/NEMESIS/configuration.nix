{
  config,
  lib,
  pkgs,
  ...
}: {
  nix.settings.experimental-features = ["nix-command" "flakes"];

  imports = [
    ./hardware-configuration.nix
    ../../common/utils/utils.nix
    ../../common/ci/woodpecker.nix
  ];
  boot.loader.systemd-boot.enable = false;
  boot.loader.grub.enable = true;
  boot.loader.grub.device = "nodev";
  boot.loader.grub.useOSProber = false;
  boot.loader.grub.efiSupport = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.efi.efiSysMountPoint = "/boot";

  networking.hostName = "NEMESIS";
  networking.firewall.checkReversePath = false;

  networking.firewall.allowedTCPPorts = [22 80 81 2222 3000 5000 8000 8001 8002 8003 8084 8096 8123 9091 29170 8555];
  networking.firewall.allowPing = true;

  # Matter/Thread discovery is mDNS on the LAN. Matter itself uses ephemeral
  # UDP ports that must stay open (do not add port rules for it), but the
  # multicast announcements have to be allowed in.
  networking.firewall.allowedUDPPorts = [5353 8555];

  # The OTBR container forwards between wpan0 and the LAN, which the host
  # kernel does; accept_ra stays at 2 so RAs from MIRAGE are still processed
  # while forwarding is on.
  boot.kernel.sysctl = {
    "net.ipv6.conf.all.forwarding" = 1;
    "net.ipv6.conf.all.accept_ra" = 2;
    # Matter controllers keep subscriptions open across long report intervals;
    # the 120s conntrack default drops reports from battery (sleepy) devices.
    # Upstream asks for >= 3700 on both, and the module has to be loaded before
    # these keys exist.
    "net.netfilter.nf_conntrack_udp_timeout" = 3700;
    "net.netfilter.nf_conntrack_udp_timeout_stream" = 3700;
  };
  boot.kernelModules = ["nf_conntrack"];

  networking.firewall.extraCommands = ''
    iptables -I DOCKER-USER -i docker0 -o wt0 -j DROP
  '';

  networking.nameservers = ["192.168.10.1" "8.8.8.8" "8.8.4.4"];

  time.timeZone = "America/Chicago";

  services.smartd.enable = true;

  users.users.jerome = {
    isNormalUser = true;
    description = "Jerome";
    extraGroups = ["wheel" "shockwaves"];
    home = "/home/jerome";
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGIM3s2S9uetJp24uZjoo9T+XEVCu3l5OVPTjh9EjmET jerome@BREAKDOWN"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICXImI+w6zGv49qq4AwTEj7JFsA8fo9b/F8GqTozx+wT jerome@STARSCREAM"
    ];
  };

  virtualisation.docker = {
    enable = true;
    daemon.settings = {
      dns = ["192.168.10.1" "8.8.8.8" "8.8.4.4"];
      insecure-registries = ["git.nemesis.home.arpa"];
    };
  };

  # Matter/Thread commissioning: the Matter server hands a new device its
  # Thread credentials over BLE, so it needs the onboard AX201 radio through
  # bluetoothd (the container speaks to it over D-Bus). Pairing is the only
  # thing that uses BLE; afterwards devices talk IPv6.
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # needed for gpu + docker
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  services.xserver.videoDrivers = ["nvidia"];

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = false;
    powerManagement.finegrained = false;
    open = false;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };

  hardware.nvidia-container-toolkit.enable = true;

  services.nginx = {
    enable = true;

    virtualHosts."nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:81";
        recommendedProxySettings = true;
        proxyWebsockets = true;
        extraConfig = ''
          client_max_body_size 1G;
        '';
      };
    };

    virtualHosts."jellyfin.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8096";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."git.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:3001";
        recommendedProxySettings = true;
        proxyWebsockets = true;
        extraConfig = ''
          client_max_body_size 1G;
        '';
      };
    };

    # Was previously published as redlib.nemesis.home.arpa; this is the app
    # that actually answers on 8001 (nolongerevil-server publishes 8001:8000).
    virtualHosts."nolongerevil.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8001";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."lubelogger.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8084";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    # Matter server dashboard: used to commission devices (the HA Companion
    # app cannot do it without Play Services) and to paste the Thread dataset.
    virtualHosts."matter.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:5580";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."homeassistant.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8123";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    # Immich compares the Origin host against the Host header on websocket
    # upgrades; without forwarded headers it sees 127.0.0.1:2283 and rejects
    # the connection as cross-origin.
    virtualHosts."immich.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:2283";
        recommendedProxySettings = true;
        proxyWebsockets = true;
        extraConfig = ''
          client_max_body_size 20G;
        '';
      };
    };

    virtualHosts."paperless.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8000";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."transmission.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:9091";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."tandoor.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:29170";
        # Django otherwise builds absolute URLs (including allauth redirects)
        # against 127.0.0.1:29170.
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."traccar.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8002";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."sftpgo.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8080";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."audiobookshelf.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:13378";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    # Pinchflat is a Phoenix LiveView app: the UI re-renders over
    # /live/websocket, so the upgrade has to be proxied rather than long-polled.
    # No client_max_body_size bump is needed - downloads are server-initiated.
    virtualHosts."pinchflat.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8945";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."searxng.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8888";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."firecrawl.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:3002";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."frigate.nemesis.home.arpa" = {
      locations."/" = {
        # 8971 is Frigate's authenticated UI/API (5000 is unauthenticated and
        # meant for the internal docker network only).
        proxyPass = "http://127.0.0.1:8971";
        recommendedProxySettings = true;
        proxyWebsockets = true;
        extraConfig = ''
          client_max_body_size 1G;
        '';
      };
    };

    virtualHosts."vector-prime.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8912";
        recommendedProxySettings = true;
        proxyWebsockets = true;
      };
    };

    virtualHosts."grafana.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:3030";
        proxyWebsockets = true;
        # Grafana's CSRF check needs the original Host header.
        recommendedProxySettings = true;
      };
    };

    virtualHosts."matrix.nemesis.home.arpa" = {
      locations."/" = {
        proxyPass = "http://127.0.0.1:8008";
        recommendedProxySettings = true;
        proxyWebsockets = true;
        extraConfig = ''
          client_max_body_size 10G;
        '';
      };
    };

    virtualHosts."fdroid.nemesis.home.arpa" = {
      locations."/fdroid/repo/" = {
        proxyPass = "http://127.0.0.1:8090/";
        recommendedProxySettings = true;
        extraConfig = ''
          client_max_body_size 2G;
        '';
      };

      locations."/upload/" = {
        proxyPass = "http://127.0.0.1:8091/";
        recommendedProxySettings = true;
        extraConfig = ''
          client_max_body_size 2G;
          proxy_request_buffering off;
          proxy_read_timeout 300s;
        '';
      };

      locations."/" = {
        return = "302 http://fdroid.nemesis.home.arpa/fdroid/repo/";
      };
    };
  };

  services.xserver.xkb.layout = "us";

  services.openssh.enable = true;
  services.netbird.enable = true;

  sops = {
    defaultSopsFile = ./secrets.yaml;
    age.keyFile = "/var/lib/sops-nix/age-key.txt";
    secrets = {
      woodpecker_agent_secret = {};
      woodpecker_gitea_client_id = {};
      woodpecker_gitea_client_secret = {};
      woodpecker_webhook_secret = {};
      woodpecker_gitea_token = {};
      vector_prime_keystore_jks = {};
      vector_prime_keystore_password = {};
    };
  };

  nixpkgs.config.allowUnfree = true;

  system.stateVersion = "24.11";
}
