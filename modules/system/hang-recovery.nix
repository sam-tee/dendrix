{
  # Opt-in per host: a faulty hardware watchdog resets a healthy machine in a loop.
  flake.modules.nixos.hang-recovery = {
    boot.kernel.sysctl = {
      "kernel.panic" = 10;
      "kernel.panic_on_oops" = 1;
    };
    systemd.settings.Manager = {
      RuntimeWatchdogSec = "30s";
      RebootWatchdogSec = "2min";
    };
  };
}
