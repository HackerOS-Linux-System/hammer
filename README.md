# hammer 0.8 — editions

| Build | Result |
|---|---|
| `bit build --release` | **immutable edition**: OCI base image + snapshots (overlayfs + hardlinks, ext4), active after reboot, one capsule per application |
| `bit build --release --features normal` | previous hammer for mutable systems |
| `bit build --release --features oci` | previous hammer with OSTree (`hammer oci …`) |

## Immutable edition

```
hammer init [--from <directory|OCI image>]
hammer install <pkg>          # application capsule; system layer when needed
hammer install --system <pkg> | --app <pkg>
hammer run <app> [-- command]
hammer upgrade | rebase <image> | rollback | status | list | history | gc
hammer diff                      # what the staged deployment changes
hammer hold | unhold <pkg>       # and: hammer install pkg=version
hammer sandbox <app> strict|host [--no-network]
hammer auto-update on|off
hammer dedup
```

A staged deployment becomes current only after the health check passes
(systemd settled, critical services running, `/etc/hammer/health.d/*`).
After 3 failed boots the previous one is used again. `/etc` is merged in the
initramfs on the first boot of a deployment.

If `/etc/hammer/cosign.pub` exists, only signed registry images are accepted.

Packages are resolved and configured by apt/dpkg inside an overlay transaction.
A failed transaction leaves the system unchanged. Boot switching is done by an
initramfs-tools hook with 3 boot attempts before automatic fallback.
Host requirements: rsync, bubblewrap, skopeo, initramfs-tools, util-linux (and cosign for signed images).

**Status: experimental.** Booted in QEMU (Ubuntu 24.04): staged activation,
/etc merge after a power cut, health confirmation, automatic fallback.
Not yet tested: Debian, a real registry, cosign, kernel updates with GRUB,
a graphical session, real hardware.

## normal edition

hammer resolves small transactions itself and installs them through apt/dpkg.
Plans over 300 packages are resolved by apt (hammer's solver runs out of memory).
Requirements: apt, dpkg, sqlite3, xz-utils, gpgv.

The shell helpers of the immutable edition live in `data/scripts/`; run
`data/gen_scripts.wren` after editing them.

---

# ![hammer - Atomic package manager for HackerOS.](https://github.com/HackerOS-Linux-System/hammer/blob/main/images/hammer-nobackground.png)
# hammer
A package manager for atomic updating of installation packages. Designed for HackerOS Atomic.
