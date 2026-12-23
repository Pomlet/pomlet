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

Pomlet is in the `pomlet` overlay and keyworded `~amd64`. Add the overlay with `eselect repository` (from
`app-eselect/eselect-repository`), accept the keyword (needed on a stable system), then install the package:

```
sudo eselect repository add pomlet git https://github.com/pomlet/gentoo-overlay.git
sudo emaint sync -r pomlet
sudo mkdir -p /etc/portage/package.accept_keywords
echo 'app-emulation/pomlet ~amd64' | sudo tee /etc/portage/package.accept_keywords/pomlet
sudo emerge app-emulation/pomlet
pomlet setup
```

## First start

`pomlet setup` pulls the Darling container image and creates the Podman container that runs it. Your prefix lives
in the Podman volume `pomlet-prefix`: the image's macOS system stays read-only, and your applications, their
settings and everything else you change live in the volume.

Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

Installed applications appear in your desktop's application menu.

## Update

`sudo emaint sync -r pomlet`, then update your system as usual, e.g. `sudo emerge -uDN @world`.

## Uninstall

```
sudo emerge --deselect app-emulation/pomlet
sudo emerge --depclean app-emulation/pomlet
```

Pomlet's container and the prefix volume `pomlet-prefix` stay, with your applications and their data. Run
`pomlet remove App` before removing the package to delete an application and its menu entries. To delete the
container, the volume and Pomlet's settings afterwards:

```
podman rm -f pomlet
podman volume rm pomlet-prefix
rm -rf ~/.config/pomlet ~/.local/state/pomlet
```

## Troubleshooting

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
