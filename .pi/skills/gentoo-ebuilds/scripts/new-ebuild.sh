#!/usr/bin/env bash
#
# new-ebuild.sh — scaffold a package directory with a header that is right.
#
# Getting the two-line copyright header wrong (wording, year, "Gentoo Authors")
# is a guaranteed pkgcheck finding and a pure review nit, so let the script do
# it. Everything upstream-specific stays a TODO, because a guessed SRC_URI or
# dependency is worse than a visible hole.
#
# Usage: new-ebuild.sh <cat>/<pn> <version> [options]
#   --template T   plain|python|cmake|meson|autotools|bin|live  (default plain)
#   --eapi N       default: the EAPI most used in this repository, else 8
#   --force        overwrite an existing ebuild
#
# Creates <cat>/<pn>/<pn>-<version>.ebuild and, if absent, <cat>/<pn>/metadata.xml.

set -uo pipefail

case "${1:-}" in -h|--help) sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; esac
TARGET=${1:-}; shift || true
VER=${1:-}; shift || true
[ -n "$TARGET" ] && [ -n "$VER" ] || { sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
case "$TARGET" in */?*) ;; *) echo "new-ebuild.sh: expected cat/pkg, got '$TARGET'" >&2; exit 2 ;; esac

TPL=plain; EAPI=""; FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --template) TPL=${2:-plain}; shift 2 ;;
    --eapi) EAPI=${2:-}; shift 2 ;;
    --force) FORCE=1; shift ;;
    *) echo "new-ebuild.sh: unknown option '$1'" >&2; exit 2 ;;
  esac
done
case "$TPL" in plain|python|cmake|meson|autotools|bin|live) ;; *)
  echo "new-ebuild.sh: unknown template '$TPL' (plain|python|cmake|meson|autotools|bin|live)" >&2; exit 2 ;;
esac

# shellcheck source=_common.sh
. "$(dirname "$0")/_common.sh"
root=$(find_repo_root || true)
[ -n "$root" ] || { echo "new-ebuild.sh: run this inside an ebuild repository" >&2; exit 2; }
cd "$root" || exit 2

cat_dir=${TARGET%%/*}; pn=${TARGET##*/}
dir="$cat_dir/$pn"; ebuild="$dir/$pn-$VER.ebuild"

# --- header: copy the repository's own wording, year included --------------
header=""
for h in "$root/header.txt" /var/portage/db/repos/gentoo/header.txt /usr/portage/header.txt; do
  [ -f "$h" ] && { header=$(head -2 "$h"); break; }
done
[ -n "$header" ] || header="# Copyright $(date +%Y) Gentoo Authors
# Distributed under the terms of the GNU General Public License v2"

# --- EAPI: follow the repository, do not invent a new convention ----------
if [ -z "$EAPI" ]; then
  # Most common EAPI in the repo; ties broken towards the newer one.
  EAPI=$(grep -rhoE '^EAPI=[0-9]+' --include='*.ebuild' . 2>/dev/null | cut -d= -f2 |
         sort -n | uniq -c | sort -k1,1nr -k2,2nr | head -1 | awk '{print $2}')
  case "$EAPI" in ''|*[!0-9]*) EAPI=8 ;; esac
fi

[ -e "$ebuild" ] && [ "$FORCE" -eq 0 ] && { echo "new-ebuild.sh: $ebuild exists (use --force)" >&2; exit 2; }
mkdir -p "$dir"

email=$(git config user.email 2>/dev/null || echo "you@example.com")
name=$(git config user.name 2>/dev/null || echo "Your Name")

printf '%s\n\nEAPI=%s\n' "$header" "$EAPI" > "$ebuild"
body() { cat >> "$ebuild"; }

tail_common() {
  body <<'BODY'

LICENSE="TODO"
SLOT="0"
KEYWORDS="~amd64"
BODY
}

case "$TPL" in
  python)
    body <<'BODY'
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools

inherit distutils-r1

# Add python_single_target / USE deps for optional features as needed.
DESCRIPTION="TODO one line, more than 10 characters"
HOMEPAGE="TODO https://pypi.org/project/NAME/"
SRC_URI="TODO   # PyPI tarball, or 'inherit pypi' + PYPI_PN (references/templates.md)"

LICENSE="TODO read the LICENSE inside the sdist, SPDX id"
SLOT="0"
KEYWORDS="~amd64"

# Copy the real requirements from pyproject.toml [project.dependencies];
# drop ones Portage satisfies another way, and keep [tool.extras] optional.
RDEPEND="
	dev-python/TODO[${PYTHON_USEDEP}]
