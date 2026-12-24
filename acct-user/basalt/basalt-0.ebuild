# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit acct-user

DESCRIPTION="User for the Basalt server service"
KEYWORDS="~amd64"
ACCT_USER_ID=-1
# video: the /dev/nvidia* device nodes are 0660 root:video on a stock
# Gentoo NVIDIA stack (the same group the strata and maya service users
# carry); without it the engine's CUDA init gets EACCES under User=basalt.
# render is NOT needed: that is the DRI/ROCm group (the strata and maya
# engines run on AMD too), Basalt is NVIDIA-only.
ACCT_USER_GROUPS=( basalt video )
ACCT_USER_HOME=/var/lib/basalt
ACCT_USER_SHELL=/sbin/nologin

acct-user_add_deps
