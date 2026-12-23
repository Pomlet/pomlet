---
title: Troubleshooting
---

## Check the installation

```
pomlet doctor
```

`pomlet doctor` checks each part Pomlet needs and prints `ok` or `FAIL` per line. A failed check names what to
install or run to fix it.

## User namespaces

Pomlet runs the macOS system in a user namespace, which needs no root rights. Some distributions turn unprivileged
user namespaces off or restrict them. There, Pomlet runs Darling's programs directly as your user instead, and
`pomlet doctor` reports the mode as `non-root`. In that mode Darling's programs share your `/dev/shm` and see all of
your processes, and installer package scripts that need root fail; `pomlet install` reports the error.

Check whether they're allowed:

```
unshare --user --map-root-user true && echo allowed
```

On Ubuntu 24.04 and later, AppArmor allows them only to programs with a profile; the `pomlet-darling` package
installs one for Darling, so the check above may fail there while Pomlet still uses a user namespace. On other
distributions, `sysctl kernel.unprivileged_userns_clone` or `sysctl user.max_user_namespaces` may be set to `0`.

## Menus inside the window instead of the top bar

On GNOME, application menus appear in the top bar only if a global-menu extension is installed. Without one, every
window has its own menu bar below its title bar. KDE Plasma's Global Menu widget shows them without any extra setup.

## Logs

Run an application from a terminal to see its output:

```
pomlet open App
```

`pomlet status` shows the running applications and the runtime.

## Start over

`pomlet remove App` deletes one application. To remove all applications and their data, delete the prefix and
Pomlet's state; Darling leaves some directories in the prefix read-only:

```
chmod -R u+w ~/.local/share/pomlet
rm -rf ~/.local/share/pomlet ~/.local/state/pomlet
```

With the container runtime, run `podman rm -f pomlet` and `podman volume rm pomlet-prefix` instead. The next
`pomlet install` sets Pomlet up afresh.
