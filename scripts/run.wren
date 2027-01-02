import "os" for Process
import "std/sys" for Sys
import "std/fs" for Fs

var upper = Sys.getenv("UPPER")
var base = Sys.getenv("BASE")
var mnt = Sys.getenv("MNT")
var ruid = Sys.getenv("RUID")
var home = Sys.getenv("HOME", "/root")
var test = Fn.new {|flag, path| Sys.call(["test", flag, path]) == 0 }

Sys.call(["mkdir", "-p", mnt])
if (Sys.call(["mount", "-t", "overlay", "hammer-app", "-o", "lowerdir=%(upper):%(base)", mnt]) != 0) Sys.exit(1)

// host identity files, only where the image has a target to bind onto
var etc = []
for (f in ["passwd", "group", "hosts", "hostname", "machine-id", "localtime", "resolv.conf"]) {
  if (Fs.exists("/etc/%(f)") && test.call("-f", "%(mnt)/etc/%(f)") && !Fs.isLink("%(mnt)/etc/%(f)")) {
    etc = etc + ["--ro-bind", "/etc/%(f)", "/etc/%(f)"]
  }
}
var bw = []
if (Sys.getenv("USERNS") == "1") bw = ["--unshare-user", "--uid", ruid, "--gid", Sys.getenv("RGID")]
if (Sys.getenv("NET", "1") == "0") bw = bw + ["--unshare-net"]

if (Sys.getenv("SANDBOX", "host") == "strict") {
  // private home, /run and /tmp; only display and sound sockets
  var runtime = Sys.getenv("XDG_RUNTIME_DIR", "/run/user/%(ruid)")
  var binds = []
  for (s in ["%(runtime)/%(Sys.getenv("WAYLAND_DISPLAY", "wayland-0"))", "%(runtime)/pipewire-0", "%(runtime)/pulse"]) {
    if (test.call("-e", s)) binds = binds + ["--ro-bind", s, s]
  }
  if (Sys.getenv("DISPLAY", "") != "" && Fs.isDir("/tmp/.X11-unix")) binds = binds + ["--ro-bind", "/tmp/.X11-unix", "/tmp/.X11-unix"]
  var xauth = Sys.getenv("XAUTHORITY", "")
  if (xauth != "" && test.call("-f", xauth)) binds = binds + ["--ro-bind", xauth, xauth]
  var privhome = Sys.getenv("PRIVHOME")
  Sys.call(["mkdir", "-p", privhome])
  bw = bw + ["--unshare-pid", "--unshare-ipc", "--unshare-uts", "--die-with-parent", "--new-session",
    "--cap-drop", "ALL", "--ro-bind", mnt, "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp",
    "--tmpfs", "/run", "--tmpfs", "/home", "--tmpfs", "/root", "--bind", privhome, home] + binds + etc +
    ["--chdir", home]
} else {
  bw = bw + ["--ro-bind", mnt, "/", "--dev-bind", "/dev", "/dev", "--proc", "/proc", "--bind", "/tmp", "/tmp"]
  for (d in ["/run", "/home", "/root", "/var/tmp", "/media", "/mnt"]) bw = bw + ["--bind-try", d, d]
  bw = bw + ["--ro-bind-try", "/sys", "/sys"] + etc + ["--chdir", Sys.getenv("WORKDIR", "/")]
}
Sys.exit(Sys.call(["bwrap"] + bw + ["--setenv", "HAMMER_CAPSULE", Sys.getenv("CAPSULE"), "--"] + Process.arguments))
