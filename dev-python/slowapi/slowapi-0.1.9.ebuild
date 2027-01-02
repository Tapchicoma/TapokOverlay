# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=poetry-core
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="A rate limiting extension for Starlette and Fastapi"
HOMEPAGE="
	https://github.com/laurents/slowapi/
	https://pypi.org/project/slowapi/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND=">=dev-python/limits-2.3[${PYTHON_USEDEP}]"
BDEPEND=">=dev-python/poetry-core-1.0.0[${PYTHON_USEDEP}]"
