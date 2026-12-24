EAPI=8

# python3_13/14 only: dev-python/textual (USE=monitor) supports nothing else,
# and both targets are the profile default on amd64.
PYTHON_COMPAT=( python3_{13..14} )
inherit python-single-r1 systemd

DESCRIPTION="Local-first LLM workstation: CLI, local web server and model tooling"
HOMEPAGE="https://github.com/Niko1221/Strata"
SRC_URI="https://github.com/Niko1221/Strata/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/Strata-${PV}"

# The base package ships the python Terminal and the model tooling only — no
# GPU runtime libraries.  Those travel with the engine packages
# (app-ai/strata-engine, app-ai/strata-engine-q4-lite), whose LICENSE carries
# NVIDIA-CUDA for the bundled CUDA runtimes; the base is plain MIT.
LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"
# monitor is enabled by default through profiles/package.use of this overlay
# (EAPI 8 has no IUSE_DEFAULTS).  main-engine/q4lite pick which engine package
# merges — exactly one (REQUIRED_USE below), and the overlay sets no default
# for them: the choice is the host's (design decision 2, owner 20.12).
IUSE="monitor main-engine q4lite"
# Exactly one engine per host ("one engine at a time"): the two engine packages
# block each other in their RDEPEND, and the base requires one of the two flags.
REQUIRED_USE="
	^^ ( main-engine q4lite )
	${PYTHON_REQUIRED_USE}
"

DEPEND="
	${PYTHON_DEPS}
	acct-group/strata
