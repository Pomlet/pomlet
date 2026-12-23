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

Your first `pomlet install` creates your prefix in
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
sudo dnf remove pomlet pomlet-darling
```

Your prefix in `~/.local/share/pomlet/prefix` stays, with your applications and their data. Run
`pomlet remove App` before removing the package to delete an application and its menu entries. To delete the
prefix and Pomlet's state afterwards (Darling leaves some directories in the prefix read-only):

```
chmod -R u+w ~/.local/share/pomlet
rm -rf ~/.local/share/pomlet ~/.local/state/pomlet
```

## Troubleshooting

On Fedora Atomic desktops such as Silverblue, add the Copr repository and layer the packages with `rpm-ostree install pomlet pomlet-darling`, then restart.

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
