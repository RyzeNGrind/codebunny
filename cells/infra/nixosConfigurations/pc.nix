# PC NixOS configuration
# Integrates phone SSH access, reverse SSH from phone, Tailscale, and
# the CodeBunny service profile.
{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../nixosProfiles/phone-ssh.nix
  ];

  # --------------------------------------------------------------------------
  # Phone SSH access validation
  # --------------------------------------------------------------------------
  services.phone-ssh = {
    enable = true;
    phoneIP = "192.168.1.100";   # Update to match Termux `ifconfig` output
    phonePort = 8022;
    user = "ryze";
    autoDiscovery = false;       # Set to true to enable LAN auto-scan
  };

  # --------------------------------------------------------------------------
  # OpenSSH server (allows reverse access from phone to PC)
  # --------------------------------------------------------------------------
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
    # Also listen on 8022 for symmetry with the phone's Termux sshd
    ports = [ 22 8022 ];
  };

  # --------------------------------------------------------------------------
  # Tailscale (WAN access layer)
  # --------------------------------------------------------------------------
  services.tailscale = {
    enable = true;
    extraUpFlags = [ "--ssh" ];   # Enable Tailscale SSH
  };

  # --------------------------------------------------------------------------
  # Firewall
  # --------------------------------------------------------------------------
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 22 8022 ];

    # Trust the phone's local IP unconditionally
    extraCommands = ''
      iptables -A INPUT -s 192.168.1.100 -j ACCEPT
    '';
    extraStopCommands = ''
      iptables -D INPUT -s 192.168.1.100 -j ACCEPT 2>/dev/null || true
    '';
  };

  # --------------------------------------------------------------------------
  # User configuration
  # --------------------------------------------------------------------------
  users.users.ryze = {
    isNormalUser = true;
    extraGroups = [ "wheel" "docker" "networkmanager" ];

    openssh.authorizedKeys.keys = [
      # Replace with the actual public key from the phone's Termux:
      #   cat ~/.ssh/id_ed25519.pub
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI... phone@termux"
    ];
  };
}
