# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit systemd

# The pnpm store is regenerated with pnpm 12 for this revision.
DEPS_URI="https://github.com/Tapchicoma/ebuild-deps/raw/refs/heads/main"

DESCRIPTION="A modern, fast, secure, fully proxied, highly customizable application dashboard"
HOMEPAGE="https://gethomepage.dev"
SRC_URI="
	https://github.com/gethomepage/homepage/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	${DEPS_URI}/npm-deps/${PN}-${PVR}-pnpm-store.tar.xz
"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="
	acct-group/homepage
	acct-user/homepage
"
RDEPEND="
	${DEPEND}
	>=net-libs/nodejs-22
"

BDEPEND="
	>=net-libs/nodejs-22
	>=sys-apps/pnpm-12
	<sys-apps/pnpm-13
"

src_prepare() {
	default
	# Allow the log directory to be overridden via $LOGS_DIR; upstream
	# hardcodes ${CONF_DIR}/logs in src/utils/logger.js.
	eapply "${FILESDIR}"/homepage-logs-dir.patch
}

src_compile() {
	# pnpm, node and next write their caches under $HOME; keep everything
	# inside ${WORKDIR} so the build neither depends on nor pollutes the
	# build user's home (the sandbox denies writes outside it anyway).
	local -x HOME="${WORKDIR}/home"
	local -x npm_config_registry="https://registry.npmjs.org/"
	mkdir -p "${HOME}" || die "failed to create build HOME"

	# Install the locked node dependencies from the bundled pnpm store.
	# --ignore-scripts skips the "only-allow pnpm" preinstall guard, which
	# would otherwise reach for the network, and optional native addon builds.
	# pnpm 12's policy check otherwise requests registry metadata even with a
	# frozen lockfile. The lockfile and offline store are fixed.
	pnpm install --frozen-lockfile --offline --ignore-scripts \
		--trust-lockfile --registry="${npm_config_registry}" \
		--store-dir "${WORKDIR}/pnpm-store" \
		--cache-dir "${WORKDIR}/pnpm-cache" \
		|| die "pnpm install failed"

	# sharp, lightningcss, @next/swc, @tailwindcss/oxide and
	# @unrs/resolver ship per-libc native packages but, unlike e.g.
	# @rolldown, declare no "libc" field for them, so pnpm cannot filter
	# and installs every linux/x64 variant on any linux/x64 machine.
	# Drop the variants that do not match the build's libc before Next
	# traces the dependencies into the standalone output: they are dead
	# weight and their sonames trip portage's QA scan. Beware the naming
	# split -- most use "-linux-x64-gnu"/"-linux-x64-musl", but sharp's
	# glibc packages carry no suffix ("sharp-linux-x64") and its musl
	# ones say "linuxmusl". Patterns are x64-specific to match the
	# bundled store; the musl branch is untested on a musl system.
	if [[ "${CHOST}" == *-musl* ]]; then
		find node_modules \( -name '*linux-x64-gnu*' -o -name '*sharp*linux-x64*' \) \
			-prune -exec rm -rf {} + \
			|| die "failed to prune glibc native packages"
	else
		find node_modules -name '*musl*' -prune -exec rm -rf {} + \
			|| die "failed to prune musl native packages"
	fi

	NEXT_TELEMETRY_DISABLED=1 \
	NEXT_PUBLIC_VERSION="${PV}" \
	pnpm run build \
		|| die "next build failed"
}

src_install() {
	local app="${WORKDIR}/install/${PN}"
	mkdir -p "${app}" || die "failed to create staging directory"
	cp -a .next/standalone/. "${app}/" || die "failed to stage standalone output"
	cp -a .next/static "${app}/.next/static" || die "failed to stage static assets"
	cp -a public "${app}/public" || die "failed to stage public files"

	mkdir -p "${app}/src/skeleton" || die "failed to create skeleton directory"
	cp -a src/skeleton/. "${app}/src/skeleton/" || die "failed to stage config skeletons"

	insinto /usr/share
	doins -r "${app}"

	insinto /etc/${PN}
	doins src/skeleton/*
	local cfg
	for cfg in "${ED}"/etc/${PN}/*; do
		chmod 0640 "${cfg}" || die "failed to set permissions on ${cfg}"
	done
	chmod 0750 "${ED}"/etc/${PN} || die "failed to set permissions on /etc/${PN}"
	fowners -R ${PN}:${PN} /etc/${PN}

	keepdir /var/log/${PN}
	fowners ${PN}:${PN} /var/log/${PN}
	fperms 0750 /var/log/${PN}

	systemd_dounit "${FILESDIR}"/${PN}.service
	newinitd "${FILESDIR}"/${PN}.initd ${PN}
	newconfd "${FILESDIR}"/${PN}.confd ${PN}

	dodoc README.md
}

pkg_postinst() {
	elog "Homepage's YAML configuration is preinstalled in"
	elog "${EROOT}/etc/homepage."
	elog "The dashboard listens on 0.0.0.0:3000 by default."
	elog "Sign-in can be enforced via the OpenRC conf.d (or a systemd"
	elog "drop-in): set HOMEPAGE_AUTH_ENABLED=true plus HOMEPAGE_AUTH_SECRET"
	elog "(at least 32 characters) and HOMEPAGE_EXTERNAL_URL, and add"
	elog "HOMEPAGE_OIDC_ISSUER, HOMEPAGE_OIDC_CLIENT_ID and"
	elog "HOMEPAGE_OIDC_CLIENT_SECRET to use OpenID Connect."
}
