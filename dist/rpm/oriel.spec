# Oriel launcher and native helpers.
# The Darling runtime is a container image that `oriel setup` pulls.
Name:           oriel
Version:        0.1.0
Release:        1%{?dist}
Summary:        Install and run macOS applications on Linux in a Darling runtime container
License:        MIT AND GPL-3.0-or-later
URL:            https://github.com/pomlet/pomlet.git
Source0:        %{url}/releases/download/v%{version}/oriel-native-%{version}.tar.gz
ExclusiveArch:  x86_64

BuildRequires:  cargo
BuildRequires:  cargo-rpm-macros
BuildRequires:  cmake
BuildRequires:  gcc
BuildRequires:  pkgconfig(gio-unix-2.0)
BuildRequires:  pkgconfig(json-glib-1.0)
BuildRequires:  pkgconfig(libsecret-1)
BuildRequires:  pkgconfig(webkitgtk-6.0)
BuildRequires:  pkgconfig(x11)
Requires:       dbus-daemon
Requires:       desktop-file-utils
Requires:       glib-networking
Requires:       podman
Requires:       xdg-utils

%description
Oriel installs macOS .pkg and .dmg packages into a Darling runtime container,
adds their applications to the desktop and opens files and URLs in them. This
package holds the launcher and its native web view, sign-in and keystore
helpers.

%prep
%autosetup -n oriel-native-%{version}

%build
export RUSTFLAGS="%{build_rustflags}" CARGO_TARGET_DIR=target ORIEL_LIBEXEC_DIR=%{_libexecdir}/oriel
cargo build --frozen --release --manifest-path launcher/Cargo.toml
cargo build --frozen --release --manifest-path keystore/Cargo.toml

%set_build_flags
for component in webview auth-session; do
    cmake -S $component -B build-$component -DCMAKE_BUILD_TYPE=None -DCMAKE_INSTALL_PREFIX=%{_prefix} \
        -DCMAKE_INSTALL_LIBEXECDIR=%{_libexecdir} -DBUILD_TESTING=OFF
    cmake --build build-$component --parallel %{_smp_build_ncpus}
done

%install
install -Dm755 target/release/oriel target/release/oriel-keystore -t %{buildroot}%{_bindir}
install -Dm644 launcher/data/oriel-installer.desktop -t %{buildroot}%{_datadir}/applications

for component in webview auth-session; do
    DESTDIR=%{buildroot} cmake --install build-$component
done

cp launcher/LICENSE LICENSE
cp keystore/COPYING COPYING

%check
CARGO_TARGET_DIR=target cargo test --frozen --release --manifest-path launcher/Cargo.toml

%files
%license LICENSE COPYING
%{_bindir}/oriel
%{_bindir}/oriel-auth-session
%{_bindir}/oriel-keystore
%{_libexecdir}/oriel/
%{_datadir}/applications/oriel-installer.desktop
%{_datadir}/applications/org.oriel.Authentication.desktop
%{_datadir}/dbus-1/services/org.oriel.Authentication.service

%changelog
* Fri Nov 27 2026 DaniD3v <sch220233@spengergasse.at> - 0.1.0-1
- First package
