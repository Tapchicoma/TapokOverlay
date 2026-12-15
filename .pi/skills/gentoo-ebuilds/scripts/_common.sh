#!/usr/bin/env bash
# _common.sh — shared helpers, sourced by the other scripts (not run directly).

# find_repo_root: print the ebuild repository root containing $PWD.
# profiles/repo_name wins over git: an overlay checkout can sit inside an
# unrelated git repository, and `git rev-parse --show-toplevel` would then
# name the wrong tree. Falls back to git, then fails.
find_repo_root() {
  local d=$PWD
  while [ -d "$d" ] && [ "$d" != "/" ]; do
    [ -f "$d/profiles/repo_name" ] && { printf '%s\n' "$d"; return 0; }
    d=$(dirname "$d")
  done
  git rev-parse --show-toplevel 2>/dev/null
}
