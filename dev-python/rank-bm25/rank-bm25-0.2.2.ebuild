# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Various BM25 algorithms for document ranking"
HOMEPAGE="
	https://github.com/dorianbrown/rank_bm25/
	https://pypi.org/project/rank-bm25/
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="dev-python/numpy[${PYTHON_USEDEP}]"

python_prepare_all() {
	# The PyPI sdist omits version.py, which setup.py imports.
	sed -i \
		-e '/^from version import get_version$/d' \
		-e "s/version=get_version()/version='${PV}'/" \
		setup.py || die "failed to fix rank-bm25 version"
	distutils-r1_python_prepare_all
}
