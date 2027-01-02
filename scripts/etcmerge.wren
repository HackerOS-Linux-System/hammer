import "os" for Process
import "io" for File
import "std/sys" for Sys
import "std/fs" for Fs

var a = Process.arguments
var live = a[0]
var pristine = a[1]
var next = a[2]

var must = Fn.new {|argv|
  if (Sys.call(argv) != 0) Sys.exit(1)
}
// one listing per tree: relative path -> [type, mode:uid:gid, size, link target]
var scan = Fn.new {|dir|
  var r = Sys.run(["find", dir, "-mindepth", "1", "!", "-type", "d", "-printf", "\%P\\t\%y\\t\%m:\%U:\%G\\t\%s\\t\%l\\n"], 0, true, false)
  if (r[0] != 0) Sys.exit(1)
  var map = {}
  for (line in r[1].split("\n")) {
    if (line == "") continue
    var f = line.split("\t")
    map[f[0]] = f[1..-1]
  }
  return map
}
var same = Fn.new {|x, y| Process.exec("/usr/bin/cmp", ["-s", x, y]) == 0 }
var accounts = ["passwd", "group", "shadow", "gshadow", "subuid", "subgid"]

var now = scan.call(live)
var before = scan.call(pristine)
for (entry in now) {
  var f = entry.key
  var i = entry.value
  var l = "%(live)/%(f)"
  var n = "%(next)/%(f)"
  var p = "%(pristine)/%(f)"
  if (before.containsKey(f)) {
    var o = before[f]
    if (i[0] == "l" || o[0] == "l") {
      if (i[0] == o[0] && i[3] == o[3]) continue
    } else if (i[1] == o[1] && i[2] == o[2] && same.call(l, p)) {
      continue
    }
  }
  if (accounts.contains(f) && File.exists(n)) {
    // union by account name: live entries win, new package users are kept
    var seen = {}
    var out = []
    for (line in File.read(l).split("\n")) {
      if (line == "") continue
      seen[line.split(":")[0]] = true
      out.add(line)
    }
    for (line in File.read(n).split("\n")) {
      if (line != "" && !seen.containsKey(line.split(":")[0])) out.add(line)
    }
    var t = "%(n).hammer-tmp"
    Fs.write(t, out.join("\n") + "\n")
    must.call(["chmod", "--reference=%(l)", t])
    must.call(["chown", "--reference=%(l)", t])
    must.call(["mv", "-f", t, n])
    continue
  }
  // both sides changed: keep the administrator's file, save the package one
  if (File.exists(n) && File.exists(p) && !same.call(n, p) && !same.call(n, l)) {
    must.call(["cp", "-a", n, "%(n).hammer-new"])
  }
  must.call(["mkdir", "-p", n.split("/")[0..-2].join("/")])
  must.call(["rm", "-rf", n])
  must.call(["cp", "-a", l, n])
}
// removed by the administrator
for (f in before.keys) {
  if (!now.containsKey(f)) must.call(["rm", "-f", "%(next)/%(f)"])
}
Sys.exit(0)
