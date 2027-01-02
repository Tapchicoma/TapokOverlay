# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1 systemd

DESCRIPTION="LLM-friendly web crawler and self-hosted scraping API"
HOMEPAGE="
	https://crawl4ai.com/
	https://github.com/unclecode/crawl4ai/
	https://docs.crawl4ai.com/
"
SRC_URI="https://github.com/unclecode/crawl4ai/archive/refs/tags/v${PV}.tar.gz \
	-> ${P}.gh.tar.gz"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64"

DOCS=( README.md LICENSE )

DEPEND="
	acct-group/crawl4ai
	acct-user/crawl4ai
"
RDEPEND="
	${DEPEND}
	$(python_gen_cond_dep '
		dev-python/aiofiles[${PYTHON_USEDEP}]
		dev-python/aiohttp[${PYTHON_USEDEP}]
		>=dev-python/anyio-4.10.0[${PYTHON_USEDEP}]
		dev-python/aiosqlite[${PYTHON_USEDEP}]
		dev-python/alphashape[${PYTHON_USEDEP}]
		dev-python/beautifulsoup4[${PYTHON_USEDEP}]
		app-arch/brotli[python,${PYTHON_USEDEP}]
		dev-python/click[${PYTHON_USEDEP}]
		dev-python/chardet[${PYTHON_USEDEP}]
		dev-python/cssselect[${PYTHON_USEDEP}]
		dev-python/fake-useragent[${PYTHON_USEDEP}]
		dev-python/h2[${PYTHON_USEDEP}]
		dev-python/humanize[${PYTHON_USEDEP}]
		dev-python/lark[${PYTHON_USEDEP}]
		dev-python/lxml[${PYTHON_USEDEP}]
		dev-python/nltk[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
		dev-python/patchright[${PYTHON_USEDEP}]
		>=dev-python/playwright-1.64.0[${PYTHON_USEDEP}]
		dev-python/playwright-stealth[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/pydantic[${PYTHON_USEDEP}]
		dev-python/pyopenssl[${PYTHON_USEDEP}]
		dev-python/python-dotenv[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		~dev-python/rank-bm25-0.2.2[${PYTHON_USEDEP}]
		dev-python/requests[${PYTHON_USEDEP}]
		dev-python/rich[${PYTHON_USEDEP}]
		dev-python/shapely[${PYTHON_USEDEP}]
		dev-python/snowballstemmer[${PYTHON_USEDEP}]
		dev-python/xxhash[${PYTHON_USEDEP}]
		~dev-python/unclecode-litellm-1.81.13[${PYTHON_USEDEP}]
		~dev-python/fastapi-0.170.9[${PYTHON_USEDEP}]
		~dev-python/starlette-1.11.2[${PYTHON_USEDEP}]
		>=dev-python/uvicorn-0.34.2[${PYTHON_USEDEP}]
		>=dev-python/redis-5.2.1[${PYTHON_USEDEP}]
		>=dev-python/dnspython-2.7.0[${PYTHON_USEDEP}]
		>=dev-python/email-validator-2.4.0[${PYTHON_USEDEP}]
		~dev-python/sse-starlette-4.0.1[${PYTHON_USEDEP}]
		>=dev-python/pyjwt-2.10.1[${PYTHON_USEDEP}]
		>=dev-python/mcp-1.18.0[${PYTHON_USEDEP}]
		<dev-python/mcp-2[${PYTHON_USEDEP}]
		>=dev-python/httpx2-2.10.0[${PYTHON_USEDEP}]
		>=dev-python/websockets-15.0.1[${PYTHON_USEDEP}]
		>=dev-python/pypdf-6.0.0[${PYTHON_USEDEP}]
		~dev-python/slowapi-0.1.9[${PYTHON_USEDEP}]
		~dev-python/prometheus-fastapi-instrumentator-8.1.1[${PYTHON_USEDEP}]
	')
	dev-db/redis
	net-libs/nodejs
	www-client/google-chrome
	www-servers/gunicorn
"

PATCHES=(
	"${FILESDIR}/${P}-config-path.patch"
	"${FILESDIR}/${P}-system-chrome.patch"
)

python_prepare_all() {
	# HTTPX2 is the maintained continuation of HTTPX. Playwright 1.64.0
	# is sufficient when using the system driver.
	sed -i \
		-e 's/"httpx>=0.27.2",/"httpx2[http2]>=2.10.0",/' \
		-e '/"httpx\[http2\]>=0.27.2",/d' \
		-e 's/"playwright>=1.64.1",/"playwright>=1.64.0",/' \
		pyproject.toml || die "failed to update Python dependencies"
	sed -i 's/^playwright>=1.64.1$/playwright>=1.64.0/' \
		requirements.txt || die "failed to relax the Playwright requirement"
	find crawl4ai deploy/docker -name '*.py' -exec sed -i \
		-e 's/^import httpx\(.*\)$/import httpx2 as httpx\1/' \
		-e 's/^from httpx\./from httpx2./' \
		-e 's/^from httpx import/from httpx2 import/' {} + ||
		die "failed to migrate HTTPX imports"
	distutils-r1_python_prepare_all
}

src_install() {
	local server="${T}/crawl4ai-server"

	distutils-r1_src_install

	insinto /usr/share/${PN}
	doins deploy/docker/*.py
	doins deploy/docker/c4ai-*.md
	doins -r deploy/docker/static

	insinto /etc/${PN}
	newins deploy/docker/config.yml config.yml
	fowners root:${PN} /etc/${PN} /etc/${PN}/config.yml
	fperms 0750 /etc/${PN}
	fperms 0640 /etc/${PN}/config.yml

	exeinto /usr/libexec/${PN}
	sed "s|@PYTHON@|${PYTHON}|" \
		"${FILESDIR}/${PN}-server" > "${server}" ||
		die "failed to prepare the server launcher"
	newexe "${server}" server ||
		die "failed to install the server launcher"

	keepdir /var/lib/${PN}/.crawl4ai
	keepdir /var/lib/${PN}/outputs
	fowners -R ${PN}:${PN} /var/lib/${PN}
	fperms 0750 /var/lib/${PN}
	fperms 0700 /var/lib/${PN}/outputs

	systemd_dounit "${FILESDIR}/${PN}.service"
	newinitd "${FILESDIR}/${PN}.initd" ${PN}
	newconfd "${FILESDIR}/${PN}.confd" ${PN}
}

pkg_postinst() {
	elog "Crawl4ai configuration is installed in ${EROOT}/etc/crawl4ai/config.yml."
	elog "Set CRAWL4AI_API_TOKEN in ${EROOT}/etc/conf.d/crawl4ai before"
	elog "exposing the API on a non-loopback address."
	elog "The service uses the separately managed Redis and Google Chrome"
	elog "services; enable both before starting crawl4ai."
	elog "Runtime data and artifacts are kept in ${EROOT}/var/lib/crawl4ai."
}