"
RDEPEND="
	${PYTHON_DEPS}
	$(python_gen_cond_dep '
		dev-python/jinja2[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/regex[${PYTHON_USEDEP}]
		dev-python/requests[${PYTHON_USEDEP}]
		dev-python/tqdm[${PYTHON_USEDEP}]
		dev-python/zstandard[${PYTHON_USEDEP}]
	')
	monitor? ( $(python_gen_cond_dep 'dev-python/textual[${PYTHON_USEDEP}]') )
	acct-user/strata
	main-engine? ( ~app-ai/strata-engine-${PV} )
	q4lite? ( ~app-ai/strata-engine-q4-lite-${PV} )
"

src_install() {
	# the Terminal: CLI, Control, the API server and its web assets.
	# The whole tree ships: strata.py and serve/ reach into tools/ and
	# data/ at runtime, so trimming needs upstream guarantees we lack.
	insinto /usr/share/strata
	doins -r "${S}"/terminal/.
	fperms 0755 /usr/share/strata/bin/strata
	# The model tools run the upstream installer (setup.py) directly, as the
	# service user; upstream ships it 0644, so it needs the exec bit too -
	# found by the live download test of 0.2.35 ("Permission denied" otherwise).
	fperms 0755 /usr/share/strata/setup.py

	cat > "${T}/strata" <<EOF || die
#!/bin/sh
# Gentoo wrapper for Strata's launcher: pin the interpreter to the one
# selected by PYTHON_TARGETS unless the user overrides STRATA_PYTHON.
STRATA_PYTHON="\${STRATA_PYTHON:-${PYTHON}}"
export STRATA_PYTHON
exec "${EPREFIX}/usr/share/strata/bin/strata" "\$@"
EOF
	dobin "${T}/strata"

	# System service: a templated unit (one unit per model instance), the env
	# file the per-instance copies are made from, and the host-facing model
	# tools.  Engine registration is the helper's job (runtime decision), so the
	# unit needs no build-time templating.  Deliberately no static strata.service
	# and no /etc/strata/strata.json: which model serves the host is a host
	# decision, and the one host port (8080 by default) can only be held by one
	# instance at a time.  Since 0.2.35 the template carries an [Install] section
	# (files/0.2.35/), so `systemctl enable strata@<id>` works per instance; the
	# merge itself still enables and starts nothing.

	# The helper runs as an ExecStartPre of strata@.service, i.e. under
	# User=strata - a sandboxed non-root user cannot execute files under
	# /usr/bin in this configuration (the same reason the engine folder
	# lives under /usr/lib), so it belongs to the libdir, not the bindir.
	# The helper is multi-root: it registers the newest component of
	# the main engine root and of every shapes/*/engine/ root, a missing
	# root a silent no-op (task 4.2v).  Written here rather than shipped as
	# an aux file on purpose: the 0.2.32 aux set in files/ already fills
	# 44100 of pkgcheck's 51200-byte files/ budget (TotalSizeViolation),
	# and both versions coexist in this package for the rollback boundary -
	# the same reason strata-catalog and manifest-refresh are heredocs.
	exeinto /usr/lib/strata
	cat > "${T}/strata-engine-register" <<'REGISTER' || die
#!/bin/sh
# Register the system-built engine components for strata's service user, as
# strata@.service's ExecStartPre (User=strata), before the model server starts.
#
# Roots and their mechanisms (the list STRATA_REG_ROOTS below, space-separated):
#   ENGINE_ROOT  the main engine (/usr/lib/strata/engine): the newest component
#       folder is registered with `strata components add-build` - a copy under
#       the user's components/, named by the stamp below, older copies of the
#       same version retired by name.
#   SHAPES_ROOT  the model shapes (/usr/lib/strata/shapes): each shape's newest
#       engine folder is copied beside the others under components/shapes/
#       <shape>/engine/ (upstream's hand-install layout, found there by its
#       manifest, never signed); newest wins, an older copy is not retired.
# A root that is not installed is a silent no-op.  Future component families
# (nemochonk: a separate change) join STRATA_REG_ROOTS with a mechanism branch
# in the dispatch loop below; the stamp and state schemes stay per root.
#
# strata resolves engines per user and runs without this entry, so no error
# path fails the unit: each print goes to stderr (journalctl -u strata@<id>)
# and the script exits 0.
#
# Registration copies a few hundred MB, and hard links are not available to
# User=strata: ProtectSystem=strict mounts /usr elsewhere (EXDEV) and outside
# it the files belong to root (protected_hardlinks, EPERM).
#
# The main engine's stamp holds the NAME of the registered folder, so a newer
# component registers on the next start and the older folder goes once nothing
# serves from it. Deleting the folder or the stamp registers again.
#
# STRATA_HOME, ENGINE_ROOT, SHAPES_ROOT, STRATA_REG_ROOTS and COMPONENTS
# point the script elsewhere in tests.

set -u

STRATA_HOME=${STRATA_HOME:-/var/lib/strata}
ENGINE_ROOT=${ENGINE_ROOT:-/usr/lib/strata/engine}
SHAPES_ROOT=${SHAPES_ROOT:-/usr/lib/strata/shapes}
STAMP="${STRATA_HOME}/.strata-engine-added"
ENGINE=strata
# The roots registered below, in order; the header names each mechanism.
STRATA_REG_ROOTS=${STRATA_REG_ROOTS:-"${ENGINE_ROOT} ${SHAPES_ROOT}"}

# An instance may point the lookup at the installed tree (STRATA_COMPONENTS_DIR=
# /usr/lib/strata): serve then uses the component itself and needs no entry of its own,
# and that tree is read-only under ProtectSystem=strict, so trying would only log a
# failure. Otherwise the state folder is where strata itself looks - the user's data dir
# (the unit sets HOME to ${STRATA_HOME}).
if [ -n "${STRATA_COMPONENTS_DIR:-}" ]; then
	STRATA_STATE="${STRATA_COMPONENTS_DIR}"
elif [ -n "${XDG_DATA_HOME:-}" ]; then
	STRATA_STATE="${XDG_DATA_HOME}/strata"
else
	STRATA_STATE="${HOME:-${STRATA_HOME}}/.local/share/strata"
fi
if [ -z "${COMPONENTS:-}" ]; then
	[ "${STRATA_STATE}" = "${ENGINE_ROOT%/*}" ] && exit 0
	COMPONENTS="${STRATA_STATE}/components/engine"
fi

strata_register_shapes() {
	# The model shapes (SHAPES_ROOT; the Qwen4 shape since 0.2.28).
	# `components add-build` registers only the main Strata engine, so a shape
	# component is registered the way upstream's hand install expects: the whole
	# package folder beside the others under components/shapes/<shape>/engine/,
	# found there by its manifest, never signed. The newest installed folder of
	# a shape wins when several backends were installed; a rebuild replaces the
	# copy, renaming the old aside first so a package another instance serves
	# from stays whole (upstream's delete_engine renames for the same reason).
	# Dot names are invisible to strata's scan, so the copy is staged at one.
	[ -n "${STRATA_COMPONENTS_DIR:-}" ] && strata_shapes="${STRATA_STATE}/shapes" \
		|| strata_shapes="${STRATA_STATE}/components/shapes"
	for strata_sroot in "${SHAPES_ROOT}"/*/; do
		[ "${STRATA_STATE}" = "${SHAPES_ROOT%/*}" ] && break  # the instance reads the installed tree itself
		strata_scomp="$(ls -1dt "${strata_sroot}"engine/*/ 2>/dev/null | head -n 1 || true)"
		[ -n "${strata_scomp}" ] || continue
		strata_scomp="${strata_scomp%/}"
		strata_swant="${strata_scomp##*/}"
		strata_sname="${strata_sroot%/}"; strata_sname="${strata_sname##*/}"
		strata_sstate="${strata_shapes}/${strata_sname}/engine"
		# registered and current: the copy's entrypoint is as new as the
		# installed one (a rebuilt revision updates that file's mtime)
		if [ -f "${strata_sstate}/${strata_swant}/strata" ] \
			&& [ ! "${strata_scomp}/strata" -nt "${strata_sstate}/${strata_swant}/strata" ]; then
			continue
		fi
		if ! mkdir -p "${strata_sstate}" 2>/dev/null; then
			echo "strata: cannot write ${strata_sstate}; shape not registered" >&2
			continue
		fi
		rm -rf "${strata_sstate}/.new" 2>/dev/null
		if ! cp -a "${strata_scomp}" "${strata_sstate}/.new" 2>/dev/null; then
			echo "strata: could not copy shape component ${strata_swant}" >&2
			continue
		fi
		if [ -d "${strata_sstate}/${strata_swant}" ] \
			&& ! mv "${strata_sstate}/${strata_swant}" "${strata_sstate}/.old" 2>/dev/null; then
			echo "strata: kept the old copy of ${strata_swant}" >&2
			rm -rf "${strata_sstate}/.new" 2>/dev/null
			continue
		fi
		rm -rf "${strata_sstate}/.old" 2>/dev/null
		mv "${strata_sstate}/.new" "${strata_sstate}/${strata_swant}" 2>/dev/null \
			|| echo "strata: could not move shape component into place" >&2
	done
}

strata_register_main() {
	# newest component folder wins when several backends were installed
	comp="$(ls -1dt "${ENGINE_ROOT}"/*/ 2>/dev/null | head -n 1 || true)"
	if [ -z "${comp}" ]; then
		# nothing installed under this prefix: silent no-op
		return 0
	fi
	comp="${comp%/}"
	want="${comp##*/}"

	registered=""
	if [ -f "${STAMP}" ]; then
		# an empty stamp (written by the first implementation) matches nothing,
		# so an installed system registers once after this update
		registered="$(tr -d '[:space:]' < "${STAMP}" 2>/dev/null || true)"
	fi

	# newest folder of this version, if any: add-build names its copy "<component>-local",
	# so the folder is not always the component's name. Variables are prefixed: sh has no
	# local
	strata_newest() {
		strata_dir="$(ls -1dt "${COMPONENTS}/${want}"*/ 2>/dev/null | head -n 1 || true)"
		strata_dir="${strata_dir%/}"
		printf '%s' "${strata_dir##*/}"
	}

	final="$(strata_newest)"
	if [ -n "${final}" ] && [ "${registered}" = "${final}" ] \
		&& [ -f "${COMPONENTS}/${final}/${ENGINE}" ] \
		&& [ ! "${comp}/${ENGINE}" -nt "${COMPONENTS}/${final}/${ENGINE}" ]; then
		# registered and current: add-build keeps the source's mtime, so a newer installed
		# binary means this engine version was rebuilt - a revision of the package
		return 0
	fi

	if ! mkdir -p "${COMPONENTS}" 2>/dev/null; then
		echo "strata: cannot write ${COMPONENTS}; engine ${want} not registered" >&2
		return 0
	fi

	if [ -n "${final}" ] && [ "${comp}/${ENGINE}" -nt "${COMPONENTS}/${final}/${ENGINE}" ]; then
		# a copy of this version that is older than what is installed. A second copy
		# next to it is not an option: two folders of one version are what strata cannot
		# choose between
		if ! out="$(strata components remove "${final}" 2>&1)"; then
			echo "strata: kept ${final}: ${out}; ${want} not re-registered" >&2
			return 0
		fi
		final=""
	fi

	if [ -z "${final}" ]; then
		out="$(strata components add-build "${comp}" 2>&1)"
		rc=$?
		if [ ${rc} -ne 0 ]; then
			# a model serving on the GPU makes add-build refuse (Busy): stamp and
			# folders stay as they are, so the next start retries. The status is read
			# first: "if ! out=$(...)" would leave 0 in $? here
			echo "strata: engine registration of ${want} failed (code ${rc}): ${out}" >&2
			return 0
		fi
		# add-build names the copy; the stamp must name what exists
		final="$(strata_newest)"
		if [ -z "${final}" ]; then
			echo "strata: added ${comp} but no folder of it in ${COMPONENTS}" >&2
			return 0
		fi
	fi

	# folders strata could not choose between: any other of this very version (a copy of a
	# previous install, a hand-made one) and the one the stamp names. By NAME, since strata
	# refuses a version matching two folders, and answers Busy while one is in use.
	strata_in_use=""
	for strata_old in "${COMPONENTS}"/*; do
		[ -d "${strata_old}" ] || continue
		strata_oldn="${strata_old##*/}"
		[ "${strata_oldn}" = "${final}" ] && continue
		case "${strata_oldn}" in "${registered}" | "${final%%-*}"*) ;; *) continue ;; esac
		if ! out="$(strata components remove "${strata_oldn}" 2>&1)"; then
			echo "strata: kept ${strata_oldn}: ${out}" >&2
			# one of this very version is still serving: it wins, because strata will
			# not resolve an engine two folders offer - the next start retries
			[ "${strata_oldn%%-*}" = "${final%%-*}" ] && strata_in_use="${strata_oldn}"
		fi
	done
	[ -n "${strata_in_use}" ] && final="${strata_in_use}"

	if ! ( echo "${final}" > "${STAMP}" ) 2>/dev/null; then
		echo "strata: could not write ${STAMP}" >&2
	fi
}

