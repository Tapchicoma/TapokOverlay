# Ebuild shapes

Adapt a shape that matches the upstream build system; do not compose from memory.
The main tree holds reviewed examples of each:

```bash
G=$(portageq get_repo_path / gentoo)
grep -rl --include='*.ebuild' 'inherit distutils-r1' "$G/dev-python" | head
```

To start a package, copy the closest reviewed ebuild, from this repository if there is
one, or start from a shape below. Then:

- take the header from `header.txt` (`ebuild-writing/file-format#ebuild-header`);
- pick the EAPI from the neighbouring ebuilds, and check that every eclass you inherit
  supports it: `grep @SUPPORTED_EAPIS "$G"/eclass/<name>.eclass`. An unsupported one
  dies while sourcing, and many eclasses lag behind the newest EAPI;
- replace every upstream-specific value with a verified one, and mark what you could
  not verify with a `TODO` instead of guessing;
- write `metadata.xml` from a sibling package, or from `$G/skel.metadata.xml` with its
  comments and example entries removed (`ebuild-writing/misc-files/metadata`).

Paths like `ebuild-writing/file-format` are devmanual pages; print them with
`scripts/devmanual.sh`. The devmanual's own worked examples are in `quickstart`. It has
no Python, CMake or Meson chapter, so for those the eclass is the documentation.

The shapes leave out the two header lines. Keep the variables in the order shown, since
pkgcheck reports `VariableOrderWrong`.

## Python on PyPI (most common overlay case)

```ebuild
EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Short one-line description"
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

EPYTEST_PLUGINS=()
distutils_enable_tests pytest
```

- **`pypi.eclass`** sets `SRC_URI` and `S`. If the PyPI project name differs from
  `${PN}`, set `PYPI_PN` before the inherit. The eclass normalises the name in the
  archive filename (lowercase, runs of `.`, `-`, `_` become one `_`); older sdists that
  do not follow that need `PYPI_NO_NORMALIZE=1`. Compare with the real filename from
  `scripts/ebuild-facts.sh`.
- **`DISTUTILS_USE_PEP517`** is required and goes before the inherit. Read `build-backend`
  in `pyproject.toml` and pick the matching value from the list in
  `distutils-r1.eclass`. The eclass adds the backend to `BDEPEND`, so do not list
  `setuptools` and the like yourself. List other build requirements, such as
  `setuptools-scm` or `cython`.
- **`PYTHON_COMPAT`** is required too: the versions upstream supports that the tree still
  has. The current set is `_PYTHON_ALL_IMPLS` in `python-utils-r1.eclass`.
- **`DISTUTILS_EXT=1`** if the package builds compiled extensions (C, Cython, Rust).
- **`DISTUTILS_SINGLE_IMPL=1`** if it can only be installed for one Python version at a
  time. Dependencies then go through `python_gen_cond_dep` (`dependencies.md`).
- **Runtime dependencies** come from `[project.dependencies]` in the sdist. Extras that
  are only imported at runtime belong in `optfeature`, not behind a USE flag: see
  `general-concepts/use-flags#when-not-to-use-use-flags`.
- **`distutils_enable_tests`** takes `pytest`, `unittest` or `import-check`. It sets
  `IUSE`, `RESTRICT` and the test `BDEPEND`, and copies `RDEPEND` into it, so call it
  after `RDEPEND` and append with `+=` afterwards. List the pytest plugins the tests
  need in `EPYTEST_PLUGINS`; an empty array says there are none.

## GitHub/GitLab archive, non-Python

```ebuild
EAPI=8

MY_PN="upstream-name"

DESCRIPTION="Short one-line description"
HOMEPAGE="https://github.com/owner/upstream-name/"
SRC_URI="https://github.com/owner/upstream-name/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/${MY_PN}-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="dev-libs/some-library:="
RDEPEND="${DEPEND}"
```

- Rename with `->` because the upstream filename is just `v1.2.3.tar.gz`, which clashes
  between packages (`ebuild-writing/variables#renaming-sources`). Renaming does not
  change the directory inside the archive.
- `S` is needed only when that directory is not `${P}`. GitHub names it
  `<repo>-<tag without the leading v>`. Check, using the name after `->`:
  `tar tzf "$(portageq envvar DISTDIR)"/<archive> | head -1`.
- Use `${PV}` or `${P}` instead of a literal version, or pkgcheck reports `StaticSrcUri`
  (`ebuild-writing/common-mistakes#including-version-numbers-in-src_uri-and-s`).
- Whether the tag has a `v` depends on upstream; `scripts/ebuild-facts.sh` shows it.
- Use `RDEPEND="${DEPEND}"` only when every build-time library is also needed at
  runtime. Header-only libraries are not.

## CMake / Meson / autotools

These show only what differs from the shape above.

```ebuild
inherit cmake

IUSE="doc test"
RESTRICT="!test? ( test )"

src_configure() {
	local mycmakeargs=(
		-DWITH_DOCS=$(usex doc)
		-DENABLE_TESTS=$(usex test)
	)
	cmake_src_configure
}
```

