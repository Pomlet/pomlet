#!/bin/sh
# Install Pomlet and its Darling from the release packages for this distribution, then set up a
# prefix for the current user. Run it as your user; installing the packages asks for sudo.
#   curl -fsSL https://github.com/pomlet/pomlet/releases/latest/download/install.sh | sh
# POMLET_DOWNLOAD names another location of the release assets, e.g. file:///path/to/assets, and
# POMLET_FLAKE another flake for Nix.
set -eu

version=0.1.0
release=1
download=${POMLET_DOWNLOAD:-https://github.com/pomlet/pomlet/releases/download/v$version}
flake=${POMLET_FLAKE:-github:pomlet/pomlet/v$version}

fail() {
    printf 'Pomlet: %s\n' "$*" >&2
    exit 1
}

say() {
    printf 'Pomlet: %s\n' "$*"
}

# Prints 1 when version $1 is at least $2 (both MAJOR.MINOR).
at_least() {
    echo "$1 $2" | awk '{ split($1, a, "."); split($2, b, "."); print (a[1] > b[1] || (a[1] == b[1] && a[2] >= b[2])) ? 1 : 0 }'
}

# Darling runs each prefix in a user namespace and mounts an overlay inside it.
check_kernel() {
    [ "$(uname -m)" = x86_64 ] || fail "Pomlet runs on x86_64 only; this machine is $(uname -m)."

    kernel=$(uname -r | cut -d. -f1,2)
    [ "$(at_least "$kernel" 5.11)" = 1 ] ||
        fail "Linux 5.11 or newer is needed for overlay mounts in user namespaces; this is $(uname -r)."

    [ "$(cat /proc/sys/user/max_user_namespaces 2>/dev/null || echo 1)" != 0 ] ||
        fail "User namespaces are disabled. Enable them with: sudo sysctl -w user.max_user_namespaces=28633"

    [ "$(cat /proc/sys/kernel/unprivileged_userns_clone 2>/dev/null || echo 1)" != 0 ] ||
        fail "Unprivileged user namespaces are disabled. Enable them with: sudo sysctl -w kernel.unprivileged_userns_clone=1"

    # Ubuntu's AppArmor allows them only to programs with a profile; the Debian package installs one for Darling.
    restricted=$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null || echo 0)
    if [ "$restricted" = 1 ]; then
        [ "$family" = debian ] ||
            fail "AppArmor restricts user namespaces (kernel.apparmor_restrict_unprivileged_userns = 1), and Pomlet has no AppArmor profile for this distribution. Allow them with: sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0"
    elif command -v unshare >/dev/null && ! unshare --user --map-root-user --mount true 2>/dev/null; then
        fail "This system refuses to create user namespaces, which Darling needs. Check for a security policy (SELinux, a hardened kernel, a container) that blocks unshare(CLONE_NEWUSER)."
    fi
}

detect() {
    [ ! -r /etc/os-release ] || . /etc/os-release
    family=
    [ -e /run/ostree-booted ] && command -v rpm-ostree >/dev/null && family=ostree
    for id in ${ID:-} ${ID_LIKE:-}; do
        [ -n "$family" ] && break
        case $id in
        nixos | steamos) family=$id ;;
        debian | ubuntu) family=debian ;;
        fedora | rhel | centos | suse | opensuse | opensuse-tumbleweed) family=rpm ;;
        arch) family=arch ;;
        esac
    done
    if [ "$family" = steamos ] || [ -z "$family" ]; then
        command -v nix >/dev/null && family=nix
    fi
    case $family in
    nixos) family=nix ;;
    steamos) fail "SteamOS's system is read-only. Install Nix (https://nixos.org/download), then run this again." ;;
    '') fail "There is no Pomlet package for ${PRETTY_NAME:-this distribution}. Install Nix (https://nixos.org/download), then run this again, or build Pomlet from source." ;;
    esac
}

root() {
    if [ "$(id -u)" = 0 ]; then
        "$@"
    elif command -v sudo >/dev/null; then
        sudo "$@"
    else
        fail "Installing the packages needs root; install sudo or run this as root."
    fi
}

fetch() {
    for asset; do
        say "downloading $asset"
        if command -v curl >/dev/null; then
            curl -fsSL "$download/$asset" -o "$work/$asset"
        elif command -v wget >/dev/null; then
            wget -q "$download/$asset" -O "$work/$asset"
        else
            fail "Downloading needs curl or wget."
        fi || fail "cannot download $download/$asset"
    done
    (cd "$work" && grep -E "  ($(echo "$@" | tr ' ' '|'))\$" SHA256SUMS | sha256sum -c --quiet) ||
        fail "the downloaded packages do not match SHA256SUMS"
}

install_packages() {
    case $family in
    debian)
        fetch SHA256SUMS "pomlet_$version-${release}_amd64.deb" "pomlet-darling_$version-${release}_amd64.deb"
        root apt-get update -q
        root apt-get install -y "$work/pomlet_$version-${release}_amd64.deb" "$work/pomlet-darling_$version-${release}_amd64.deb"
        ;;
    rpm)
        fetch SHA256SUMS "pomlet-$version-$release.x86_64.rpm" "pomlet-darling-$version-$release.x86_64.rpm"
        if command -v dnf >/dev/null; then
            root dnf install -y "$work"/*.rpm
        elif command -v zypper >/dev/null; then
            root zypper --non-interactive install --allow-unsigned-rpm "$work"/*.rpm
        else
            fail "Installing the RPM packages needs dnf or zypper."
        fi
        ;;
    ostree)
        fetch SHA256SUMS "pomlet-$version-$release.x86_64.rpm" "pomlet-darling-$version-$release.x86_64.rpm"
        root rpm-ostree install --idempotent "$work"/*.rpm
        if ! root rpm-ostree apply-live; then
            say "restart the computer to finish the installation, then run: pomlet setup --host"
            exit 0
        fi
        ;;
    arch)
        fetch SHA256SUMS "pomlet-$version-$release-x86_64.pkg.tar.zst" "pomlet-darling-$version-$release-x86_64.pkg.tar.zst"
        root pacman -U --noconfirm --needed "$work"/*.pkg.tar.zst
        ;;
    nix)
        nix --extra-experimental-features 'nix-command flakes' profile install "$flake#pomlet-host"
        ;;
    esac
}

detect
check_kernel
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
install_packages
command -v pomlet >/dev/null || PATH=$HOME/.nix-profile/bin:$HOME/.local/state/nix/profile/bin:$PATH
pomlet setup --host
say "installed. Install an application with: pomlet install ~/Downloads/App.pkg"
