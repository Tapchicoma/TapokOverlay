# Tooling: pkgcheck, pkgdev, and the Portage toolbox

Behaviour below was checked on pkgcheck 0.10.50, pkgdev 0.2.19, Portage 3.0.83.
Re-check with `pkgcheck --version`, `pkgdev --help` before trusting an option.

## Finding the repositories you are actually working on

```bash
portageq repos_config /            # INI-ish: [repo] sections with location/masters/sync-type
portageq envvar DISTDIR            # where distfiles live (pkgdev manifest writes here)
cat "$(git rev-parse --show-toplevel)/profiles/repo_name"
cat "$(git rev-parse --show-toplevel)/metadata/layout.conf"
cat "$(git rev-parse --show-toplevel)/metadata/pkgcheck.conf" 2>/dev/null
```

Three traps in that output:

- **Your checkout is not what `emerge` sees.** `repos_config` points at the synced
  copy (e.g. `/var/portage/db/repos/<name>`). An ebuild you edit in a git checkout
  elsewhere stays invisible to `emerge`/`equery` until it lands there. Do not
  "test" a change by emerging it, and do not run the repository's sync to fix a
  "missing package" you just wrote — that overwrites nothing but wastes time.
  `pkgcheck` and `pkgdev` work fine in any checkout that has `profiles/repo_name`,
  registered or not, with or without `.git`.
- **`masters =`** decides which eclasses and packages you may use. `inherit foo`
  failing with "inherit failed: foo" almost always means the eclass lives in a
  master repo you do not list.
- **`thin-manifests = true`** (common in overlays, also `sign-manifests = false`)
  means `Manifest` holds only `DIST` lines. Editing ebuild *text* then needs no
  Manifest change at all; changing `SRC_URI` always does. Full-manifest repos
  additionally hash `EBUILD` and `MISC` files, so any ebuild edit makes the
  Manifest stale — and **pkgcheck does not report a stale Manifest**, only a
  missing distfile entry (`MissingManifest`). Run `pkgdev manifest` after touching
  `SRC_URI` in any repo, and after any ebuild edit in a full-manifest repo.

## pkgcheck

```bash
pkgcheck scan                                  # whole repo
pkgcheck scan dev-python/foo                   # one package
pkgcheck scan dev-python/foo/foo-1.2.ebuild    # one file (path form works)
pkgcheck scan --net dev-python/foo             # + URI reachability (DeadUrl)
pkgcheck scan --staged                         # what is staged right now
pkgcheck scan --commits                        # what is committed but unpushed
pkgcheck scan -R FlycheckReporter dev-python/foo   # one line per finding, with severity
pkgcheck show -k | grep -i dead                # what a keyword means, from the tool itself
pkgcheck show -c ; pkgcheck show -s ; pkgcheck show -r
```

Use `-R FlycheckReporter` when you need severities: output is
`<file>:<line>:<severity>:<Keyword>:<description>`, which is far easier to triage
than the grouped default, and it separates `error:` from `warning:`.

### Exit codes — the part everyone gets wrong

Measured on a package with findings and a clean package:

| Command | Exit code |
|---|---|
| `pkgcheck scan <pkg>` with findings | **0** |
| `pkgcheck scan --exit error <pkg>` while an error-class result exists | 1 |
| `pkgcheck scan --exit style <pkg>` / `--exit warning <pkg>` | 1 / 0 as applicable |
| `pkgcheck scan --exit MissingLicense,DeadUrl <pkg>` | 1 if any of those appear |
| `pkgcheck scan --exit warnings` | 2 — **argparse error**: `--exit` takes checksets, checks or keywords, not the word "warnings" |
| `pkgcheck scan -q <pkg>` | 0, and the findings are *hidden* |

So a gate is either non-empty output, or
`pkgcheck scan --exit error,warning,style <target>`. Do not gate on
"the command returned 0". For CI, `-C GentooCI` selects the check set Gentoo's own
CI uses (available checksets: `GentooCI`, `all`, `net`; note it *selects checks*,
it does not change the exit code).

`metadata/pkgcheck.conf` in the repository tunes this per repo, e.g. a personal
overlay with only `~amd64` keywording legitimately carries:

```ini
[DEFAULT]
checks = -UnstableOnlyCheck,-RedundantVersionCheck,-ImlateCheck
keywords = -NonsolvableDepsInDev,-NonsolvableDepsInExp
```

Clean output means "clean under this config". Do not re-enable a check the
maintainer switched off, and do not report those classes as problems.

If results look stale, pkgcheck is caching: `pkgcheck scan --cache=-pkg ...`, or
`--cache-dir /tmp/pkgcheck-cache` for a scratch run.

## pkgdev

```bash
pkgdev manifest dev-python/foo        # regenerate Manifest (fetches distfiles!)
pkgdev manifest --if-modified         # only packages with uncommitted changes
pkgdev manifest -f                    # force, e.g. after fixing a wrong hash
pkgdev commit                         # stage-aware commit with generated message
pkgdev commit -a -e                   # stage everything, then edit the message
pkgdev commit -n -s                   # dry run + pkgcheck over staged changes
pkgdev commit -b 999999 -c 999999:FIXED   # Bug:/Closes: tags (Gentoo bug or URL)
pkgdev push                           # only when the user explicitly asks
```

