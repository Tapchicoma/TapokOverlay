# Writing an ebuild: what the devmanual does not say

Variables, phases, install helpers, error handling, USE flags, accounts and
`metadata.xml` syntax are devmanual topics: find the section in `devmanual.md` and
read it. This file holds what pkgcheck 0.10.50 enforces, what lives only in eclasses,
and the mistakes no tool reports.

## What pkgcheck enforces

| Result | Cause |
|---|---|
| `BadDescription` | `DESCRIPTION` too short, too long, or just the package name |
| `EmptyGlobalAssignment` | `IUSE=""` and the like; leave the line out instead |
| `MissingLicense`, `UnknownLicense` | no `LICENSE`, or a value absent from `licenses/` of this repo and its masters |
| `UnsortedKeywords` | use `ekeyword` instead of editing the line |
| `UnknownUseFlags` (error) | a flag that is neither global nor described in `metadata.xml` |
| `MissingTestRestrict` | `IUSE="test"` without `RESTRICT="!test? ( test )"` |
| `UnusedInherits` | an eclass inherited but never used, typically `autotools` without `eautoreconf` |
| `PkgInvalidXml`, `PkgBadlyFormedXml` | `metadata.xml` fails its schema or does not parse |

Global flags (`doc`, `test`, `static-libs`...) need no local description; check with
`euse -i <flag>` or the master repo's `profiles/use.desc`.

## Phases

Override as few as possible, and start an overridden `src_prepare` with `default` or
the eclass's own `<eclass>_src_prepare`. Skipping it drops `eapply_user`, and with it
the user's `/etc/portage/patches`.

`assert` is banned in EAPI 9. Use `pipestatus || die`, which is built in from EAPI 9
and comes from `inherit eapi9-pipestatus` before that. `edo` is likewise built in from
EAPI 9 and needs `inherit edo` in EAPI 8.

## systemd, tmpfiles, OpenRC

The eclasses are the documentation for the first two:

- **systemd** (`inherit systemd`): `systemd_dounit foo.service`,
  `systemd_newunit <old> <new>`, `systemd_douserunit`,
  `systemd_install_serviced <conf> [service]`, `systemd_install_dropin <unit> <conf>`,
  and `systemd_enable_service <target> <service>`, all in `src_install`.
  `systemd_reenable` goes in `pkg_postinst`, and only for units with an `Alias` in
  `[Install]`.
- **tmpfiles** (`inherit tmpfiles`): `dotmpfiles` or `newtmpfiles` in `src_install`,
  then `tmpfiles_process <file>.conf` in **`pkg_postinst`**. The eclass adds
  `virtual/tmpfiles` to `RDEPEND` itself.
- **OpenRC**: `newinitd "${FILESDIR}"/foo.initd foo` and `newconfd` install to
  `/etc/init.d` and `/etc/conf.d`. Script contents: `tasks-reference/init-scripts`.

## metadata.xml

`<remote-id>` feeds pkgcheck's URI checks and the package index, so a wrong one is
worse than none. `<pkg>` tags reference other packages, which makes them something to
clean up when one of those is moved or removed.

## The mistakes pkgcheck cannot see

Read `ebuild-writing/common-mistakes` as well. Beyond that page:

- Inventing `SRC_URI`, `LICENSE`, `HOMEPAGE` or dependency versions because a similar
  ebuild had them. Check `LICENSE` against upstream's actual licence file.
- Guessing `S` instead of reading it from the tarball.
- Automagic dependencies: the build picks up a library if present, and the package
  breaks when it goes away. Require it, or put it behind a USE flag.
- `--disable-*` for everything so it "just builds". Disable only what cannot work, and
  comment each one.
- A stale `PYTHON_COMPAT` range or untested `KEYWORDS` copied from an old ebuild.
- `RESTRICT="test"` to turn a red build green without a comment saying why.
- Editing in place where a revision bump was needed (`general-concepts/ebuild-revisions`).
