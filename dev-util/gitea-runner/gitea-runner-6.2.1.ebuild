# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-env systemd

DEPS_URI="https://github.com/Tapchicoma/ebuild-deps/raw/refs/heads/main"

DESCRIPTION="Runs jobs of Gitea Actions workflows"
HOMEPAGE="https://gitea.com/gitea/runner"
SRC_URI="
	https://gitea.com/api/v1/repos/gitea/runner/archive/v${PV}.tar.gz \
		-> ${P}.tar.gz
	${DEPS_URI}/go-deps/${P}-vendor.tar.xz
"
S="${WORKDIR}/runner"

# Licenses reported by lichen for the statically linked Go dependencies.
LICENSE="Apache-2.0 BSD CC-BY-SA-4.0 ISC MIT"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+docker podman"
REQUIRED_USE="|| ( docker podman )"

DEPEND="
	acct-group/gitea-runner
	acct-user/gitea-runner[docker=,podman=]
"
RDEPEND="
	${DEPEND}
	>=dev-vcs/git-2.34.1
	app-shells/bash
	docker? ( app-containers/docker )
	podman? ( app-containers/podman )
"
# go.mod declares Go 1.27 and toolchain go1.27.5.
BDEPEND=">=dev-lang/go-1.27.5"

src_unpack() {
	default

	# The Go dependency tree ships as a vendor distfile rather than a
	# module cache; put it where the toolchain expects it.
	mv "${WORKDIR}/vendor" "${S}/" || \
		die "failed to move vendor directory into ${S}"
}

src_compile() {
	local -x CGO_ENABLED=0
	go-env_set_compile_environment

	go build -mod=vendor -trimpath \
		-ldflags "-X gitea.com/gitea/runner/internal/pkg/ver.version=v${PV}" \
		-o "${PN}" . || die "failed to build ${PN}"
}

src_install() {
	local initd="${T}/${PN}.initd"
	local unit="${T}/${PN}.service"

	dobin "${PN}"

	insinto /etc/${PN}
	newins "${FILESDIR}/config.yaml" config.yaml
	fowners root:${PN} /etc/${PN}
	fowners root:${PN} /etc/${PN}/config.yaml
	fperms 0640 /etc/${PN}/config.yaml
	fperms 0750 /etc/${PN}

	keepdir /var/lib/${PN}
	fowners ${PN}:${PN} /var/lib/${PN}
	fperms 0750 /var/lib/${PN}

	cp "${FILESDIR}/${PN}.initd" "${initd}" || \
		die "failed to copy OpenRC init script"
	cp "${FILESDIR}/${PN}.service" "${unit}" || \
		die "failed to copy systemd unit"

	if use docker; then
		sed -i '/need net/a\\tuse docker' "${initd}" || \
			die "failed to add Docker OpenRC dependency"
		sed -i \
			-e '/^After=network-online.target$/a\\After=docker.service' \
			-e '/^Wants=network-online.target$/a\\Wants=docker.service' \
			"${unit}" || die "failed to add Docker systemd dependency"
	fi

	if use podman; then
		sed -i '/need net/a\\tuse podman' "${initd}" || \
			die "failed to add Podman OpenRC dependency"
		sed -i \
			-e '/^After=network-online.target$/a\\After=podman.service' \
			-e '/^Wants=network-online.target$/a\\Wants=podman.service' \
			"${unit}" || die "failed to add Podman systemd dependency"
	fi

	systemd_dounit "${unit}"
	newinitd "${initd}" ${PN}
	newconfd "${FILESDIR}/${PN}.confd" ${PN}

	dodoc README.md internal/pkg/config/config.example.yaml
}

pkg_postinst() {
	elog "Register the runner before starting the service. Run the command as"
	elog "${PN} so the registration file remains writable by the service:"
	elog "  runuser -u ${PN} -- ${EROOT}/usr/bin/${PN} register \\"
	elog "    --config ${EROOT}/etc/${PN}/config.yaml"
	elog "See ${EROOT}/usr/share/doc/${PF}/config.example.yaml.bz2"
	elog "for all configuration options."
}
