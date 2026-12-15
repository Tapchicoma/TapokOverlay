# Ebuild shapes

Adapt a shape that matches the upstream build system; do not compose from memory.
The tree at `$(portageq repos_config / | sed -n 's/^location *= *//p' | head -1)`
holds ~2000 reviewed examples of each:
`ls $repo/dev-python/<similar-package>`, and
`grep -rl 'inherit distutils-r1' $repo/dev-python | head`.

`scripts/new-ebuild.sh <cat>/<pn> <version> --template T` writes the header, the
repository's usual EAPI and a skeleton with `TODO` markers, so the mechanical parts
are not your problem. These are the shapes to fill in, annotated with what each line
is for and what pkgcheck will say if you get it wrong.

## Python on PyPI (most common overlay case)

```ebuild
# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Short one-line description, more than 10 characters"
HOMEPAGE="
	https://github.com/owner/name/
	https://pypi.org/project/name/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	dev-python/dep-one[${PYTHON_USEDEP}]
	dev-python/dep-two[${PYTHON_USEDEP}]
"
BDEPEND="
	dev-python/setuptools[${PYTHON_USEDEP}]
"

distutils_enable_tests pytest
```

- `inherit pypi` supplies `SRC_URI`; you only write it when upstream's PyPI name
  differs from `${PN}`, via `PYPI_PN="Other-Name"` before the inherit. The tarball
  name uses the *normalised* PyPI project name, so a project with `-`/`_` in its
  name sometimes needs `PYPI_NO_NORMALIZE=1` (see `dev-python/py-cpuinfo` in the
  tree). Check the real filename in `scripts/ebuild-facts.sh` output rather than
  assuming.
- `DISTUTILS_USE_PEP517` is marked `@REQUIRED` in `distutils-r1.eclass` and every
  Python ebuild in the tree sets it. Its value is the backend upstream uses:
  `setuptools`, `flit-core`, `poetry-core`, `meson-python`, `hatchling`, `standalone`.
  Read `[build-system] requires / build-backend` in `pyproject.toml`.
- `DISTUTILS_EXT=1` only for packages with C extensions (it pulls Python headers into
  `DEPEND`). `DISTUTILS_SINGLE_IMPL=1` when the package cannot support several
  Python targets at once — then `REQUIRED_USE` and `${PYTHON_USEDEP}` handling change.
- `PYTHON_COMPAT` is mandatory; without it sourcing dies with
  `PYTHON_COMPAT not declared`. List what upstream supports *and* this machine's
  Portage accepts; the tree currently uses `python3_{12..15}`.
- Real dependencies come from the sdist's `pyproject.toml`
  `[project.dependencies]`, not from memory. Convert PEP 508 extras to USE-conditional
  deps (`distutils_enable_tests` and `distutils_enable_sphinx` do the common ones),
  and use `optfeature`/`metadata.xml` for genuinely optional ones.
- `distutils_enable_tests pytest|unittest` replaces a hand-written `src_test` and
  wires up the `test` USE flag correctly (hand-written `IUSE="test"` without
  `RESTRICT="!test? ( test )"` is a `MissingTestRestrict` finding).

## GitHub/GitLab archive, non-Python

```ebuild
EAPI=8

MY_PN="upstream-name"          # when upstream's name != ${PN}

inherit optfeature

DESCRIPTION="..."
HOMEPAGE="https://github.com/owner/upstream-name/"
SRC_URI="https://github.com/owner/upstream-name/archive/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/${MY_PN}-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="..."
RDEPEND="${DEPEND}"
```

- Always rename with `-> ${P}.tar.gz` (or `${PN}-${PV}.tar.gz` when the unpacked
  directory name and `${P}` disagree, as in the `streaming-form-data` overlay
  ebuild). Without the rename, `S` defaults to `${WORKDIR}/${P}` and the build dies
  with "S does not exist"; with a static URL, pkgcheck reports `StaticSrcUri`
  because the URI will not follow the next bump.
- Determine `S` from the tarball, not from hope:
  `tar tzf "$(portageq envvar DISTDIR)/${P}.tar.gz" | head -1`.
- `v${PV}` vs `${PV}` in the tag: whatever upstream's tag actually is — see
  `scripts/ebuild-facts.sh`.