# The roots and their mechanisms (header).  A listed root without a mechanism
# is reported on stderr and skipped; the unit never fails on it.
for strata_root in ${STRATA_REG_ROOTS}; do
	if [ "${strata_root}" = "${SHAPES_ROOT}" ]; then
		strata_register_shapes
	elif [ "${strata_root}" = "${ENGINE_ROOT}" ]; then
		strata_register_main
	else
		echo "strata: no registration mechanism for root ${strata_root}" >&2
	fi
done

exit 0
REGISTER
	newexe "${T}/strata-engine-register" engine-register

	# The manifest refresher is the administrative copy: only root runs it, by
	# hand on a staged image or an unpacked binary package (the build-time copy
	# that refreshes a component at merge lives in strata-engine.eclass — the
	# two texts are synced, task 2.2).  It is written here rather than shipped as
	# an aux file on purpose: the only variables pointing at the package directory
	# are ${FILESDIR} and ${EBUILD}, and pkgcheck's EbuildReservedName bans
	# referring to either of them.  Its indentation is tabs and it has no double
	# blank lines because it lives inside an ebuild, which is linted for
	# whitespace rather than for PEP 8.
	cat > "${T}/manifest-refresh" <<'REFRESHER' || die
#!/usr/bin/env python3
"""Refresh the Strata engine component manifest after Portage strips the files.

tools/packaging/package_engine.py writes engine-component.json while the ebuild
stages the component, but Portage strips ELF files and splits their debug info
at the end of the install phase (FEATURES=binpkg-dostrip/splitdebug), so the
recorded sizes and hashes stop describing the bytes that get installed. Strata
verifies that manifest before it starts an engine and refuses the component
when a file differs, which leaves the freshly installed engine unusable.

The ebuild installs this as /usr/lib/strata/manifest-refresh and calls it from
pkg_preinst, on ${ED}: by then estrip has run and the package database digests
are not taken yet, so the installed manifest, the installed files and
/var/db/pkg CONTENTS agree. Running it by hand is how a tree that was never
merged (an unpacked binary package, a staged image) is checked.

usage: manifest-refresh <component root>   # .../usr/lib/strata/engine

Only the "bytes" and "sha256" of the listed files are rewritten; every other
field (and the file's mode) stays as upstream wrote it, and a manifest whose
entries already match is left untouched. A missing or empty root is a silent
success: USE=-cuda -hip installs no component. A listed file that is gone, or
a non-null "signature" (a package signed by the release feed), is an error -
that means upstream packaging changed and a human has to look at it.
"""

import hashlib
import json
import os
import stat
import sys

MANIFEST = "engine-component.json"
CHUNK = 1 << 20

def sha256_of(path):
	digest = hashlib.sha256()
	with open(path, "rb") as handle:
		while True:
			block = handle.read(CHUNK)
			if not block:
				break
			digest.update(block)
	return digest.hexdigest()

def fail(message):
	sys.exit("strata: manifest-refresh: %s" % message)

def refresh(folder):
	"""Rewrite the digests of one component folder; return the changed count."""
	manifest = os.path.join(folder, MANIFEST)
	try:
		with open(manifest, encoding="utf-8") as handle:
			data = json.load(handle)
	except (OSError, ValueError) as exc:
		fail("%s: unreadable manifest (%s)" % (manifest, exc))
	if data.get("signature") is not None:
		fail("%s: a signed component must not be re-hashed" % manifest)

	entries = data.get("files")
	if not isinstance(entries, list):
		fail("%s: no file list to refresh" % manifest)

	changed = 0
	for entry in entries:
		name = entry.get("path") if isinstance(entry, dict) else None
		if not name:
			fail("%s: a manifest entry has no path" % manifest)
		path = os.path.join(folder, name)
		try:
			size = os.path.getsize(path)
		except OSError as exc:
			fail("%s: %s is listed but missing (%s)" % (manifest, name, exc))
		digest = sha256_of(path)
		if entry.get("bytes") != size or entry.get("sha256") != digest:
			entry["bytes"] = size
			entry["sha256"] = digest
			changed += 1
	if not changed:
		return 0

	# the same shape package_engine.py writes, replaced atomically
	temporary = manifest + ".refresh"
	mode = stat.S_IMODE(os.stat(manifest).st_mode)
	with open(temporary, "w", encoding="utf-8") as handle:
		handle.write(json.dumps(data, indent=1) + "\n")
	os.chmod(temporary, mode)
	os.replace(temporary, manifest)
	print("strata: refreshed %d digest(s) in %s" % (changed, manifest))
	return changed

def main(argv):
	if len(argv) != 2:
		fail("usage: %s <component root>" % os.path.basename(argv[0]))
	root = argv[1]
	if not os.path.isdir(root):
		return 0

	if os.path.isfile(os.path.join(root, MANIFEST)):
		# called on a single component folder instead of the engine root
		refresh(root)
		return 0

	folders = sorted(
		os.path.join(root, name)
		for name in os.listdir(root)
		if os.path.isfile(os.path.join(root, name, MANIFEST))
	)
	if not folders:
		# built without USE=cuda|hip: nothing to refresh, nothing to say
		return 0
	for folder in folders:
		refresh(folder)
	return 0

if __name__ == "__main__":
	sys.exit(main(sys.argv))
REFRESHER
	newexe "${T}/manifest-refresh" manifest-refresh

	# The catalog helper is what the /usr/bin model tools ask their questions
	# to; administrators do not run it directly, so it sits in the libdir
	# beside the engine helper. Like the manifest refresher above, it is
	# written here rather than shipped as an aux file: the Qwen4 support grew
	# files/ past the 50 KiB cap pkgcheck enforces on it even before the
	# catalog itself was extended, so this is the one and only copy - the copy
	# written here is the copy installed and executed. Its plain
	# '#!/usr/bin/env python3' shebang is fine: it only parses source files
	# with the stdlib ast module, so the interpreter the target system already
	# runs is enough.
	exeinto /usr/lib/strata
	cat > "${T}/strata-catalog" <<'CATALOG'
#!/usr/bin/env python3
"""Read the upstream model catalog out of the packaged code without running it.

The catalog - FAMILIES and MODELS in setup.py, SUPPORTED_SELECTIONS in
strata_control/models.py, plus the Qwen4 family (setup.py's QWEN4_FAMILIES,
whose key and fields name strata_control/qwen4_family.py constants) - is the
single source of truth: strata-list-available, strata-models-inspect and
strata-download-model ask it which family/model pairs can be installed, what a
model costs to download and run, and which instance id a pair gets.  Upstream
names the run config of an installed model after f"{family tag}{model}"
(setup.py writes home()/strata-<tag+model>.json), so the strata@<id> instance
of e.g. unsloth/UD-Q5_K_XL is strata@unsloth-ud-q5_k_xl.  The scripts must use
exactly that id, so it is derived here, from the catalog.

The files are only parsed (ast), never imported: setup.py at import time is
the interactive installer.  Its FAMILIES build Hugging Face urls with a small
hf() helper, which plain literal_eval cannot read, so the handful of constant
nodes is picked out of the tree instead; qwen4_family.py is pure data (every
constant a literal) and is read with literal_eval.

Subcommands:
	families             supported families: name<TAB>tag<TAB>title
	models [family]      supported pairs: family<TAB>MODEL<TAB>id<TAB>download_gb
						<TAB>ram_gb<TAB>arena_gb<TAB>gate (gate = gated or -)
	license <family>     the family's license text, if the catalog carries one
	id <family> <MODEL>  the instance id of a supported pair
	for-id <id>          the family/MODEL an instance id was derived from
	show <MODEL>         everything known about one model, key=value lines
Exit 2 for an unknown family/model/pair/id (message on stderr).

Environment: STRATA_CODE points at the installed Strata code (a test hook; the
package installs it as /usr/share/strata).  Do not confuse it with STRATA_LIB,
the service users' instance directory /var/lib/strata.
"""

