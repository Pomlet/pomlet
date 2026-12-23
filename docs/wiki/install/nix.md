---
title: Install Pomlet on Nix
sidebar:
  label: Nix
---

These instructions are for the first release, which isn't published yet.

## Requirements

- An x86_64 PC. Pomlet doesn't run on ARM.
- A Linux kernel that lets unprivileged users create user namespaces. Most distributions allow this by default; see
  [Troubleshooting](/wiki/troubleshooting/#user-namespaces) if yours doesn't.
- A Wayland or X11 desktop session.
- Nix with flakes enabled. Without them, add `--extra-experimental-features 'nix-command flakes'` to the `nix`
  commands.

## Install

```
nix profile install github:pomlet/pomlet
pomlet setup --host
```

The package installs the `pomlet` command together with Darling.

## First start

`pomlet setup --host` creates your prefix in `~/.local/share/pomlet/prefix`. Pomlet runs the packaged Darling, whose
macOS system stays read-only; your applications, their settings and everything else you change live in the prefix.

Install a macOS application from its `.pkg` or `.dmg` by double-clicking it in your file manager, or run:

```
pomlet install ~/Downloads/App.pkg
```

Installed applications appear in your desktop's application menu.

## Update

```
nix profile upgrade --all
```

## Uninstall

```
pomlet uninstall
nix profile remove pomlet
```

`pomlet uninstall` removes Pomlet's desktop entries and settings and keeps your prefix. To delete your applications
and their data too, run `pomlet uninstall --purge` instead.

## Troubleshooting

On NixOS, applications need a desktop session with `XDG_RUNTIME_DIR` set, which graphical logins provide.

For anything else, run `pomlet doctor` and see [Troubleshooting](/wiki/troubleshooting/).
