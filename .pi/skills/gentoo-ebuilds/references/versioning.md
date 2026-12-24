# Versions, revisions, keywords: what the devmanual does not say

| Question | Read |
|---|---|
| Is this version string valid, and how does it sort? | `ebuild-writing/file-format#file-naming-rules` |
| How do I name a snapshot or live ebuild? | `ebuild-writing/file-format#snapshots-and-live-ebuilds` |
| Revision bump, or edit in place? | `general-concepts/ebuild-revisions` |
| What happens to keywords on a bump? | `keywording/workflow#keywording-on-upgrades` |
| How do I use `ekeyword`? | `tools-reference/ekeyword` |
| Does this need a slot or subslot? | `general-concepts/slotting` |

The mechanics behind the revision rules: Portage treats `-r1` as a newer package, so a
bump reaches existing installs, while an in-place edit reaches only new ones.

## Translating upstream versions

Never paste an upstream version string in raw.

| Upstream | Gentoo |
|---|---|
| `v1.2.3` (tag) | `1.2.3`, with `v${PV}` in the URL |
| `1.2a1` | `1.2_alpha1` |
| `1.2b1` | `1.2_beta1` |
| `1.2rc1`, `1.2-rc1` | `1.2_rc1` |
| `1.2.dev3` | `1.2_pre3` |
| `1.2.post1` | `1.2_p1` |

`pypi.eclass` reverses the PyPI forms to build `SRC_URI`, so with `inherit pypi` this
mapping is all you need. Other upstreams need the tag spelled out.

## Choosing the version for a new ebuild or bump

1. `scripts/ebuild-facts.sh <pypi-name|owner/repo>` prints the latest release, recent
   versions, sdist filename and licence.
2. Translate the version as above.
3. Confirm the archive name and tag form, which decide `SRC_URI`, and the unpacked
   directory, which decides `S`.
4. Check what already exists: `ls <cat>/<pn>/*.ebuild`, and `equery which <cat>/<pn>`
   for the main tree.

## Live ebuilds

A `9999` ebuild breaks whenever upstream does, and nobody else will notice. Add one
only if someone will retest it, and keep it alongside the release ebuild. To ship
a specific commit, use a `_p`/`_pre` snapshot version with that commit's archive in
`SRC_URI`; an ebuild using `EGIT_COMMIT` must stay unkeyworded.

## Keywords in a personal overlay

- Keyword only what is actually run, typically `~amd64`. Copying the tree's `KEYWORDS`
  claims testing nobody did.
- This overlay is `~arch`-only by design and disables `UnstableOnlyCheck` for that
  reason.
- `RedundantVersionCheck` is disabled here too, so keeping older versions is a choice,
  not a finding.

## Which versions to keep

Usually the newest, anything a dependent package pins, and any revision deliberately
kept as a fallback. Before dropping one, follow `removal.md`.

Changing the `SLOT` of an existing package is a slot move, not an edit: see
`package-moves.md`.
