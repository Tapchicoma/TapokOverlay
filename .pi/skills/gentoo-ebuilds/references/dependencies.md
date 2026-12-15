# Dependencies

Getting these wrong is the difference between "builds on my machine" and "correct".
Definitions are from the DevManual (`general-concepts/dependencies`); the QA results
are what pkgcheck 0.10.50 reports here.

## Which variable, and why

| Variable | Meaning | Typical contents |
|---|---|---|
| `BDEPEND` | CBUILD — must *execute* during the build (EAPI 7+) | `virtual/pkgconfig`, `dev-build/meson`, `dev-build/cmake`, `app-alternatives/ninja`, `dev-python/setuptools[${PYTHON_USEDEP}]`, `virtual/rust` |
| `DEPEND` | CHOST — must be *present* to compile/link (EAPI 7+) | libraries and headers the package links against |
| `RDEPEND` | runtime | shared libraries, interpreters, data packages, programs it shells out to |
| `IDEPEND` | EAPI 8+: run during `pkg_preinst`/`pkg_postinst`/`pkg_prerm`/`pkg_postrm`, not needed after | cache updaters, `sys-apps/debianutils`-style helpers pulled by eclasses |
| `PDEPEND` | "install after", ordering hint only | things that must merge after you, e.g. `app-eselect/eselect-*` consumers |

Two rules that follow from this:

- **Anything needed at runtime must appear in `RDEPEND` literally** (or via
  `${RDEPEND}`-style inheritance). When installing from a binary package only
  `RDEPEND` is consulted, so a dep that lives only in `DEPEND` will not be pulled.
  The tree-wide convention is unambiguous and worth copying:
  ```ebuild
  RDEPEND="
  	dev-libs/foo:=
  "
  DEPEND="${RDEPEND}"
  BDEPEND="
  	virtual/pkgconfig
  "
  ```
  `DEPEND="${RDEPEND}"` reads as redundant; it is the explicit form of "everything I
  need at runtime I also need to build", and it survives someone later splitting the
  list. Do not rely on pkgcheck to catch a missing runtime dep — it does not know
  what the software links against.
- **Toolchain and `@system` members are implicit.** Never depend on `sys-devel/gcc`,
  `sys-devel/binutils`, `sys-apps/findutils`, `sys-libs/glibc`, `sys-devel/make`
  and friends: every package already depends on `@system`. Adding them does not make
  the dependency more correct, and it does create resolver conflicts whenever a user
  masks or replaces one (`app-alternatives`, `virtual/libc` providers).

## Atoms

```
dev-libs/foo                      any version, any slot
>=dev-libs/foo-1.2                version range (also <=, <, >, =, !=)
=dev-libs/foo-1.2*                version prefix
dev-libs/foo:0                    specific slot
dev-libs/foo:0/1.2                subslot pin (build-time; rarely right)
dev-libs/foo:0=                   subslot operator: rebuild/relink when subslot changes
dev-libs/foo:*                    any slot, but record which one was used
dev-libs/foo[slot=0,abi_x86_32(-)] USE-conditional / dep-use on the target
!!dev-libs/old-foo                slot-independent blocker
!!dev-libs/old-foo:0              blocker for one slot
|| ( a b )                        alternatives (last resort)
```

- `:=` is what library consumers almost always want: it forces the consumer to be
  rebuilt when the dependency's subslot (its `.so` version) changes, without you
  hardcoding a version. Adding `:=` to an existing dependency is a *meaningful*
  change and needs an `-rN` revision bump.
- `:*` is for packages whose slot is meaningless to you but whose install must not
  collide.
- Blockers are only for real package names that existed (or exist) and whose files
  would collide, or for an unavoidable conflict. `pkgcheck` reports
  `NonexistentBlocker` when you block a name that never existed in the repo history.
- `|| ( a b )` is legal but usually wrong at runtime: you cannot know which one the
  user has. It belongs in `BDEPEND` for interchangeable tools, or in a `virtual/*`.
- Sort alphabetically, unconditional first then conditionals
  (`||` groups and `!cond?` blockers go where they read best). pkgcheck does not
  enforce dep sorting; the tree style does.

## USE-conditional dependencies

```ebuild
IUSE="doc examples +nls ssl test"

RDEPEND="
	ssl? ( dev-libs/openssl:0= )
"
DEPEND="
	${RDEPEND}
	nls? ( sys-devel/gettext )
"
BDEPEND="
	doc? ( app-text/doxygen )
	test? ( dev-python/pytest[${PYTHON_USEDEP}] )
"
```

