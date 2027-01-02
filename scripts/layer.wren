import "os" for Process
import "std/sys" for Sys
import "std/fs" for Fs

var a = Process.arguments
var blob = a[0]
var root = a[1]
var capture = Fn.new {|argv|
  var r = Sys.run(argv, 0, true, false)
  if (r[0] != 0) Sys.exit(1)
  return r[1]
}
var real = capture.call(["realpath", root]).trim()
for (w in capture.call(["tar", "-tf", blob]).split("\n")) {
  var parts = w.split("/")
  var base = parts[-1]
  if (!base.startsWith(".wh.")) continue
  var dir = parts.count > 1 ? parts[0..-2].join("/") : "."
  var parent = capture.call(["realpath", "-m", "%(root)/%(dir)"]).trim()
  if (parent != real && !parent.startsWith(real + "/")) {
    Sys.err("hammer: unsafe whiteout %(w)\n")
    Sys.exit(1)
  }
  if (base == ".wh..wh..opq") {
    if (Fs.isDir(parent)) Sys.call(["find", parent, "-mindepth", "1", "-delete"])
  } else {
    var name = base[4..-1]
    if (name != "." && name != ".." && name != "") Sys.call(["rm", "-rf", "--", "%(parent)/%(name)"])
  }
}
Sys.exit(Sys.call(["tar", "-xpf", blob, "-C", root, "--numeric-owner", "--xattrs", "--xattrs-include=*",
  "--keep-directory-symlink", "--exclude=.wh.*"]))
