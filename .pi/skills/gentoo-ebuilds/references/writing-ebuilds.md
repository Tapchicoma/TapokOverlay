# Writing an ebuild

Rules here are either from the Gentoo DevManual (cached copies of
`ebuild-writing/*`, `general-concepts/*`, `function-reference/*`) or from what
pkgcheck 0.10.50 on this machine actually reports. Where a rule is convention
rather than checked, it says so.

## Structure, in this order

```ebuild
# Copyright <year> Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

<eclass variables>          # e.g. PYTHON_COMPAT, EGIT_REPO_URI, MY_PN — must precede inherit
inherit <eclasses>

DESCRIPTION="..."
HOMEPAGE="..."
SRC_URI="..."

LICENSE="..."
SLOT="0"
KEYWORDS="~amd64"
IUSE="..."
RESTRICT="..."

<dependency variables>      # DEPEND, RDEPEND, BDEPEND, PDEPEND, IDEPEND

<phase functions>           # src_unpack src_prepare src_configure src_compile src_test src_install
<pkg_* functions>           # only when there is something only they can do
```

The header is copied verbatim from the repository's `header.txt` (the main tree's
says `# Copyright 1999-2026 Gentoo Authors`); a new ebuild uses the current year,
and editing an existing one makes the mangling update the year range. Never add
`$Id$`/`$Header$` lines. Tabs for indentation (one per level, four positions
each), nothing else at the start of a line, no trailing whitespace, ≤80 columns
where it does not hurt readability, UTF-8 only.

`DESCRIPTION` must be more than ten characters (`BadDescription`), needs no period
at the end, and must not contain the package name spelled differently from `${PN}`
— use `${PN}` where you would repeat the name.

Do not assign empty strings to metadata variables: `IUSE=""` and `LICENSE=""`
produce `EmptyGlobalAssignment`. If a value is not needed, leave the line out —
except `LICENSE`, which is never optional (`MissingLicense`).

## Variables you may read but must not assign

`P` `${PN}-${PV}`, `PV`, `PN`, `PR`, `A` (archive filename derived from
`SRC_URI`), `FILESDIR` (now `<cat>/<pn>/files/` — patches live *beside* the
ebuild, not in a global dir), `WORKDIR` (top unpack dir; the build dir is `S`),
`D` (`${ED}` with prefix, the install image), `T` (temp dir), `HOME` (build-time
fake HOME), `SYSROOT`, `BROOT`, `EROOT`, `EPREFIX`, `CBUILD`, `CHOST`.

Assigning to them is a bug: pkgcheck reports `EmptyGlobalAssignment` for the empty
form and the value is recomputed by the package manager anyway.

## SLOT, KEYWORDS, LICENSE, RESTRICT

- **SLOT** is the compatibility range, not "0 means one". Use `0` unless two
  versions must co-install. `SLOT="0/1.2"` declares a *subslot* (the shared-library
  version); consumers then write `:=` and get rebuilt when the subslot changes.
  Document slots and subslots in `metadata.xml` (`<slots><slot><subslots>`) so the
  purpose survives its author.
- **KEYWORDS** are space-separated, `~arch` for testing, no `~` for stable, empty
  for live ebuilds. Sort them (`UnsortedKeywords`). A personal overlay normally
  carries only what the maintainer has actually tested, typically `~amd64`.
  Never copy stable keywords from the tree into an overlay for a package you have
  not built on that arch.
- **LICENSE** values must exist in the master repo's `licenses/` directory
  (`UnknownLicense` otherwise), space-separated, `|| ( A B )` for dual-licensed.
  Verify against upstream's actual licence file — a `LICENSE=` copied from a similar
  ebuild is the single most common wrong fact in new packages.
- **RESTRICT** values include `mirror` (do not mirror, e.g. vendor binaries or
  licence-redistributed distfiles), `fetch` (cannot be fetched by the user), `strip`,
  `test` (tests are known to fail or need network), `userpriv` (build fails as
  portage user), `binchecks`, `primarycache`. Gate them on USE when only a
  configuration breaks: `RESTRICT="!test? ( test )"` is required when `IUSE` has
  `test` (`MissingTestRestrict`).

## Phases

