# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Tested with Rust 1.99.1. Upstream's rust-toolchain.toml pins 1.101.0.
RUST_MIN_VER="1.99.1"

inherit cargo

DEPS_URI="https://github.com/Tapchicoma/ebuild-deps/raw/refs/heads/main"

DESCRIPTION="Fast, disk space efficient package manager"
HOMEPAGE="https://pnpm.io/"
SRC_URI="
	https://github.com/pnpm/pnpm/archive/refs/tags/v${PV}.tar.gz \
		-> ${P}.tar.gz
	${DEPS_URI}/rust-deps/${P}-crates.tar.xz
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="!net-libs/nodejs[corepack(-)]"
BDEPEND="
	dev-build/cmake
	dev-lang/nasm
	virtual/pkgconfig
"

QA_FLAGS_IGNORED="usr/bin/${PN}"
DOCS=( README.md LICENSE )

src_unpack() {
	cargo_src_unpack

	# cargo.eclass replaces crates.io with its directory source. Add the
	# equivalent replacements for the three git dependencies in Cargo.lock.
	local dashmap_uri="https://github.com/pnpm/dashmap"
	local dashmap_rev="4401b5c0b2626266dd5d5a9202677bca8b53e57a"
	local libsql_uri="https://github.com/pnpm/libsql"
	local libsql_rev="f1163c94b50cb45670496caf9154436bfefa4625"
	local node_semver_uri="https://github.com/pnpm/node-semver-rs"
	local node_semver_rev="35c62d50b64e4a945d578c0b1687f0f5dc8dd209"

	cat >> "${ECARGO_HOME}/config.toml" <<-EOF || \
		die "failed to configure vendored git dependencies"
[source."git+${dashmap_uri}?rev=${dashmap_rev}"]
git = "${dashmap_uri}"
rev = "${dashmap_rev}"
replace-with = "gentoo"

[source."git+${libsql_uri}?rev=${libsql_rev}"]
git = "${libsql_uri}"
rev = "${libsql_rev}"
replace-with = "gentoo"

[source."git+${node_semver_uri}?rev=${node_semver_rev}"]
git = "${node_semver_uri}"
rev = "${node_semver_rev}"
replace-with = "gentoo"
	EOF
}

src_configure() {
	cargo_src_configure --bin pnpm
}

src_compile() {
	cargo_src_compile
}

src_install() {
	dobin "$(cargo_target_dir)/pnpm" || die "failed to install pnpm"
	einstalldocs
}
