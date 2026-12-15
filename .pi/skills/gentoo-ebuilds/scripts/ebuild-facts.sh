#!/usr/bin/env bash
#
# ebuild-facts.sh — ask upstream what it actually ships, instead of recalling.
#
# Guessing a version, a tarball URL or a license is the failure mode that makes
# an ebuild useless to every user, and no linter catches it. This prints the
# facts PyPI / GitHub / Repology and the local repositories agree on.
#
# Usage: ebuild-facts.sh <target> [options]
#   target       PyPI project name | owner/repo (GitHub) | cat/pkg (local lookup)
#   --versions N  also list the N most recent versions (default 5)
#   --no-net      skip PyPI/GitHub/Repology lookups
#
# Exit status: 0 if anything was found, 1 if every lookup came up empty.

set -uo pipefail

case "${1:-}" in -h|--help) sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; esac
TARGET=${1:-}
shift || true
[ -n "$TARGET" ] || { sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
NV=5; NONET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --versions) NV=${2:-5}; shift 2 ;;
    --no-net) NONET=1; shift ;;
    -h|--help) sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "ebuild-facts.sh: unknown option '$1'" >&2; exit 2 ;;
  esac
done

have() { command -v "$1" >/dev/null 2>&1; }
get() { # get URL -> body, or nothing on failure
  curl -sSL --max-time 25 -H 'User-Agent: ebuild-facts (gentoo-ebuilds skill)' "$1" 2>/dev/null || true
}
found=0

# --- what the local repositories already have ------------------------------
pn=$TARGET; pn=${pn##*/}
repos=()
# shellcheck source=_common.sh
. "$(dirname "$0")/_common.sh"
lr=$(find_repo_root || true); [ -n "$lr" ] && repos+=("$lr")
while IFS= read -r l; do p=${l#*= }; p=${p// /}; [ -n "$p" ] && [ -d "$p" ] && repos+=("$p"); done \
  < <(portageq repos_config / 2>/dev/null | sed -n 's/^location[[:space:]]*=[[:space:]]*//p')

echo "=== local repositories ==="
lhit=0
for r in "${repos[@]}"; do
  rn=$(cat "$r/profiles/repo_name" 2>/dev/null || basename "$r")
  case "$TARGET" in
    */*) dirs=("$r/${TARGET}") ;;
    *)   dirs=("$r"/*/"$pn") ;;
  esac
  for d in "${dirs[@]}"; do
    [ -d "$d" ] || continue
    [ -f "$d/profiles/repo_name" ] && continue
    vs=$(find "$d" -maxdepth 1 -name '*.ebuild' -printf '%f\n' 2>/dev/null | sed "s/^${pn}-//; s/\.ebuild$//" | sort -V | tr '\n' ' ')
    [ -n "${vs// /}" ] || continue
    printf '  %-16s %s/%-24s versions: %s\n' "$rn" "$(basename "$(dirname "$d")")" "$pn" "$vs"
    lhit=1; found=1
  done
done
[ "$lhit" -eq 1 ] || echo "  not packaged in any local repository"

if have qlist; then
  echo
  echo "=== installed on this system ==="
  # qlist takes a regex, not a glob: "*/foo" is a syntax error.
  esc=$(printf '%s' "$pn" | sed 's/[].[^$*+?()|{}\\/]/\\&/g')
  case "$TARGET" in */*) pat="^${TARGET%%/*}/$esc-" ;; *) pat="/$esc-" ;; esac
  out=$(qlist -I "$pat" 2>/dev/null | tr '\n' ' ' || true)
  if [ -n "${out// /}" ]; then echo "  $out"; else echo "  none"; fi
fi

[ "$NONET" -eq 1 ] && exit 0

# owner/repo on GitHub, or a local cat/pkg whose project name we look up.
github="" pypi="" pypi_note=""
case "$TARGET" in
  */*)
    if [ "$lhit" -eq 1 ]; then
      pypi="$pn"
      [ "${TARGET%%/*}" = dev-python ] ||
        pypi_note="target is ${TARGET}; a PyPI project named '$pn' may be unrelated software"
    else
      github="$TARGET"
    fi
    ;;
  *) pypi="$TARGET" ;;
esac

