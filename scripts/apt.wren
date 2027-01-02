import "os" for Process
import "io" for File
import "std/sys" for Sys

var args = Process.arguments
var allow = args[0]
var cmd = args[1..-1]
var opts = ["-o", "Dpkg::Options::=--force-confdef", "-o", "Dpkg::Options::=--force-confold",
  "-o", "APT::Sandbox::User=root"]
if (File.exists("/run/hammer/apt/sources.list")) {
  opts = opts + ["-o", "Dir::Etc::sourcelist=/run/hammer/apt/sources.list", "-o", "Dir::Etc::sourceparts=/dev/null"]
}
var aptGet = Fn.new {|extra| Sys.call(["apt-get"] + opts + extra) }
var update = Fn.new { aptGet.call(["update", "--error-on=any"]) }

var run = Fn.new {
  if (cmd[0] == "update") return update.call()
  if (cmd[0] == "hold" || cmd[0] == "unhold") return Sys.call(["apt-mark"] + cmd)
  if (cmd[0] == "outdated") {
    var sim = Sys.run(["apt-get"] + opts + ["-s", "dist-upgrade"], 0, true, true)[1]
    return sim.split("\n").any {|l| l.startsWith("Inst ") } ? 20 : 0
  }
  if (Sys.shell("ls /var/lib/apt/lists/*Packages* >/dev/null 2>&1") != 0) {
    var rc = update.call()
    if (rc != 0) return rc
  }
  var sim = Sys.run(["apt-get"] + opts + ["-s"] + cmd, 0, true, true)
  if (sim[0] != 0) {
    aptGet.call(["-s"] + cmd)
    return 100
  }
  var removed = []
  for (line in sim[1].split("\n")) {
    if (line.startsWith("Remv ")) removed.add(line.split(" ")[1])
  }
  var critical = ["apt", "dpkg", "systemd", "systemd-sysv", "libc6", "bash", "coreutils", "rsync",
    "bubblewrap", "util-linux", "initramfs-tools"]
  for (p in removed) {
    if (critical.contains(p)) {
      Sys.err("hammer: refusing: this would remove the critical package %(p)\n")
      return 3
    }
  }
  if (removed.count > 0 && allow == "0") {
    Sys.err("hammer: refusing: this would remove installed packages: %(removed.join(" "))\n")
    Sys.err("hammer: use --app to install it in an isolated capsule, or --allow-removals\n")
    return 3
  }
  return aptGet.call(["-y"] + cmd)
}
Sys.exit(run.call())
