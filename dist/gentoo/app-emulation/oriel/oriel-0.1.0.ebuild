# Oriel launcher and native helpers.
# The Darling runtime is a container image that `oriel setup` pulls.

EAPI=8

RUST_MIN_VER="1.89.0"

inherit cargo cmake xdg

DESCRIPTION="Install and run macOS applications on Linux in a Darling runtime container"
HOMEPAGE="https://github.com/pomlet/pomlet.git"
SRC_URI="https://github.com/pomlet/pomlet.git/releases/download/v${PV}/oriel-native-${PV}.tar.gz"
S="${WORKDIR}/oriel-native-${PV}"

# The keystore is GPL-3+, the rest of Oriel MIT; the others belong to the vendored crates.
LICENSE="MIT GPL-3+ Apache-2.0 BSD MPL-2.0 Unicode-3.0 ZLIB"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="
	app-crypt/libsecret
	dev-libs/glib:2
	dev-libs/json-glib
	net-libs/webkit-gtk:6
	x11-libs/libX11
"
RDEPEND="${DEPEND}
	app-containers/podman
	dev-util/desktop-file-utils
	net-libs/glib-networking
	sys-apps/dbus
	x11-misc/xdg-utils
"
BDEPEND="virtual/pkgconfig"

COMPONENTS=( webview auth-session )

src_unpack() {
	default
	ECARGO_VENDOR="${S}/vendor" cargo_gen_config
}

src_prepare() {
	default
	# cargo_gen_config already points crates-io at the vendored crates.
	rm .cargo/config.toml || die

	local component
	for component in "${COMPONENTS[@]}"; do
		CMAKE_USE_DIR="${S}/${component}" BUILD_DIR="${WORKDIR}/build-${component}" cmake_prepare
	done
}

src_configure() {
	local component
	for component in "${COMPONENTS[@]}"; do
		local mycmakeargs=( -DCMAKE_INSTALL_LIBEXECDIR=libexec -DBUILD_TESTING=OFF )
		CMAKE_USE_DIR="${S}/${component}" BUILD_DIR="${WORKDIR}/build-${component}" cmake_src_configure
	done
}

src_compile() {
	export ORIEL_LIBEXEC_DIR="${EPREFIX}/usr/libexec/oriel"
	cargo_src_compile --manifest-path launcher/Cargo.toml
	cargo_src_compile --manifest-path keystore/Cargo.toml

	local component
	for component in "${COMPONENTS[@]}"; do
		CMAKE_USE_DIR="${S}/${component}" BUILD_DIR="${WORKDIR}/build-${component}" cmake_src_compile
	done
}

src_test() {
	cargo_src_test --manifest-path launcher/Cargo.toml
}

src_install() {
	# Each crate builds in its own target directory.
	dobin "launcher/$(cargo_target_dir)/oriel" "keystore/$(cargo_target_dir)/oriel-keystore"
	domenu launcher/data/oriel-installer.desktop

	local component
	for component in "${COMPONENTS[@]}"; do
		CMAKE_USE_DIR="${S}/${component}" BUILD_DIR="${WORKDIR}/build-${component}" cmake_src_install
	done
}
