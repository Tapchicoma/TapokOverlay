# Removing ebuilds and packages

Policy is in `ebuild-maintenance/removal`; read the section for your case (one ebuild,
a package, or a virtual). This file covers the overlay differences and the dependency
sweep. Do the dependency check first and `git rm` second: the removed package's own
scan stays clean while a dependent elsewhere becomes uninstallable.

## Overlay or tree

| | Personal overlay | Gentoo tree |
|---|---|---|
| Announce | not required | last-rites mail to `gentoo-dev-announce` + `gentoo-dev` |
| Mask first | optional (useful if others sync it) | required, with reason and bug reference |
| Wait | your call | 30 days or more |
| Bugs | n/a | close as `PKGREMOVED` |
| Commit message | `cat/pkg: treeclean`, `cat/pkg: drop 1.2.3` | `cat/pkg: remove last rited package` + `Closes:` |

In both, no dependency may break, and the commit message says why.

## Dropping one old version

1. See what is there: `grep -H '^KEYWORDS' <cat>/<pn>/*.ebuild`. Never drop the newest
   or the only stable ebuild for an arch, and never force a `~arch` downgrade.
2. Check reverse dependencies (`tooling.md`), looking for ranges only this version
   satisfies: `>=cat/pkg-1.0` survives, `=cat/pkg-1.2*` or `~cat/pkg-1.2` does not.
3. `git rm <cat>/<pn>/<pn>-1.2.ebuild`.
4. `pkgdev manifest -f <cat>/<pn>` to drop `DIST` lines nothing references any more.
5. `pkgcheck scan --exit error,warning,style <cat>/<pn>`.

## Removing a whole package

1. Check reverse dependencies (`tooling.md`), then the same for each dependent that is
   going too.
2. Fix every reference, in the same commit as the removal so nobody syncs a broken
   state:
   - dependency lines, including USE-conditional ones. If a flag existed only for this
     package, remove it from `IUSE` and `metadata.xml` too;
   - `has_version`/`best_version` calls and `optfeature` lines in ebuilds and eclasses;
   - `<pkg>` tags and `restrict` entries in other packages' `metadata.xml`;
   - every `profiles/` entry naming it;
   - **not** blockers: they protect users who still have the old copy installed.
3. `git rm -r <cat>/<pn>`. If the category is now empty, drop it from
   `profiles/categories`.
4. `pkgcheck scan --exit error,warning,style` with no target, to scan the whole repository:
   the damage shows up in other packages. Findings that were there before do not count,
   so compare with a scan taken before the removal. Look for
   `NonexistentDeps`, `UnknownUseFlags`, `OutdatedProfilePackage` and
   `PkgMetadataXmlInvalidPkgRef`.

## Undoing a removal

```bash
git log --diff-filter=D --name-only --oneline -- dev-python/foo | head
git checkout <removal-commit>^ -- dev-python/foo       # note the ^
```

Then re-run the reverse-dependency check: the reason for removal may still hold.

## Machines that had it installed

Nothing unmerges automatically. Tell the user, and leave `emerge --ask --depclean` to
them: it can remove far more than the package you dropped.
