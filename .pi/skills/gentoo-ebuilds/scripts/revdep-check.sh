#!/usr/bin/env bash
#
# revdep-check.sh — what breaks if you delete, move or drop this package?
#
# Removal is the operation that quietly corrupts a repository: a dependency in
# another package, a profile entry or another package's metadata.xml keeps
# pointing at a name that no longer exists, and the resolver failure surfaces
# on someone else's machine weeks later. Search before deleting.
#
# Usage: revdep-check.sh <cat>/<pn> [options]
#   --repos <p[,p...]>   repositories to search (default: every repo from
#                        `portageq repos_config /` plus the current repo)
#   --no-system          skip installed reverse deps (equery/qlist)
#   --pattern <regex>    extra search, e.g. bare package name for news items,
#                        optfeature lines, has_version calls, docs
#
# Exit status: 0 = no external references found, 1 = references found,
#              2 = bad usage/environment.

set -uo pipefail

case "${1:-}" in -h|--help) sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; esac
PKG=${1:-}
shift || true
[ -n "$PKG" ] || { sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
case "$PKG" in */*) ;; *) echo "revdep-check.sh: expected cat/pkg, got '$PKG' (e.g. dev-python/smart-open)" >&2; exit 2 ;; esac

REPOS_OPT="" SYSTEM=1 EXTRA=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repos) REPOS_OPT=${2:-}; shift 2 ;;
    --no-system) SYSTEM=0; shift ;;
    --pattern) EXTRA=${2:-}; shift 2 ;;
    -h|--help) sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "revdep-check.sh: unknown option '$1'" >&2; exit 2 ;;
  esac
done

# Atom -> cat/pkg. Handles =cat/pkg-1.2.3, cat/pkg:slot, dev-python/foo[bar].
atom=${PKG##*'>='}; atom=${atom##'~'}; atom=${atom##'='}
atom=${atom%%[\[::<]*}
cat_dir=${atom%%/*}; pn=${atom##*/}
case "$atom" in
  */?*) ;;
  *) echo "revdep-check.sh: cannot parse category/package from '$PKG'" >&2; exit 2 ;;
esac

# --- repositories ----------------------------------------------------------
repos=()
if [ -n "$REPOS_OPT" ]; then
  IFS=',' read -r -a repos <<< "$REPOS_OPT"
else
  # shellcheck source=_common.sh
  . "$(dirname "$0")/_common.sh"
  local_repo=$(find_repo_root || true)
  [ -n "$local_repo" ] && repos+=("$local_repo")
  while IFS= read -r l; do
    p=${l#*= }; p=${p// /}
    [ -n "$p" ] && [ -d "$p" ] && repos+=("$p")
  done < <(portageq repos_config / 2>/dev/null | sed -n 's/^location[[:space:]]*=[[:space:]]*//p')
fi
# dedupe, keep order
seen=$'\n'; uniq_repos=()
for r in "${repos[@]}"; do
  case "$seen" in *$'\n'"$r"$'\n'*) continue ;; esac
  seen+="$r"$'\n'; uniq_repos+=("$r")
