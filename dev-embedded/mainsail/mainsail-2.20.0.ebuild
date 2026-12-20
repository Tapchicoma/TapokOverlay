# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Web user interface for Klipper 3D printers"
HOMEPAGE="https://github.com/mainsail-crew/mainsail/"
SRC_URI="https://github.com/mainsail-crew/mainsail/releases/download/v${PV}/mainsail.zip -> ${P}.zip"

# The release zip is flat (no top-level directory), so it unpacks directly
# into ${WORKDIR}.
S="${WORKDIR}"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

BDEPEND="app-arch/unzip"

src_install() {
	insinto /usr/share/${PN}
	doins -r .
}

pkg_postinst() {
	elog "Mainsail is a static web interface for Klipper."
	elog "Serve ${EPREFIX}/usr/share/${PN} with a web server (such as nginx)"
	elog "and configure it to proxy the Moonraker API."
	elog "Setup instructions: https://docs.mainsail.xyz/setup"
}
