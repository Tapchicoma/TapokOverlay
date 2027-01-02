# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=standalone
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1

DESCRIPTION="Undetected Python version of the Playwright automation library"
HOMEPAGE="
	https://github.com/Kaliiiiiiiiii-Vinyzu/patchright-python
	https://pypi.org/project/patchright/
"
# Upstream publishes wheels without sdists. The amd64 wheel contains the
# JavaScript driver; its bundled node binary is removed below.
MY_HASH="0dd1fbe35c279e52d4e0e1414592381eb938a79345ea2dd008597259ac6a"
MY_WHEEL="${P}-py3-none-manylinux1_x86_64.whl"
SRC_URI="https://files.pythonhosted.org/packages/1b/76/${MY_HASH}/${MY_WHEEL}"
S=${WORKDIR}

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	dev-python/greenlet[${PYTHON_USEDEP}]
	dev-python/pyee[${PYTHON_USEDEP}]
	net-libs/nodejs
"

distutils_enable_tests import-check

src_unpack() {
	# The wheel is installed directly by distutils_wheel_install.
	:
}

python_compile() {
	distutils_wheel_install "${BUILD_DIR}/install" \
		"${DISTDIR}/${MY_WHEEL}"

	local pkgdir="${BUILD_DIR}/install$(python_get_sitedir)/${PN}"
	rm -f "${pkgdir}/driver/node" "${pkgdir}/driver/node.exe" ||
		die "failed to remove the bundled Node.js executable"

	# Use Gentoo's Node.js with the upstream JavaScript driver.
	sed -i \
		-e 's|str(driver_path / "node.exe")|"/usr/bin/node"|' \
		-e 's|str(driver_path / "node")|"/usr/bin/node"|' \
		"${pkgdir}/_impl/_driver.py" ||
		die "failed to configure the Patchright driver"
}
