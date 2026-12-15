# Removing ebuilds and packages

Deletion is where an agent does silent, permanent damage: the package compiles
fine, the scan passes, and a dependent package stops being installable three
categories away. The procedure is a dependency check first and a `git rm` second.

## Two different rule sets

| | Personal overlay | Gentoo tree |
|---|---|---|
| Announce | not required | last-rites mail to `gentoo-dev-announce` + `gentoo-dev` |
| Mask first | optional (useful if users sync it) | required: `profiles/package.mask` with reason + bug reference |
| Wait | your call | 30 days or more after the announcement |
| Bug closure | n/a | close open bugs as `PKGREMOVED` |
| Commit message | `cat/pkg: treeclean`, `cat/pkg: drop 1.2.3` | `cat/pkg: remove last rited package` + `Closes: https://bugs.gentoo.org/NNNNNN` |

The shared, non-negotiable part in both: **no dependency may break because of the
removal**, and the commit message must say why.

## Dropping one old version

1. Check what you would be deleting:
   ```bash
   ls <overlay>/<cat>/<pn>/*.ebuild
   grep -H '^KEYWORDS' <overlay>/<cat>/<pn>/*.ebuild
   ```
2. Never remove the newest version, and never the only **stable**-keyworded ebuild for
   any arch. If you want a newer version stable, that is a keywording request (tree)
   or your own decision after testing (overlay) — not a side effect of a cleanup.
3. Never cause an unnecessary `~arch` downgrade: if the newest ebuild is the one being
   dropped, get the newer version in and keyworded first, then drop.
4. Check reverse dependencies for version ranges that only the dropped ebuild
   satisfies:
   ```bash
   scripts/revdep-check.sh <cat>/<pn>
   grep -RnE -- "(>=|<=|>|<|=|~)?<cat>/<pn>-" <repo> --include='*.ebuild' --include='*.eclass'
   ```
   A `>=cat/pkg-1.0` range survives; `=cat/pkg-1.2*` or `~cat/pkg-1.2` does not.
5. Delete, update nothing else in the Manifest by hand, verify:
   ```bash
   git rm <cat>/<pn>/<pn>-1.2.ebuild
   scripts/verify.sh <cat>/<pn>
   ```
6. Commit as `<cat>/<pn>: drop 1.2`.

If the dropped version had distfiles that nothing else references, `pkgdev manifest
<f> --force` regenerates the Manifest without them; leaving stale `DIST` lines is
harmless in a thin-manifest repo but wrong in a full-manifest one.

## Removing a whole package

Work out the blast radius **before** deleting anything:

```bash
scripts/revdep-check.sh dev-python/foo      # ebuilds, eclasses, profiles, metadata, installed
```

Then, in order:

1. **Fix every reference** rather than leaving them dangling:
   - `RDEPEND`/`DEPEND`/`BDEPEND` lines, including USE-conditional ones
     (`foo? ( dev-python/foo )` — delete the whole conditional and the `IUSE` flag it
     existed for, plus its `metadata.xml` `<use>` entry, or the flag becomes a lie);
   - blockers — **the one exception**: leave `!!cat/pkg` lines in place, since they
     exist precisely to keep an installed old copy from colliding;
   - `has_version` / `best_version` calls in other ebuilds and eclasses;
   - `optfeature` lines mentioning it;
   - `<pkg>` tags and `restrict` entries in other packages' `metadata.xml`;
   - `profiles/package.mask`, `package.use.*`, `package.unmask`, `packages`,
     `packages.build`, any `profiles/` entry naming it;
   - news items' `Display-If-Installed` (tree only, and only for unreleased items).
   Combine these into the same commit as the removal so no intermediate state is
   broken — during a `--sync`, users see the tree as one atomic change.
2. **Remove**: `git rm -r <cat>/<pn>`.
3. **Verify the whole repository, not just the package**, because the damage lives
   elsewhere:
   ```bash
   scripts/verify.sh --all          # or: cd <overlay> && pkgcheck scan
   ```
   Relevant results you may now see: `NonexistentDeps`, `UnknownUseFlags`,
   `NonexistentBlocker`, `UnknownCategoryDirs`, `NonexistentProfilePath`,
   `OutdatedProfilePackage`, `RedundantPackageUpdate`.
4. **Commit**: `cat/pkg: treeclean` (whole package) or `cat/pkg: drop 1.2.3`
   (version). Say why in the body if the reason is not obvious — "upstream dead,
   nothing in the overlay depends on it" is the kind of note future-you needs.

### Virtual packages

A virtual is removed when one provider is left. The variant procedure (DevManual):
include the virtual in the last-rites mail but **not** in `package.mask` (users need
no nudge to unmerge something that installs no files); instead add it to
`profiles/package.deprecated` so developers stop depending on it; wait out the last
rites; update all ebuilds to reference the implementation directly, following the
normal revision policy; then delete the virtual and do the usual cleanup.

### Whole-category / treeclean sweeps

When cleaning a category that has no maintainers left, additionally check: the
category directory is referenced by `profiles/categories`? any `metadata.xml`
`<cat>`-level references? `virtual/*` provider lists naming packages in it? eclasses
in the overlay that hardcode those atoms? news items? Only then `git rm -r`. In the
tree this is done via the `treeclean` bug/PR flow and is deliberately slow; in an
overlay the same thoroughness is what keeps your users' worlds resolvable.

## Undoing a removal

Nothing here is permanent while the git history exists:

```bash
git log --diff-filter=D --name-only --oneline -- dev-python/foo | head
git show <commit>^:dev-python/foo/foo-1.2.ebuild > dev-python/foo/foo-1.2.ebuild
git show <commit>^:dev-python/foo/Manifest > dev-python/foo/Manifest   # or regenerate
pkgdev manifest dev-python/foo
```

Restore the whole directory with `git checkout <commit> -- dev-python/foo` when you
want it exactly as it was. Then re-run the reverse-dependency check: the reason it
was removed may still be valid.

## After the removal, for the machines that had it

The package manager keeps the installed copy; nothing auto-unmerges. Tell the user
(mostly, `emerge --ask --depclean` is what cleans up orphans) rather than running
dependency-driven unmerges yourself — `--depclean` can remove far more than the
package you just dropped, and it is not your call.
