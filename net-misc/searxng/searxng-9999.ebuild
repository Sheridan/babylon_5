# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{13..14} )

EGIT_REPO_URI="https://github.com/searxng/searxng.git"

inherit distutils-r1 git-r3 systemd

DESCRIPTION="Free internet metasearch engine"
HOMEPAGE="https://docs.searxng.org/"

LICENSE="AGPL-3+"
SLOT="0"
# Upstream ships no tags, releases, or a VERSION file: the version is
# derived from git (searx/version.py, fallback 1.0.0).  Overlay convention
# for live ebuilds (mcp-gentoo, observer).
KEYWORDS=""
# Live-ebuild declaration: portage grants the unpack phase network access
# only to ebuilds marked live, which the git-r3 fetch needs under
# FEATURES="network-sandbox".
PROPERTIES="live"

# The app needs exactly one WSGI server to run searx.webapp:app.  The
# overlay defaults to gunicorn via profiles/package.use (EAPI 8 has no
# IUSE_DEFAULTS); switch with `net-misc/searxng -gunicorn uwsgi`.
IUSE="gunicorn uwsgi"
REQUIRED_USE="^^ ( gunicorn uwsgi )"

# RDEPEND per the upstream contract (requirements.txt of the tracked
# master), minus httpx/httpx-socks: they are not imported anywhere in the
# tree (verified against the sources).  The valkey *client* is the rate
# limiter's backend (off by default); no daemon-like backends (valkey/
# redis/DB servers) are pulled in — the engine caches use SQLite.
# Pins from requirements.txt are not enforced (live ebuild).
RDEPEND="
	acct-group/searxng
	acct-user/searxng

	gunicorn? ( www-servers/gunicorn )
	uwsgi? ( www-servers/uwsgi[python] )

	$(python_gen_cond_dep '
		dev-python/babel[${PYTHON_USEDEP}]
		dev-python/certifi[${PYTHON_USEDEP}]
		dev-python/curl-cffi[${PYTHON_USEDEP}]
		dev-python/flask[${PYTHON_USEDEP}]
		dev-python/flask-babel[${PYTHON_USEDEP}]
		dev-python/isodate[${PYTHON_USEDEP}]
		dev-python/jinja2[${PYTHON_USEDEP}]
		dev-python/lxml[${PYTHON_USEDEP}]
		dev-python/markdown-it-py[${PYTHON_USEDEP}]
		dev-python/msgspec[${PYTHON_USEDEP}]
		dev-python/pygments[${PYTHON_USEDEP}]
		dev-python/python-dateutil[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/typer[${PYTHON_USEDEP}]
		dev-python/typing-extensions[${PYTHON_USEDEP}]
		dev-python/valkey[${PYTHON_USEDEP}]
		dev-python/whitenoise[${PYTHON_USEDEP}]
	')
"
# acct-user/acct-group: BDEPEND because src_install's fowners must resolve
# the service user and group at build time.  msgspec/pyyaml/typing-
# extensions are imported at build time: setup.py reads the brand URLs
# through searx's settings loader, and the project has no pyproject.toml
# build requirements — gpep517 builds the wheel in-process, so the
# imports resolve against BDEPEND.  The test set is the upstream test
# extra the suite actually uses (the robot tests need selenium/splinter —
# they are deselected below).
BDEPEND="
	acct-group/searxng
	acct-user/searxng

	$(python_gen_cond_dep '
		dev-python/msgspec[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/typing-extensions[${PYTHON_USEDEP}]
	')

	test? (
		$(python_gen_cond_dep '
			dev-python/aiounittest[${PYTHON_USEDEP}]
			dev-python/mock[${PYTHON_USEDEP}]
			dev-python/parameterized[${PYTHON_USEDEP}]
		')
	)
"

# Robot tests need selenium/splinter (not in BDEPEND); the xpath test is
# deselected as in the reference ebuild.
EPYTEST_DESELECT=(
	"tests/robot/test_webapp.py"
	"tests/unit/test_utils.py::TestXPathUtils::test_eval_xpath_unregistered_function"
)

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_install() {
	distutils-r1_src_install

	# The unit runs the WSGI application (searx.webapp:app) through the
	# USE-selected server — not the searxng-run console script (Flask
	# development server; upstream: "Do not use in a production setting").
	# Both unit files carry the same name; ^^ guarantees exactly one
	# installs.  No autostart, no file logging (journald).
	use gunicorn && systemd_dounit "${FILESDIR}/gunicorn/searxng.service"
	use uwsgi && systemd_dounit "${FILESDIR}/uwsgi/searxng.service"

	# Settings stub under /etc (CONFIG_PROTECTED via the default /etc):
	# 0640, group searxng — the service user reads it.
	insinto /etc/searxng
	insopts -m0640 -gsearxng
	doins "${FILESDIR}/settings.yml"

	# Writable home for the service user (the unit's working directory).
	keepdir /var/lib/searxng
	fowners searxng:searxng /var/lib/searxng

	dodoc "${FILESDIR}/README.gentoo"
	dodoc LICENSE
}

pkg_postinst() {
	elog "Configuration: ${EPREFIX}/etc/searxng/settings.yml"
	elog "(safe defaults: loopback-only listener 127.0.0.1:8888, rate"
	elog "limiter off; CONFIG_PROTECTED — edits survive upgrades)."
	elog ""
	ewarn "server.secret_key ships as the upstream placeholder"
	ewarn "'ultrasecretkey' and SearXNG refuses to start with it"
	ewarn "(safe-failure).  Generate a real key and replace the"
	ewarn "placeholder in ${EPREFIX}/etc/searxng/settings.yml:"
	ewarn ""
	ewarn "    openssl rand -hex 32"
	ewarn ""
	elog "The service is not enabled: systemctl enable --now searxng"
	elog "starts it.  Behind nginx (vhost example, secret_key, worker"
	elog "tuning, gunicorn vs uwsgi): /usr/share/doc/${PF}/README.gentoo"
}
