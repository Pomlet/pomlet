---
title: Install Pomlet on Fedora
sidebar:
  label: Fedora
---

These instructions are for the first release with distribution packages, which isn't published yet.

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- A Linux kernel that lets unprivileged users create user namespaces. Most distributions allow this by default; see
  [Troubleshooting](/wiki/troubleshooting/#user-namespaces) if yours doesn't.
- A Wayland or X11 desktop session.

## Install

```
sudo dnf copr enable <owner>/pomlet
sudo dnf install pomlet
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
sudo dnf upgrade pomlet
```

## Uninstall

```
sudo dnf remove pomlet
sudo dnf copr remove <owner>/pomlet
```

Removing the package keeps your applications and their data. To delete them too, remove your prefix:

```
rm -rf ~/.local/share/pomlet
```

## Troubleshooting

If `dnf copr` is missing, install the COPR plugin with `sudo dnf install dnf-plugins-core`.

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
