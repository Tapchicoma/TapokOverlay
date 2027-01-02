# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1 pypi

DESCRIPTION="Pre-compromise fork of litellm for LLM API providers"
HOMEPAGE="
	https://github.com/unclecode/nanollm/
	https://pypi.org/project/unclecode-litellm/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	>=dev-python/aiohttp-3.10[${PYTHON_USEDEP}]
	dev-python/click[${PYTHON_USEDEP}]
	>=dev-python/fastuuid-0.13.0[${PYTHON_USEDEP}]
	>=dev-python/httpx2-2.10.0[${PYTHON_USEDEP}]
	>=dev-python/importlib-metadata-6.8.0[${PYTHON_USEDEP}]
	>=dev-python/jinja2-3.1.2[${PYTHON_USEDEP}]
	>=dev-python/jsonschema-4.23.0[${PYTHON_USEDEP}]
	<dev-python/jsonschema-5.0.0[${PYTHON_USEDEP}]
	>=dev-python/openai-2.8.0[${PYTHON_USEDEP}]
	>=dev-python/pydantic-2.5.0[${PYTHON_USEDEP}]
	>=dev-python/python-dotenv-0.2.0[${PYTHON_USEDEP}]
	sci-ml/tokenizers[${PYTHON_USEDEP}]
	>=dev-python/tiktoken-0.7.0[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/setuptools-64.0.0[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

python_prepare_all() {
	# HTTPX2 is the maintained continuation of HTTPX. Keep the local
	# variable name so the many type annotations and private imports stay
	# unchanged while their implementation moves to HTTPX2.
	sed -i 's/"httpx>=0.23.0"/"httpx2>=2.10.0"/' \
		pyproject.toml || die "failed to update the HTTPX dependency"
	find litellm -name '*.py' -exec sed -i \
		-e 's/^import httpx\(.*\)$/import httpx2 as httpx\1/' \
		-e 's/^from httpx\./from httpx2./' \
		-e 's/^from httpx import/from httpx2 import/' {} + ||
		die "failed to migrate HTTPX imports"
	distutils-r1_python_prepare_all
}
