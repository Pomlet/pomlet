---
title: Install Pomlet on Gentoo
sidebar:
  label: Gentoo
---

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- A Linux kernel that lets unprivileged users create user namespaces. Most distributions allow this by default; see
  [Troubleshooting](../troubleshooting.md#user-namespaces) if yours doesn't.
- A Wayland or X11 desktop session.

## Install

Pomlet is in the `pomlet` overlay. Add the overlay with `eselect repository` (from `app-eselect/eselect-repository`),
then install the package:

```
sudo eselect repository add pomlet git https://github.com/pomlet/gentoo-overlay.git
sudo emaint sync -r pomlet
sudo emerge app-emulation/pomlet-bin
```

## First start

Your first `pomlet install` creates your prefix in
`~/.local/share/pomlet/prefix`. Pomlet runs the Darling that `pomlet-bin` ships, whose macOS system stays
read-only; your applications, their settings and everything else you change live in the prefix.

Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

Installed applications appear in your desktop's application menu.

## Update

`sudo emaint sync -r pomlet`, then update your system as usual, e.g. `sudo emerge -uDN @world`.

## Uninstall

```
sudo emerge --deselect app-emulation/pomlet-bin
sudo emerge --depclean app-emulation/pomlet-bin
```

Your prefix in `~/.local/share/pomlet/prefix` stays, with your applications and their data. Run
`pomlet remove App` before removing the package to delete an application and its menu entries. To delete the
prefix and Pomlet's state afterwards (Darling leaves some directories in the prefix read-only):

```
chmod -R u+w ~/.local/share/pomlet
rm -rf ~/.local/share/pomlet ~/.local/state/pomlet
```

## Troubleshooting

For anything else, run `pomlet doctor` and see [Troubleshooting](../troubleshooting.md).
