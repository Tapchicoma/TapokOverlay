# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )
DISTUTILS_USE_PEP517="setuptools"

inherit distutils-r1 pypi

DESCRIPTION="GCode processor to add klipper cancel-object markers"
HOMEPAGE="https://github.com/kageurufu/cancelobject-preprocessor"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="amd64 arm arm64"

BDEPEND="
	dev-python/setuptools[${PYTHON_USEDEP}]
"
