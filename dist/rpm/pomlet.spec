# Pomlet launcher and native helpers.
# Darling comes from pomlet-darling, or else from a container image that `pomlet setup --container` pulls.
Name:           pomlet
Version:        0.1.0
Release:        1%{?dist}
Summary:        Install and run macOS applications on Linux in a Darling runtime container
License:        MIT AND GPL-3.0-or-later
Source0:        pomlet-native-%{version}.tar.gz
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
BuildRequires:  pkgconfig(xkbcommon)
# Files and sonames rather than package names, which differ between Fedora and openSUSE.
Requires:       /usr/bin/dbus-daemon
Requires:       /usr/bin/desktop-file-validate
Requires:       /usr/bin/xdg-open
Requires:       glib-networking
Requires:       shared-mime-info
Requires:       (pomlet-darling or podman)

%description
Pomlet installs macOS .pkg and .dmg packages into a Darling runtime container,
adds their applications to the desktop and opens files and URLs in them. This
package holds the launcher and its native web view, sign-in and keystore
helpers.

%prep
%autosetup -n pomlet-native-%{version}

%build
export RUSTFLAGS="%{build_rustflags}" CARGO_TARGET_DIR=target POMLET_LIBEXEC_DIR=%{_libexecdir}/pomlet
cargo build --frozen --release --manifest-path launcher/Cargo.toml
cargo build --frozen --release --manifest-path keystore/Cargo.toml

%set_build_flags
for component in webview auth-session; do
    cmake -S $component -B build-$component -DCMAKE_BUILD_TYPE=None -DCMAKE_INSTALL_PREFIX=%{_prefix} \
        -DCMAKE_INSTALL_LIBEXECDIR=%{_libexecdir} -DBUILD_TESTING=OFF
    cmake --build build-$component --parallel %{_smp_build_ncpus}
done

%install
install -Dm755 target/release/pomlet target/release/pomlet-keystore -t %{buildroot}%{_bindir}
install -Dm644 launcher/data/pomlet-installer.desktop -t %{buildroot}%{_datadir}/applications
install -Dm644 launcher/data/mime/packages/pomlet.xml -t %{buildroot}%{_datadir}/mime/packages
cp -r launcher/data/icons %{buildroot}%{_datadir}/

for component in webview auth-session; do
    DESTDIR=%{buildroot} cmake --install build-$component
done

cp launcher/LICENSE LICENSE
cp keystore/COPYING COPYING

%check
CARGO_TARGET_DIR=target cargo test --frozen --release --manifest-path launcher/Cargo.toml

%files
%license LICENSE COPYING
%{_bindir}/pomlet
%{_bindir}/pomlet-auth-session
%{_bindir}/pomlet-keystore
%{_libexecdir}/pomlet/
%{_datadir}/applications/pomlet-installer.desktop
%{_datadir}/mime/packages/pomlet.xml
%{_datadir}/icons/hicolor/*/mimetypes/pomlet-package.*
%{_datadir}/applications/org.pomlet.Authentication.desktop
%{_datadir}/dbus-1/services/org.pomlet.Authentication.service

%changelog
* Fri Nov 27 2026 DaniD3v <sch220233@spengergasse.at> - 0.1.0-1
- First package
