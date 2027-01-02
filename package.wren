import "wren-package" for WrenPackage, Dependency

class Package is WrenPackage {
  construct new() {}
  name { "hammer" }
  dependencies {
    return [
      Dependency.new("std", "ac311ca", "https://github.com/HackerOS-Linux-System/wren-std.git")
    ]
  }
}

Package.new().default()
