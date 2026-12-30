# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit acct-user

DESCRIPTION="User to run the Gitea Actions runner"
IUSE="+docker podman"

ACCT_USER_ID=-1
ACCT_USER_GROUPS=( gitea-runner )

acct-user_add_deps

BDEPEND="
	docker? ( acct-group/docker )
	podman? ( acct-group/docker )
"

pkg_setup() {
	if use docker || use podman; then
		ACCT_USER_GROUPS+=( docker )
	fi
}
