import "std/sys" for Sys

var waitS = Num.fromString(Sys.getenv("HEALTH_WAIT", "180"))
var stable = Sys.getenv("HEALTH_STABLE", "30")
var capture = Fn.new {|cmd| Sys.run(["sh", "-c", cmd], 0, true, true)[1].trim() }
var quiet = Fn.new {|args| Sys.run(["systemctl"] + args, 0, false, true)[0] == 0 }
var fail = Fn.new {|m|
  Sys.err("hammer health: %(m)\n")
  Sys.exit(1)
}

// Wait for boot to settle. Our own job is ignored: "is-system-running --wait"
// would wait for this very check and time out.
var waited = 0
while (true) {
  var jobs = capture.call("systemctl list-jobs --no-legend --plain | grep -v hammer-health")
  if (jobs == "") break
  if (waited >= waitS) fail.call("boot did not finish:\n%(jobs)")
  Sys.sleep(3)
  waited = waited + 3
}
var state = capture.call("systemctl is-system-running")
if (["maintenance", "stopping", "offline", "unknown", ""].contains(state)) fail.call("system state is '%(state)'")
for (u in ["dbus.service", "systemd-logind.service"]) {
  if (!quiet.call(["is-active", "--quiet", u])) fail.call("%(u) is not running")
}
for (u in ["display-manager.service", "NetworkManager.service", "systemd-networkd.service"]) {
  if (quiet.call(["is-enabled", "--quiet", u]) && !quiet.call(["is-active", "--quiet", u])) fail.call("%(u) is not running")
}
if (quiet.call(["is-enabled", "--quiet", "display-manager.service"])) {
  var restarts = "systemctl show -p NRestarts --value display-manager.service"
  var before = capture.call(restarts)
  Sys.sleep(Num.fromString(stable))
  if (!quiet.call(["is-active", "--quiet", "display-manager.service"])) fail.call("the display manager died")
  if (capture.call(restarts) != before) fail.call("the display manager keeps restarting")
}
// administrator checks (shell scripts)
for (f in capture.call("ls -1 /etc/hammer/health.d/* 2>/dev/null").split("\n")) {
  if (f != "" && Sys.call(["timeout", "%(waitS)", "sh", f]) != 0) fail.call("check %(f) failed")
}
Sys.exit(0)
