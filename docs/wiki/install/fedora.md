---
title: Install Pomlet on Fedora
sidebar:
  label: Fedora
---

These instructions are for the first release, which isn't published yet.

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- A Linux kernel that lets unprivileged users create user namespaces. Most distributions allow this by default; see
  [Troubleshooting](/wiki/troubleshooting/#user-namespaces) if yours doesn't.
- A Wayland or X11 desktop session.

## Install

```
curl -fsSL https://github.com/pomlet/pomlet/releases/latest/download/install.sh | sh
```

The script downloads the `pomlet` and `pomlet-darling` packages of the latest release, checks them against the
release's `SHA256SUMS`, installs them and runs `pomlet setup --host`. It asks for your password to install the
packages.

To install without the script, download both `.rpm` packages from the
[latest release](https://github.com/pomlet/pomlet/releases/latest), then run:

```
sudo dnf install ./pomlet-*.rpm ./pomlet-darling-*.rpm
pomlet setup --host
```

## First start

`pomlet setup --host` creates your prefix in `~/.local/share/pomlet/prefix`. Pomlet runs the Darling of the
`pomlet-darling` package, whose macOS system stays read-only; your applications, their settings and everything else
you change live in the prefix.

Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

Installed applications appear in your desktop's application menu.

## Update

Run the install script again. It installs the packages of the latest release.

## Uninstall

```
pomlet uninstall
sudo dnf remove pomlet pomlet-darling
```

`pomlet uninstall` removes Pomlet's desktop entries and settings and keeps your prefix. To delete your applications
and their data too, run `pomlet uninstall --purge` instead.

## Troubleshooting

On Fedora Atomic desktops such as Silverblue, the script layers the packages with `rpm-ostree`. If it asks you to restart, restart, then run `pomlet setup --host`.

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
