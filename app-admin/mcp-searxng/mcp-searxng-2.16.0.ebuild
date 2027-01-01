# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit systemd

DESCRIPTION="MCP server for private web search via SearXNG"
HOMEPAGE="https://github.com/ihor-sokoliuk/mcp-searxng"

# Two distfiles:
#   - the npm tarball is the application artifact: the upstream-built
#     dist/ (published artifact, SLSA provenance). It does not carry
#     package-lock.json.
#   - the GitHub tag tarball is the source of package-lock.json — the
#     closure contract: npm ci installs strictly per the upstream
#     lockfile (integrity per package via its sha512 hashes).
SRC_URI="
	https://registry.npmjs.org/mcp-searxng/-/mcp-searxng-${PV}.tgz
	https://github.com/ihor-sokoliuk/mcp-searxng/archive/refs/tags/v${PV}.tar.gz -> ${P}-tag.tar.gz
"

# The app tree is assembled in ${S} the way the upstream release
# Dockerfile stage does it: dist/ + package.json + package-lock.json +
# node_modules in one directory.
S="${WORKDIR}/app"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# HTTP transport as a service (opt-in daemon): with the flag the package
# installs a systemd unit, the /etc config stub and the acct pair. Off by
# default (the overlay sets no default in profiles/package.use): the
# default build stays the stdio server of the MCP client.
IUSE="http"

# No test phase by design: the upstream suite is unit tests through
# tsx/c8 (dev-dependencies, not packaged) and e2e tests against a live
# SearXNG instance (impossible inside the build sandbox).
#
# network-sandbox: npm ci installs the runtime closure from the npm
# registry at build time (the closure is not vendored into DIST), so
# the compile phase needs network access.
RESTRICT="test network-sandbox"

# node is needed both at build time (npm ci installs the runtime
# closure) and at runtime. The upstream engines contract is node >=22;
# the minimum available in ::gentoo is 24 (no 22).
#
# The acct pair gates the HTTP service mode (USE=http): the unit runs as
# the dedicated user. It also lands in BDEPEND via ${RDEPEND} —
# src_install's fowners must resolve the user and group at build time
# (overlay invariant, searxng precedent).
RDEPEND="
	>=net-libs/nodejs-24
	http? (
		acct-user/mcp-searxng
		acct-group/mcp-searxng
	)
"
BDEPEND="${RDEPEND}"

src_unpack() {
	mkdir "${S}" || die
	cd "${S}" || die

	# Application artifact: dist/ + package.json + LICENSE + README.md;
	# the npm tarball unpacks into a package/ subdirectory.
	unpack mcp-searxng-${PV}.tgz
	mv package/* . || die
	rmdir package || die

	# Tag tarball: only package-lock.json is needed from it (the npm
	# tarball does not carry it); the rest of the upstream tree is
	# dropped — building from sources would need the dev-dependencies.
	unpack ${P}-tag.tar.gz
	mv "${P}"/package-lock.json . || die
	rm -rf "${P}" || die
}

src_compile() {
	# Install the runtime closure strictly per the upstream lockfile:
	# --omit=dev (dev-dependencies must not ship), --ignore-scripts (no
	# postinstall execution — supply-chain hygiene, as in the upstream
	# release Dockerfile stage). The npm cache lives in ${T} so the
	# sandbox never touches ~/.npm. Network (npm registry) is required
	# at build time — the accepted trade-off of this closure strategy.
	local -x npm_config_cache="${T}/npm-cache"
	npm ci --omit=dev --ignore-scripts || die
}

src_install() {
	# App-private tree under /usr/lib: node ESM resolves bare specifiers
	# by walking node_modules upward from the script directory, so
	# /usr/lib/mcp-searxng/node_modules is found automatically.
	insinto /usr/lib/mcp-searxng
	doins package.json package-lock.json
	doins -r dist node_modules

	# Wrapper: the app tree is self-contained under /usr/lib/mcp-searxng;
	# node comes from net-libs/nodejs (RDEPEND).
	cat > "${T}"/mcp-searxng <<EOF || die
#!/bin/sh
exec node ${EPREFIX}/usr/lib/mcp-searxng/dist/cli.js "\$@"
EOF
	dobin "${T}"/mcp-searxng

	# Default build: no systemd unit, no service user, no /etc surface —
	# the server is a stdio process living under its MCP client (one per
	# client); configuration is env-only (SEARXNG_URL).
	#
	# USE=http additionally installs the HTTP transport as a service:
	# unit + EnvironmentFile config + the acct pair (RDEPEND/BDEPEND
	# above) + its home directory.
	if use http; then
		systemd_dounit "${FILESDIR}/mcp-searxng.service"

		# Config stub under /etc (CONFIG_PROTECTED via the default /etc):
		# 0600 root:root — only systemd reads it (as root, before dropping
		# privileges), and it may hold the bearer token credential.
		insinto /etc/mcp-searxng
		insopts -m0600
		doins "${FILESDIR}"/mcp-searxng.conf

		# Home for the service user.
		keepdir /var/lib/mcp-searxng
		fowners mcp-searxng:mcp-searxng /var/lib/mcp-searxng
	fi

	dodoc "${FILESDIR}"/README.gentoo LICENSE
}

pkg_postinst() {
	if use http; then
		elog "HTTP service configuration: ${EPREFIX}/etc/mcp-searxng/mcp-searxng.conf"
		elog "(safe defaults: loopback-only listener 127.0.0.1:8800,"
		elog "SEARXNG_URL pointing at this overlay's net-misc/searxng;"
		elog "CONFIG_PROTECTED — edits survive upgrades)."
		elog ""
		elog "The service is not enabled: systemctl enable --now mcp-searxng"
		elog "starts it. Client endpoint: http://127.0.0.1:8800/mcp"
		elog "(health check: http://127.0.0.1:8800/health)."
		elog ""
		elog "For network access, set MCP_HTTP_HOST to the target interface"
		elog "and enable hardening with a bearer token — hardening without"
		elog "its companion settings refuses to start:"
		elog ""
		elog "    openssl rand -hex 32   # MCP_HTTP_AUTH_TOKEN"
		elog ""
		elog "Full surface: /usr/share/doc/${PF}/README.gentoo"
	fi
}