# --- PyPI ------------------------------------------------------------------
if [ -n "$pypi" ]; then
  perr=$(mktemp)
  body=$(get "https://pypi.org/pypi/$pypi/json")
  if [ -n "$body" ]; then
    echo
    echo "=== PyPI: $pypi ==="
    [ -n "$pypi_note" ] && printf '  note: %s\n' "$pypi_note"
    out=$(printf '%s' "$body" | NV="$NV" python3 -c '
import json,os,sys,re
d=json.load(sys.stdin)
if "info" not in d:
    print("no project with that name: %s" % (d.get("message") or "response has no 'info'"))
    sys.exit(3)
i=d["info"]; nv=int(os.environ["NV"])
print("latest version :", i["version"])
lic=i.get("license") or ""
expr=i.get("license_expression") or ""
known=lic.strip() not in ("","UNKNOWN","None")
print("license        :", expr or (lic if known else "(unspecified - read the LICENSE file inside the sdist)"))
for k,v in (i.get("project_urls") or {}).items():
    print("url[%-14s]: %s" % (k[:14], v))
print("home page      :", i.get("home_page") or "(unset in metadata)")
rd=i.get("requires_dist") or []
print("requires_dist  : %d entries" % len(rd))
for r in rd[:40]: print("   -", r)
def vsort(vs):
    try:
        import functools
        from portage.versions import vercmp
        return sorted(vs, key=functools.cmp_to_key(vercmp), reverse=True)
    except Exception:
        def k(v):
            return [(0,int(p)) if p.isdigit() else (1,p)
                    for p in re.findall(r"\d+|[A-Za-z]+", v)]
        return sorted(vs, key=k, reverse=True)
rel=vsort(list(d.get("releases") or []))[:nv]
print("recent versions:", ", ".join(rel) or "(none listed)")
files=d.get("urls") or []
sd=[f for f in files if f["packagetype"]=="sdist"]
for f in sd:
    print("sdist file :", f["filename"])
    print("        sha256", f["digests"]["sha256"])
    print("        ", f["url"])
if not sd:
    print("sdist file : NONE for this release - wheels only (%d files)." % len(files))
    print("             upstream ships no source archive; check the VCS tag instead.")
elif len(files) > len(sd):
    print("other files: %d wheels/eggs (Gentoo builds from the sdist above)" % (len(files)-len(sd)))
    print("             the sdist name above is what SRC_URI/Manifest must resolve to.")
' 2>"$perr"); rc=$?
    if [ "$rc" -eq 0 ]; then
      printf '%s\n' "$out" | sed 's/^/  /'
      found=1
    elif [ "$rc" -eq 3 ]; then
      printf '  %s\n' "${out#no project with that name: }"
      echo "  (the exact project name matters: https://pypi.org/project/<name>/)"
    else
      echo "=== PyPI: $pypi — answer was not usable JSON ==="
      sed 's/^/  python: /' "$perr" | head -2
      printf '%s' "$body" | head -c 160 | tr -d '\n' | sed 's/^/  body: /'; echo
    fi
    rm -f "$perr"
  else
    echo
    echo "=== PyPI: $pypi — no answer (name not on PyPI, or no network) ==="
  fi
fi

# --- GitHub ----------------------------------------------------------------
if [ -n "$github" ]; then
  echo
  echo "=== GitHub: $github ==="
  rel=$(get "https://api.github.com/repos/$github/releases/latest")
  tag=$(printf '%s' "$rel" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("tag_name") or "")
except Exception: print("")' 2>/dev/null)
  if [ -n "$tag" ]; then
    printf '  latest release   : %s\n' "$tag"
  else
    tag=$(get "https://api.github.com/repos/$github/tags?per_page=${NV}" \
      | python3 -c 'import json,sys
try:
    for t in json.load(sys.stdin): print(t["name"])
except Exception: pass' 2>/dev/null)
    if [ -n "$tag" ]; then
      printf '  recent tags      : %s\n' "$(echo "$tag" | tr '\n' ' ')"
      tag=$(echo "$tag" | head -1)
    fi
  fi
  if [ -n "$tag" ]; then
    found=1
    printf '  archive URL      : https://github.com/%s/archive/refs/tags/%s.tar.gz\n' "$github" "$tag"
    printf '  in an ebuild     : SRC_URI="https://github.com/%s/archive/refs/tags/%s.tar.gz -> ${P}.tar.gz"\n' "$github" "$tag"
    printf '  check top dir    : tar tzf <tarball> | head -1   (drives S=)\n'
  else
    echo "  (no release/tag found; check the repository path)"
  fi
fi

# --- Repology --------------------------------------------------------------
# Singular endpoint: a flat list. Matched by name, so unrelated projects with the
# same name show up — confirm the summary before trusting any row.
body=$(get "https://repology.org/api/v1/project/$pn")
if [ -n "$body" ] && [ "${#body}" -gt 40 ]; then
  echo
  echo "=== Repology: packages named '$pn' elsewhere (same name != same project) ==="
  printf '%s' "$body" | python3 -c '
import json,sys
try: d=json.load(sys.stdin)
except Exception: raise SystemExit(0)
if not isinstance(d, list): raise SystemExit(0)
for e in d:
    lic = ",".join(e.get("licenses") or []) or "-"
    print("  %-20s %-24s %-14s %-9s %s" % (
        e.get("repo") or "?", e.get("visiblename") or "?",
        e.get("version") or "?", e.get("status") or "?", lic[:28]))
' 2>/dev/null | head -20
  found=1
fi

echo
if [ "$found" -eq 1 ]; then
  echo "Next: read the dependency and license truth from inside the tarball"
  echo "(pyproject.toml / meson.build / configure.ac / LICENSE), not from this summary."
  exit 0
fi
echo "Nothing found for '$TARGET'. Try the exact PyPI project name, owner/repo, or cat/pkg."
exit 1
