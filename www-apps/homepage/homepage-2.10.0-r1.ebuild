# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit systemd

# Homepage is built with pnpm, which Gentoo does not package, so fetch the
# self-contained pnpm tarball from the npm registry as a distfile. The
# upstream lockfile is version 9, which pnpm 10 handles (the upstream CI
# itself uses pnpm 9 and 10).
PNPM_PV="10.34.10"

DESCRIPTION="A modern, fast, secure, fully proxied, highly customizable application dashboard"
HOMEPAGE="https://gethomepage.dev"
SRC_URI="
	https://github.com/gethomepage/homepage/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	https://registry.npmjs.org/pnpm/-/pnpm-${PNPM_PV}.tgz
	https://github.com/Tapchicoma/ebuild-deps/raw/main/npm-deps/${P}-pnpm-store.tar.xz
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
	>=net-libs/nodejs-22[npm]
"

src_prepare() {
	default
	# Allow the log directory to be overridden via $LOGS_DIR; upstream
	# hardcodes ${CONF_DIR}/logs in src/utils/logger.js.
	eapply "${FILESDIR}"/${P}-logs-dir.patch
}

src_compile() {
	# pnpm, npx and next write their caches under $HOME; keep everything
	# inside ${WORKDIR} so the build neither depends on nor pollutes the
	# build user's home (the sandbox denies writes outside it anyway).
	local -x HOME="${WORKDIR}/home"
	mkdir -p "${HOME}" || die "failed to create build HOME"

	local pnpm=(node "${WORKDIR}/package/bin/pnpm.cjs")

	"${pnpm[@]}" install --frozen-lockfile --offline \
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
	"${pnpm[@]}" run build \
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
	elog "${EROOT}/etc/homepage (owned by homepage:homepage, mode 0640,"
	elog "because the files may contain API keys). Add your services in"
	elog "${EROOT}/etc/homepage/services.yaml and see"
	elog "https://gethomepage.dev/configs/ for all options."
	elog "The dashboard listens on 0.0.0.0:3000 by default - adjust"
	elog "${EROOT}/etc/conf.d/homepage (OpenRC) or use a systemd drop-in"
	elog "to change the bind address, port or log directory."
	elog "Access from hosts other than localhost requires listing them"
	elog "(comma-separated, without spaces) in HOMEPAGE_ALLOWED_HOSTS;"
	elog "see https://gethomepage.dev/installation/ for details."
}