You usually override none: the eclasses provide everything. Override only to do
something the eclass cannot, and start an overridden phase with `default` (or the
eclass's own `*_src_*`) so user patches in `${FILESDIR}` still apply:

```ebuild
src_prepare() {
	default
	eapply "${FILESDIR}/${PN}-1.0-fix-tests-gcc15.patch"
}
```

Skipping `default` silently disables `eapply_user` and the user's
`/etc/portage/patches`. That is defensible only when patching the tree genuinely
breaks the build; say why in a comment.

- **src_unpack** — override only for multiple archives or odd layouts.
  `default` unpacks `SRC_URI`; `${A}` lists the archives. Do not `unpack` by hand
  what `default` can do, and never `git clone` here without `git-r3`.
- **src_prepare** — patches, `eautoreconf` after touching autotools inputs,
  `sed` on files that upstream refuses to fix (prefer a patch; `sed` on generated
  configure scripts is fragile and hides intent).
- **src_configure / src_compile / src_test / src_install** — delegate to
  `econf`/`cmake_src_*`/`meson_src_*`/`distutils-r1_src_*`.
- **src_test** — run upstream's suite; if it needs network, a display, or root,
  add `RESTRICT="test"` and a comment naming the reason instead of silently
  disabling it. `distutils_enable_tests pytest` is the Python way.
- **pkg_preinst / pkg_postinst** — for state the image cannot express
  (`systemd_reenable`, migration notices). Use `elog`/`ewarn`/`einfo`, never
  `echo` (the user sees only elog-family output, and `echo` bypasses the log).
  `eerror` goes to stderr in `pkg_pretend`.

### Install helpers, and where files land

`dobin`, `dosbin`, `dolib.a`, `dolib.so` put files in `/usr/bin`, `/usr/sbin`,
`/usr/lib`; `doins` honours `insinto`; `dodoc` honours `docinto` and is wrapped in
`use doc` for large docs; `doman` installs man pages; `newbin`/`newins`/`newman`
install `<src>` under `<newname>`; `exeinto`+`doexe` for non-`/usr/bin` programs
with `exeopts` for modes; `fperms`/`fowners` for permissions of files *already
installed* (do not use them on the source tree); `keepdir` for empty dirs that
must exist; `dosym target linkname` with `-r` (EAPI 8+) to convert an absolute
target into a prefix-relative symlink; `into`/`prefix` for `$(install)`-style
helpers. All of them `die` on failure, so `|| die` around them is noise.

Everything must go to `${D}` (or via the helpers, which use it). Writing outside
`${D}` at install time is sandbox-violating and the single most common cause of a
failed install; if upstream's install target writes to `/`, redirect it with
`DESTDIR="${D}"` rather than disabling the sandbox.

## Error handling

Bash runs in a mode where an unchecked failure does **not** stop the ebuild, so
every command whose failure matters needs `|| die` — except functions that already
die (all the `do*`/`dosym` helpers, eclass `*_src_*` wrappers, `eapply`, `econf`).

```ebuild
emake test || die "tests failed"
grep -q "HAVE_FOO" config.h || die "foo support not detected"
mycmd | tee log
[[ ${PIPESTATUS[0]} -eq 0 ]] || die "mycmd failed"     # EAPI 9: use pipestatus
edo mycmd                                             # EAPI 9 builtin; EAPI 8: inherit edo
```

`assert` is banned in EAPI 9; `pipestatus` is provided by the package manager only
from EAPI 9 (before that, `inherit eapi9-pipestatus`). Never add
`|| die "..."` to a command inside an `if`/`&&`/`||` condition — it changes what
the condition tests.

## USE flags and conditional code

Every USE flag you introduce must be documented in `metadata.xml` with
`<use>`/`<flag name="...">`, or pkgcheck reports `UnknownUseFlags` — an **error**,
not a warning. Flags already described in the master profiles (`doc`, `test`,
`static-libs`, `verify-sig`, ...) do not need local docs; check with
`euse -i <flag>` and against `$master/profiles/use.desc` / `use.local.desc`.

```ebuild
IUSE="doc examples +ssl test"          # '+' = on by default

RDEPEND="
	ssl? ( dev-libs/openssl:0= )
"
BDEPEND="
	doc? ( app-text/doxygen )
	test? ( dev-python/pytest[${PYTHON_USEDEP}] )
"
```

```ebuild
src_configure() {
	econf $(use_with ssl openssl) $(use_enable doc)     # --with-openssl --enable-doc
}

src_configure() {                                        # cmake flavour
	local mycmakeargs=( -DENABLE_SSL=$(usex ssl) -DBUILD_DOCS=$(usex doc) )
	cmake_src_configure
}

src_install() {
	cmake_src_install
	use examples && insinto /usr/share/${PN}/examples && doins -r examples/*
}
```

Use `usex`, `use_enable`, `use_with`, `use_if_iuse` instead of open-coded `if use`.
A USE flag that selects between implementations must have its dependencies
conditional too, and a flag that only *documents* an optional integration is
better expressed with `optfeature` (from `optfeature.eclass`) plus a `<pkg>` entry.

## Users, groups, services, tmpfiles

New system users and groups are **packages**, per GLEP 81: create `acct-user/<name>`
and/or `acct-group/<name>` using `acct-user.eclass`/`acct-group.eclass`, pick a free
UID/GID in 101–749 (same number for a matching user and group), and reserve it in
the `uid-gid.txt` of Gentoo's `data/api.git` before adding the packages. The
packages are tiny and fixed in shape (see `acct-user/alertmanager` in the tree):

```ebuild
EAPI=8

inherit acct-user

DESCRIPTION="A user for alertmanager"
ACCT_USER_ID=294
ACCT_USER_GROUPS=( alertmanager )

acct-user_add_deps
```

`acct-user_add_deps` is required when `ACCT_USER_GROUPS` or `ACCT_USER_HOME_OWNER`
is set (it generates the `acct-group/*` RDEPEND). Consumers then just depend on the
name: `RDEPEND="acct-user/foo"`. `user.eclass` with raw `enewuser`/`enewgroup` is
deprecated for new packages.

systemd units: `inherit systemd`, `systemd_dounit foo.service` (or
`systemd_newunit <src> <name>`), `systemd_douserunit` for user units,
`systemd_install_serviced`/`systemd_install_dropin` for configuration,
`systemd_enable_service target.service foo.service` to enable at install,
`systemd_reenable` in `pkg_postinst` after changing a unit. tmpfiles:
`inherit tmpfiles`, `dotmpfiles ${PN}.conf` then `tmpfiles_process` in
`src_install`, and depend on `virtual/tmpfiles` (or `sys-apps/systemd` where the
virtual does not exist). OpenRC init scripts go to `rundir` via `newinitd`/`initscript`;
`depend` lines in the script matter for boot order.

## metadata.xml

Validate against the DTD schema (`/usr/share/sgml/.../metadata.dtd` or the master
repo's `metadata/xml-schema/`) — pkgcheck parses it and reports `MetadataDtdError`.
The parts that earn their keep:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE pkgmetadata SYSTEM "https://www.gentoo.org/dtd/metadata.dtd">
<pkgmetadata>
	<maintainer type="person">
		<email>you@example.com</email>
		<name>Your Name</name>
	</maintainer>
	<longdescription>Longer prose for the website, if DESCRIPTION is too short</longdescription>
	<upstream>
		<remote-id type="github">owner/name</remote-id>
		<maintainer status="upstream">
			<email>upstream@example.org</email>
			<name>Upstream Author</name>
		</maintainer>
		<changelog>https://github.com/owner/name/releases</changelog>
		<bugs-to>https://github.com/owner/name/issues</bugs-to>
	</upstream>
	<use>
		<flag name="foo">What turning this on actually does</flag>
	</use>
	<slots>
		<slot name="2">API/ABI level 2</slot>
	</slots>
</pkgmetadata>
```

`<remote-id>` feeds pkgcheck's URI checks and the Gentoo package index; a wrong
`remote-id` is worse than none. `<pkg>` tags inside `<upstream>`/`<use>`/`<maintainer>`
are how other packages reference this one, and they are what you must clean up when
removing a package.

## The mistakes pkgcheck cannot see

From the DevManual's common-mistakes page, and from what breaks at merge time:

- Inventing `SRC_URI`, `LICENSE`, `HOMEPAGE`, or dependency versions because a
  similar ebuild had them.
- `S` guessed instead of read from the tarball.
- Silent optional dependencies: build succeeds without the dep, package is broken
  at runtime. Fix by requiring the dep or adding a USE flag whose *only* effect is
  that dependency, and `die` in `pkg_pretend` if the combination is unsupported.
- `--disable-*` for everything by default so it "just builds": users get a crippled
  package. Disable only what you cannot make work, and comment each one.
- Copying `${PV}`-free URLs, `KEYWORDS` for arches you did not test, or a stale
  `PYTHON_COMPAT` range from an old ebuild.
- `RESTRICT="test"` to make a red build green without telling anyone why.
- Adding `inherit autotools` "for `eautoreconf`" and never calling `eautoreconf`,
  or calling `eautoreconf` when nothing in the autotools inputs changed
  (`UnusedInherits`).
- Hand-editing `Manifest`, or committing a new version without `pkgdev manifest`.
- Fixing a bug in place in a stable-keyworded ebuild where a `-rN` bump was needed
  (see `references/versioning.md`).
