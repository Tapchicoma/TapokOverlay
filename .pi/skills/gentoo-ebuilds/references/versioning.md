# Versions, revisions, keywords

Version strings are parsed, not read: `1.2b` is *newer* than `1.2`, `_rc1` is
*older* than plain, and `-r1` is a Gentoo change to identical upstream bits. The
grammar below is from the DevManual's file-format page; the QA results are pkgcheck's.

## What a version may contain

`name-version[-rN].ebuild`, name in lowercase letters, digits, `-`, `_`, `+`
(no `.`), not starting with `-` or `+`.

Version = one or more numbers separated by `.`, optionally with a single trailing
letter, optionally a release suffix, optionally `-rN`:

| Suffix | Means | Order |
|---|---|---|
| `_alpha` | alpha | oldest |
| `_beta` | beta | ↓ |
| `_pre` | pre-release | ↓ |
| `_rc` | release candidate | ↓ |
| *(none)* | normal release | ↓ |
| `_p` | patch release | newest |

Any suffix may carry a number (`_beta2`, `_p3`) and suffixes chain
(`1.0.0_alpha_pre` < `1.0.0_alpha_rc1` < `1.0.0_beta_pre` < `1.0.0_beta_p1`). No
numeric component may be longer than 18 digits. The trailing letter is *not* a
beta marker: `1.2b > 1.2a > 1.2`.

Consequences worth internalising:

- Upstream `1.2.post1` (PyPI) becomes `1.2_p1` in Gentoo — see the tree's
  `dev-python/cbor2`, where PyPI's `6.2.0.post1`/`6.2.0.post2` are
  `cbor2-6.2.0_p1`/`_p2`. Upstream `1.2.dev0`/`1.2a1` map to `_pre`/`_alpha`.
  Always read the upstream version string and translate; do not paste it raw.
- A tag like `v1.2.3` is not a version: `${PV}` is `1.2.3` and the URL uses `v${PV}`.
- `-r1` is *yours*: only for Gentoo-side changes, never for an upstream release.
  The first revision of a version is `-r1` (implicit `-0`).

## Snapshots and live ebuilds

| Situation | Version | Notes |
|---|---|---|
| Snapshot treated as a patch after the last release | `<last-release>_pYYYYMMDD` | e.g. `asn1crypto-1.5.1_p20231012` |
| Snapshot ahead of the last release, release expected | `<upcoming-version>_preYYYYMMDD` | moves to plain version when it ships |
| Live ebuild (VCS HEAD) | `9999`, or `9999` as last component | `KEYWORDS=""`; `99999999` when the project's versions are `YYYYMMDD`-shaped |

A `9999` ebuild is a standing commitment: it breaks whenever upstream does, and
nobody but you will notice. Add one only if you will retest it, and keep it
alongside the last release ebuild (not instead of it). For a pinned VCS revision
of a released project, prefer `_pYYYYMMDD` + `EGIT_COMMIT` over `9999`.

## Ebuild revisions: bump or edit in place

From the DevManual's revision policy. Bump to `-rN` (and **base the new ebuild on
the previous revision**, so fixes are not silently dropped) when:

- the change could break the package badly enough that users might need to revert —
  then keep the old revision too;
- the package has stable keywords and the change is non-trivial — then also drop the
  new revision's keywords to `~arch` (protect stable users);
- the change is substantial for someone who already installed it and would not
  otherwise be propagated: adding a runtime patch, installing extra files, adding a
  missing runtime dep, adding `:=` to a dependency, changing a dependency's default
  USE flags, fixing automagic dependency detection, restricting a runtime dep version
  (unless `:=` already forces the rebuild), updating a non-free or soon-removed
  licence, changing the `EAPI` (unless the edit is obviously trivial);
  in this case keep the keywords as they were.

Edit in place (no new revision) when users who already merged the package are
unaffected — e.g. a patch that only fixes a *build* failure, metadata/`metadata.xml`
fixes, `HOMEPAGE`/`DESCRIPTION` corrections, dead-URI fixes, QA cleanups, or adding
`~arch` keywords.

