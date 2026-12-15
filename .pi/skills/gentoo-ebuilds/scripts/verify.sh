#!/usr/bin/env bash
#
# verify.sh — turn pkgcheck output into a real pass/fail gate.
#
# The reason this exists: plain `pkgcheck scan` exits 0 even when it printed
# findings, so "the command succeeded" never means "the ebuild is clean". The
# gate is `pkgcheck scan --exit error,warning,style` (severity names, lowercase;
# `--exit warnings` is not a thing and errors out).
#
# Output comes from -R FlycheckReporter, one line per finding as
# `file:line:severity:Keyword:message`, so severities are machine-checkable:
# error/warning/style block, info-level hints (e.g. PythonCompatUpdate) are
# printed as advisory and do not fail the run. Unparseable output fails.
#
# Usage: verify.sh [options] [target ...]
#   target       cat/pkg, cat/pkg-1.2.3, an atom, or an ebuild path.
#                With no targets, infer them from `git status`; if that yields
#                nothing, scan the whole repo.
#   --net        also run network checks (DeadUrl catches unreachable
#                HOMEPAGE/SRC_URI — the most embarrassing class of bug)
#   --manifest   regenerate Manifests for the targets with `pkgdev manifest`
#                first (fetches distfiles; this is how hashes get created)
#   --staged     scan staged changes instead of targets
#   --commits    scan unpushed commits instead of targets
#   --all        scan the whole repository
#
# Exit status: 0 clean, 1 findings, 2 environment/usage problem.

set -uo pipefail

NET=0 MANIFEST=0 MODE="" TARGETS=()
for a in "$@"; do
  case "$a" in
    --net) NET=1 ;;
    --manifest) MANIFEST=1 ;;
    --staged) MODE=staged ;;
    --commits) MODE=commits ;;
    --all) MODE=all ;;
    -h|--help) sed -n '3,23p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "verify.sh: unknown option: $a" >&2; exit 2 ;;
    *) TARGETS+=("$a") ;;
  esac
done

command -v pkgcheck >/dev/null 2>&1 || {
  echo "verify.sh: pkgcheck not installed (app-portage/pkgcheck)" >&2; exit 2; }

# --- repository root -------------------------------------------------------
# find_repo_root (in _common.sh) prefers profiles/repo_name over git, so a
# nested overlay checkout is not mistaken for its enclosing repository.
# shellcheck source=_common.sh
. "$(dirname "$0")/_common.sh"
root=$(find_repo_root || true)
[ -n "$root" ] || {
  echo "verify.sh: not inside an ebuild repository (no profiles/repo_name above $PWD)" >&2; exit 2; }
cd "$root" || exit 2
repo_name=$(cat profiles/repo_name 2>/dev/null || echo '?')

