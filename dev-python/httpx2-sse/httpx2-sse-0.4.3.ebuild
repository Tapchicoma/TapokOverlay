# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..14} )

PYPI_PN="httpx-sse"

inherit distutils-r1 pypi

DESCRIPTION="Consume Server-Sent Event messages with HTTPX2"
HOMEPAGE="
	https://github.com/florimondmanca/httpx-sse
	https://pypi.org/project/httpx-sse/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND=">=dev-python/httpx2-2.10.0[${PYTHON_USEDEP}]"
BDEPEND="
	dev-python/setuptools-scm[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

python_prepare_all() {
	# HTTPX2 is a compatible continuation of HTTPX.
	find src -name '*.py' -exec sed -i \
		-e 's/^import httpx\(.*\)$/import httpx2 as httpx\1/' \
		-e 's/^from httpx\./from httpx2./' \
		-e 's/^from httpx import/from httpx2 import/' {} + ||
		die "failed to migrate HTTPX imports"
	distutils-r1_python_prepare_all
}
