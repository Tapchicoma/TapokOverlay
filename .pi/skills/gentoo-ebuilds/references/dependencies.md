# Dependencies: what the devmanual does not say

Dependency classes, atom syntax, slot operators, blockers and USE dependencies are in
`general-concepts/dependencies`; `REQUIRED_USE` operators are in
`ebuild-writing/variables#required_use`. Read them rather than recalling them: the
operators look alike and guessing gets them backwards. `devmanual.md` lists the
sections.

## Rules of thumb

- A binary-package install does not pull in `DEPEND` or `BDEPEND`, so anything needed
  at runtime must be in `RDEPEND`. pkgcheck does not know what the software links
  against and will not report a missing one.
- Libraries you link against usually want `:=` (or `:SLOT=`). Adding it to an existing
  dependency needs a revision bump.

## What pkgcheck reports

| Result | Cause |
|---|---|
| `NonexistentDeps` | the atom matches no package: wrong name or category, or a repo that is not a master of yours |
| `NonsolvableDepsInStable` (`...InDev`, `...InExp`) | it exists, but not with the keywords or USE flags that profile needs |
| `NonexistentBlocker` | blocks something that never existed in the repo history |
| `BadDependency`, `InvalidDepend`, `InvalidRdepend` | malformed or unsuitable atom |
| `RequiredUseUnsatisfiable` | masked or forced flags leave no valid combination |
| `RequiredUseDefaults` | the default USE flags violate `REQUIRED_USE` |

## Python, Lua, Ruby: use the eclass-generated USE deps

Never hand-write what `${PYTHON_USEDEP}` expands to; the eclass derives it from
`PYTHON_COMPAT`:

```ebuild
PYTHON_COMPAT=( python3_{12..14} )
inherit distutils-r1

RDEPEND="
	dev-python/requests[${PYTHON_USEDEP}]
"
```

- With `python-r1` or `python-single-r1` directly, you must add
  `REQUIRED_USE="${PYTHON_REQUIRED_USE}"` and `${PYTHON_DEPS}` yourself
  (`PythonMissingRequiredUse`). `distutils-r1` does both unless `DISTUTILS_OPTIONAL`
  is set.
- Under `python-single-r1` or `DISTUTILS_SINGLE_IMPL`, dependencies on multi-impl
  packages go through `$(python_gen_cond_dep '...[${PYTHON_USEDEP}]')`.
- Pinning `dev-lang/python:3.x` by hand gives `MissingPythonEclass`; use an eclass.
- Lua works the same way (`lua.eclass`, `${LUA_USEDEP}`). Ruby does not: use
  `ruby_add_rdepend` and `ruby_add_bdepend` from `ruby-ng.eclass`.

## Optional features that are not dependencies

An integration the user may or may not want should be neither a hard dependency nor
silent:

```ebuild
inherit optfeature

pkg_postinst() {
	optfeature_header "Optional integrations:"
	optfeature "PDF text extraction" dev-python/pypdf
}
```

These lines name other packages, so they need updating when one is moved or removed.

## Virtuals

Policy is in `general-concepts/virtuals`. The provider list lives in the virtual's
**ebuild**, not in its `metadata.xml`: `virtual/tmpfiles` is a good example to read.

## Finding what depends on you

The commands are in `tooling.md` under "Reverse dependencies"; what to do with each kind
of hit is in `removal.md`.
