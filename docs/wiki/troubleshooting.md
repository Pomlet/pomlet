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
user namespaces off or restrict them.

Check whether they're allowed:

```
unshare --user --map-root-user true && echo allowed
```

On Ubuntu 24.04 and later, AppArmor restricts them. On other distributions, `sysctl kernel.unprivileged_userns_clone`
or `sysctl user.max_user_namespaces` may be set to `0`.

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

To remove all applications and their data, delete your prefix. Pomlet creates a new one the next time you open or
install an application.

```
rm -rf ~/.local/share/pomlet
```