import ast
import os
import sys
from pathlib import Path

DEFAULT_CODE = "/usr/share/strata"

#: families whose download asks for an accepted license upstream (the catalog
#: carries their FAMILIES[..]["license"] text); everything else downloads freely
GATED = ("swift", "gyro")

#: the qwen4 family module: pure upstream data, read like setup.py.  setup.py's
#: QWEN4_FAMILIES names its key and every field through these constants
QWEN4_MODULE = "strata_control/qwen4_family.py"
#: the qwen4 fit module (0.2.29): where the draft-layer figures live.  A fresh
#: install of an Unsloth GGUF build fetches the BF16 mtp.* tensors of the pinned
#: Qwen checkpoint (GGUF_MTP_DOWNLOAD_BYTES, measured "1.72 GB") and builds the
#: runtime from them locally; a GSQ-RCO build carries its draft layer in shard 1
#: (its row's mtp_in_file) and fetches nothing.  Read with the same literal-only
#: way as the family module; without the constant the Unsloth rows answer "?"
#: rather than guess a size.
QWEN4_FIT_MODULE = "strata_control/qwen4_fit.py"

def die(msg: str) -> None:
	print(f"strata-catalog: {msg}", file=sys.stderr)
	sys.exit(2)

def code_file(relative: str) -> Path:
	path = Path(os.environ.get("STRATA_CODE", DEFAULT_CODE)) / relative
	if not path.is_file():
		die(f"no catalog found: {path} is not a file (set STRATA_CODE to the Strata code folder)")
	return path

def _const(node):
	return node.value if isinstance(node, ast.Constant) else None

def _call_str(node, fname):
	"""First string argument of a call like hf("https://...") anywhere in the node."""
	for sub in ast.walk(node):
		if isinstance(sub, ast.Call) and isinstance(sub.func, ast.Name) and sub.func.id == fname and sub.args:
			value = _const(sub.args[0])
			if isinstance(value, str):
				return value
	return None

def _dict_fields(node, names=None):
	"""Constant scalar fields of a dict literal; hf()-built urls get their url
	string, and a qwen4_family.X reference resolves against `names`."""
	fields = {}
	if not isinstance(node, ast.Dict):
		return fields
	for key, value in zip(node.keys, node.values):
		name = _const(key)
		if name is None and isinstance(key, ast.Attribute) and names:
			name = names.get(key.attr)
		if not isinstance(name, str):
			continue
		value_ = _const(value)
		if isinstance(value_, (str, int, float)):
			fields[name] = value_
		elif isinstance(value, ast.Tuple):
			items = [_const(elt) for elt in value.elts]
			if all(isinstance(item, str) for item in items):
				fields[name] = tuple(items)
		elif isinstance(value, ast.Attribute) and names:
			ref = names.get(value.attr)
			if isinstance(ref, (str, int, float)):
				fields[name] = ref
		else:
			url = _call_str(value, "hf")
			if url:
				fields[name] = url
	return fields

def _assignments(tree):
	for node in ast.walk(tree):
		if isinstance(node, ast.Assign) and node.targets and isinstance(node.targets[0], ast.Name):
			yield node.targets[0].id, node.value

def _literal_assignments(tree):
	"""name -> value of the assignments that are plain literals (a module like
	qwen4_family.py is all data, but entries upstream computes are skipped)."""
	out = {}
	for name, value in _assignments(tree):
		try:
			out[name] = ast.literal_eval(value)
		except (ValueError, SyntaxError, MemoryError):
			pass
	return out

def _literal_dict(tree, name):
	"""One dict-valued assignment, each entry literal_eval'd on its own: an
	entry whose value upstream computes (GGUF_FILES' shard1 index) is left out."""
	for node in ast.walk(tree):
		if isinstance(node, ast.Assign) and node.targets and isinstance(node.targets[0], ast.Name) \
				and node.targets[0].id == name and isinstance(node.value, ast.Dict):
			out = {}
			for key, value in zip(node.value.keys, node.value.values):
				try:
					out[_const(key)] = ast.literal_eval(value)
				except (ValueError, SyntaxError, MemoryError):
					pass
			return out
	return {}

def _quant_row_fields(node):
	"""The fields of one GGUF_QUANTS row the catalog reads: shard1 (name, bytes,
	sha256), ple, mtp_in_file and backends."""
	out = {}
	if not isinstance(node, ast.Dict):
		return out
	for key, value in zip(node.keys, node.values):
		name = _const(key)
		if name == "shard1" and isinstance(value, ast.Tuple):
			items = [_const(elt) for elt in value.elts]
			if len(items) == 3 and isinstance(items[0], str) and isinstance(items[1], int) \
					and not isinstance(items[1], bool):
				out["shard1"] = tuple(items)
		elif name == "ple" and isinstance(_const(value), str):
			out["ple"] = _const(value)
		elif name == "mtp_in_file" and isinstance(value, ast.Constant) and isinstance(value.value, bool):
			out["mtp_in_file"] = value.value
		elif name == "backends" and isinstance(value, ast.Tuple):
			items = [_const(elt) for elt in value.elts]
			if items and all(isinstance(item, str) for item in items):
				out["backends"] = tuple(items)
	return out

def _quant_rows(tree):
	"""GGUF_QUANTS field by field: since 0.2.29 a GSQ row computes mtp_bytes as
	576 * 2 ** 20, and literal_eval refuses the whole table over one such field."""
	for node in ast.walk(tree):
		if isinstance(node, ast.Assign) and node.targets and isinstance(node.targets[0], ast.Name) \
				and node.targets[0].id == "GGUF_QUANTS" and isinstance(node.value, ast.Dict):
			out = {}
			for key, value in zip(node.value.keys, node.value.values):
				name = _const(key)
				if isinstance(name, str):
					out[name] = _quant_row_fields(value)
			return out
	return {}

#: The backends this package's engines are built for: the ebuild has no Intel USE flag
#: and REQUIRED_USE allows cuda or hip only.  A build whose GGUF_QUANTS row names other
#: backends exclusively (0.2.30: GSQ-RCO-Q2_K_XL, ("sycl",) - Intel Arc) can never run on
#: them, and upstream's own list hides it there (qwen4_family.gsq_hidden: "its engine has
#: no kernels for these files' expert types yet"), so the catalog does not offer it and
#: strata-download-model refuses the pair before the download.  A row without the field
#: (the UD quants) is offered everywhere.  Source of truth: the row's field, not the build
#: name - if upstream opens a build for cuda/hip, the catalog offers it again by itself.
PACKAGE_BACKENDS = ("cuda", "hip")

def _build_offered(build, q4):
	"""True when the package's engines take the build's expert types (PACKAGE_BACKENDS)."""
	row = (q4.get("GGUF_QUANTS") or {}).get(build) or {}
	backends = row.get("backends")
	if not backends:
		return True
	return any(backend in PACKAGE_BACKENDS for backend in backends)

