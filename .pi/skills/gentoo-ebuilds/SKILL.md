---
name: gentoo-ebuilds
description: >-
  Create, modify and delete Gentoo ebuilds: new packages for an overlay, version
  and revision bumps, USE flags and dependency fixes, patches, live/VCS and binary
  packages, dropping old ebuilds, treecleaning, and package or slot moves — with
  pkgcheck and pkgdev doing the verification. Use whenever the user mentions
  ebuilds, .ebuild or .eclass files, Portage, EAPI, SLOT/KEYWORDS/IUSE/RESTRICT,
  USE flags, dependency atoms, Manifest files, a Gentoo overlay, pkgcheck/pkgdev,
  or asks to package, bump, keyword, mask, move or remove upstream software for
  Gentoo — even when they never say the word "ebuild".
---

# Working with Gentoo ebuilds

An ebuild is a bash script Portage executes to fetch, build and install software,
so almost any change has consequences for users who build on twelve architectures
with odd USE combinations. Two things decide whether a change is good: the package
must actually build and install correctly, and the repository must stay consistent
(dependencies resolvable, Manifests matching distfiles, profiles and metadata
agreeing with the ebuilds).

`pkgcheck` and `pkgdev` encode far more policy than any cheat sheet can hold, and
they are current on this machine while memory is not. So treat them as the arbiter
of style and correctness, and use this skill for what tools cannot tell you: the
order of operations, the judgment calls (revision bump or not, drop the old version
or keep it, what a removal breaks), and the handful of errors no linter catches —
invented facts above all.

## Devmanual first

Ebuild policy lives in the Gentoo Development Guide, packaged as `app-doc/devmanual`.
Check for the local copy before starting:

```bash
scripts/devmanual.sh --check     # exit 3 = not installed
```

- **Not installed:** ask the user to run `emerge --ask --noreplace app-doc/devmanual`
  as root and wait for their answer. Do not run it yourself, since it changes their
  system. If they decline or cannot, carry on with the online copy at
  `https://devmanual.gentoo.org/<page>/index.html`, and do not ask again this session.
- **Installed:** look the task up in `references/devmanual.md` and read the page or
  section it names *before* editing, e.g.
  `scripts/devmanual.sh general-concepts/ebuild-revisions`. Read only what the task
  touches; use `--search REGEX` when no route fits.

## Orient before editing

Run these first; they take a minute and prevent most damage.

```bash
git rev-parse --show-toplevel            # or: walk up to the dir holding profiles/repo_name
cat profiles/repo_name                   # "gentoo" = upstream tree, anything else = overlay
cat metadata/pkgcheck.conf 2>/dev/null   # this repo's own check tweaks
equery which <cat>/<pn>                  # does the main tree already ship this?
grep -l . */*/*.ebuild | head            # then read two or three neighbours
```

- **Overlay or tree?** In an overlay you own the policy: no Certificate of Origin
  sign-off ceremony, no last-rites mailing list, you may keyword freely because
  you test what you ship. The tree demands `Signed-off-by:` on every commit (added
  automatically by `pkgdev commit`), a `@gentoo.org` identity, bug references, and
  a 30-day masked last-rites period before deleting a package. Each reference notes
  where the two diverge.
- **`metadata/pkgcheck.conf`** can silence or add checks. Respect it — "fix all
  pkgcheck output" means "clean under this repo's config", and re-adding a check
  the maintainer deliberately disabled is noise.
- **Match the repo's dialect.** Which EAPI its ebuilds declare, whether it commits
  `Manifest` files and `metadata.xml`, `KEYWORDS` with or without tildes, whether
  it uses eclasses heavily. New work that reads like the surrounding files gets
  reviewed faster and behaves the same for users. The Gentoo tree is the reference
  for eclass usage even in an overlay, so use it: `ls /var/portage/db/repos/gentoo/<cat>/<pn>`
  (find the path with `portageq repos_config`).
- **If the package already exists in the main tree, say so** before writing an
  overlay copy. An overlay ebuild shadows the tree version, keeps its own keywords,
  and silently rots when the tree moves on. Legitimate reasons exist (newer version,
  extra USE flag, local patch), but they should be the user's reason, not yours.

## The loop

1. **Read the policy**: the devmanual sections `references/devmanual.md` routes this
   task to.
2. **Get the facts** — version, distfile URL, license, dependencies, homepage.
   `scripts/ebuild-facts.sh <pypi-name|owner/repo|cat/pkg>` prints what PyPI, GitHub
   and the local repos actually say.
