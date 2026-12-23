---
title: Install Pomlet on Fedora
sidebar:
  label: Fedora
---

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- Unprivileged user namespaces, which most distributions allow by default. Without them Pomlet still runs, with less
  isolation; see [Troubleshooting](/wiki/troubleshooting/#user-namespaces).
- A Wayland or X11 desktop session.

## Install

Pomlet and its Darling are in the `pomlet/pomlet` Copr repository:

```
sudo dnf copr enable pomlet/pomlet
sudo dnf install pomlet pomlet-darling
```

## First start

The first `pomlet` command that needs Darling, such as `pomlet install`, creates your prefix in
`~/.local/share/pomlet/prefix`. Pomlet runs the Darling of the `pomlet-darling` package, whose macOS system stays
read-only; your applications, their settings and everything else you change live in the prefix.

Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

Installed applications appear in your desktop's application menu.

## Update

`sudo dnf upgrade` updates them with your other packages.

## Uninstall

```
pomlet uninstall
sudo dnf remove pomlet pomlet-darling
```

`pomlet uninstall` removes Pomlet's desktop entries and settings and keeps your prefix. To delete your applications
and their data too, run `pomlet uninstall --purge` instead.

## Troubleshooting

On Fedora Atomic desktops such as Silverblue, add the Copr repository and layer the packages with `rpm-ostree install pomlet pomlet-darling`, then restart.

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