done
[ ${#uniq_repos[@]} -gt 0 ] || { echo "revdep-check.sh: no repositories found to search (pass --repos)" >&2; exit 2; }

work_rn=$(cat "${uniq_repos[0]}/profiles/repo_name" 2>/dev/null || basename "${uniq_repos[0]}")
hits=0
selfhits=0
comments=0
shown=0
MAXSHOWN=40

# Search ebuilds/eclasses (dependency atoms), profiles (masks, package.* files,
# updates) and metadata.xml (<pkg> tags, restrict entries). Portage's generated
# metadata/md5-cache is excluded: it mirrors the ebuilds and would only echo them.
# The atom is matched as a regex with boundaries, so dev-python/foo does not hit
# dev-python/foo-bar (but still hits =dev-python/foo-1.2 and dev-python/foo:=).
# Generated indexes (pkg_desc_index, Manifest) only echo ebuild metadata.
atom_re=$(printf '%s' "$atom" | sed 's/[].[^$*+?()|{}\\/]/\\&/g')
atom_re="(^|[^A-Za-z0-9_+.-])${atom_re}(\$|[^A-Za-z0-9_+-]|-[0-9])"
scan_repo() { # scan_repo <path> <pattern> [grep flags...]
  local path=$1 pat=$2; shift 2
  [ -d "$path" ] || return 0
  grep -RnEI --exclude-dir=md5-cache --exclude-dir=.git \
    --exclude=pkg_desc_index --exclude=Manifest "$@" -- "$pat" "$path" 2>/dev/null
}

for r in "${uniq_repos[@]}"; do
  rn=$(cat "$r/profiles/repo_name" 2>/dev/null || basename "$r")
  # An installed copy of the repository being edited (same repo_name, other
  # path) would only echo the same hits twice; the working tree is authoritative.
  if [ "$r" != "${uniq_repos[0]}" ] && [ "$rn" = "$work_rn" ]; then
    echo "  (skipping $r: installed copy of $work_rn)"; continue
  fi
  [ "$r" = "${uniq_repos[0]}" ] && rn="$rn@work"
  found_here=""
  for f in \
    "$(scan_repo "$r" "$atom_re" --include='*.ebuild' --include='*.eclass')" \
    "$(scan_repo "$r" "$atom_re" --include='metadata.xml')" \
    "$(scan_repo "$r/profiles" "$atom_re")" \
    "$(scan_repo "$r/metadata" "$atom_re")" \
    ${EXTRA:+$(scan_repo "$r" "$EXTRA" --include='*.ebuild' --include='*.eclass' --include='*.xml')}
  do
    [ -n "$f" ] || continue
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      file=${line%%:*}
      case "$file" in "$r/"*) : ;; *) file=$r/$file ;; esac
      case "$file" in */metadata/md5-cache/*|*/.git/*) continue ;; esac
      lineno=${line#*:}; lineno=${lineno%%:*}
      body=${line#*:*:}
      body=${body//$'\t'/ }
      # A mention in a comment is not a dependency; count it, do not block on it.
      if [[ "$body" =~ ^[[:space:]]*# ]]; then comments=$((comments+1)); continue; fi
      if [ "$file" = "$r/$cat_dir/$pn/metadata.xml" ] || [[ "$file" == "$r/$cat_dir/$pn/$pn-"*.ebuild ]]; then
        selfhits=$((selfhits+1))
        echo "  self      ${file#"$r/"}:$lineno | ${body:0:120}"
      else
        key="$file:${line#*:}"
        case $'\n'"$found_here" in *$'\n'"$key"$'\n'*) continue ;; esac
        hits=$((hits+1))
        found_here+="$key"$'\n'
        if [ "$shown" -lt "$MAXSHOWN" ]; then
          echo "  [$rn] ${file#"$r/"}:$lineno | ${body:0:120}"
          shown=$((shown+1))
        fi
      fi
    done <<< "$f"
  done
done
[ "$hits" -gt "$MAXSHOWN" ] && echo "  ... $((hits-MAXSHOWN)) more hits (re-run with the repo narrowed by --repos)"

# --- installed reverse dependencies ---------------------------------------
if [ "$SYSTEM" -eq 1 ] && command -v equery >/dev/null 2>&1; then
  echo
  echo "=== installed packages depending on $atom (timeout 180s) ==="
  inst=$(timeout 180 equery depends "$atom" 2>/dev/null | grep -vE '^$|^Usage:|^ *options|^ *-h,|--' || true)
  if [ -n "$inst" ]; then
    printf '%s\n' "$inst" | sed 's/^/  /'
    echo "  -> installed dependents exist: removal needs an upgrade path, not just deletion"
  else
    echo "  none installed (or equery could not answer; try: equery depends $atom)"
  fi
fi

echo
echo "=== verdict ==="
[ "$comments" -gt 0 ] && echo "(ignored $comments comment-only mention(s); grep for them if you want docs updated too)"
if [ "$hits" -eq 0 ]; then
  echo "CLEAN — nothing outside $atom itself references it."
  echo "Before deleting anyway, confirm: is a stable (non-~arch) ebuild being removed, would"
  echo "~arch users be downgraded, and does the main tree still provide a newer version?"
  exit 0
fi
echo "REFERENCES FOUND: $hits external, $selfhits inside the package itself."
echo "Do not delete until each one is updated or the dependent package goes too"
echo "(follow the chain: dependents of dependents). See references/removal.md."
exit 1
