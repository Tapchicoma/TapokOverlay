# Copyright 2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit acct-user

DESCRIPTION="User to run the Crawl4AI self-hosted API"
ACCT_USER_ID=-1
ACCT_USER_GROUPS=( crawl4ai )

acct-user_add_deps
