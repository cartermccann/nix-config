# Host limits for the WagerBabe rust-port lab (experiments/rust-wasm-lab in
# wagerbabe-platform): the experiment slice's resource caps, declared here
# instead of being set at runtime, and the lab's ports kept out of the kernel's
# client port range.
#
# - wb-a01-experiment.slice (a user slice, nested under wb.slice/wb-a01.slice):
#   6 GiB, no swap, CPUs 0 and 1. front.sh starts the lab's Phoenix, Next and
#   Caddy units and its heavy builds in it.
# - AllowedCPUs needs the cpuset controller in the user manager, so user@ gets
#   it delegated alongside the default controllers. On perkons the switch
#   applied the new delegation to the running user manager without a restart;
#   if `systemctl --user show -p AllowedCPUs wb-a01-experiment.slice` reads
#   empty after a switch, log out and back in (or reboot).
# - The lab's front ports (41010-41019, 41080-41090) sit inside the ephemeral
#   range (32768-60999). Reserving them stops the kernel from picking them as a
#   client connection's source port, which once held 41012 in TIME-WAIT and made
#   `front.sh up` refuse. Services still bind them normally.
{ ... }:

{
  boot.kernel.sysctl."net.ipv4.ip_local_reserved_ports" = "41010-41019,41080-41090";

  systemd.services."user@".serviceConfig.Delegate = "pids memory cpu cpuset io";

  systemd.user.slices.wb-a01-experiment = {
    description = "WagerBabe lab experiment slice (6G, no swap, CPUs 0-1)";
    sliceConfig = {
      MemoryMax = "6G";
      MemorySwapMax = "0";
      AllowedCPUs = "0-1";
    };
  };
}
