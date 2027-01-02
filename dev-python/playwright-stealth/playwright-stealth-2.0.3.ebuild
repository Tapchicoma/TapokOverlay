# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=poetry-core
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1 pypi

DESCRIPTION="Make your playwright instance stealthy"
HOMEPAGE="
	https://github.com/Mattwmaster58/playwright_stealth/
	https://pypi.org/project/playwright-stealth/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND=">=dev-python/playwright-1.40.0[${PYTHON_USEDEP}]"
BDEPEND=">=dev-python/poetry-core-2.0.0[${PYTHON_USEDEP}]"
