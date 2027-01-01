# AGENTS.md

Guidance for AI coding agents working in this repository. For humans, see
`README.md`.

## What this is

TapokOverlay is a personal Gentoo ebuild overlay (`masters = gentoo guru`,
`thin-manifests = true`) holding packages that are not in the main tree.

## First: read the gentoo-ebuilds skill

The repo carries a detailed ebuild policy under `.pi/skills/gentoo-ebuilds/`:

- `SKILL.md` — the workflow, judgment calls, and rules
- `references/` — devmanual routing, ebuild templates, tooling, removal/move recipes
- `scripts/devmanual.sh <page>` — local copy of the Gentoo development guide
- `scripts/ebuild-facts.sh <owner/repo>` — verified package facts from PyPI/GitHub/repos

The devmanual wins when references disagree. Never invent versions, URLs,
licenses or dependency facts — get them from upstream or the scripts.

## Repository dialect

Match the neighbouring ebuilds:

- `EAPI=8`; the two-line copyright header used by sibling ebuilds, year
  range extended to the current year (`pkgdev commit` mangles it)
- `KEYWORDS="~amd64"` — keyword only what is actually tested here
- `metadata.xml` in every package dir: maintainer block plus
  `<remote-id type="github">owner/repo</remote-id>`
- Service-bearing apps get `acct-group/<pn>` + `acct-user/<pn>` packages
  (`ACCT_GROUP_ID=-1` / `ACCT_USER_ID=-1` + `acct-user_add_deps`), one
  commit each, before the app commit
- OpenRC and systemd files in `files/` follow `www-apps/homepage/files/`
- For OpenRC services using `supervise-daemon`, pass environment variables
  with `start_stop_daemon_args="-e NAME=value"`; `export NAME=value` does
  not propagate them to the supervised process.
- Tabs, ≤80 columns, no trailing whitespace; every fallible command gets
  `|| die "<what failed>"`
- `metadata/pkgcheck.conf` disables some checks on purpose — respect it

## The build sandbox is offline

The portage build sandbox denies network access and writes outside
`${WORKDIR}`/`${HOME}`. Everything a build needs must arrive as a distfile:

- **pnpm** is not packaged: fetch `https://registry.npmjs.org/pnpm/-/pnpm-<pv>.tgz`
  as a distfile and run it via `node "${WORKDIR}"/package/bin/pnpm.cjs`,
  with `HOME` redirected into `${WORKDIR}`. Pin `PNPM_PV` to the version
  upstream's `packageManager` field names (fall back to the `engines`
  range). Note: this machine's global npm config may point at a private
  registry mirror — pass `--registry=https://registry.npmjs.org/` and
  export `npm_config_registry` when generating dependency tarballs.
- **Go dependencies**: prefer a small `go mod vendor` tarball over a full
  module cache (https://wiki.gentoo.org/wiki/Writing_go_Ebuilds); apply
  any upstream vendor patches at build time, and remember
  `-buildmode=pie` from go-env must be overridden for `GOOS=js` builds.
- **Node dependencies**: bundle a pre-populated pnpm store; install with
  `--frozen-lockfile --offline --ignore-scripts` (skips registry-hitting
  preinstall guards and optional native addon builds).
- Dependency tarballs live in **github.com/Tapchicoma/ebuild-deps**
  (git-lfs): `go-deps/<P>-vendor.tar.xz` (top-level dir `vendor/`) and
  `npm-deps/<P>-pnpm-store.tar.xz` (top-level dir `pnpm-store/`), built
  with `--owner=0 --group=0 --numeric-owner`. Creating and uploading new
  ones needs network and the user's OK — ask first.

## Verify before handing off

From the repo root:

1. `pkgdev manifest <cat>/<pn>` after any `SRC_URI` change — never write
   hashes by hand. Distfiles not yet uploaded can be pre-seeded into
   `$(portageq envvar DISTDIR)` (portage-group writable) to verify
   locally; it will not re-hash existing entries, so delete the Manifest
   first when a distfile's bytes change.
2. `pkgcheck scan --exit error,warning,style <cat>/<pn> ...` — the exit
   code is the gate. A mistyped target also exits 0 with no output, so
   confirm the directory exists first.
3. `pkgcheck scan --net <cat>/<pn>` once per new or bumped package
   (DeadUrl check).
4. Prove the build offline: unpack the distfiles as the normal user, then
   run the build phases inside `unshare -rn` (unpacking inside the
   namespace fails on uid mapping). Never run `emerge` unless asked — it
   needs root and mutates the system.
5. `pkgcheck scan --commits` before pushing.

## Commits

- Use `pkgdev commit`, never raw `git commit`: it prefixes the subject
  with `<cat>/<pn>`, re-runs pkgcheck over the staged files, and GPG-signs
  per git config. Pass the subject via `-m`; the body follows a blank
  line (without one, pkgdev prefixes the first body line instead).
- Subject: `<cat>/<pn>: <what changed>` — "new package, add 0.8.3",
  "version bump to 1.2.3", "drop 1.2.2". One package per commit, in
  dependency order (group, user, app).
- Do not push unless explicitly asked.

