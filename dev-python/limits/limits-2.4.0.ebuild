# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Rate limiting utilities"
HOMEPAGE="
	https://limits.readthedocs.org/
	https://github.com/alisaifee/limits/
	https://pypi.org/project/limits/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

PATCHES=(
	"${FILESDIR}/limits-2.4.0-versioneer-configparser.patch"
)

# pkg_resources was split out of setuptools in version 82.
RDEPEND="
	dev-python/setuptools[${PYTHON_USEDEP}]
	<dev-python/setuptools-82[${PYTHON_USEDEP}]
"