Every flag in a condition must be in your `IUSE`, and every non-profile flag must be
described in `metadata.xml`, or pkgcheck fails the scan with `UnknownUseFlags`.
Dependencies on another package's USE flag (`dev-libs/foo[bar]`) require `bar` to
exist in *that* package's `IUSE`; if it does not, the atom matches nothing and
pkgcheck reports `NonexistentDeps` (plus `NonsolvableDepsInStable`/`...InDev` for the
keyword set). A `REQUIRED_USE` expression no profile can satisfy is
`RequiredUseUnsatisfiable`; a syntactically broken `IUSE` or dep-flag list is
`InvalidUseFlags`, and a malformed atom is `BadDependency`/`InvalidRdepend`.

Negation is for conflicts and for "at least one of":

```ebuild
IUSE="lua python"
REQUIRED_USE="^^ ( lua python )"
RDEPEND="
	lua? ( dev-lang/lua:0= )
	python? ( ${PYTHON_DEPS} )
	!lua? ( !python? ( dev-lang/python:* ) )
"
```

`REQUIRED_USE` supports `^^` (exactly one), `??` (at least one), `!!` (at most one),
`a? ( b )` (implication), and `||` (same as `??`). Use it whenever a USE combination
is unsupported rather than letting it fail mid-compile — but keep the set of
combinations small enough that someone can still install the package.

## Python, Lua, Ruby: use the eclass-generated USE deps

Never hand-write `${PYTHON_USEDEP}` contents; it is set by the Python eclasses from
`PYTHON_COMPAT`/`PYTHON_TARGETS`:

```ebuild
PYTHON_COMPAT=( python3_{12..14} )
inherit distutils-r1

RDEPEND="
	dev-python/requests[${PYTHON_USEDEP}]
"
BDEPEND="
	test? ( dev-python/pytest[${PYTHON_USEDEP}] )
"
```

For single-implementation packages (`DISTUTILS_SINGLE_IMPL=1`, `python-single-r1`)
add `REQUIRED_USE="${PYTHON_REQUIRED_USE}"` and `RDEPEND="${PYTHON_DEPS} ... "`.
Depending on a specific `dev-lang/python:3.x` without the Python eclasses produces
`MissingPythonEclass` — which is correct: pick an eclass instead of pinning an
interpreter by hand. `lua.eclass` and `ruby-utils.eclass` provide `${LUA_USEDEP}` and
`${RUBY_USEDEP}` in the same spirit.

## Optional features that are not dependencies

Upstream integration points the user may or may not want (a plugin, a bot backend,
a client program) should not become hard dependencies, and should not be silent:

```ebuild
inherit optfeature

pkg_postinst() {
	optfeature_header "Optional integrations:"
	optfeature "PDF text extraction" dev-python/pypdf
	optfeature "S3 support" dev-python/boto3
}
```

This prints an install-time hint without depending on anything. `metadata.xml`
`<pkg>` entries serve the discoverability side. Note the direction: `optfeature`
lines live in *your* ebuild, so when the referenced package is removed you must
delete the line — this is one of the reference sites in a removal.

## Virtuals

Depend on `virtual/*` when several packages can serve the same role, so the resolver
can pick: `virtual/pkgconfig`, `virtual/udev`, `virtual/tmpfiles`, `virtual/cron`,
`virtual/ssh`, `virtual/openssh`, `virtual/perl-*`. The provider list lives in the
virtual's **ebuild**, as a `||` group — look at `virtual/cron` (`|| ( sys-process/cronie
sys-process/bcron ... )`) or `virtual/tmpfiles` (USE-conditional `systemd?`/`!systemd?`
alternatives, with `[tmpfiles]` dep-use). Its `metadata.xml` carries only
maintainership and `<stabilize-allarches/>`; nothing generates dependencies from
metadata.

So adding an implementation means editing the virtual's ebuild: put the new provider
in the `||` group in a sensible precedence position (the first alternative the
resolver is happy with is what most users get), keep `SLOT` and flag propagation
consistent (`[flag(+)=]` when the virtual must force a flag on the provider), and
bump the virtual's revision. Consumers then need no change — that indirection is the
whole point.

If a virtual has only one provider left, it is normally removed rather than kept, and
consumers depend on the implementation directly; the removal is preceded by updating
every ebuild that referenced the virtual.

## When bumping or removing: find what depends on you

Before dropping a version, a slot, or a package:

```bash
scripts/revdep-check.sh dev-python/foo        # all configured repos + installed pkgs
grep -RnF -- 'dev-python/foo' <repo>/profiles <repo>/metadata
```

Look for, and handle, each of: `RDEPEND`/`DEPEND`/`BDEPEND` lines, `DEPEND` inside
eclasses, `has_version`/`best_version` calls, `profiles/package.mask` and
`package.use.*` entries, `metadata.xml` `<pkg>` and `restrict` entries, `optfeature`
lines, and news items' `Display-If-Installed`. Blockers are the one reference you
leave in place after removing a package. If a reverse dependency's version range no
longer matches, the revdep needs an `-rN` bump (or a new version), not just an edit.

`equery depends -a` finds these too but takes tens of seconds and complains about
unrelated broken repos; grep is faster and complete, which is why the script uses it.