`pkgdev commit` is worth using instead of raw `git commit` because it:

- prefixes the subject with `${CATEGORY}/${PN}` — the format Gentoo history uses,
- runs pkgcheck over the staged files and shows the result before committing
  (`--scan`, on by default via `commit.scan = true`, `-A/--ask` confirms),
- adds `Signed-off-by:` (required by the tree's DCO; `--signoff` toggles),
- mangles the copyright year in edited ebuilds and refreshes Manifests (`--mangle`),
- appends `Bug:`/`Closes:` trailers.

Flags worth knowing: `-n/--dry-run` prints the commit without creating it — the
fastest way to see what pkgdev would include and say; `-u/--update` stages changed
files, `-a/--all` also new and deleted ones; `-M/--message-template` reuses a
message shape. `--gpg-sign` follows your git config; this machine signs with a
configured key, so check `git config commit.gpgsign` before assuming.

`pkgdev manifest` errors out when a distfile cannot be fetched. That is a feature:
it means your `SRC_URI` is wrong, the upstream moved, or the file is genuinely
missing — fix the URI rather than hand-editing the Manifest. Hand-written hashes
are always wrong; they are computed over bytes you cannot see. `-m/--mirrors` pulls
from Gentoo mirrors, and `GENTOO_MIRRORS= pkgdev manifest` forces fetching from the
original upstream location instead (relevant when a file is too new to be mirrored).

**When a hash changes for a distfile you already shipped** (upstream respawned the
same filename), the DevManual requires more than re-running the tool: diff the old
and new archives, record what changed in the commit message, bump the ebuild revision
if the difference affects the built package, and regenerate or drop every ebuild still
referencing the old checksum — otherwise those ebuilds fail with checksum mismatches.
Treat an unexplained respawn as a possible supply-chain problem, not as housekeeping.

## ebuild(1) and emerge for the parts tools cannot check

```bash
ebuild /path/to/foo-1.2.ebuild help          # the phases available by hand
ebuild /path/to/foo-1.2.ebuild digest        # Manifest update without pkgdev
ebuild /path/to/foo-1.2.ebuild clean unpack prepare compile install qmerge
sudo emerge -1 --nodeps "=cat/foo-1.2"       # build+install this version only
sudo emerge -1 --nodeps repo::cat/foo-1.2    # pin to a specific repository
sudo emerge -av --tree --backtrack=30 cat/foo  # resolver view, with USE display
emerge --info                                # arch, USE, CFLAGS, DISTDIR, repos
```

`ebuild ... compile install` can catch compile and install errors without merging.
A live `qmerge`/`emerge` is only for a real installation or resolver test; do not
use it for an isolated check. `--nodeps` skips dependency satisfaction, so a live
build tests *your ebuild*, not the repository state; drop it when you want the
resolver exercised. See [Isolated ebuild builds](#isolated-ebuild-builds) below.

### Isolated ebuild builds

Use `ebuild(1)` phases instead of `emerge`/`qmerge` for a test that must not change
the live system. Direct `ebuild` does not install `BDEPEND`; missing tools must be
provided temporarily.

1. Create scratch directories and symlink the existing distfiles. `PORTAGE_TMPDIR`
   must exist before the first invocation:

   ```bash
   tmp=$(mktemp -d)
   mkdir -p "$tmp"/{distfiles,tmp/portage,home,dep}
   ln -s "$(portageq envvar DISTDIR)"/* "$tmp/distfiles/"
   export HOME="$tmp/home" TMPDIR="$tmp/tmp"
   export PORTAGE_TMPDIR="$tmp/tmp/portage"
   export PORTAGE_DEPCACHEDIR="$tmp/dep" DISTDIR="$tmp/distfiles"
   ebuild /path/to/foo-1.2.ebuild clean unpack
   ```

   Unpack as the normal user, outside the user namespace. Do not use `qmerge`.

2. Run compile/install in a network-isolated user namespace. Portage may try to
   chown its caches to the host `portage` group; inside `unshare -rn` that GID is
   not mapped. For this scratch test, use root account names and a scratch depcache:

   ```bash
   unshare -rn env \
       HOME="$HOME" TMPDIR="$TMPDIR" \
       PORTAGE_TMPDIR="$PORTAGE_TMPDIR" \
       PORTAGE_DEPCACHEDIR="$PORTAGE_DEPCACHEDIR" DISTDIR="$DISTDIR" \
       PORTAGE_USERNAME=root PORTAGE_GRPNAME=root \
       ebuild /path/to/foo-1.2.ebuild compile install
   ```

   The `root` overrides are only for the namespace test; do not use them for a
   normal build. If the scratch build already has `temp/environment`, remove that
   file (and `die.env`) after changing the environment, or clean and unpack again.

3. If a build tool is missing, direct `ebuild` will not fix `BDEPEND`. In testing,
   a calling `PATH`, `__PORTAGE_TEST_PATH_OVERRIDE`, or `PORTAGE_BIN_PATH` override
   did not change Portage's build `PATH`. A scratch `PORTAGE_CONFIGROOT` with
   symlinks to `/etc/portage` and a copied `make.conf` containing a `PATH=...`
   override did work. Pass that config root to the same `ebuild` invocation and
   regenerate the scratch environment as described above. Keep repository and
   profile symlinks intact so Portage can find the checkout's masters.

4. For `fowners` or `pkg_postinst`, the host may lack the package's user/group.
   Use `unshare -rnm` and bind-mount scratch passwd/group files with test entries
   (UID/GID 0 inside the namespace). For postinst tests, also bind-mount a scratch
   directory over `/var/log`; never create a system account or write the host log.
   Inspect the resulting image/log with `find`/`stat`.

## Querying without breaking things

```bash
equery which cat/pkg            # which repo provides it (fast, and tells you if the tree already has it)
equery depends cat/pkg          # installed reverse deps
equery depends -a cat/pkg       # all packages: slow (tens of seconds) and noisy about broken foreign repos
equery files cat/pkg | head     # what is installed where — settles PATH/ownership questions
equery list -o                  # overlay-installed packages
qlist -I '^dev-python/foo-'     # installed versions; NOTE: qlist takes a REGEXP, not a glob
euse -i flag                    # what a USE flag means, from the profile descriptions
```

## Reverse dependencies

Run this before dropping, moving or removing anything, from the repository root:

```bash
# every textual reference: deps, blockers, optfeature, has_version, metadata, profiles
git grep --untracked -nE 'dev-python/foo($|[^A-Za-z0-9_+-]|-[0-9])' -- \
    '*.ebuild' '*.eclass' '*metadata.xml' profiles metadata/news

# resolved dependencies in this checkout, including ones an eclass generates
pquery -r "$PWD" --unfiltered --restrict-revdep dev-python/foo

# the same across every configured repository (about 30 s)
pquery --unfiltered --restrict-revdep dev-python/foo

equery depends dev-python/foo      # installed packages that need it
```

- Run the first two every time: only `git grep` sees `optfeature`, `metadata.xml` and
  `profiles/`, and only `pquery` sees dependencies that are not spelled out in the
  ebuild.
- **Never omit `--unfiltered`.** Without it `pquery` hides packages this machine does
  not accept, such as `~arch` ones, and prints nothing, which looks like "no
  dependents".
- The pattern ends in a boundary so that `dev-python/foo` does not match
  `dev-python/foo-bar`. Escape `.` and `+` in package names.
- Search all repositories when others may depend on the package. That run reads the
  *synced* copy of this overlay, not your checkout.
- Repeat for each dependent that is going too, and for its dependents.

## Finding out what a QA result means

```bash
pkgcheck show -k | grep -i '<fragment of the result name>'
pkgcheck scan -k KeywordName dev-python/foo     # run only the check that produced it
```

Then fix the cause, never the symptom: suppressing a result (editing
`metadata/pkgcheck.conf`, adding `RESTRICT`, hardcoding `QA_*`) is right only when
the check is genuinely wrong about this package — for instance `QA_PREBUILT` for a
vendor binary, which is exactly what it exists for.

## Frequently hit failures

- **`SourcingError: failed sourcing ebuild`** — bash ran and died. Line number in
  the message is the ebuild line; common causes: unset `@REQUIRED` eclass variable
  (`PYTHON_COMPAT not declared`, `EGIT_REPO_URI`), a command executed at scope
  level, unbalanced quotes. Read the parenthetical: it names the eclass and line
  that died.
- **`InvalidEapi: EAPI 'N' is not supported`** — the ebuild asks for an EAPI newer
  than this pkgcheck/Portage. Use what the repository already uses.
- **`MissingManifest: distfile missing from Manifest`** — `pkgdev manifest <cat>/<pn>`.
- **`DeadUrl` / `StaticSrcUri`** — URI unreachable, or `${PV}`/`${P}` missing so the
  URL will break on the next bump.
- **`UnknownUseFlags`** (error) — a non-profile USE flag is not described in
  `metadata.xml`. Add the `<use>` entry; do not drop the flag if it is in use.
- **`NonexistentDeps` / `NonsolvableDepsInStable`** — the atom does not match any
  ebuild for that keyword. Wrong name, wrong category, or the dependency exists
  only in a repo that is not a master of yours.
- **`NonexistentBlocker`** — `!!cat/pkg` where nothing by that name ever existed;
  blockers are for real, previously-released package names.
- **`MissingPythonEclass`** — depends on `dev-lang/python:3.x` without
  `python-r1`/`python-single-r1`; the package needs the Python eclasses instead.
- **`MissingTestRestrict`** — `IUSE` contains `test` but the ebuild lacks
  `RESTRICT="!test? ( test )"`.
- **pkgdev refuses to work: "not in a git repository" / "unable to detect repo"** —
  run it from inside the checkout, and make sure `profiles/repo_name` exists.
- **`Permission denied` writing DISTDIR** — the distfile cache belongs to portage's
  group; run `pkgdev manifest` as a user in that group rather than chmod'ing the
  cache or fetching into a temp dir and copying.
