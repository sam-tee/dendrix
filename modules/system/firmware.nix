{
  flake.modules.nixos.fleetFirmware = {
    lib,
    pkgs,
    ...
  }: {
    hardware = {
      enableRedistributableFirmware = lib.mkForce false;
      wirelessRegulatoryDatabase = true;
      firmware = [
        (pkgs.runCommand "fleet-firmware" {} ''
          cd ${pkgs.linux-firmware}/lib/firmware
          for f in rtw88/rtw8821c* rtw88/rtw8821a* iwlwifi-ty-a0-gf-a0* xe/bmg_* i915/bmg_dmc* i915/tgl_dmc* amdgpu/picasso_* amdgpu/raven_dmcu*; do
            install -Dm444 "$(readlink -f "$f")" "$out/lib/firmware/$f"
          done
        '')
      ];
    };
  };
}