def _qwen4_rows(q4):
	"""The qwen4 build rows, keyed family/build: the download size of a fresh
	install from the pinned file tables (a .strata build: the model, the PLE-Q4
	table, the Vision shard and the MTP sidecar - setup.py fetches all four on
	a fresh download, the Loop file only with --loop; a GGUF build: its shard 1,
	the PLE shard its type names, the picture reader and, when the draft layer is
	not in the model file, the tensors the install fetches for it), RAM/VRAM left
	unknown - upstream fits those per machine at install (setup.py's qwen4_fit
	calls, not readable statically).  Builds another backend's engine alone takes
	are left out (PACKAGE_BACKENDS)."""
	builds = q4["BUILD_ABOUT"]
	rows = {}
	ple_q4 = q4["FILES"][q4["PLE_FILES"]["Q4"]][0]
	side = q4["FILES"][q4["VISION_FILE"]][0] + q4["FILES"][q4["MTP_FILE"]][0]
	for build, file in q4["MODEL_FILES"].items():
		gb = (q4["FILES"][file][0] + ple_q4 + side) / 1e9
		rows[f"{q4['FAMILY']}/{build}"] = {
			"download_gb": round(gb, 1), "ram_gb": "?", "arena_gb": "?",
			"about": builds.get(build, "")}
	mmproj = (q4["GGUF_MMPPROJ"] or (0, 0))[1]
	fetch = q4.get("GGUF_MTP_FETCH_BYTES")
	for build in q4["GGUF_BUILDS"]:
		if not _build_offered(build, q4):            # another backend's engine alone takes it: not offered
			continue
		row = q4["GGUF_QUANTS"].get(build) or {}
		shard1 = row.get("shard1")
		if not shard1:                                  # a row no reader can read: no honest size
			download = "?"
		else:
			shard2 = q4["GGUF_PLE_SHARDS"][row.get("ple", q4["GGUF_DEFAULT_PLE"])][1]
			gb = shard1[1] + shard2 + mmproj
			if row.get("mtp_in_file"):                  # the draft layer is blk.40 of shard 1: nothing fetched
				download = round(gb / 1e9, 1)
			elif fetch is None:                         # the fetch figure is not in the tree: do not guess
				download = "?"
			else:
				download = round((gb + fetch) / 1e9, 1)
		rows[f"{q4['FAMILY']}/{build}"] = {
			"download_gb": download, "ram_gb": "?", "arena_gb": "?",
			"about": builds.get(build, "")}
	return rows

def load():
	"""(families, models, supported pairs, qwen4 build rows) from the sources."""
	families, models, pairs = {}, {}, []
	setup = ast.parse(code_file("setup.py").read_text(encoding="utf-8"), filename="setup.py")
	# the Qwen4 family (0.2.28): setup.py's QWEN4_FAMILIES names its key and
	# fields through strata_control/qwen4_family.py, a pure-data module (each
	# constant a literal) parsed the same ast way; its pairs are the builds
	q4 = {}
	q4path = Path(os.environ.get("STRATA_CODE", DEFAULT_CODE)) / QWEN4_MODULE
	if q4path.is_file():                                   # a tree older than 0.2.26 has none: the old pairs still answer
		q4tree = ast.parse(q4path.read_text(encoding="utf-8"), filename="qwen4_family.py")
		q4 = _literal_assignments(q4tree)
		q4["GGUF_MMPPROJ"] = _literal_dict(q4tree, "GGUF_FILES").get("mmproj")
		if "GGUF_BUILDS" in q4 and "GGUF_QUANTS" not in q4:
			q4["GGUF_QUANTS"] = _quant_rows(q4tree)     # 0.2.29: a GSQ row's computed mtp_bytes
		fitpath = Path(os.environ.get("STRATA_CODE", DEFAULT_CODE)) / QWEN4_FIT_MODULE
		if fitpath.is_file():                               # 0.2.26+ has it: the draft-layer fetch figure
			q4["GGUF_MTP_FETCH_BYTES"] = _literal_assignments(
				ast.parse(fitpath.read_text(encoding="utf-8"), filename="qwen4_fit.py")).get("GGUF_MTP_DOWNLOAD_BYTES")
	q4names = {k: v for k, v in q4.items() if isinstance(v, (str, int, float, bool))}
	for name, value in _assignments(setup):
		if name == "FAMILIES" and isinstance(value, ast.Dict):
			for key, entry in zip(value.keys, value.values):
				family = _const(key)
				if isinstance(family, str):
					families[family] = _dict_fields(entry)
		elif name == "MODELS" and isinstance(value, ast.Dict):
			for key, entry in zip(value.keys, value.values):
				model = _const(key)
				if isinstance(model, str):
					models[model] = _dict_fields(entry)
		elif name == "QWEN4_FAMILIES" and isinstance(value, ast.Dict) and "FAMILY" in q4names:
			for key, entry in zip(value.keys, value.values):
				if isinstance(key, ast.Attribute) and key.attr in q4names:
					families[q4names[key.attr]] = _dict_fields(entry, q4names)
	if "FAMILY" in q4 and "BUILDS" in q4 and q4["FAMILY"] in families:
		for build in q4["BUILDS"]:
			pairs.append(f"{q4['FAMILY']}/{build}")
		for build in q4["GGUF_BUILDS"]:
			if _build_offered(build, q4):            # a build for another backend's engine only: not a pair
				pairs.append(f"{q4['FAMILY']}/{build}")
	# the pairs that can actually be installed live in the control module: a
	# family/model only works when its files are complete, and that module is
	# where upstream records it
	control = ast.parse(code_file("strata_control/models.py").read_text(encoding="utf-8"),
						filename="models.py")
	for name, value in _assignments(control):
		if name == "SUPPORTED_SELECTIONS":
			container = value.args[0] if (isinstance(value, ast.Call) and value.args) else value
			for element in getattr(container, "elts", []):
				pair = _const(element)
				if isinstance(pair, str) and "/" in pair:
					pairs.append(pair)
	rows = _qwen4_rows(q4) if ("FAMILY" in q4 and "GGUF_BUILDS" in q4 and q4["FAMILY"] in families) else {}
	if not families or not pairs:
		die("the installed code carries no FAMILIES/SUPPORTED_SELECTIONS: refusing to guess which models are offered")
	return families, models, pairs, rows

def instance_id(family: str, model: str, families) -> str:
	"""The id upstream gives this pair: the family tag (setup.py FAMILIES) plus
	the model, lower-cased - the run config is named strata-<id>.json."""
	tag = families.get(family, {}).get("tag", "")
	return f"{tag}{model}".lower()

def check_family(families, pairs, family):
	if family not in families or not any(pair.startswith(family + "/") for pair in pairs):
		die(f"unknown family {family!r}; supported families: "
			+ ", ".join(sorted({pair.split('/', 1)[0] for pair in pairs})))

def check_pair(families, pairs, family, model):
	check_family(families, pairs, family)
	if f"{family}/{model}" not in pairs:
		die(f"{family}/{model} is not an offered selection; see strata-list-available {family}")

