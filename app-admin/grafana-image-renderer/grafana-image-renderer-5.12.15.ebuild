# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit systemd

DESCRIPTION="Renders Grafana panels and dashboards to PNG/PDF via headless Chromium"
HOMEPAGE="https://github.com/grafana/grafana-image-renderer"
UPSTREAM_URI="https://github.com/grafana/grafana-image-renderer/releases/download/v${PV}"
# The release ships no LICENSE asset; take it from the tagged tree
# (opencode-bin pattern).
LICENSE_URI="https://raw.githubusercontent.com/grafana/grafana-image-renderer/v${PV}/LICENSE"

SRC_URI="
	${UPSTREAM_URI}/grafana-image-renderer-linux-amd64 -> ${P}-linux-amd64
	${LICENSE_URI} -> ${P}-LICENSE
"
S="${WORKDIR}"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64"

# Rendering requires a headless browser. The upstream default browser
# path "chromium" is not provided by the google-chrome package, whose
# entry point is /usr/bin/google-chrome-stable — the config stub pins
# that path. Side finding: google-chrome hard-depends on net-print/cups
# (the print daemon is not needed for rendering and is not enabled by
# the merge).
RDEPEND="
	www-client/google-chrome
	acct-user/grafana-image-renderer
"
# acct-user.eclass convention: BDEPEND so that src_install's fowners
# can resolve the service user at build time.
BDEPEND="acct-user/grafana-image-renderer"

# Ships the statically linked prebuilt binary from the upstream release
# (CGO_ENABLED=0, already stripped); must not be stripped or rebuilt
# (opencode-bin/openspec-bin pattern).
RESTRICT="strip"

# The package installs a prebuilt binary: there is nothing to compile.
src_compile() { :; }

src_install() {
	# The release asset is a single binary; install it under the service
	# name.
	exeinto /usr/bin
	newexe "${DISTDIR}/${P}-linux-amd64" grafana-image-renderer

	# Configuration stub under /etc (CONFIG_PROTECTED: downstream-role
	# edits survive upgrades). Group-readable only because it will hold
	# the render auth token. The service reads config.yaml from its
	# working directory (no --config flag upstream); the unit pins
	# WorkingDirectory=/etc/grafana-image-renderer.
	insinto /etc/grafana-image-renderer
	insopts -m0640 -ggrafana-image-renderer
	doins "${FILESDIR}/config.yaml"

	# Writable home for the service user: Chromium keeps its browser
	# profile directory under HOME.
	keepdir /var/lib/grafana-image-renderer
	fowners grafana-image-renderer:grafana-image-renderer /var/lib/grafana-image-renderer

	systemd_dounit "${FILESDIR}/grafana-image-renderer.service"

	newdoc "${DISTDIR}/${P}-LICENSE" LICENSE
	dodoc "${FILESDIR}/README.gentoo"
}

pkg_postinst() {
	elog "Configuration: ${EPREFIX}/etc/grafana-image-renderer/config.yaml"
	elog "(safe defaults: loopback-only listener 127.0.0.1:8001, auth off,"
	elog "browser /usr/bin/google-chrome). The managing role renders the"
	elog "real values; see README.gentoo for the configuration surface."
	elog "Enable the service with: systemctl enable --now grafana-image-renderer"
}