The mechanical reason: Portage sees `-r1` as a newer package, so only a revision bump
makes existing installs rebuild. An in-place edit reaches only new installs.

## Keywords

```ebuild
KEYWORDS="~alpha amd64 arm arm64 ~ppc64 x86"
```

Sorted (`UnsortedKeywords` if not), `~arch` = testing, bare `arch` = stable, empty =
live/not for general use. Use `ekeyword` rather than editing the line by hand — it
guarantees ordering:

```bash
ekeyword '~amd64' foo-1.2.ebuild        # mark testing
ekeyword 'amd64' foo-1.2.ebuild         # mark stable
ekeyword '-amd64' foo-1.2.ebuild        # mark unavailable
ekeyword '^amd64' foo-1.2.ebuild        # remove the keyword entirely
ekeyword '~all' foo-1.2.ebuild          # all arches as testing (common on a bump)
```

- In the **Gentoo tree**, stable keywords come from arch teams (or
  `stabilize-allarches`/`straight-to-stable` in `metadata.xml` for arch-independent
  packages). Do not add a stable keyword to a package in the tree just because a
  bump looks safe.
- In a **personal overlay** you set whatever you actually run, typically `~amd64`.
  Copying the tree's full `KEYWORDS` from a similar ebuild claims testing you did not
  do and, in an overlay that users sync, breaks their `ACCEPT_KEYWORDS` assumptions.
  This overlay legitimately disables `UnstableOnlyCheck` because it is `~arch`-only
  by design.
- Users opt in locally with `accept_keywords`; that is a user-side choice, not a
  reason to change the ebuild.

## Slots, subslots and slot moves

`SLOT` is the co-installability contract. Keep `SLOT="0"` unless two versions
genuinely must coexist (e.g. `python_targets`, `slotted` compiler releases, major
API versions like `dev-libs/boost`-style). `SLOT="0/1.2"` adds a subslot that
consumers track with `:=`; the subslot should reflect the shared-library soname
range, which is why consumers get rebuilt when it changes.

Changing an existing package's `SLOT` is a **slot move**: it needs a
`slotmove` entry in `profiles/updates`, not just an edit — see
`references/package-moves.md`. Package-manager-side keywords and `package.mask`
entries that name a slot also need updating.

## Which versions to keep in the tree

- Never remove the newest, or the only **stable**-keyworded, ebuild for any arch.
- Never leave `~arch` pointing at an older version than a stable one — get the newest
  version keyworded `~arch` first, then drop the redundant older ebuilds.
- Keep the minimum that serves users: usually the newest plus anything a stable
  branch or a dependent package needs, plus any `-rN` kept deliberately as a fallback.
  In the main tree, pkgcheck's `RedundantVersion` check nags when an older ebuild is
  strictly dominated by a newer one in the same slot — a personal overlay normally
  disables that check to stay free to keep old versions around.
- Deleting a version of a package that *other* local packages depend on with a `>=`
  range is fine; deleting the only version satisfying that range is not. Check with
  `scripts/revdep-check.sh <cat>/<pn>` before removing anything.

## Deciding the version for a new ebuild or bump

1. Read the upstream truth: `scripts/ebuild-facts.sh <pypi-name|owner/repo>` prints
   the latest release, recent versions, sdist filename and licence, from the
   authoritative source rather than memory.
2. Translate it into a Gentoo version (`post` → `_p`, strip a leading `v`, `~`/`rc`
   → `_rc`).
3. Confirm the archive name and the tag form, because both go into `SRC_URI`, and
   the unpacked directory name decides `S`.
4. Check whether the repository already has a *newer* version than the one you are
   about to add (`ls <cat>/<pn>/*.ebuild`, and `equery which <cat>/<pn>` for the main
   tree) — adding an older version silently shadows nothing but confuses everyone,
   and pkgcheck's `RedundantVersion` (where enabled) will call it out.
