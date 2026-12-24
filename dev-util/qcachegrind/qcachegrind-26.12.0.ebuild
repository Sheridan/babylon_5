# Copyright 2023
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit qmake-utils

DESCRIPTION="QCacheGrind - Graphical Calltree/DAG browser for Valgrind's output"
HOMEPAGE="https://kcachegrind.github.io/"
SRC_URI="https://github.com/KDE/kcachegrind/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/kcachegrind-${PV}"

LICENSE="GPL-2 LGPL-2.1"
SLOT="0"
KEYWORDS="~amd64 ~x86"
IUSE=""

DEPEND="dev-qt/qtbase:6[dbus,gui,widgets]"
RDEPEND="${DEPEND}"

src_configure() {
  eqmake6
}

src_compile() {
  emake
}

src_install() {
  dobin cgview/cgview
  dobin qcachegrind/qcachegrind
  dodoc README
}
