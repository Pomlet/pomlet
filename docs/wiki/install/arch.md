---
title: Install Pomlet on Arch Linux
sidebar:
  label: Arch Linux
---

These instructions are for the first release with distribution packages, which isn't published yet.

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- A Linux kernel that lets unprivileged users create user namespaces. Most distributions allow this by default; see
  [Troubleshooting](/wiki/troubleshooting/#user-namespaces) if yours doesn't.
- A Wayland or X11 desktop session.

## Install

```
yay -S pomlet-bin
```

The package installs the `pomlet` command and a read-only macOS system in `/usr/lib/pomlet/prefix`.

## First start

There is no setup step. Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file
manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

The first `pomlet install` or `pomlet open` creates your own prefix in `~/.local/share/pomlet/prefix`. Your
applications and their settings live there. Installed applications appear in your desktop's application menu.

## Update

```
yay -Syu
```

## Uninstall

```
sudo pacman -Rns pomlet-bin
```

Removing the package keeps your applications and their data. To delete them too, remove your prefix:

```
rm -rf ~/.local/share/pomlet
```

## Troubleshooting

The `pomlet-bin` package ships a prebuilt macOS system. Building it from source takes hours, so prefer `pomlet-bin` over a source package.

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