def main(argv):
	command = argv[0] if argv else ""

	if command in ("-h", "--help", "help"):
		print("usage: strata-catalog families|models [family]|license <family>"
			"|id <family> <MODEL>|for-id <id>|show <MODEL>")
		print()
		print("Reads the upstream model catalog - FAMILIES and MODELS in setup.py,")
		print("SUPPORTED_SELECTIONS in strata_control/models.py, the Qwen4 family")
		print("(QWEN4_FAMILIES through strata_control/qwen4_family.py) - out of the")
		print("installed Strata code (STRATA_CODE, default /usr/share/strata) without")
		print("importing it, and answers the questions the management scripts ask:")
		print("which family/model pairs can be installed, what a model costs, which")
		print("strata@<id> a pair gets.  All output is TAB-separated or key=value,")
		print("for scripts.")
		print()
		print("  families         name<TAB>tag<TAB>title for every family with a supported model")
		print("  models [family]  family<TAB>MODEL<TAB>id<TAB>download_gb<TAB>ram_gb"
			"<TAB>arena_gb<TAB>gate")
		print("                   for every supported pair (gate is 'gated' or '-')")
		print("  license <family> the license text a gated family's download is behind")
		print("  id <family> MODEL   the instance id of a supported pair, e.g. qwen UD-Q5_K_XL")
		print("  for-id <id>      the family/MODEL an instance id was derived from")
		print("  show <MODEL>     everything known about one model, key=value lines")
		print()
		print("Exit 2 for an unknown family, model, pair or id (message on stderr).")
		return

	families, models, pairs, rows = load()

	if command == "families":
		for family in families:
			if any(pair.startswith(family + "/") for pair in pairs):
				print("\t".join((family, families[family].get("tag", ""), families[family].get("title", ""))))

	elif command == "models":
		wanted = argv[1] if len(argv) > 1 else None
		if wanted:
			check_family(families, pairs, wanted)
		for pair in pairs:
			family, model = pair.split("/", 1)
			if wanted and family != wanted:
				continue
			info = rows.get(pair) or models.get(model, {})
			print("\t".join(str(part) for part in (
				family, model, instance_id(family, model, families),
				info.get("download_gb", "?"), info.get("ram_gb", "?"), info.get("arena_gb", "?"),
				"gated" if family in GATED else "-",
				info.get("about", ""))))

	elif command == "license":
		family = argv[1] if len(argv) > 1 else die("license needs a family")
		check_family(families, pairs, family)
		text = families.get(family, {}).get("license")
		if not text:
			print(f"the catalog carries no license text for {family}")
			sys.exit(1)
		print(text)

	elif command == "id":
		if len(argv) < 3:
			die("id needs a family and a model")
		family, model = argv[1], argv[2]
		check_pair(families, pairs, family, model)
		print(instance_id(family, model, families))

	elif command == "for-id":
		# the reverse of `id`: an installed strata@<id> names its catalog pair,
		# e.g. unsloth-ud-q5_k_xl -> unsloth/UD-Q5_K_XL
		wanted = argv[1] if len(argv) > 1 else die("for-id needs an instance id")
		for pair in pairs:
			family, model = pair.split("/", 1)
			if instance_id(family, model, families) == wanted.lower():
				print(pair)
				return
		die(f"no catalog pair produces the instance id {wanted!r}")

	elif command == "show":
		model = argv[1] if len(argv) > 1 else die("show needs a model")
		if model not in models and not any(pair.endswith("/" + model) for pair in pairs):
			die(f"unknown model {model!r}; see strata-list-available")
		info = models.get(model, {})
		print(f"model={model}")
		for key in ("about", "download_gb", "ram_gb", "arena_gb"):
			if key in info:
				print(f"{key}={info[key]}")
		for pair in pairs:
			family, named = pair.split("/", 1)
			if named != model:
				continue
			row = rows.get(pair)
			if row:
				for key in ("about", "download_gb", "ram_gb", "arena_gb"):
					if key in row:
						print(f"{key}={row[key]}")
			fam = families.get(family, {})
			print(f"family={family}")
			print(f"family.title={fam.get('title', family)}")
			print(f"family.gate={'gated' if family in GATED else '-'}")
			if fam.get("by"):
				print(f"family.by={fam['by']}")
			if fam.get("about"):
				print(f"family.about={fam['about']}")
			if fam.get("hf"):
				print(f"family.hf={fam['hf']}")
			if fam.get("file"):
				print(f"family.file={fam['file']}")
			if fam.get("license"):
				print(f"family.license={fam['license']}")
			print(f"instance={instance_id(family, model, families)}")

	else:
		die("usage: strata-catalog families|models [family]|license <family>|id <family> <MODEL>|for-id <id>|show <MODEL>")

if __name__ == "__main__":
	main(sys.argv[1:])
CATALOG
	newexe "${T}/strata-catalog" strata-catalog

	# pkgcheck bans '@' in files/ names, so the packaged template unit is
	# stored without it and installed under the name systemd expects.  The
	# 0.2.35 template carries the [Install] section and is unchanged since;
	# this ebuild reuses it (no files/0.2.37/ copy: the flat-plus-0.2.35
	# set already nears the pkgcheck files/ budget below).
	systemd_newunit "${FILESDIR}/0.2.35/strata.template.service" strata@.service

	# The model tools are run by an administrator directly, so they live in
	# /usr/bin like the other CLIs.
	exeinto /usr/bin
	doexe "${FILESDIR}/strata-list-available"
	doexe "${FILESDIR}/strata-download-model"
	doexe "${FILESDIR}/strata-list-installed"
	doexe "${FILESDIR}/strata-models-inspect"
	doexe "${FILESDIR}/strata-rm-model"

	# The packaged env file is a default, world-readable because it holds no
	# secrets; a copy that gets credentials must be tightened to 0640
	# root:strata - the tools refuse to use or ship anything else.
	# The files/ name carries the package prefix; the installed name is the
	# plain one the tools look for as STRATA_DEFAULT_CONF default, so newins
	# (a doins here silently installs the wrong name - caught by the first
	# real merge, 26.11).
	insinto /etc/strata/instances.d
	newins "${FILESDIR}/strata-model-instance.conf" model-instance.conf
	fperms 0644 /etc/strata/instances.d/model-instance.conf

	# files/ as a whole is capped by pkgcheck at 51200 bytes
	# (TotalSizeViolation) and the 0.2.32 aux set in files/ already fills
	# 44100 of it - the versions coexist here for the rollback boundary, so
	# the version-dependent texts are written here rather than shipped as
	# aux files (the same reason as strata-catalog and manifest-refresh
	# above).  The unit stays an aux file in files/0.2.35/ (systemd_newunit
	# naming, reused unchanged by this ebuild); the heredoc below is the
	# 0.2.41 README text.
	cat > "${T}/README.gentoo" <<'README' || die
Strata in the babylon_5 overlay
===============================

Packages
--------
app-ai/strata (the base) holds the Terminal - the strata CLI and the local
web server - the model tools and the host helpers.  The engines are separate
packages, and the base pulls exactly one of them:

* app-ai/strata-engine          the main engine (flash_next geometry)
* app-ai/strata-engine-q4-lite  the Qwen4 shape engine (q4_lite geometry)

The base requires one of the USE flags main-engine/q4lite (REQUIRED_USE), and
the two engine packages block each other: one engine per host.  The overlay
sets no default for either flag - as for the cuda/hip backends, the choice is
the host's, in /etc/portage/package.use:

	app-ai/strata monitor q4lite
	app-ai/strata-engine-q4-lite cuda vision

A CLI-only install without an engine is gone: the 0.2.32 monolith allowed
both engine flags off, and an engine package requires exactly one of
cuda/hip, so the family needs a GPU toolkit either way.  Without the flags
set, a plain `emerge app-ai/strata` fails on REQUIRED_USE, naming both.

