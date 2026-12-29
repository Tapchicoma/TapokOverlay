# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-env systemd

# Upstream asks for pnpm 12 and Node >=22.22.0. pnpm 12 uses a native
# executable, so the package matching the active libc is included as well.
PNPM_PV="12.31.0"
PNPM_NPM_URI="https://registry.npmjs.org/@pnpm"
SWAGGER_UI_PV="5.33.0"
SWAGGER_UI_URI="https://github.com/swagger-api/swagger-ui/archive/refs/tags"
DEPS_URI="https://github.com/Tapchicoma/ebuild-deps/raw/refs/heads/main"

DESCRIPTION="Authentication and authorization server"
HOMEPAGE="https://www.authelia.com"
SRC_URI="
	https://github.com/authelia/authelia/archive/refs/tags/v${PV}.tar.gz \
		-> ${P}.tar.gz
	https://registry.npmjs.org/pnpm/-/pnpm-${PNPM_PV}.tgz
	elibc_glibc? (
		${PNPM_NPM_URI}/exe.linux-x64/-/exe.linux-x64-${PNPM_PV}.tgz \
			-> ${P}-pnpm-exe.linux-x64.tgz
	)
	elibc_musl? (
		${PNPM_NPM_URI}/exe.linux-x64-musl/-/exe.linux-x64-musl-${PNPM_PV}.tgz \
			-> ${P}-pnpm-exe.linux-x64-musl.tgz
	)
	swagger? ( ${SWAGGER_UI_URI}/v${SWAGGER_UI_PV}.tar.gz \
		-> swagger-ui-${SWAGGER_UI_PV}.tar.gz )
	${DEPS_URI}/npm-deps/${P}-pnpm-store.tar.xz
	${DEPS_URI}/go-deps/${P}-vendor.tar.xz
"

LICENSE="Apache-2.0 BSD MIT OFL-1.1"
SLOT="0"
KEYWORDS="~amd64"
IUSE="swagger"

DEPEND="
	acct-group/authelia
	acct-user/authelia
"
RDEPEND="${DEPEND}"

BDEPEND="
	>=dev-lang/go-1.27.1
	>=net-libs/nodejs-22.22.0
"

src_unpack() {
	cd "${WORKDIR}" || die "failed to enter ${WORKDIR}"
	unpack "${P}.tar.gz" "${P}-vendor.tar.xz" \
		"${P}-pnpm-store.tar.xz" "pnpm-${PNPM_PV}.tgz" \
		|| die "failed to unpack Authelia sources"

	# The native archives also contain a top-level package directory. Unpack
	# the selected libc variant beside the pnpm wrapper, where its launcher
	# expects it.
	local native_pkg
	if use elibc_glibc; then
		native_pkg="exe.linux-x64"
	elif use elibc_musl; then
		native_pkg="exe.linux-x64-musl"
	else
		die "unsupported libc for pnpm native executable"
	fi
	mkdir -p "${WORKDIR}/@pnpm/${native_pkg}" || \
		die "failed to create pnpm native package directory"
	tar -xf "${DISTDIR}/${P}-pnpm-${native_pkg}.tgz" \
		-C "${WORKDIR}/@pnpm/${native_pkg}" --strip-components=1 || \
		die "failed to unpack pnpm native executable"

	mv "${WORKDIR}/vendor" "${S}/" || \
		die "failed to move vendor directory into ${S}"
}

src_compile() {
	# Keep all tool caches inside the build sandbox.
	local -x HOME="${WORKDIR}/home"
	local -x npm_config_registry="https://registry.npmjs.org/"
	mkdir -p "${HOME}" || die "failed to create build HOME"

	go-env_set_compile_environment

	local pnpm=(node "${WORKDIR}"/package/bin/pnpm.mjs)
	cd web || die "failed to enter web directory"
	# pnpm 12's policy check otherwise requests registry metadata even
	# with a frozen lockfile. The lockfile and offline store are fixed.
	"${pnpm[@]}" install --frozen-lockfile --offline --ignore-scripts \
		--trust-lockfile --registry="${npm_config_registry}" \
		--store-dir "${WORKDIR}"/pnpm-store \
		--cache-dir "${WORKDIR}"/pnpm-cache \
		|| die "pnpm install failed"
	"${pnpm[@]}" run build || die "web app build failed"
	cd "${S}" || die "failed to return to ${S}"

	# Authelia requires the API templates at startup. Keep the OpenAPI
	# specification, but omit Swagger UI assets unless requested.
	cp -r api internal/server/public_html/ || \
		die "failed to install API documentation assets"
	if use swagger; then
		tar -C internal/server/public_html/api \
			--exclude=index.html --exclude='*.map' --exclude='*-es-*' \
			--exclude='swagger-ui.js' --exclude='swagger-initializer.js' \
			--strip-components=2 \
			-xf "${DISTDIR}/swagger-ui-${SWAGGER_UI_PV}.tar.gz" \
			"swagger-ui-${SWAGGER_UI_PV}/dist" || \
			die "failed to unpack Swagger UI assets"
	else
		# Authelia loads this template at startup even without Swagger UI.
		: > internal/server/public_html/api/index.html || \
			die "failed to create disabled Swagger UI index"
	fi

	# Source archives have no Git metadata; identify the release tag.
	local utils_pkg="github.com/authelia/authelia/v4/internal/utils"
	local ldflags="-linkmode=external -s -w"
	ldflags+=" -X '${utils_pkg}.BuildTag=v${PV}'"
	ldflags+=" -X '${utils_pkg}.BuildState=tagged clean'"
	go build -mod=vendor -buildmode=pie -trimpath \
		-ldflags "${ldflags}" \
		-o authelia ./cmd/authelia/ || die "failed to build Authelia"
}

src_install() {
	dobin authelia

	insinto /etc/${PN}
	newins config.template.yml configuration.yml
	fowners "${PN}:${PN}" /etc/${PN}
	fowners "${PN}:${PN}" /etc/${PN}/configuration.yml
	fperms 0750 /etc/${PN}
	fperms 0640 /etc/${PN}/configuration.yml

	keepdir /var/lib/${PN}
	fowners "${PN}:${PN}" /var/lib/${PN}
	fperms 0750 /var/lib/${PN}

	systemd_dounit "${FILESDIR}/${PN}.service"
	newinitd "${FILESDIR}/${PN}.initd" ${PN}
	newconfd "${FILESDIR}/${PN}.confd" ${PN}

	dodoc README.md
}

pkg_postinst() {
	elog "Authelia reads its configuration from"
	elog "${EROOT}/etc/authelia/configuration.yml."
	elog "Edit the installed upstream template before starting the service."
	elog "Configure authentication, access control, session secrets, and"
	elog "storage. SQLite data can be kept in ${EROOT}/var/lib/authelia."
}
