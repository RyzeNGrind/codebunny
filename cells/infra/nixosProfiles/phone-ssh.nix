# Phone SSH access validation NixOS module
# Provides SSH client config, a validation script, and an optional
# auto-discovery systemd service for an Android phone running Termux sshd.
{ config, pkgs, lib, ... }:

with lib;

let
  cfg = config.services.phone-ssh;
in {
  options.services.phone-ssh = {
    enable = mkEnableOption "Phone SSH access validation";

    phoneIP = mkOption {
      type = types.str;
      description = "Phone's local IP address (run `ifconfig` in Termux to find it).";
      example = "192.168.1.100";
    };

    phonePort = mkOption {
      type = types.port;
      default = 8022;
      description = "Termux SSH daemon port.";
    };

    sshKey = mkOption {
      type = types.path;
      description = "Path to the SSH private key used for passwordless authentication.";
      default = "/home/${cfg.user}/.ssh/id_ed25519";
    };

    user = mkOption {
      type = types.str;
      default = "ryze";
      description = "Local Unix user whose SSH config is updated.";
    };

    autoDiscovery = mkOption {
      type = types.bool;
      default = false;
      description = ''
        When enabled, a systemd service scans the LAN every 5 minutes for a
        Termux SSH daemon (port 8022) and updates /etc/hosts accordingly.
        Requires nmap to be installed.
      '';
    };
  };

  config = mkIf cfg.enable {
    # SSH client stanza so `ssh phone` works out of the box
    programs.ssh.extraConfig = ''
      Host phone
        HostName ${cfg.phoneIP}
        Port ${toString cfg.phonePort}
        User ${cfg.user}
        IdentityFile ${cfg.sshKey}
        StrictHostKeyChecking no
        UserKnownHostsFile /dev/null
    '';

    # Validation helper available as `validate-phone-ssh`
    environment.systemPackages = [
      (pkgs.writeShellScriptBin "validate-phone-ssh" ''
        set -euo pipefail

        echo "📱 Validating phone SSH access..."

        # 1. LAN reachability
        echo "[1/5] Checking LAN connectivity to ${cfg.phoneIP}..."
        ping -c 1 ${cfg.phoneIP} >/dev/null 2>&1 || {
          echo "❌ Phone not reachable. Ensure phone is on the same WiFi."
          exit 1
        }
        echo "  ✅ LAN OK"

        # 2. SSH port open
        echo "[2/5] Checking SSH port ${toString cfg.phonePort}..."
        ${pkgs.netcat-openbsd}/bin/nc -zv ${cfg.phoneIP} ${toString cfg.phonePort} 2>&1 || {
          echo "❌ SSH port not open. Run 'sshd' in Termux."
          exit 1
        }
        echo "  ✅ Port open"

        # 3. SSH connection
        echo "[3/5] Testing SSH connection..."
        ssh -o BatchMode=yes \
            -o ConnectTimeout=10 \
            -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile=/dev/null \
            -i ${cfg.sshKey} \
            -p ${toString cfg.phonePort} \
            ${cfg.user}@${cfg.phoneIP} \
            "echo 'SSH working'" || {
          echo "❌ SSH auth failed. Ensure the public key is in Termux's ~/.ssh/authorized_keys."
          exit 1
        }
        echo "  ✅ SSH auth OK"

        # 4. Tailscale WAN access (best-effort)
        echo "[4/5] Testing Tailscale WAN access..."
        if systemctl is-active --quiet tailscale 2>/dev/null; then
          TAILSCALE_IP=$(tailscale ip -4 2>/dev/null | head -1 || true)
          if [ -n "$TAILSCALE_IP" ]; then
            ssh -o BatchMode=yes \
                -o ConnectTimeout=10 \
                -o StrictHostKeyChecking=no \
                -o UserKnownHostsFile=/dev/null \
                -i ${cfg.sshKey} \
                -p ${toString cfg.phonePort} \
                "$TAILSCALE_IP" \
                "echo 'WAN SSH working'" 2>/dev/null \
              && echo "  ✅ Tailscale WAN OK" \
              || echo "  ⚠️  WAN access failed. Install Tailscale on the phone."
          else
            echo "  ⚠️  Could not determine Tailscale IP."
          fi
        else
          echo "  ⚠️  Tailscale not running – skipping WAN test."
        fi

        # 5. Cross-platform connection info
        echo "[5/5] Cross-platform connection info:"
        echo "  Termius  : ssh://${cfg.phoneIP}:${toString cfg.phonePort}"
        echo "  JuiceSSH : ${cfg.phoneIP}:${toString cfg.phonePort}"
        echo "  OpenSSH  : ssh -p ${toString cfg.phonePort} ${cfg.user}@${cfg.phoneIP}"

        echo ""
        echo "✅ Phone SSH validation complete!"
      '')
    ];

    # Optional: auto-discover phone on LAN every 5 minutes
    systemd.services.phone-discovery = mkIf cfg.autoDiscovery {
      description = "Discover Termux SSH daemon on the local network";
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.nmap pkgs.openssh pkgs.gnugrep pkgs.gawk ];

      script = ''
        while true; do
          echo "🔍 Scanning LAN for Termux SSH (port ${toString cfg.phonePort})..."

          for ip in $(nmap -p ${toString cfg.phonePort} --open 192.168.1.0/24 \
                       | grep "Nmap scan" | awk '{print $5}'); do
            if ssh-keyscan -p ${toString cfg.phonePort} "$ip" 2>/dev/null \
                 | grep -q ssh; then
              echo "Found phone at $ip"
              # Upsert entry in /etc/hosts
              if ! grep -q "^$ip[[:space:]]*phone" /etc/hosts; then
                echo "$ip phone" >> /etc/hosts
              fi
            fi
          done

          sleep 300
        done
      '';

      serviceConfig = {
        Restart = "always";
        RestartSec = "10s";
        # Needs cap to write /etc/hosts
        AmbientCapabilities = [ "CAP_DAC_OVERRIDE" ];
      };
    };
  };
}
