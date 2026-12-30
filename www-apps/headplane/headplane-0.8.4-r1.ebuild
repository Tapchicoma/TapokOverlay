# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-env systemd

# pnpm 12 requires the settings in package.json#pnpm to be moved to
# pnpm-workspace.yaml. The patch also removes the upstream pnpm pin, which
# otherwise makes pnpm 12 try to download pnpm 10 during the offline build.
# The Go module lockfile is unchanged since 0.8.3, so reuse its vendor bundle.
# The pnpm store is regenerated with pnpm 12 for this revision.
DEPS_PV="0.8.3"
DEPS_URI="https://github.com/Tapchicoma/ebuild-deps/raw/refs/heads/main"

DESCRIPTION="A feature-complete Web UI for Headscale"
HOMEPAGE="https://headplane.net"
SRC_URI="
	https://github.com/tale/headplane/archive/refs/tags/v${PV}.tar.gz \
		-> ${P}.tar.gz
	${DEPS_URI}/npm-deps/${PN}-${PVR}-pnpm-store.tar.xz
	${DEPS_URI}/go-deps/headplane-${DEPS_PV}-vendor.tar.xz \
		-> ${P}-vendor.tar.xz
"

LICENSE="Apache-2.0 BSD ISC MIT"
SLOT="0"
KEYWORDS="~amd64"
# Preserve the previous behavior: build the agent unless explicitly disabled.
IUSE="+agent"

DEPEND="
	acct-group/headplane
	acct-user/headplane
"
# Upstream's engines field asks for node >=24.2 <25; 26.x is known to work
# (build and runtime smoke-tested), so no upper bound is imposed. The server
# bundle inlines every node dependency, so nothing else is needed at runtime.
RDEPEND="
	${DEPEND}
	>=net-libs/nodejs-24.2
"
# go.mod requires go >= 1.27.1 with toolchain go1.27.3; anything at or above
# that avoids the toolchain auto-download.
BDEPEND="
	>=net-libs/nodejs-24.2
	>=dev-lang/go-1.27.3
	>=sys-apps/pnpm-12
	<sys-apps/pnpm-13
"

src_prepare() {
	default
	eapply "${FILESDIR}/pnpm-12.patch"
}

src_unpack() {
	default

	# The Go dependency tree ships as a vendor distfile rather than a
	# module cache; put it where the toolchain expects it.
	mv "${WORKDIR}"/vendor "${S}"/ \
		|| die "failed to move vendor directory into ${S}"
}

src_compile() {
	# pnpm, node and the Go toolchain write their caches under $HOME; keep
	# everything inside ${WORKDIR} so the build neither depends on nor
	# pollutes the build user's home (the sandbox denies writes outside it
	# anyway).
	local -x HOME="${WORKDIR}/home"
	local -x npm_config_registry="https://registry.npmjs.org/"
	mkdir -p "${HOME}" || die "failed to create build HOME"

	go-env_set_compile_environment

	if use agent; then
		# Tailscale agent. Build it before the vendor tree gets patched below
		# (matching upstream build.sh) and keep the binary out of build/,
		# which the web app build empties.
		go build -o hp_agent ./cmd/hp_agent || die "failed to build hp_agent"
	fi

	# Browser SSH WASM module. Upstream build.sh vendors the module tree
	# and patches tailscale.com before building it; the vendored tree
	# ships as a distfile, so only the patch step remains. The patch makes
	# DERP servers on non-443 ports usable from the browser.
	mkdir -p public || die "failed to create public directory"
	{
		echo "// $(go version)"
		cat "$(go env GOROOT)/lib/wasm/wasm_exec.js"
	} > public/wasm_exec.js || die "failed to assemble wasm_exec.js"

	patch -d vendor/tailscale.com -p1 \
		< "${S}"/patches/tailscale-netcheck-derp-port.patch \
		|| die "failed to apply the netcheck DERP port patch"

	# GOFLAGS carries -buildmode=pie from go-env, which js/wasm rejects.
	GOFLAGS="-modcacherw -buildvcs=false" GOOS=js GOARCH=wasm \
		go build -mod=vendor -tags "$(cat cmd/hp_ssh/build-tags.txt)" \
		-trimpath -ldflags "-s -w" -o public/hp_ssh.wasm ./cmd/hp_ssh \
		|| die "failed to build the SSH WASM module"

	# Install the locked node dependencies from the bundled pnpm store.
	# --ignore-scripts skips the "only-allow pnpm" preinstall guard, which
	# would otherwise reach for the network, and the optional native addon
	# builds (ssh2 and friends fall back to pure JavaScript; the app itself
	# uses the built-in node:sqlite module).
	# pnpm 12's policy check otherwise requests registry metadata even
	# with a frozen lockfile. The lockfile and offline store are fixed.
	pnpm install --frozen-lockfile --offline --ignore-scripts \
		--trust-lockfile --registry="${npm_config_registry}" \
		--store-dir "${WORKDIR}"/pnpm-store \
		--cache-dir "${WORKDIR}"/pnpm-cache \
		|| die "pnpm install failed"

	HEADPLANE_VERSION="${PV}" pnpm run build \
		|| die "web app build failed"
}

src_install() {
	# The server bundle inlines every node dependency at build time, so
	# only build/ and drizzle/ are needed at runtime. The server resolves
	# both relative to its working directory; the init script and unit set
	# it to /usr/share/headplane.
	insinto /usr/share/${PN}
	doins -r build drizzle

	if use agent; then
		# The server looks the agent up here by default
		# (integration.agent.executable_path).
		exeinto /usr/libexec/${PN}
		newexe hp_agent agent
	fi

	insinto /etc/${PN}
	newins config.example.yaml config.yaml

	keepdir /var/lib/${PN}
	fowners -R ${PN}:${PN} /var/lib/${PN}
	fperms 0750 /var/lib/${PN}

	systemd_dounit "${FILESDIR}"/headplane.service
	newinitd "${FILESDIR}"/headplane.initd headplane
	newconfd "${FILESDIR}"/headplane.confd headplane

	dodoc README.md CHANGELOG.md
}

pkg_postinst() {
	elog "Headplane reads its configuration from"
	elog "${EROOT}/etc/headplane/config.yaml."
	elog "Before starting the service, set at least:"
	elog "  - server.cookie_secret to a random 32-character string"
	elog "  - headscale.url to your Headscale HTTP endpoint"
	elog "The UI is then served under http://<host>:3000/admin and can be"
	elog "reached with a Headscale API key or via OpenID Connect (see the"
	elog "oidc section of the configuration file)."
	elog "Runtime data (SQLite database and caches) is kept in"
	elog "${EROOT}/var/lib/headplane."
	if use agent; then
		elog "To let Headplane sync node information from your tailnet, enable"
		elog "integration.agent in the configuration."
	fi
}
