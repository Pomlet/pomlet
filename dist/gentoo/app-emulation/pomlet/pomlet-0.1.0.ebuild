# Pomlet launcher and native helpers.
# The Darling runtime is a container image that `pomlet setup` pulls.

EAPI=8

RUST_MIN_VER="1.92.0"

inherit cargo cmake xdg

DESCRIPTION="Install and run macOS applications on Linux in a Darling runtime container"
# The release's source archive, with the crates vendored. The Manifest is not tracked: the published overlay
# carries the one `ebuild pomlet-${PV}.ebuild manifest` generates from that archive.
SRC_URI="https://github.com/pomlet/pomlet/releases/download/v${PV}/pomlet-native-${PV}.tar.gz"
S="${WORKDIR}/pomlet-native-${PV}"

# The keystore is GPL-3+, the rest of Pomlet MIT; the others belong to the vendored crates.
LICENSE="MIT GPL-3+ Apache-2.0 BSD MPL-2.0 Unicode-3.0 ZLIB"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="
	app-crypt/libsecret
	dev-libs/glib:2
	dev-libs/json-glib
	net-libs/webkit-gtk:6
	x11-libs/libX11
	x11-libs/libxkbcommon
"
RDEPEND="${DEPEND}
	app-containers/podman
	dev-util/desktop-file-utils
	net-libs/glib-networking
	sys-apps/dbus
	x11-misc/shared-mime-info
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
	export POMLET_LIBEXEC_DIR="${EPREFIX}/usr/libexec/pomlet"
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
	dobin "launcher/$(cargo_target_dir)/pomlet" "keystore/$(cargo_target_dir)/pomlet-keystore"
	domenu launcher/data/pomlet-installer.desktop
	insinto /usr/share/mime/packages
	doins launcher/data/mime/packages/pomlet.xml
	insinto /usr/share
	doins -r launcher/data/icons

	local component
	for component in "${COMPONENTS[@]}"; do
		CMAKE_USE_DIR="${S}/${component}" BUILD_DIR="${WORKDIR}/build-${component}" cmake_src_install
	done
}
