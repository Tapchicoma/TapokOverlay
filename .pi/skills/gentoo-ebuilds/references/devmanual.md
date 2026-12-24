# Routing to the devmanual

The Gentoo Development Guide is the policy source. The other references here do not
repeat it: they cover tool behaviour, eclasses and overlay practice, and name devmanual
pages the way this file does. Find the task below and read the listed section before
deciding. If a reference and the devmanual disagree, the devmanual wins.

```bash
scripts/devmanual.sh general-concepts/slotting#sub-slots   # one section (subsections included)
scripts/devmanual.sh ebuild-maintenance/removal            # a whole page
scripts/devmanual.sh --toc ebuild-writing/variables        # a page's anchors
scripts/devmanual.sh --search 'REQUIRED_USE'               # when no row below fits
```

Prefer `page#section`: `variables`, `eapi`, `dependencies` and `common-mistakes` are
long. Anchors can change between snapshots; on a miss the script lists the page's
current ones. Every route is also a URL:
`https://devmanual.gentoo.org/<page>/index.html#<section>`.

If the script exits 3, `app-doc/devmanual` is missing: see "Devmanual first" in
`SKILL.md`.

## By task

| Task | Read |
|---|---|
| Add a new package | `ebuild-maintenance/new-ebuild`, `ebuild-writing/file-format`, `keywording/workflow#keywording-new-packages`; a worked example is in `quickstart` |
| Bump a version | `keywording/workflow#keywording-on-upgrades`, `general-concepts/manifest#updating-manifest-files` |
| Revision bump or edit in place | `general-concepts/ebuild-revisions` |
| Move to a newer EAPI | `ebuild-writing/eapi#upgrade-path`, then `ebuild-writing/eapi#eapi-8` or `#eapi-9` for each step crossed |
| Drop an old version | `ebuild-maintenance/removal#removing-ebuilds`, `keywording/workflow#removing-package-versions` |
| Remove a package | `ebuild-maintenance/removal#removing-a-package`, `profiles/package.mask` |
| Remove a virtual | `ebuild-maintenance/removal#removing-a-virtual-package` |
| Move or rename a package | `ebuild-maintenance/package-moves#moving-or-renaming-a-package`, `profiles/updates` |
| Move a package again | `ebuild-maintenance/package-moves#updating-prior-update-entries-when-moving-the-package-again` |
| Change SLOT | `ebuild-maintenance/package-moves#changing-ebuilds-slot`, `general-concepts/slotting` |
| Edit `KEYWORDS` with `ekeyword` | `tools-reference/ekeyword` |
| Stabilize, or drop to `~arch` | `keywording/workflow#stabilization-rules`, `keywording/maintenance` |
| Commit to the Gentoo tree | `ebuild-maintenance/git#git-commit-message-format`, `ebuild-maintenance/git#atomic-commits`, `general-concepts/copyright-policy` |
| Write or change an eclass | `eclass-writing` |
| Review an ebuild | `ebuild-writing/common-mistakes` |
| Explain a Portage QA notice | `appendices/common-problems` |

## By ebuild element

| Element | Read |
|---|---|
| Header, file naming, whitespace | `ebuild-writing/file-format` |
| Predefined variables (`P`, `PV`, `WORKDIR`, `ED`…) | `ebuild-writing/variables#predefined-read-only-variables` |
| `SRC_URI`: renames, `mirror://`, `fetch+` | `ebuild-writing/variables#src_uri`, `general-concepts/mirrors` |
| `LICENSE` | `general-concepts/licenses` |
| `KEYWORDS` | `ebuild-writing/variables#keywords`, `keywording/concepts` |
| `IUSE`, `REQUIRED_USE` | `ebuild-writing/variables#iuse`, `ebuild-writing/variables#required_use`, `general-concepts/use-flags` |
| `RESTRICT` | `ebuild-writing/variables#restrict` |
| `QA_*` | `ebuild-writing/variables#qa-control-variables` |
| `SLOT` and subslots | `general-concepts/slotting`, `general-concepts/slotting#sub-slots` |
| `DEPEND`/`BDEPEND`/`RDEPEND`/`IDEPEND` | `general-concepts/dependencies#dependency-types` |
| Atoms, version ranges, blockers | `general-concepts/dependencies#basic-dependency-syntax` |
| `:=`, `:*`, `:slot` | `general-concepts/dependencies#slot-dependencies` |
| `[flag]` USE deps | `general-concepts/dependencies#built-with-use-dependencies` |
| `\|\| ( )` and its traps | `general-concepts/dependencies#any-of-many-dependencies`, `general-concepts/dependencies#common-pitfalls` |
| Virtuals | `general-concepts/virtuals` |
| `inherit` | `ebuild-writing/using-eclasses`; for one eclass's API read the eclass itself |
| `use`, `usex`, `use_enable` | `ebuild-writing/use-conditional-code`, `function-reference/query-functions` |
| `die`, `nonfatal`, pipelines | `ebuild-writing/error-handling` |
| `ver_cut`, `ver_rs`, `ver_test` | `function-reference/version-functions` |
| `elog`, `ewarn`, `eqawarn` | `ebuild-writing/messages` |
| `metadata.xml` | `ebuild-writing/misc-files/metadata` |

## By phase and install topic

Every phase has a page, `ebuild-writing/functions/<phase>`, giving its default
implementation and a sample: `pkg_pretend`, `pkg_nofetch`, `pkg_setup`, `src_unpack`,
`src_prepare`, `src_configure`, `src_compile`, `src_test`, `src_install`,
`pkg_preinst`, `pkg_postinst`, `pkg_prerm`, `pkg_postrm`, `pkg_config`, `pkg_info`.

| Topic | Read |
|---|---|
| Patches, `eapply` | `ebuild-writing/functions/src_prepare/eapply`, `ebuild-writing/misc-files/patches` |
| Live/VCS sources | `ebuild-writing/functions/src_unpack/vcs-sources`, `ebuild-writing/file-format#snapshots-and-live-ebuilds` |
| Binary packages, RPMs | `ebuild-writing/file-format#binary-packages`, `ebuild-writing/functions/src_unpack/rpm-sources` |
| `econf` options | `ebuild-writing/functions/src_configure/configuring` |
| Autotools problems | `general-concepts/autotools` |
| No build system, ignored `CC` | `ebuild-writing/functions/src_compile/no-build-system`, `ebuild-writing/functions/src_compile/building` |
| `CFLAGS` filtering | `ebuild-writing/functions/src_compile/build-environment` |
| Tests needing network or X11 | `ebuild-writing/functions/src_test` |
| `do*`/`new*`/`*into` helpers | `function-reference/install-functions` |
| Where files belong | `general-concepts/install-destinations`, `general-concepts/filesystem` |
| Users and groups | `ebuild-writing/users-and-groups` |
| OpenRC scripts, `conf.d` | `tasks-reference/init-scripts` |
| `env.d` | `tasks-reference/environment` |
| PAM, shell completion | `tasks-reference/pam`, `tasks-reference/completion` |
| `CONFIG_PROTECT` | `general-concepts/config-protect` |
| File collisions | `general-concepts/package-collisions` |
| Sandbox violations | `general-concepts/sandbox`, `function-reference/sandbox-functions` |
| Bundled libraries | `general-concepts/bundled-deps` |
| News items | `general-concepts/news` |
