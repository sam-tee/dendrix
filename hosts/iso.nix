_: let
  hostname = "iso";
in {
  flake = {
    hosts.${hostname} = {
      username = "iso";
      system = "x86_64-linux";
      hostType = "iso";
      pubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBe8FOM8Yi42JJ84SMyZBHTMo3w1hBccEqRHwRJpCa8t";
    };

    modules.nixos.${hostname} = {
      # Lets the USB stick be pulled once booted.
      boot.kernelParams = ["toram"];
      # Not joined automatically: there is no auth key on the image, so run
      # `sudo tailscale up` from the console for installs outside the LAN.
      services.tailscale.enable = true;
    };
  };
}