3. **Find a model ebuild** in the main tree — same package, or the same build
   system. Adapting a reviewed ebuild beats composing one from memory; see
   `references/templates.md` for the shapes that cover most packages.
4. **Edit** the ebuild, plus `files/` companions and `metadata.xml`.
5. **Verify** — `pkgdev manifest <cat>/<pn>` if `SRC_URI` changed, then
   `pkgcheck scan --exit error,warning,style <cat>/<pn>` from the repository root. Fix
   and repeat until it exits 0.
6. **Report** what changed, what you verified, and what you did not. Commit only if
   the user asked; then `pkgdev commit` (see `references/tooling.md`).

## Never invent facts

This is where model-written ebuilds hurt users most, and pkgcheck cannot save you:

| Fact | Get it from | Cost of guessing |
|---|---|---|
| Version, release date | `scripts/ebuild-facts.sh`, upstream changelog | ebuild fails to fetch for everyone |
| `SRC_URI`, `HOMEPAGE` | upstream release page, PyPI JSON; then `pkgcheck scan --net` (`DeadUrl`) | broken fetch, dead mirror churn |
| `LICENSE` | upstream `LICENSE`/`COPYING` file inside the tarball, SPDX id | shipping a package under wrong terms |
| Dependencies | upstream `pyproject.toml`, `setup.py`, `meson.build`, `CMakeLists.txt`, `configure.ac` | unsolvable or incomplete installs |
| `Manifest` hashes | `pkgdev manifest` only — never write them by hand | every user's digest check fails |
| Eclass variables | the eclass itself, see below | silently wrong phases, QA warnings later |

Read eclass documentation locally instead of recalling it — the eclasses are on this
machine and their doc comments are the contract:

```bash
G=$(portageq get_repo_path / gentoo)
grep -E '^# @(ECLASS_VARIABLE|FUNCTION|USAGE|DESCRIPTION)' -A4 $G/eclass/python-r1.eclass
```

If a fact is genuinely unreachable, write the ebuild with the gap marked (a comment
naming what is unverified) and tell the user plainly. A visible hole is better than
a confident invention.

## Verification is a gate, not a suggestion

- **pkgcheck exits 0 even when it reports findings.** Gate on
  `pkgcheck scan --exit error,warning,style <target>` (non-zero when any of those
  appear) or on non-empty output, never on "it ran successfully". `--exit warnings`
  is not a thing — that spelling is an argparse error. Add `-R FlycheckReporter` for
  one line per finding with its severity. Verified on pkgcheck 0.10.50.
- **A mistyped target also exits 0**, with no output: `pkgcheck scan no-such/pkg` looks
  clean. Confirm the directory exists (`ls <cat>/<pn>/*.ebuild`) before trusting it.
- Scan the narrow thing while iterating (`pkgcheck scan dev-python/foo`), then the
  whole change before finishing: `pkgcheck scan --staged` before committing,
  `pkgcheck scan --commits` after.