# --- targets ---------------------------------------------------------------
# A target is anything pkgcheck accepts, but for nicer messages resolve ebuild
# paths and =cat/pkg-1.2.3 forms to their package directory.
resolve() {
  local t=${1#./}; t=${t%/}
  if [ -f "$t" ]; then dirname "$t"; return; fi
  if [ -d "$t" ]; then echo "$t"; return; fi
  # Atoms: [=][repo::]cat/pkg[-PV][::slot][[use]] -> the cat/pkg directory.
  # Package names contain dashes, so trim version components from the right
  # until a real directory matches: smart-open-7.1.0 -> smart-open.
  local p=${1##*::}; p=${p##'='}; p=${p##'~'}; p=${p%%'*'}
  p=${p%%::*}; p=${p%%[*}; p=${p%%[<>]*}
  case "$p" in */?*) ;; *) return 1 ;; esac
  local cat=${p%%/*}
  local name=${p#"$cat"/}
  while [ -n "$name" ] && [ ! -d "$cat/$name" ]; do
    case "$name" in *-*) name=${name%-*} ;; *) return 1 ;; esac
  done
  [ -d "$cat/$name" ] && echo "$cat/$name"
}

if [ -z "$MODE" ] && [ ${#TARGETS[@]} -eq 0 ]; then
  if git rev-parse --git-dir >/dev/null 2>&1; then
    echo ">>> inferring targets from git status" >&2
    # Only paths inside the ebuild repository: the git tree may be wider.
    mapfile -t changed < <(git status --porcelain -- . | sed -E 's/^.{1,3}//; s/^"(.*)"$/\1/; s/ -> .*$//')
    for p in "${changed[@]}"; do
      p=${p%/}
      [ -n "$p" ] || continue
      case "$p" in
        *.ebuild|*.eclass) TARGETS+=("$(dirname "$p")") ;;
        *)
          d=$p
          while [ "$d" != "." ] && [ -d "$d" ]; do
            case "$d" in
              metadata/*|profiles/*|.*) break ;;
            esac
            if [ -n "$(find "$d" -maxdepth 1 -name '*.ebuild' -print -quit 2>/dev/null)" ]; then
              TARGETS+=("$d"); break
            fi
            d=$(dirname "$d")
          done
          ;;
      esac
    done
    [ ${#TARGETS[@]} -eq 0 ] && MODE=all
  else
    MODE=all
  fi
fi

NORM=()
if [ -z "$MODE" ]; then
  for t in "${TARGETS[@]}"; do
    c=$(resolve "$t")
    if [ -n "$c" ]; then NORM+=("$c"); else NORM+=("$t"); fi
  done
fi

# --- optional Manifest regeneration ---------------------------------------
note=""
if [ "$MANIFEST" -eq 1 ]; then
  if command -v pkgdev >/dev/null 2>&1; then
    echo ">>> pkgdev manifest ${NORM[*]}"
    if [ ${#NORM[@]} -gt 0 ]; then
      pkgdev manifest "${NORM[@]}" || note="pkgdev manifest failed — distfile URLs may be wrong"
    else
      pkgdev manifest || note="pkgdev manifest failed"
    fi
  else
    note="pkgdev is not installed; update digests by hand with 'ebuild <file> digest'"
    echo "verify.sh: $note" >&2
  fi
fi

# --- scan ------------------------------------------------------------------
# Fail on any finding of these severities. Verified on pkgcheck 0.10.50:
# severity names are lowercase, repeatable, and comma-separable.
args=(scan --exit error,warning,style)
[ "$NET" -eq 1 ] && args+=(--net)
case "$MODE" in
  staged)  args+=(--staged) ;;
  commits) args+=(--commits) ;;
  all)     ;;
  *)       args+=("${NORM[@]}") ;;
esac

# FlycheckReporter, not the grouped default: every line carries its severity, so
# error/warning/style can be gated on while info-level hints are reported without
# failing the run.
echo ">>> pkgcheck ${args[*]} -R FlycheckReporter    (repo: $repo_name)"
out=$(pkgcheck "${args[@]}" -R FlycheckReporter 2>&1)
rc=$?
blocking=$(printf '%s\n' "$out" | grep -E ':(error|warning|style):' || true)
advisory=$(printf '%s\n' "$out" | grep -E ':info:' || true)
[ -n "$out" ] && printf '%s\n' "$out"
if [ -n "$advisory" ]; then
  echo
  echo "Advisory (info-level, does not fail the run):"
  printf '%s\n' "$advisory" | sed 's/^/    /'
fi

first=${NORM[0]:-<cat>/<pn>}
# Highest version in the first target directory, for a copy-pasteable emerge line.
pv=""
if [ -n "${NORM[0]:-}" ] && [ -d "${NORM[0]}" ]; then
  pv=$(find "${NORM[0]}" -maxdepth 1 -name '*.ebuild' -printf '%f\n' 2>/dev/null |
       sed "s/^$(basename "${NORM[0]}")-//; s/\.ebuild$//" | sort -V | tail -1)
fi
echo
if [ "$rc" -eq 0 ] && [ -z "$blocking" ]; then
  echo "PASS — no errors, warnings or style findings for: ${NORM[*]:-whole repo}"
  echo "pkgcheck cannot prove the package compiles; to actually merge it:"
  if [ -n "$pv" ]; then
    echo "    sudo emerge -1 --nodeps \"=$repo_name::$first-$pv\""
  else
    echo "    sudo emerge -1 --nodeps $repo_name/$first"
  fi
  [ -n "$note" ] && echo "NOTE: $note"
  exit 0
fi

if [ -z "$blocking" ]; then
  # Output we could not classify as a finding never means "pass".
  echo "FAIL — pkgcheck produced unrecognised output; read it above in full."
  exit 1
fi
echo "FAIL — $(printf '%s\n' "$blocking" | grep -c .) blocking finding(s); pkgcheck exit $rc."
echo "Findings are labelled by check name:"
echo "    MissingManifest  -> pkgdev manifest $first"
echo "    DeadUrl          -> wrong SRC_URI/HOMEPAGE (or the upstream moved)"
echo "    EbuildOld*Copyright / *Copyright -> extend the header year range"
echo "    NonsolvableDeps* -> a dependency cannot be satisfied for that keyword/profile;"
echo "                        read the 'solutions:' list, then fix the dep or the KEYWORDS"
[ -n "$note" ] && echo "NOTE: $note"
exit 1
