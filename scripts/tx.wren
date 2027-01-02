import "os" for Process
import "io" for File
import "std/sys" for Sys
import "std/fs" for Fs

var parent = Sys.getenv("PARENT")
var work = Sys.getenv("WORK")
var cache = Sys.getenv("CACHE")
var mode = Sys.getenv("MODE")
var new = Sys.getenv("NEW", "")
var force = Sys.getenv("FORCE_COMMIT", "") != ""
var U = "%(work)/upper"
var M = "%(work)/merged"

var must = Fn.new {|argv|
  var rc = Sys.call(argv)
  if (rc != 0) {
    Sys.err("hammer: transaction step failed (%(rc)): %(argv.join(" "))\n")
    Sys.exit(1)
  }
}
var test = Fn.new {|flag, path| Sys.call(["test", flag, path]) == 0 }

must.call(["mkdir", "-p", U, "%(work)/ovl", M, "%(cache)/lists/partial", "%(cache)/archives/partial"])
must.call(["mount", "-t", "overlay", "hammer-tx", "-o",
  "lowerdir=%(parent),upperdir=%(U),workdir=%(work)/ovl,index=off,metacopy=off,redirect_dir=off", M])
must.call(["mkdir", "-p"] + ["proc", "sys", "dev", "run", "tmp", "var/lib/apt/lists", "var/cache/apt/archives",
  "etc", "usr/sbin"].map {|d| "%(M)/%(d)" }.toList)
must.call(["mount", "-t", "proc", "proc", "%(M)/proc"])
must.call(["mount", "--rbind", "/sys", "%(M)/sys"])
must.call(["mount", "--rbind", "/dev", "%(M)/dev"])
must.call(["mount", "-t", "tmpfs", "-o", "mode=755", "tmpfs", "%(M)/run"])
must.call(["mount", "-t", "tmpfs", "-o", "mode=1777", "tmpfs", "%(M)/tmp"])
must.call(["mount", "--bind", "%(cache)/lists", "%(M)/var/lib/apt/lists"])
must.call(["mount", "--bind", "%(cache)/archives", "%(M)/var/cache/apt/archives"])

// the chroot gets interpreter, std and helper from tmpfs, not from the image
var H = "%(M)/run/hammer"
must.call(["mkdir", "-p", "%(H)/wren_modules", "%(H)/apt"])
must.call(["cp", Sys.getenv("WREN"), "%(H)/wren"])
must.call(["cp", "-rL", Sys.getenv("STD"), "%(H)/wren_modules/std"])
must.call(["cp", Sys.getenv("APT_WREN"), "%(H)/apt.wren"])
must.call(["chmod", "755", "%(H)/wren"])
var aptconf = Fs.isDir("%(cache)/aptconf")
if (aptconf) must.call(["mount", "--bind", "%(cache)/aptconf", "%(H)/apt"])

if (File.exists("/etc/resolv.conf")) {
  Fs.write("%(M)/run/resolv.conf", File.read("/etc/resolv.conf"))
  if (Fs.isLink("%(M)/etc/resolv.conf")) {
    var target = Sys.run(["readlink", "%(M)/etc/resolv.conf"], 0, true, true)[1].trim()
    var at = target.indexOf("/run/")
    if (at >= 0) {
      var t = "%(M)/run/%(target[(at + 5)..-1])"
      var dir = t.split("/")[0..-2].join("/")
      must.call(["mkdir", "-p", dir])
      must.call(["cp", "%(M)/run/resolv.conf", t])
    }
  } else {
    if (!test.call("-e", "%(M)/etc/resolv.conf")) must.call(["touch", "%(M)/etc/resolv.conf"])
    must.call(["mount", "--bind", "%(M)/run/resolv.conf", "%(M)/etc/resolv.conf"])
  }
}

// never start services inside a transaction
var policy = "%(M)/usr/sbin/policy-rc.d"
var madePolicy = false
if (!test.call("-e", policy)) {
  Fs.write(policy, "#!/bin/sh\nexit 101\n")
  must.call(["chmod", "755", policy])
  madePolicy = true
}

var rc = Sys.call(["chroot", M, "/usr/bin/env", "-i", "HOME=/root", "TERM=%(Sys.getenv("TERM", "dumb"))",
  "LANG=C.UTF-8", "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
  "DEBIAN_FRONTEND=noninteractive", "http_proxy=%(Sys.getenv("http_proxy", ""))",
  "https_proxy=%(Sys.getenv("https_proxy", ""))", "/run/hammer/wren", "/run/hammer/apt.wren"] + Process.arguments)

if (madePolicy) Sys.call(["rm", "-f", policy])
if (aptconf) must.call(["umount", "%(H)/apt"])
for (p in ["var/cache/apt/archives", "var/lib/apt/lists", "tmp", "run", "proc"]) must.call(["umount", "%(M)/%(p)"])
must.call(["umount", "-l", "%(M)/dev"])
must.call(["umount", "-l", "%(M)/sys"])
Sys.run(["umount", "%(M)/etc/resolv.conf"], 0, false, true)
if (rc != 0) Sys.exit(rc)

if (mode == "system") {
  if (!force && !test.call("-e", "%(U)/var/lib/dpkg/status")) {
    must.call(["umount", M])
    Sys.exit(10)
  }
  must.call(["mkdir", "-p", new])
  // /usr is read-only at runtime -> hardlink with the parent; /etc is writable -> private copy
  var excludes = ["/etc", "/proc/*", "/sys/*", "/dev/*", "/run/*", "/tmp/*", "/hammer/*"].map {|e| "--exclude=%(e)" }.toList
  must.call(["rsync", "-aHAX", "--numeric-ids", "--link-dest=%(parent)"] + excludes + ["%(M)/", "%(new)/"])
  must.call(["rsync", "-aHAX", "--numeric-ids", "%(M)/etc/", "%(new)/etc/"])
}
must.call(["umount", M])
Sys.exit(0)
