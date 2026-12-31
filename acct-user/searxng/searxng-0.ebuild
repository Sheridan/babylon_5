# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit acct-user

DESCRIPTION="User for net-misc/searxng"
KEYWORDS="~amd64"
ACCT_USER_ID=-1
ACCT_USER_GROUPS=( searxng )
ACCT_USER_HOME=/var/lib/searxng
ACCT_USER_SHELL=/sbin/nologin

acct-user_add_deps
