# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-env systemd

# Upstream asks for pnpm 12 and Node >=22.22.0.
SWAGGER_UI_PV="5.33.0"
SWAGGER_UI_URI="https://github.com/swagger-api/swagger-ui/archive/refs/tags"
DEPS_URI="https://github.com/Tapchicoma/ebuild-deps/raw/refs/heads/main"

DESCRIPTION="Authentication and authorization server"
HOMEPAGE="https://www.authelia.com"
SRC_URI="
	https://github.com/authelia/authelia/archive/refs/tags/v${PV}.tar.gz \
		-> ${P}.tar.gz
	swagger? ( ${SWAGGER_UI_URI}/v${SWAGGER_UI_PV}.tar.gz \
		-> swagger-ui-${SWAGGER_UI_PV}.tar.gz )
	${DEPS_URI}/npm-deps/${P}-pnpm-store.tar.xz
	${DEPS_URI}/go-deps/${P}-vendor.tar.xz
"

LICENSE="Apache-2.0 BSD MIT OFL-1.1"
SLOT="0"
KEYWORDS="~amd64"
IUSE="redis swagger"

DEPEND="
	acct-group/authelia
	acct-user/authelia
"
RDEPEND="${DEPEND}
	redis? ( dev-db/redis )
"

BDEPEND="
	>=dev-lang/go-1.27.1
	>=net-libs/nodejs-22.22.0
	>=sys-apps/pnpm-12
	<sys-apps/pnpm-13
"

src_unpack() {
	cd "${WORKDIR}" || die "failed to enter ${WORKDIR}"
	unpack "${P}.tar.gz" "${P}-vendor.tar.xz" \
		"${P}-pnpm-store.tar.xz" \
		|| die "failed to unpack Authelia sources"

	mv "${WORKDIR}/vendor" "${S}/" || \
		die "failed to move vendor directory into ${S}"
}

src_compile() {
	# Keep all tool caches inside the build sandbox.
	local -x HOME="${WORKDIR}/home"
	local -x npm_config_registry="https://registry.npmjs.org/"
	mkdir -p "${HOME}" || die "failed to create build HOME"

	go-env_set_compile_environment

	cd web || die "failed to enter web directory"
	# pnpm 12's policy check otherwise requests registry metadata even
	# with a frozen lockfile. The lockfile and offline store are fixed.
	pnpm install --frozen-lockfile --offline --ignore-scripts \
		--trust-lockfile --registry="${npm_config_registry}" \
		--store-dir "${WORKDIR}"/pnpm-store \
		--cache-dir "${WORKDIR}"/pnpm-cache \
		|| die "pnpm install failed"
	pnpm run build || die "web app build failed"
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
	local ldflags="-linkmode=external"
	ldflags+=" -X '${utils_pkg}.BuildTag=v${PV}'"
	ldflags+=" -X '${utils_pkg}.BuildState=tagged clean'"
	go build -mod=vendor -buildmode=pie -trimpath \
		-ldflags "${ldflags}" \
		-o authelia ./cmd/authelia/ || die "failed to build Authelia"
}

src_install() {
	local initd="${T}/${PN}.initd"
	local unit="${T}/${PN}.service"

	dobin authelia

	insinto /etc/${PN}
	newins config.template.yml configuration.yml
	sed -i \
		-e 's/^# log:$/log:/' \
		-e "s|^  # file_path:.*|  file_path: '/var/log/authelia.log'|" \
		"${ED}/etc/${PN}/configuration.yml" || \
		die "failed to configure Authelia logging"
	fowners "${PN}:${PN}" /etc/${PN}
	fowners "${PN}:${PN}" /etc/${PN}/configuration.yml
	fperms 0750 /etc/${PN}
	fperms 0640 /etc/${PN}/configuration.yml

	keepdir /var/lib/${PN}
	fowners "${PN}:${PN}" /var/lib/${PN}
	fperms 0750 /var/lib/${PN}

	cp "${FILESDIR}/${PN}.initd" "${initd}" || \
		die "failed to copy OpenRC init script"
	cp "${FILESDIR}/${PN}.service" "${unit}" || \
		die "failed to copy systemd unit"

	if use redis; then
		sed -i '/need net/a\\tneed redis' "${initd}" || \
			die "failed to add Redis OpenRC dependency"
		sed -i \
			'/^After=network.target$/a\Requires=redis.service\nAfter=redis.service' \
			"${unit}" || die "failed to add Redis systemd dependency"
	fi

	systemd_dounit "${unit}"
	newinitd "${initd}" ${PN}
	newconfd "${FILESDIR}/${PN}.confd" ${PN}

	dodoc README.md
}

pkg_postinst() {
	local log="${EROOT}/var/log/${PN}.log"

	if [[ ! -e "${log}" ]]; then
		touch "${log}" || die "failed to create ${log}"
	fi
	chown --no-dereference "${PN}:${PN}" "${log}" || \
		die "failed to set ownership on ${log}"
	chmod 0640 "${log}" || die "failed to set permissions on ${log}"

	elog "Authelia reads its configuration from"
	elog "${EROOT}/etc/authelia/configuration.yml."
	elog "Edit the installed upstream template before starting the service."
	elog "Configure authentication, access control, session secrets, and"
	elog "storage. SQLite data can be kept in ${EROOT}/var/lib/authelia."
}