- **Manifests.** `pkgdev manifest <cat>/<pn>` regenerates the file and fetches the
  distfiles; it fails loudly when a URI is unreachable, which is a useful check by
  itself. `SRC_URI` changes always need it; a text-only ebuild edit needs it only
  where `thin-manifests = false` (dev repos are thin — and note that **pkgcheck does
  not report a stale Manifest**, so this is your step, not the linter's). Never write
  hashes by hand, and if upstream respun a distfile under the same name, diff the two
  archives, say so in the commit message, bump the revision if the change affects the
  built package, and regenerate every Manifest that references it
  (`references/tooling.md`).
- **Build tests:** never run `emerge` or `qmerge` for an isolated test. When a build
  proof is needed, use the scratch-directory/`unshare` procedure in
  `references/tooling.md`: unpack as the normal user, then run `compile install`
  inside the namespace. Report any skipped build plainly.
- Net checks (`pkgcheck scan --net`) cost seconds per URI and catch the most
  embarrassing class of bug. Worth running once per new or bumped package.

## Recipes

### Add a new package
Confirm it is not already in the tree → pick the closest template
(`references/templates.md`) → fill in verified facts → `KEYWORDS="~amd64"` only for
architectures actually tested → add `metadata.xml` when the repo uses it →
`pkgdev manifest <cat>/<pn>` → verify. Companion files (patches, init scripts,
config samples) go in `<cat>/<pn>/files/` and stay under ~20 KiB; larger patches
belong at a stable URL of your own, referenced from `SRC_URI`.

### Bump to a new upstream version
Copy the newest ebuild to the new `<pn>-<PV>.ebuild` rather than editing in place —
that preserves the old one for users mid-upgrade and keeps the diff reviewable. Then
re-read the upstream diff for changed build requirements, `S`, installed paths and
license text; extend the copyright year range; regenerate the Manifest; decide about
the old version (`references/versioning.md`, `references/removal.md`).

### Change an ebuild in place
The question is whether users who already installed the current revision need a
rebuild. Runtime fix, new installed file, new/changed runtime dependency, subslot
operator added → rename to `-rN` and keep the old. Build-only fix,
typo, style, dead-URL cleanup → edit in place. The devmanual's
`general-concepts/ebuild-revisions` has the full lists, including licence and EAPI
changes and the conservative path for packages with stable keywords.

### Drop old ebuilds
Check reverse dependencies first (`references/tooling.md`), then: never remove the newest or only
stable ebuild for an architecture, and never leave `~arch` users with a downgrade.
Delete with `git rm`, refresh the Manifest, and check that nothing in the repo still
pins the dropped version.

### Remove a package entirely
Check reverse dependencies (`references/tooling.md`), follow the chain (here
`moonraker` needs `streaming-form-data`, which needs `smart-open`), and only then
remove the ebuilds, `files/`, `metadata.xml` and `Manifest`. Sweep the leftovers:
`<pkg/>` tags and `restrict` entries in other packages' `metadata.xml`,
`optfeature` lines, `has_version`/`best_version` calls, profile entries, news items.
In an overlay that is the whole job; in the tree, precede it with last rites and a
30-day mask (`references/removal.md`).

### Move a package or change its SLOT
Do not improvise this one. Old names are reserved forever, moves must be one-to-one,
and `${CATEGORY}`/`${PN}` uses have to be replaced with literal text *before* the
move so they survive it. Then `git mv` plus a `profiles/updates` entry plus a sweep
of every reference. `references/package-moves.md`.

## Conventions that survive review

- Header: the exact two lines from `header.txt` in the repository root (fall back to
  a sibling ebuild). Editing an ebuild means extending the year range to the current
  year — `pkgdev commit` mangles this for you.
- Tabs for indentation, ≤80 columns, no trailing whitespace, UTF-8.
- Prefer an eclass over hand-rolled phases. When you must override a `src_*` phase,
  call `default` (or `eapply_user`) so user patches keep working.
- No empty assignments — `DESCRIPTION=""` is a finding, not a placeholder
  (`EmptyGlobalAssignment`).
- `S=` only when the unpacked directory differs from the `${WORKDIR}/${P}` default,
  and derive it from what `src_unpack` actually produced rather than from a hunch.
- Every shell command that can fail quietly needs `|| die`, with a message naming the
  command. For pipelines test `${PIPESTATUS[0]}`; the package manager provides
  `pipestatus` from EAPI 9 (earlier: `inherit eapi9-pipestatus`), and `assert` is
  banned in EAPI 9.
- Commit subject is `${CATEGORY}/${PN}: <what changed>` ("version bump to 1.2.3",
  "drop 1.2.2", "new package, add 1.2.3", "treeclean"), wrapped at 70-75 columns,
  with `Bug:`/`Closes:` tags for tracked issues.

## Where to read more

| Question | Read |
|---|---|
| Which devmanual page or section covers a task, variable, phase or helper | `references/devmanual.md` |
| Exact pkgcheck/pkgdev/pquery/equery commands, reverse dependencies, diagnostics glossary, failures | `references/tooling.md` |
| pkgcheck results for ebuild text, systemd/tmpfiles/OpenRC, mistakes no tool reports | `references/writing-ebuilds.md` |
| pkgcheck dependency results, Python USE deps, `optfeature`, virtuals | `references/dependencies.md` |
| Translating upstream versions, choosing a version, overlay keywording | `references/versioning.md` |
| Overlay vs. tree removal rules, dropping versions, the reference sweep, undoing a removal | `references/removal.md` |
| Moves in an overlay, names that must stay literal, pkgcheck update results | `references/package-moves.md` |
| Copy-adapt ebuild skeletons (Python, autotools/CMake/Meson, GitHub archive, binary release, live 9999) | `references/templates.md` |

The references cover tools, eclasses and overlay practice. Policy is in the canonical
sources:

- Gentoo Development Guide: `scripts/devmanual.sh <page>[#section]`, routed by
  `references/devmanual.md`. It wins over anything here.
- Basic guide to writing Gentoo ebuilds:
  <https://wiki.gentoo.org/wiki/Basic_guide_to_write_Gentoo_Ebuilds> — slower,
  tutorial-paced; good for someone learning, not for policy detail.
- The Package Manager Specification (`app-doc/pms`) is the normative text when the
  devmanual and an eclass disagree.