- `optfeature` + `metadata.xml` `<pkg>` entries advertise optional integrations
  without forcing dependencies.

## CMake / Meson / autotools

```ebuild
inherit cmake          # or meson, autotools, qmake5, ...

src_configure() {
	local mycmakeargs=(
		-DBUILD_SHARED_LIBS=ON
		-DWITH_DOCS=$(usex doc)
		-DENABLE_TESTS=$(usex test)
	)
	cmake_src_configure
}
```

```ebuild
inherit meson
src_configure() {
	local emesonargs=(
		-Ddocs=$(usex doc)
		$(meson_use test tests)
	)
	meson_src_configure
}
```

```ebuild
inherit autotools
src_prepare() {
	default
	eapply "${FILESDIR}/${PN}-1.0-fix-build.patch"
	eautoreconf            # only if you patched autotools inputs
}
src_configure() {
	econf $(use_enable doc docs)
}
```

`use_enable`/`use_with` pass `--enable-X`/`--with-X`; `usex a b` is plain shell and
is what the newer eclasses want. Never use `use foo && EXTRA...` to *silently*
enable a feature that has a dependency — that is automagic dependency detection,
and pkgcheck/QA will find it eventually.

## Pre-built binary release

```ebuild
EAPI=8

inherit desktop xdg   # only if it ships .desktop files / needs desktop db updates

DESCRIPTION="..."
HOMEPAGE="https://example.com/"
SRC_URI="https://example.com/download/${PV}/${PN}-linux-x86_64.tar.gz -> ${P}.tar.gz"

S=${WORKDIR}
LICENSE="EULA-that-exists-in-licenses-dir"
SLOT="0"
KEYWORDS="~amd64"
RESTRICT="mirror strip"
QA_PREBUILT="opt/${PN}/* usr/lib/${PN}/*.so"

src_install() {
	insinto /opt/${PN}
	doins -r .
	fperms 0755 /opt/${PN}/${PN}
	dosym /opt/${PN}/${PN} /usr/bin/${PN}
}
```

`RESTRICT="mirror strip"` is required in practice (upstream binaries are not
mirrored and must not be stripped), `QA_PREBUILT` lists what the ELF checks would
otherwise complain about, and non-free licenses need the licence text in the
repository's `licenses/` directory (`LICENSE` alone is not enough — `UnknownLicense`).
Name the package `${PN}-bin` when a source-based equivalent exists (devmanual
convention). Prefer linking against system libraries; if upstream vendors
`libssl.so.1.1`, that is a story the user needs in `metadata.xml`, not a surprise.

## Live ebuild (VCS HEAD)

```ebuild
EAPI=8

EGIT_REPO_URI="https://github.com/owner/name.git"
inherit git-r3

DESCRIPTION="..."
HOMEPAGE="https://github.com/owner/name/"
# no SRC_URI: git-r3 fetches

LICENSE="MIT"
SLOT="0"
KEYWORDS=""
```

Version must be `9999`. Empty `KEYWORDS` is correct here (live ebuilds are never
keyworded). Keep a `9999` ebuild only if you will actually fix it when it breaks;
`EGIT_BRANCH`/`EGIT_COMMIT` pin when the user needs something other than HEAD.
Snapshots of a released project use `$(upcoming-version)_preYYYYMMDD` or
`$(last-release)_pYYYYMMDD` instead.

## Shell/install-only package (no build system)

```ebuild
EAPI=8

DESCRIPTION="..."
HOMEPAGE="https://github.com/owner/name/"
SRC_URI="https://github.com/owner/name/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

src_install() {
	dobin bin/*
	dodoc README.md CHANGELOG.md
	insinto /usr/share/${PN}
	doins -r assets
}
```

Only reach for this when nothing else fits; every phase you override must call
`default` first if user patches should still apply (see
`references/writing-ebuilds.md`). `dobin`/`dodoc`/`doins` all `die` on missing
files already, so `|| die` is not needed around them.

If you need `edo` to run a command verbosely and die on failure: in EAPI 8 write
`inherit edo`; in EAPI 9 the package manager provides it and `inherit edo`
**dies** (`edo.eclass: EAPI 9 not supported`) — drop the inherit. `edob` comes
from `edob.eclass` in EAPI 9.
