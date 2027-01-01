# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{13..14} )

MY_COMMIT="682cdd7637c297197cf8ea9b5e831a4c2d73b473"
MY_SHORT_COMMIT="682cdd763"
export SEARXNG_VERSION="${PV%%_p*}+${MY_SHORT_COMMIT}"

inherit distutils-r1 systemd

DESCRIPTION="Privacy-respecting metasearch engine"
HOMEPAGE="
	https://docs.searxng.org/
	https://github.com/searxng/searxng/
"
SRC_URI="
	https://github.com/searxng/searxng/archive/${MY_COMMIT}.tar.gz \
		-> ${P}.tar.gz
"
S="${WORKDIR}/searxng-${MY_COMMIT}"

LICENSE="AGPL-3+"
SLOT="0"
KEYWORDS="~amd64"
IUSE="valkey"

DEPEND="
	acct-group/searxng
	acct-user/searxng
"
RDEPEND="
	${DEPEND}
	valkey? ( dev-db/valkey )
	$(python_gen_cond_dep '
		dev-python/babel[${PYTHON_USEDEP}]
		dev-python/certifi[${PYTHON_USEDEP}]
		dev-python/curl-cffi[${PYTHON_USEDEP}]
		dev-python/flask-babel[${PYTHON_USEDEP}]
		dev-python/flask[${PYTHON_USEDEP}]
		dev-python/isodate[${PYTHON_USEDEP}]
		dev-python/jinja2[${PYTHON_USEDEP}]
		dev-python/lxml[${PYTHON_USEDEP}]
		dev-python/markdown-it-py[${PYTHON_USEDEP}]
		dev-python/msgspec[${PYTHON_USEDEP}]
		dev-python/pygments[${PYTHON_USEDEP}]
		dev-python/python-dateutil[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/typer[${PYTHON_USEDEP}]
		dev-python/typing-extensions[${PYTHON_USEDEP}]
		dev-python/valkey[${PYTHON_USEDEP}]
		dev-python/whitenoise[${PYTHON_USEDEP}]
	')
"
BDEPEND="
	test? (
		$(python_gen_cond_dep '
			dev-python/aiounittest[${PYTHON_USEDEP}]
			dev-python/mock[${PYTHON_USEDEP}]
			dev-python/parameterized[${PYTHON_USEDEP}]
			dev-python/requests[${PYTHON_USEDEP}]
		')
	)
"

# Browser tests need Splinter and a Gecko driver; run the unit tests only.
EPYTEST_IGNORE=( "tests/robot" )
EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_prepare_all() {
	# The source archive has no Git metadata. Freeze the version that the
	# container build generates before setup.py is executed.
	eapply "${FILESDIR}/setup.py-no-searx-import.patch"
	local sed_script=$'/^    project_urls=/c\\\n'
	sed_script+=$'    project_urls={\\\n'
	sed_script+=$'        "Code": GIT_URL,\\\n'
	sed_script+=$'        "Issue tracker": "https://github.com/searxng/'
	sed_script+=$'searxng/issues",\\\n'
	sed_script+=$'    },'
	sed -i "${sed_script}" setup.py || die "failed to update setup.py metadata"
	cat > searx/version_frozen.py <<-EOF || die "failed to write version metadata"
	# SPDX-License-Identifier: AGPL-3.0-or-later
	VERSION_STRING = "${SEARXNG_VERSION}"
	VERSION_TAG = "${SEARXNG_VERSION}"
	DOCKER_TAG = "${SEARXNG_VERSION/+/-}"
	GIT_URL = "https://github.com/searxng/searxng"
	GIT_BRANCH = "master"
	EOF

	distutils-r1_python_prepare_all
}

src_install() {
	local initd="${T}/${PN}.initd"
	local unit="${T}/${PN}.service"

	distutils-r1_src_install

	newconfd "${FILESDIR}/searxng.confd" searxng
	cp "${FILESDIR}/searxng.initd" "${initd}" || \
		die "failed to copy OpenRC init script"
	cp "${FILESDIR}/searxng.service" "${unit}" || \
		die "failed to copy systemd unit"
	if use valkey; then
		sed -i '/need net/a\\tneed valkey' "${initd}" || \
			die "failed to add Valkey OpenRC dependency"
		sed -i \
			'/^After=network.target$/a\Requires=valkey.service\nAfter=valkey.service' \
			"${unit}" || die "failed to add Valkey systemd dependency"
	fi
	newinitd "${initd}" ${PN}
	systemd_dounit "${unit}"

	insinto /etc/searxng
	newins utils/templates/etc/searxng/settings.yml settings.yml
	if use valkey; then
		newins searx/limiter.toml limiter.toml
		fowners root:searxng /etc/searxng/limiter.toml
		fperms 0640 /etc/searxng/limiter.toml
	else
		sed -i \
			-e 's|^  limiter: true$|  limiter: false|' \
			-e 's|^  url: valkey://localhost:6379/0$|  url: false|' \
			"${ED}/etc/searxng/settings.yml" || \
			die "failed to disable Valkey support"
	fi

	keepdir /var/lib/searxng
	keepdir /var/log/searxng

	fowners root:searxng /etc/searxng
	fowners root:searxng /etc/searxng/settings.yml
	fowners searxng:searxng /var/lib/searxng
	fowners searxng:searxng /var/log/searxng

	fperms 0750 /etc/searxng
	fperms 0640 /etc/searxng/settings.yml
	fperms 0750 /var/lib/searxng
	fperms 0750 /var/log/searxng
}

pkg_postinst() {
	elog "SearXNG's configuration is installed in ${EROOT}/etc/searxng."
	elog "Replace the ultrasecretkey value in settings.yml before starting it."
	elog "Configure general.contact_url to avoid errors (default: false)."
	elog ""
	elog "To start:"
	elog "  OpenRC: rc-update add searxng default && rc-service searxng start"
	elog "  systemd: systemctl enable --now searxng"
	elog ""
	elog "SearXNG will listen on http://127.0.0.1:8888"
}
