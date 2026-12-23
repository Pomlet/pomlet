---
title: Install Pomlet on Gentoo
sidebar:
  label: Gentoo
---

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- A Linux kernel that lets unprivileged users create user namespaces. Most distributions allow this by default; see
  [Troubleshooting](/wiki/troubleshooting/#user-namespaces) if yours doesn't.
- A Wayland or X11 desktop session.

## Install

Pomlet is in the `pomlet` overlay and keyworded `~amd64`. Add the overlay with `eselect repository`, accept the
keyword on a stable system, then install the package:

```
sudo eselect repository add pomlet git https://github.com/pomlet/gentoo-overlay.git
sudo emaint sync -r pomlet
echo 'app-emulation/pomlet ~amd64' | sudo tee /etc/portage/package.accept_keywords/pomlet
sudo emerge app-emulation/pomlet
pomlet setup
```

## First start

`pomlet setup` creates your prefix in `~/.local/share/pomlet/prefix` and pulls the Darling container image, which
runs in Podman. The image's macOS system stays read-only; your applications, their settings and everything else you
change live in the prefix.

Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

Installed applications appear in your desktop's application menu.

## Update

`sudo emaint sync -r pomlet`, then update your system as usual, e.g. `sudo emerge -uDN @world`.

## Uninstall

```
pomlet uninstall
sudo emerge --depclean app-emulation/pomlet
```

`pomlet uninstall` removes Pomlet's desktop entries and settings and keeps your prefix. To delete your applications
and their data too, run `pomlet uninstall --purge` instead.

## Troubleshooting

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
