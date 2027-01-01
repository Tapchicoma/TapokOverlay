# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit acct-user

DESCRIPTION="User to run the SearXNG metasearch engine"
ACCT_USER_ID=-1
ACCT_USER_GROUPS=( searxng )

acct-user_add_deps
