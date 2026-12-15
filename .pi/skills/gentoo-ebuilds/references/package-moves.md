# Package and slot moves

A move is a rename of an already-released package: same software, same versions, new
address (`cat/pkg`). Its power is that Portage rewrites users' installed metadata
automatically; its danger is that the entries are permanent.

## Rules that cannot be negotiated

From the DevManual's package-moves chapter:

- **Update entries are not one-shot and not stateful.** Every entry is applied again
  on every sync, and all old entries apply to fresh installs. An entry is a standing
  rewrite rule, not a note about the past.
- **Old names are reserved forever.** Once `dev-libs/foo` has been moved to
  `dev-libs/bar`, nothing else may ever be called `dev-libs/foo` — the entry would
  rewrite it again. A package may move back to a previous name, but every name it ever
  used stays reserved to it.
- **Only one-to-one moves.** Never use an update entry to merge two packages into one
  name; that can seriously break users. Merging is a removal plus a bump, with
  blockers if files collide.

If the change you want is really "two projects became one", or "this is now a
different upstream product", a move is still usually right — but plan it as move +
removal, and read the rules above first.

## Moving or renaming

1. **Make the ebuild survive the rename first.** If the category changes, every
   `${CATEGORY}` use breaks; if the name changes, so does every `${PN}`, `${P}`.
   Where the *old* literal value must stay (upstream `SRC_URI`, `HOMEPAGE`,
   `PYPI_PN`, `EGIT_REPO_URI`, a systemd unit name, an install path chosen years
   ago), replace the variable reference with verbatim text **before** the move, in a
   separate commit. This is also the moment to grep for the name inside the ebuild's
   own `${FILESDIR}` patches and `metadata.xml`.
2. **Move the files with history**: `git mv <cat>/<old> <cat>/<new>` (or between
   categories). Do not delete-and-add: `git log --follow` and GitHub's rename tracking
   are how the next maintainer learns what this package was.
3. **Add the update entry** to `profiles/updates/<quarter>Q-<year>`, one per quarter,
   e.g. `1Q-2026` (the tree's current files run `1Q-…` through `4Q-…`; add to the file
   for the current quarter, creating it if the quarter has just started):

   ```
   move old-category/old-name new-category/new-name
   ```

4. **Update every reference to the old name**, ideally in one commit so the update is
   atomic for anyone syncing mid-history:
   - dependencies in ebuilds and eclasses,
   - `optfeature` calls,
   - `has_version` / `best_version` uses in other ebuilds and eclasses,
   - **all** `profiles/` entries, including `package.mask`, `package.use.*`,
     `package.accept_keywords`, `packages`,
   - `<pkg/>` tags and `restrict` entries in `metadata.xml` files,
   - news item `Display-If-Installed` conditions,
   - open bug summaries and wiki pages (outside git — mention them in the PR/commit
     so a human can do it).
5. **Reverse dependencies need rebuilding.** A move changes the atom, so revdeps that
   were built against the old name must be rebuilt; in the tree that means revision
   bumps for them, which is another reason to move only when the benefit outweighs the
   churn.
6. Verify the whole repository, not the moved package:
   ```bash
   scripts/verify.sh --all
   ```
   pkgcheck validates update files (`BadPackageUpdate`, `RedundantPackageUpdate`,
   `MovedPackageUpdate`, `MultiMovePackageUpdate`, `OldPackageUpdate`) and will report
   atoms that no longer exist anywhere.

## Changing SLOT (a slotmove)

Same discipline, different entry. Edit `SLOT` in the ebuild and add:

```
slotmove app-text/gtkspell 0 2
```

to the current quarter's `profiles/updates` file. Then fix every reference to the old
slot: `:=`-style atoms in revdeps are fine, but explicit `cat/pkg:0` dependencies,
`profiles/` entries naming a slot, and `package.*` entries all need updating. If you
change a slot without adding the entry, pkgcheck reports `MissingSlotmove`.

Subslot changes (`SLOT="0/1.2"` → `0/1.3`) are *not* slotmoves — that is what the
subslot operator `:=` is for, and it needs no update entry.

## Moving a package that moved before

Update the earlier entries rather than appending a chain, so the file stays readable
and managers that process entries naively still get it right:

- `A → B → C` becomes two entries: `A → C` and `B → C`.
- `A → B → A` (moving back) becomes the single reverse entry `B → A`, and the original
  `A → B` entry is **removed** — otherwise a system that never saw the first move gets
  touched anyway.
- `A → B → C → A` becomes `B → A` and `C → A`.
- Slot moves get rewritten to the final package name and placed **after** the final
  package move: `A → B`, then `B: S1 → S2`.
- All package and slot move entries for one package must live in the **same** file, so
  they are processed in order.

## In a personal overlay

Portage reads `profiles/updates` from **every configured repository** (`_global_updates`
iterates `portdb.getRepositories()`), so an overlay's move entries are applied for
users who sync it — no special profile wiring needed. Still, weigh the cost:

- The name is burned permanently for anyone who keeps the overlay, and overlays rarely
  have the history the tree has.
- If nobody installed the old name yet, **do not create an update entry at all** — just
  `git mv` and update references. Entries exist to migrate installs; with none, they are
  permanent noise (and `RedundantPackageUpdate` in a repo where that check is enabled).
- If users have it installed, entry + `git mv` is the clean path; announce it in the
  commit and let them sync. As a fallback they can always do
  `emerge -C cat/old && emerge cat/new`.
- An overlay move that mirrors an upcoming tree move is worth coordinating: if the tree
  also moves the package, both repos ship entries and they must agree, or users get
  rewritten twice in different directions.

## What a move is not

- Not a version bump (no `-rN`, no version changes — the entry rewrites names only).
- Not a way to install two different upstreams under one name.
- Not a replacement for blockers: if old and new install the same files while both are
  merged, you still need `!!` handling and the usual migration care.
- Not a licence to leave the old name's `metadata.xml` behind — the directory is moved,
  including its metadata, and the new name's `<remote-id>` still has to describe the
  real project.
