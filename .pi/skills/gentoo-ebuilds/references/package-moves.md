# Package and slot moves

Read `ebuild-maintenance/package-moves` in full before starting. It is short, and the
entries it describes are permanent. The entry format and file naming (`1Q-2026`) are in
`profiles/updates`. This file adds only what those pages leave out.

If the package has been moved before, the earlier entries must be **rewritten**, not
appended to: `ebuild-maintenance/package-moves#updating-prior-update-entries-when-moving-the-package-again`.

## While doing it

- Values that must keep the old name are easy to miss: `SRC_URI`, `HOMEPAGE`,
  `PYPI_PN`, `EGIT_REPO_URI`, systemd unit names, install paths, and `S`. Replace the
  variable with literal text in a separate commit *before* the move.
- Find the references to update with the commands in `tooling.md`, "Reverse
  dependencies", using the old name.
- Reverse dependencies changed only because of the move do not need a revision bump
  (`general-concepts/ebuild-revisions`).
- A subslot change (`0/1.2` to `0/1.3`) is not a slot move and needs no entry.
- Finish with a whole-repository scan (`pkgcheck scan --exit error,warning,style`, no
  target), since breakage appears in other packages.

| Result | Cause |
|---|---|
| `BadPackageUpdate` | malformed entry |
| `MissingSlotmove` | `SLOT` changed without an entry |
| `MultiMovePackageUpdate` | a chain of moves that should have been rewritten |
| `MovedPackageUpdate` | entry for a package that has already moved |
| `OldPackageUpdate` | entry for a package since removed |
| `RedundantPackageUpdate` | source and target are the same |

## In a personal overlay

Portage applies `profiles/updates` from every configured repository, so overlay entries
work without extra wiring. Weigh the cost first:

- **If nobody has installed the old name, do not create an entry.** `git mv` and
  updating the references is enough; an entry only exists to migrate installs.
- If someone has, use the entry plus `git mv` and mention it in the commit message.
- If the tree is moving the same package, the two entries must agree, or users get
  rewritten twice in different directions.