Moving from the monolith: the cuda/hip/vision USE flags moved off
app-ai/strata onto the engine packages; stale 'app-ai/strata cuda|hip|vision'
entries in package.use are ignored by portage with a warning - set the
backend on the engine package instead (example above).  The merge from a
monolith host needs two steps: the engine package takes over
/usr/bin/strata-gguf, strata-dequant and strata-plan from the monolith, and
portage refuses that file collision while 0.2.32 is still installed - so run
`emerge --nodeps app-ai/strata` first (replaces the monolith), then
`emerge app-ai/strata` (pulls the engine); a running instance serves from
its registered component copy until you restart it.  Strata older than
0.2.32 also shipped a static strata.service and the /etc/strata/strata.json
template, both gone for good: if yours was enabled,
`systemctl disable strata && systemctl daemon-reload`.  Rolling
back: unmerge the engine package first (the monolith carries its own
components, so the split's engine would be orphaned), then
`emerge =app-ai/strata-0.2.32` - the monolith is the rollback boundary and
keeps its files/ set.

Layout
------
* /usr/bin/strata - wrapper pinning STRATA_PYTHON to the ebuild's interpreter
	(override STRATA_PYTHON); /usr/share/strata holds the Terminal tree
* /usr/bin/strata-{list-available,download-model,list-installed,models-inspect,
	rm-model} - the host-facing model tools
* /usr/lib/strata/engine/<version>-linux-x86_64-<backend>/ - the main engine
	component folder (app-ai/strata-engine, USE=cuda/hip): the binary,
	BUILD.json and, with USE=vision, the reader
* /usr/lib/strata/shapes/q4_lite/engine/<version>-linux-x86_64-<backend>/ -
	the Qwen4 engine component (app-ai/strata-engine-q4-lite); with USE=vision
	its own reader ships inside the component (strata-vision on cuda,
	strata-vision-hip on hip)
* /usr/lib/strata/engine-register - ExecStartPre of strata@.service, making
	the component folders below available to the service user (next section)
* /usr/lib/strata/manifest-refresh, /usr/lib/strata/strata-catalog - the
	administrative helpers (Engine registration and Models below)
* /etc/strata/instances.d/model-instance.conf - the default env file
	instances are copied from (Configuration updates below)

Engine registration
-------------------
Strata resolves engines per user: the service keeps a component folder under
/var/lib/strata/.local/share/strata. engine-register (ExecStartPre, as
User=strata) makes the newest installed component of every root available
there.  The main engine root goes through `strata components add-build` - a
copy of a few hundred MB, because User=strata cannot hard-link the installed
files: ProtectSystem=strict puts /usr on another mount (EXDEV) and outside it
they belong to root (protected_hardlinks, EPERM).  Every shapes root is
copied into the hand-install layout components/shapes/<shape>/engine/, found
by its manifest.  A root that is not installed is skipped silently; with one
engine per host, exactly one root carries components.

/var/lib/strata/.strata-engine-added names the registered main-engine folder,
so a merge with a newer component re-registers on the next start and drops
the older folder unless a model still serves from it; a rebuild of the same
version re-registers once the installed binary is newer than the copy. strata
will not choose between two folders of one version, so the step retires the
others by name and keeps an in-use one. Unlike the main engine, an older
shape copy is not retired automatically: the newest wins, and the old one can
be removed by hand. The engine changes when the instance restarts:

	systemctl restart strata@<id>

Registration never fails the unit: when it cannot run, the stamp keeps the
old name, journalctl -u strata@<id> says why, and the next start retries. To
do without a copy, point the lookup at the system tree - STRATA_COMPONENTS_DIR
under Server service below.

	strata components engines                # what is registered, in use
	strata components use <folder|newest>    # switch, or pin, no download
	strata components remove <folder>        # drop one; rm the stamp to re-register

The install recomputes the integrity manifest (Portage strips the engine
after package_engine.py wrote it), so the installed folder passes Strata's
check; one from a binary package needs /usr/lib/strata/manifest-refresh
first - the administrative copy, run by hand on a staged image or an unpacked
package; the engine packages refresh it themselves at merge.

Building for this PC (USE=cuda on the engine package)
-----------------------------------------------------
The engine is built for the GPU of this machine: pkg_pretend reads its compute
capability (the sandboxed phases cannot - as the portage user NVML answers
"Insufficient Permissions") and the build emits SASS for that architecture
only, no PTX for other generations to run through the driver:

	cat /usr/lib/strata/engine/*/BUILD.json   # "archs": [120], "ptx": false

Overrides go in one /etc/portage/env file, on the engine package:

	app-ai/strata-engine strata-build.conf

	STRATA_CUDA_ARCHS="80;120"  # a list of cards instead of this one's
	STRATA_CUDA_PTX=yes         # add PTX for cards not built for
	STRATA_CUDA_HOST_GCC=15     # nvcc host compiler; by default the newest gcc
	# the toolkit allows - no gcc slot is a dependency

With no GPU visible to pkg_pretend and no STRATA_CUDA_ARCHS the build warns
and compiles the fallback list 80;86;89;120. CXXFLAGS reach the host side of
the kernel files through -Xcompiler; the instruction-set floor upstream keeps
for part of that code (it dispatches at runtime) stays in force.

An engine package requires exactly one of cuda/hip - there is no CPU-only
build, and USE=vision needs the backend like the engine itself (the reader
ships inside the component, where the engine looks it up).

Server service (systemd)
------------------------
The base installs the strata@.service template and the strata system user
(acct-user/strata). The merge enables and starts nothing: a web server on
this machine is an explicit decision, and serving a model is three steps:

	strata-list-available                    # which pairs exist, their sizes
	strata-download-model unsloth/UD-Q5_K_XL # weights, config, state dir
	systemctl enable --now strata@unsloth-ud-q5_k_xl
	# logs: journalctl -u strata@<id>

Since 0.2.35 the template carries an [Install] section, so enable works per
instance and creates the wants symlink for that one instance; start alone
works as before. The instance id is the name the upstream installer gives the
model's run config (qwen/Q2_0 -> q2_0). strata@<id> runs
`strata serve --profile /var/lib/strata/<id>/strata-<id>.json` with --host
and --port from the instance's env file, as User=strata with sandboxing, in
Control mode (STRATA_CONTROL_INSTALL=1, STRATA_INSTALL_DIR=/var/lib/
strata/<id>): model, weights and state come from that folder and nothing
else. Its run config names the engine as "exe": "component:strata-engine",
a reference serve resolves to the newest registered engine, so a merge moves
every instance after a restart. To skip the per-user folder, point the lookup
at the system tree in /etc/strata/<id>/daemon.conf - that folder's manifest
matches its bytes:

	STRATA_COMPONENTS_DIR=/usr/lib/strata

* /etc/strata/<id>/daemon.conf - the instance's STRATA_HOST / STRATA_PORT and
	an optional HF_TOKEN (0640 root:strata)
* /var/lib/strata/<id>/ - the weights, strata-<id>.json and the state

127.0.0.1:8080 by default, one port held by one running instance: give the
next one another STRATA_PORT in its own daemon.conf (strata-list-installed
shows who holds what). The unit and the server share the journal; "log" in
the run config is /var/lib/strata/<id>/strata-<id>.log, the engine's
append-only log. The API is reachable from this machine only; to expose an
instance (STRATA_HOST=0.0.0.0), set an "api_key" in its run config first -
without a key the server answers only requests whose Host is a name it knows
(DNS rebinding protection, extra names in "allowed_hosts" or
STRATA_ALLOWED_HOSTS).

Taking a model away: systemctl stop strata@<id>, then strata-rm-model <id>
(it refuses a running instance and names the stop command). strata-rm-model
removes the files only - if the instance was enabled, `systemctl disable
strata@<id>` as well: the wants symlink is the administrator's to manage,
and a dangling one at boot only fails that instance's start (WantedBy is a
weak dependency, boot is not blocked). Neither the tools nor the package
merge ever enable or disable instances on their own.

Configuration updates
---------------------
/etc/strata is under CONFIG_PROTECT and its two kinds of files differ.
/etc/strata/<id>/daemon.conf comes from strata-download-model, never the
recipe, so a merge leaves your edits alone: adjust an instance by editing it
and restarting. /etc/strata/instances.d/model-instance.conf is a recipe file:
your edits survive and the new version lands beside it as
._cfg0000_model-instance.conf, merged with etc-update or dispatch-conf. The
unit file is not protected - under /usr it is replaced on every merge - so
keep local overrides in drop-ins (systemctl edit strata@<id>).

CUDA note (USE=cuda, sm_120 / RTX 50)
-------------------------------------
Engines built with CUDA < 13.0 can crash on long prompts on sm_120 cards
(upstream engine issues #220, #224). Build against dev-util/nvidia-cuda-
toolkit >= 13 (bentoo has 13.5) and rebuild: the engine ships its own CUDA
runtime libs.

Minimum NVIDIA driver
---------------------
Registering the engine records a minimum driver version (package_engine.py,
default 570.124.06 - the oldest R570 branch release CUDA 12.8 toolkits
require) and strata refuses an engine with an older driver. If your branch is
older but works, or you built against a newer toolkit, override the threshold
in /etc/portage/package.env (STRATA_NVIDIA_DRIVER="570.86") and rebuild: it
only changes this self-check, not what the engine links against.

Bundled licenses
----------------
With USE=cuda/hip the component folder embeds GPU toolkit runtime libraries:
the NVIDIA ones (libcudart, libcublas, libcublasLt, libnvrtc) fall under the
NVIDIA CUDA EULA (the engine package's LICENSE gains NVIDIA-CUDA and its
binary redistribution is restricted), the ROCm ones under MIT. The folder
carries LICENSE.txt, LICENSE-BUNDLED.txt (library -> license),
LICENSE-CUDA-EULA.txt and upstream notices; the same texts ship under
/usr/share/licenses/strata-engine-0.2.41/ or
/usr/share/licenses/strata-engine-q4-lite-0.2.41/, and the base - which
carries no GPU libraries - under /usr/share/licenses/strata-0.2.41/ (MIT).
The docs of the base are /usr/share/doc/strata-0.2.41/ (this file included).

Models
------
No model weights ship with the package: a model becomes a service instance
and the upstream installer downloads it as the service user strata (Server
service above). The host tools are strata-list-available,
strata-download-model, strata-models-inspect, strata-list-installed and
strata-rm-model. Gated families (swift, gyro) need an accepted license and an
HF_TOKEN - strata-download-model --help says where it goes.
The Qwen4-35B-A3B family (qwen4-35b-a3b: the .strata tiers, the UD and
GSQ-RCO GGUF builds - the full list: strata-list-available) runs on the
Qwen4 engine: app-ai/strata-engine-q4-lite builds it into the shapes root
above, and the same ExecStartPre registers it. Since 0.2.35 every Qwen4 case
- the .strata tiers and the GGUF builds alike - runs on that component's
strata: upstream's one engine, and the standalone host strata-q4-lite is
gone on cuda and hip alike. A host that serves Qwen4 models sets the q4lite
flag; which engine an installed model runs on is its run config's "exe"
field - strata-models-inspect <model> shows it. The instance id of e.g.
Compact is strata@qwen4-35b-a3b-compact.

Other Strata installs and HIP
-----------------------------
The CLI shares ~/.local/share/strata with desktop/standalone installs and a
newer CLI migrates instance configs on sight: smoke the package in an
isolated home, HOME=$(mktemp -d) strata --help. The HIP path is untested on
ROCm hardware. STRATA_HIP_ARCHS overrides "gfx1100;gfx1201".
README
	# Install the upstream LICENSE (the MIT text): the base carries no GPU
	# runtime libraries, so this is its whole license story (the engine
	# packages install the component's LICENSE* files beside their own).
	insinto /usr/share/licenses/${PF}
	doins "${S}/LICENSE"
	dodoc "${S}/README.md" "${T}/README.gentoo"
}

pkg_postinst() {
	if use main-engine; then
		elog "This install pulled the main engine: app-ai/strata-engine, component"
		elog "folder under ${EPREFIX}/usr/lib/strata/engine/."
	elif use q4lite; then
		elog "This install pulled the q4_lite shape engine (Qwen4-35B-A3B):"
		elog "app-ai/strata-engine-q4-lite, component folder under"
		elog "  ${EPREFIX}/usr/lib/strata/shapes/q4_lite/engine/"
	fi
	elog "One engine per host (owner decision 20.12): app-ai/strata-engine and"
	elog "app-ai/strata-engine-q4-lite block each other.  The overlay sets no"
	elog "engine defaults; the base requires exactly one of main-engine/q4lite."
	elog "Switch by setting the other engine's USE flag in"
	elog "/etc/portage/package.use and re-emerging app-ai/strata."
	elog "strata@.service registers the newest component folder of each root"
	elog "before an instance starts (helper /usr/lib/strata/engine-register)."
	if ! use monitor; then
		ewarn "USE=-monitor: 'strata monitor' needs dev-python/textual."
	fi
	elog "The web server is packaged as the strata@.service template - one"
	elog "unit per model instance, and nothing is enabled or started"
	elog "automatically: serving the host is a three-step act of explicit"
	elog "consent (exposure, resource use):"
	elog "  1. strata-list-available [family]    - what can be installed"
	elog "  2. strata-download-model <family>/<model>"
	elog "     (downloads the model and prepares its config and state dir)"
	elog "  3. systemctl start strata@<model>    - logs: journalctl -u strata@<model>"
	elog "Address and port live in"
	elog "  ${EPREFIX}/etc/strata/<model>/daemon.conf"
	elog "(default port 8080 - one port, one instance at a time; set"
	elog "STRATA_PORT for the next one). Installed instances:"
	elog "strata-list-installed; details: strata-models-inspect <model>;"
	elog "remove again: strata-rm-model <model>. Models are not shipped with"
	elog "the package; see ${EPREFIX}/usr/share/doc/${PF}/README.gentoo"
	elog "Since 0.2.35 the template carries an [Install] section, so"
	elog "'systemctl enable --now strata@<model>' works: it creates the wants"
	elog "symlink for that instance only and starts it (the merge itself still"
	elog "enables and starts nothing)."
	ewarn "If you come from a Strata older than 0.2.32, it shipped a static"
	ewarn "strata.service and the /etc/strata/strata.json config template;"
	ewarn "both are gone for good.  Configs you edited yourself are kept by"
	ewarn "portage, but if the old service was enabled its enablement points"
	ewarn "at a removed unit:"
	ewarn "  systemctl disable strata && systemctl daemon-reload"
	ewarn "and serve a model through strata@<model> instead."
	ewarn "The cuda/hip/vision USE flags moved off app-ai/strata into the engine"
	ewarn "packages (app-ai/strata-engine, app-ai/strata-engine-q4-lite).  Stale"
	ewarn "'app-ai/strata cuda|hip|vision' entries in package.use are ignored by"
	ewarn "portage with a warning; set the backend on the engine package instead."
	# the manager must notice a replaced unit file; the guarded call degrades
	# to a warning when the sandbox blocks the D-Bus/private-socket hop
	if [[ -d ${ROOT}/run/systemd/system ]]; then
		systemctl daemon-reload -q 2>/dev/null \
			|| ewarn "could not reach systemd; run: systemctl daemon-reload"
	fi
	systemd_update_catalog
}
