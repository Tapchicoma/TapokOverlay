# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Toolbox for generating alpha shapes"
HOMEPAGE="
	https://github.com/bellockk/alphashape/
	https://pypi.org/project/alphashape/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	>=dev-python/click-6.0[${PYTHON_USEDEP}]
	>=dev-python/click-log-0.3.2[${PYTHON_USEDEP}]
	>=dev-python/networkx-2.5[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.8.0[${PYTHON_USEDEP}]
	>=dev-python/rtree-0.9.7[${PYTHON_USEDEP}]
	>=dev-python/scipy-1.0.0[${PYTHON_USEDEP}]
	>=dev-python/shapely-1.4.0[${PYTHON_USEDEP}]
	>=dev-python/trimesh-3.9.8[${PYTHON_USEDEP}]
"