```ebuild
inherit meson

IUSE="doc test wayland"
RESTRICT="!test? ( test )"

src_configure() {
	local emesonargs=(
		$(meson_use doc docs)
		$(meson_use test tests)
		$(meson_feature wayland)
	)
	meson_src_configure
}
```

```ebuild
inherit autotools

IUSE="doc"

PATCHES=(
	"${FILESDIR}/${PN}-1.0-fix-build.patch"
)

src_prepare() {
	default
	eautoreconf
}

src_configure() {
	econf $(use_enable doc docs)
}
```

- **CMake** accepts the `yes`/`no` that `usex` prints. `cmake.eclass` already sets
  `BUILD_SHARED_LIBS=ON`.
- **Meson does not**: boolean options take only `true`/`false` and feature options only
  `enabled`/`disabled`. Use `meson_use` for the first kind and `meson_feature` for the
  second; `meson_options.txt` or `meson.options` says which is which.
- **Autotools**: inherit `autotools` and call `eautoreconf` only when a patch touches
  `configure.ac` or `Makefile.am`. Otherwise drop both, and the default phases are
  usually enough. See `general-concepts/autotools` and
  `ebuild-writing/functions/src_configure/configuring`.
- **Patches** go in the `PATCHES` array, which the default `src_prepare` applies
  (`ebuild-writing/functions/src_prepare/eapply`).
- **Every optional dependency** the build system can detect needs an explicit on or off
  switch, tied to a USE flag or fixed. Otherwise it is automagic: the result depends on
  what happened to be installed (`general-concepts/use-flags`).

## Pre-built binary release

```ebuild
EAPI=8

DESCRIPTION="Short one-line description"
HOMEPAGE="https://example.com/"
SRC_URI="https://example.com/download/${PV}/${PN}-linux-x86_64.tar.gz -> ${P}-amd64.tar.gz"
S="${WORKDIR}"

LICENSE="all-rights-reserved"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="bindist mirror strip"

QA_PREBUILT="opt/${PN}/*"

src_install() {
	insinto /opt/${PN}
	doins -r .
	fperms 0755 /opt/${PN}/${PN}
	dosym -r /opt/${PN}/${PN} /usr/bin/${PN}
}
```

- **`LICENSE`** must name a file in `licenses/`, of this repository or a master. Use
  `all-rights-reserved` when upstream states no licence
  (`general-concepts/licenses#determining-the-correct-license`).
- **`RESTRICT`**: `mirror` and `bindist` follow from the licence, not from the package
  being a binary; drop them if redistribution is allowed
  (`general-concepts/licenses#license-implied-restrictions`). `strip` leaves upstream's
  binaries untouched.
- **`KEYWORDS="-* ~amd64"`**: `-*` says other architectures cannot work
  (`keywording/concepts`).
- **`QA_PREBUILT`** paths are relative to the image, without a leading slash
  (`ebuild-writing/variables#qa-control-variables`).
- **`doins` drops the executable bit**, so restore it on every program with `fperms`.
- **Name**: add `-bin` when a source-built equivalent exists
  (`ebuild-writing/file-format#binary-packages`).
- **`RDEPEND`** must list the libraries it links to; `scanelf -n <file>` shows them. For
  libraries upstream ships inside, see `general-concepts/bundled-deps`.
- For a `.desktop` file or icons, inherit `desktop xdg` and use `domenu`/`doicon`.

## Live ebuild (VCS HEAD)

```ebuild
EAPI=8

inherit git-r3

DESCRIPTION="Short one-line description"
HOMEPAGE="https://github.com/owner/name/"
EGIT_REPO_URI="https://github.com/owner/name.git"

LICENSE="MIT"
SLOT="0"
```

- **Leave `KEYWORDS` out.** Anything that fetches through a VCS eclass must be
  unkeyworded, including an ebuild pinned with `EGIT_COMMIT`
  (`ebuild-writing/functions/src_unpack/vcs-sources`).
- The version is `9999`, or has it as the last component
  (`ebuild-writing/file-format#snapshots-and-live-ebuilds`).
- To ship a specific commit to users, package a snapshot instead: a `_p` or `_pre`
  version with the forge's archive of that commit in `SRC_URI`. That can be keyworded.
- `versioning.md` covers when a live ebuild is worth having.

## Files only (no build system)

```ebuild
EAPI=8

DESCRIPTION="Short one-line description"
HOMEPAGE="https://github.com/owner/name/"
SRC_URI="https://github.com/owner/name/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

DOCS=( README.md CHANGELOG.md )

src_install() {
	dobin bin/*
	insinto /usr/share/${PN}
	doins -r assets
	einstalldocs
}
```

- If there is a `Makefile`, the default `src_compile` runs it. Override that phase if it
  should not run.
- The helpers die on failure, so they need no `|| die`
  (`function-reference/install-functions`).
- For a few C files without a build system, see
  `ebuild-writing/functions/src_compile/no-build-system`.

`edo` runs a command verbosely and dies on failure. It needs `inherit edo` in EAPI 8,
and is built in from EAPI 9, where `edo.eclass` refuses to load. `edob`, which hides the
output unless the command fails, comes from `edob.eclass` there.