"
BDEPEND="
	dev-python/setuptools[${PYTHON_USEDEP}]
"
BODY
    ;;
  cmake)
    body <<'BODY'
inherit cmake

DESCRIPTION="TODO one line, more than 10 characters"
HOMEPAGE="TODO"
SRC_URI="TODO"

LICENSE="TODO"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="TODO"
RDEPEND="${DEPEND}"

src_configure() {
	local mycmakeargs=(
		# -DWITH_QT=$(usex qt)     # one per optional feature
	)
	cmake_src_configure
}
BODY
    ;;
  meson)
    body <<'BODY'
inherit meson

DESCRIPTION="TODO one line, more than 10 characters"
HOMEPAGE="TODO"
SRC_URI="TODO"

LICENSE="TODO"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="TODO"
RDEPEND="${DEPEND}"

src_configure() {
	local emesonargs=(
		# -Ddocs=$(usex doc)
	)
	meson_src_configure
}
BODY
    ;;
  autotools)
    body <<'BODY'
inherit autotools

DESCRIPTION="TODO one line, more than 10 characters"
HOMEPAGE="TODO"
SRC_URI="TODO"

LICENSE="TODO"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="TODO"
RDEPEND="${DEPEND}"

src_prepare() {
	default
	eautoreconf    # only if autotools files were patched, else delete this phase
}

src_configure() {
	econf \
		$(use_enable doc docs)
}
BODY
    ;;
  bin)
    body <<'BODY'
# Binary packages: name every distfile, rename it to use ${P}, and set
# RESTRICT="mirror strip". The license must exist in the repository's
# licenses/ directory unless upstream ships an SPDX-recognised one.
DESCRIPTION="TODO one line, more than 10 characters"
HOMEPAGE="TODO"
SRC_URI="TODO https://example.com/dl/${P}-linux-x86_64.tar.gz"

S=${WORKDIR}
LICENSE="TODO"
SLOT="0"
KEYWORDS="~amd64"
RESTRICT="mirror strip"

# QA_PREBUILT silences the "executable marked executable but not stripped"
# and ELF-filename checks; list what upstream ships, e.g. "usr/bin/*".
QA_PREBUILT="usr/bin/TODO"

src_install() {
	# Prefer dobin/dodir over copying whole trees, and link against nothing
	# you can provide from the system instead.
	insinto /usr/lib/TODO
	doins -r .
	fperms 0755 /usr/lib/TODO/TODO
}
BODY
    ;;
  live)
    body <<'BODY'
# Live ebuilds take version 9999 and no SRC_URI: the eclass fetches.
EGIT_REPO_URI="TODO https://github.com/OWNER/REPO.git"

inherit git-r3

DESCRIPTION="TODO one line, more than 10 characters"
HOMEPAGE="TODO"

LICENSE="TODO"
SLOT="0"
KEYWORDS=""
# Empty KEYWORDS is correct here: live ebuilds are never keyworded.
BODY
    ;;
  *)
    body <<'BODY'
# No eclass: only do this when nothing fits (see references/templates.md).
DESCRIPTION="TODO one line, more than 10 characters"
HOMEPAGE="TODO"
SRC_URI="TODO"

LICENSE="TODO"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="TODO"
RDEPEND="${DEPEND}"

src_install() {
	# Every phase override must call default so user patches keep working.
	default
	dobin TODO
}
BODY
    ;;
esac

if [ ! -f "$dir/metadata.xml" ]; then
  cat > "$dir/metadata.xml" <<META
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE pkgmetadata SYSTEM "https://www.gentoo.org/dtd/metadata.dtd">
<pkgmetadata>
  <maintainer type="person">
    <email>${email}</email>
    <name>${name}</name>
  </maintainer>
  <upstream>
    <!-- set the remote-id that matches upstream hosting, or drop this block -->
    <remote-id type="github">OWNER/REPO</remote-id>
  </upstream>
  <!-- describe every non-profile USE flag here -->
</pkgmetadata>
META
fi

echo "created: $ebuild"
[ -f "$dir/metadata.xml" ] && echo "metadata: $dir/metadata.xml"
echo
echo "Next:"
echo "  1. scripts/ebuild-facts.sh <pypi-name|owner/repo>   # real version/URL/license/deps"
echo "  2. replace every TODO; delete unused assignments (empty ones are findings)"
echo "  3. pkgdev manifest $cat_dir/$pn            # only once SRC_URI is real"
echo "  4. scripts/verify.sh $cat_dir/$pn --net"
