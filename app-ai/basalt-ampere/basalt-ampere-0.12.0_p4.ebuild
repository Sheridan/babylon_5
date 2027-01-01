# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# python3_13/14 only: the upstream floor is 3.12 and its ceiling is <3.15
# (pyproject.toml: the pyyaml and markupsafe wheels in uv.lock stop at 3.14),
# and both targets are the profile default on amd64 - the same pin as
# app-ai/basalt, app-ai/strata and app-ai/maya.
PYTHON_COMPAT=( python3_{13..14} )
inherit cmake python-single-r1 systemd

# The fork's tag carries a hyphen (v0.10.0-ampere.2), which no PV may hold:
# the mapping is <base>_p<rev> <-> v<base>-ampere.<rev> (change
# add-basalt-ampere-ebuild, design D2). Both the tag and the extraction root
# derive from PV below, so a bump cannot desynchronise them.
MY_FORK_PV="${PV/_p/-ampere.}"

DESCRIPTION="Local inference engine for large language models on NVIDIA Ampere GPUs"
HOMEPAGE="https://github.com/dunkman/Basalt-Ampere"
SRC_URI="https://github.com/dunkman/Basalt-Ampere/archive/refs/tags/v${MY_FORK_PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/Basalt-Ampere-${MY_FORK_PV}"

# The engine links the CUDA runtime statically (CUDA::cudart_static): NVIDIA's
# object code travels inside every binary, hence the NVIDIA-CUDA license on
# top of the fork's MIT - the same reasoning as app-ai/basalt, which carries
# the runtime libraries as bundled files instead. Nothing else is bundled:
# cuBLAS/cuBLASLt are dlopen'd from the system at first use, so the toolkit
# is an RDEPEND as well.
LICENSE="MIT NVIDIA-CUDA"
SLOT="0"
KEYWORDS="~amd64"
# The model architectures compiled into the engine - the fork's
# BASALT_MODELS ids (cmake/models.cmake, the same list as upstream basalt's),
# one USE flag each. The overlay enables all of them by default through
# profiles/package.use; a host trims the set in its own package.use to cut
# build time (DeepSeek is the heaviest model upstream ships). No peer-arch
# flags: the fork's releases build the single sm_86 main target only
# (design D4). ffmpeg only feeds the runtime video decode (dlopen'd, nothing
# on the build side).
IUSE="
	qwen4exp deepseek41 qwen35 qwen35moe hy4flash inkling2 ernie55 gemma4
	glm5next mistral5 museglimmer
	ffmpeg
"
# The EULA-licensed CUDA runtime code statically linked into the binaries
# restricts binary redistribution; the NVIDIA-CUDA license group also
# carries the mirror-removal attribute pkgcheck enforces (the same RESTRICT
# set as app-ai/basalt), even though the distfile itself is plain MIT source.
RESTRICT="bindist mirror"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# the fork's BASALT_BUILTIN_MODELS, verbatim (cmake/models.cmake)
BASALT_MODELS_ALL="qwen4exp deepseek41 qwen35 qwen35moe hy4flash inkling2 ernie55 gemma4 glm5next mistral5 museglimmer"

# The package owns /var/lib/basalt-ampere with fowners basalt:basalt - the
# overlay invariant: the acct packages of fowners/fperms targets go into
# DEPEND (the strata/maya arrangement). RDEPEND carries them too: the unit
# runs as User=/Group=basalt at run time.
DEPEND="
	${PYTHON_DEPS}
	>=dev-util/nvidia-cuda-toolkit-13
	sys-devel/gcc
	acct-user/basalt
	acct-group/basalt
"
# The server's python packages come from ::gentoo at the tree's versions -
# upstream pins them through uv.lock for its own .venv, which this package
# does not build (BASALT_PYTHON_ENV=OFF); the same arrangement as
# app-ai/basalt. pypdf reads the PDF documents attached in chat
# (serve/api/documents.py). The toolkit stays for the runtime dlopen of
# libcublas.so.13.
RDEPEND="
	${PYTHON_DEPS}
	$(python_gen_cond_dep '
		dev-python/jinja2[${PYTHON_USEDEP}]
		dev-python/markupsafe[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/pypdf[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/regex[${PYTHON_USEDEP}]
		dev-python/tqdm[${PYTHON_USEDEP}]
	')
	>=dev-util/nvidia-cuda-toolkit-13
	acct-user/basalt
	acct-group/basalt
	ffmpeg? ( media-video/ffmpeg )
"

# The enabled model USE flags, in upstream's order (BASALT_MODELS_ALL), one
# per line: the -DBASALT_MODELS list of the build and the built-architectures
# marker of the management tools are the same list.
basalt_models_enabled() {
	local m
	for m in ${BASALT_MODELS_ALL}; do
		if use "${m}"; then
			echo "${m}"
		fi
	done
	return 0
}

src_configure() {
	# The model set: the enabled USE flags, as upstream's semicolon list.
	# An empty set is upstream's configure FATAL_ERROR; name it here instead.
	local -a models=( )
	mapfile -t models < <(basalt_models_enabled)
	[[ ${#models[@]} -gt 0 ]] || die "at least one model USE flag must be enabled;" \
		"the overlay enables all by default (profiles/package.use)"
	# join with upstream's semicolon separator. Not the IFS=';' echo trick:
	# "${models[*]}" there expands under the PARENT shell's IFS (the
	# assignment only colours the command's environment), yielding spaces -
	# which cmake then reads as one bogus model name.
	local models_list="" m
	for m in "${models[@]}"; do
		models_list+="${models_list:+;}${m}"
	done

	# nvcc refuses host compilers newer than the toolkit was built for; the
	# boundary is read from the toolkit's own header instead of a fixed slot
	# (the same mechanism as app-ai/basalt: the fork builds for one GPU
	# capability named below, 86, so no card detection is needed -
	# cmake/target_arch.cmake still rejects mixed or unknown ones).
	local ceiling="" header n host=""
	for header in \
		"$(dirname "$(command -v nvcc 2>/dev/null || echo /dev/null)")/../include/crt/host_config.h" \
		"${EPREFIX}/opt/cuda/include/crt/host_config.h" \
		"${EPREFIX}/usr/local/cuda/include/crt/host_config.h"
	do
		[[ -r ${header} ]] || continue
		ceiling="$(sed -n 's/^#if __GNUC__ > \([0-9]\{1,\}\).*/\1/p' "${header}" | head -n 1)"
		[[ -n ${ceiling} ]] && break
	done
	if [[ -z ${ceiling} ]]; then
		ceiling=13
		ewarn "Could not read the host compiler range from the CUDA headers;"
		ewarn "assuming gcc <= ${ceiling}. Override with BASALT_CUDA_HOST_GCC."
	fi
	if [[ -n ${BASALT_CUDA_HOST_GCC:-} ]]; then
		command -v "${CHOST}-gcc-${BASALT_CUDA_HOST_GCC}" >/dev/null 2>&1 \
			|| die "BASALT_CUDA_HOST_GCC=${BASALT_CUDA_HOST_GCC}: no such ${CHOST}-gcc slot"
		host="${BASALT_CUDA_HOST_GCC}"
	else
		# the newest installed slot inside the range nvcc accepts and the
		# upstream floor (GCC 13) allows
		for (( n = ceiling; n >= 13; n-- )); do
			if command -v "${CHOST}-gcc-${n}" >/dev/null 2>&1; then
				host="${n}"
				break
			fi
		done
	fi
	[[ -n ${host} ]] || die "no ${CHOST}-gcc slot between 13 and ${ceiling} (nvcc's range);" \
		"install one or set BASALT_CUDA_HOST_GCC"
	# the whole tree with the same gcc nvcc hosts to, so that the libstdc++
	# symbols line up at link time (the app-ai/basalt arrangement: the cmake
	# eclass takes CC/CXX from tc-get* which honour these exports)
	export CC="${CHOST}-gcc-${host}"
	export CXX="${CHOST}-g++-${host}"

	# The user's CXXFLAGS are deliberately NOT forwarded to nvcc's host
	# passes: upstream keeps a per-file instruction-set design (the _isa_*
	# flag lists in CMakeLists.txt guard every vector extension with
	# -mno-avx512f and friends), and a global -march through -Xcompiler
	# would fight it. CXXFLAGS still reach every plain C/C++ file.
	local mycmakeargs=(
		# the build fetches nothing (the ggml and llama.cpp parts are
		# vendored in src/ and include/); the uv .venv is off - the server
		# runs on the system python instead (README.gentoo)
		-DBASALT_PYTHON_ENV=OFF
		# keep the binaries out of the source tree (upstream ships them to
		# $S/bin by default)
		"-DBASALT_BIN_DIR=${BUILD_DIR}/bin"
		"-DBASALT_MODELS=${models_list}"
		# the fork's release identity (its release.yml builds exactly this):
		# the single sm_86 main target. cmake/target_arch.cmake of the fork
		# accepts 80/86/89/120/121 and defaults to 120 (Blackwell), so the
		# architecture is named explicitly. BASALT_CUDA_RUNPATH is left at
		# its default (ON): on Gentoo the toolkit folder is stable
		# (/opt/cuda), the RUNPATH only helps the runtime dlopen find
		# cuBLAS (design D4).
		-DCMAKE_CUDA_ARCHITECTURES=86
		"-DCMAKE_CUDA_HOST_COMPILER=${CHOST}-gcc-${host}"
	)
	cmake_src_configure
}

src_install() {
	# The release set of tools/package_release.py - the one layout upstream
	# tests (the release archives and its quick start both use it): the
	# executables, the Python server, the data trees, the three host tools
	# and the docs. bin/, serve/ and data/ must stay siblings: `basalt
	# serve` enters the parent of its own bin/ folder and imports serve
	# from there (src/program/cli/serve.cpp). The tree is this package's
	# own (/opt/basalt-ampere): app-ai/basalt keeps /opt/basalt for the
	# Blackwell build, and the two install side by side (design D1).
	exeinto /opt/basalt-ampere/bin
	doexe "${BUILD_DIR}"/bin/basalt "${BUILD_DIR}"/bin/basalt-bench \
		"${BUILD_DIR}"/bin/basalt-device "${BUILD_DIR}"/bin/basalt-vision

	insinto /opt/basalt-ampere
	doins -r serve data docs
	# what the release archive leaves out (package_release.py SKIP_DIRS):
	# the server's tests, the web-only docs folders, the byte-code caches.
	# data/min-driver.txt goes too: a release-tooling input
	# (tools/release_manifest.py), not read at run time, and not in the
	# archive's data set (flags.toml, profiles, draft-vocab, bench).
	rm -rf "${ED}"/opt/basalt-ampere/serve/tests || die
	rm -f "${ED}"/opt/basalt-ampere/data/min-driver.txt || die
	find "${ED}"/opt/basalt-ampere -depth -name '__pycache__' -type d -exec rm -rf {} + || die
	find "${ED}"/opt/basalt-ampere/docs -maxdepth 1 -depth \
		\( -name img -o -name community -o -name assets \) -type d -exec rm -rf {} + || die

	insinto /opt/basalt-ampere/tools
	doins tools/tokenizer.py tools/model_file.py
	insinto /opt/basalt-ampere/tools/migrations
	doins tools/migrations/config_v1_to_v2.py

	insinto /opt/basalt-ampere
	doins pyproject.toml uv.lock LICENSE THIRD_PARTY_LICENSES README.md

	# The interpreter `basalt-ampere serve` and `basalt-ampere doctor` default to:
	# <root>/.venv/bin/python when it is executable (src/platform/system.cpp).
	# A symlink to the ebuild's python - no pyvenv.cfg beside it, so it is
	# not a venv and sys.prefix resolves to the system tree holding the
	# portage-installed dependencies. The link is relative (pkgcheck bans
	# the absolute form): from /opt/basalt-ampere/.venv/bin four levels up
	# reach the root.
	mkdir -p "${ED}/opt/basalt-ampere/.venv/bin" || die
	dosym "../../../../usr/bin/${EPYTHON}" "/opt/basalt-ampere/.venv/bin/python"

	# The PATH entry point (the strata/basalt convention): the binary
	# computes the tree root from its own resolved path, so a plain exec is
	# enough - the .venv symlink above answers that. dobin, not dosbin: a
	# user-facing command belongs in /usr/bin, which the default user PATH
	# carries.
	cat > "${T}"/basalt-ampere <<EOF || die
#!/bin/sh
# Gentoo wrapper for the Basalt-Ampere engine tree in /opt/basalt-ampere.
exec "${EPREFIX}/opt/basalt-ampere/bin/basalt" "\$@"
EOF
	dobin "${T}/basalt-ampere"

	# The model management tools (the app-ai/basalt pattern, adapted copies
	# with their own names and paths): the five host-facing commands in the
	# bindir, the catalog helper in the libdir (it parses the installed
	# tree, administrators do not run it directly). The catalog reads
	# docs/models/models.json of the tree above and the built-architectures
	# marker below it.
	exeinto /usr/bin
	doexe "${FILESDIR}"/basalt-ampere-list-available \
		"${FILESDIR}"/basalt-ampere-download-model \
		"${FILESDIR}"/basalt-ampere-list-installed \
		"${FILESDIR}"/basalt-ampere-models-inspect \
		"${FILESDIR}"/basalt-ampere-rm-model
	exeinto /usr/lib/basalt-ampere
	doexe "${FILESDIR}"/basalt-catalog
	# The built-architectures marker: exactly the list that went into
	# -DBASALT_MODELS, one arch per line. The management tools answer
	# "compiled in?" with it (BUILT column, the download gate); a rebuild
	# with a trimmed USE set refreshes it at merge.
	basalt_models_enabled > "${T}"/built-models || die
	insinto /usr/lib/basalt-ampere
	doins "${T}"/built-models

	# The instance state root: NOT the acct-user's home (/var/lib/basalt
	# belongs to acct-user/basalt and stays app-ai/basalt's) - this package
	# owns its own tree, basalt-ampere@ instances live below it (design D1,
	# D3). The download tool creates the per-model directories as root with
	# the service user as owner.
	keepdir /var/lib/basalt-ampere
	fowners basalt:basalt /var/lib/basalt-ampere
	fperms 0750 /var/lib/basalt-ampere

	# The service template: one instance per model, nothing enabled or
	# started by the merge (the no-auto-enable doctrine of strata/maya/basalt).
	systemd_newunit "${FILESDIR}/basalt-ampere.template.service" basalt-ampere@.service

	insinto "/usr/share/licenses/${PF}"
	doins LICENSE THIRD_PARTY_LICENSES
	dodoc README.md "${FILESDIR}/README.gentoo"
}

pkg_postinst() {
	elog "Serving this host is three explicit steps (exposure, resource use):"
	elog "  1. basalt-ampere-list-available [filter]         - what exists, what"
	elog "       this build compiled in (BUILT)"
	elog "  2. basalt-ampere-download-model <id> [--pack F]  - the pack from"
	elog "       Hugging Face (tens of GB, resumable)"
	elog "  3. systemctl enable --now basalt-ampere@<slug>   - logs:"
	elog "       journalctl -u basalt-ampere@<slug>"
	elog "Beyond the fork's catalog the community publishes .basalt packs on"
	elog "Hugging Face (STQ, abliterated, uncensored, Unbound, finetunes):"
	elog "basalt-ampere-list-available --live lists them (versions in the pack"
	elog "names; --packs), download-model installs from any (<owner>/<name>)."
	elog "One port is held by one running instance; the model packs are large"
	elog "and are not shipped with the package. app-ai/basalt (the Blackwell"
	elog "build) keeps its own tree, instances and service - the two coexist."
	# the manager must notice the new unit file; the guarded call degrades to
	# a warning when the sandbox blocks the D-Bus/private-socket hop (the
	# strata/maya/basalt arrangement)
	if [[ -d ${ROOT}/run/systemd/system ]]; then
		systemctl daemon-reload -q 2>/dev/null \
			|| ewarn "could not reach systemd; run: systemctl daemon-reload"
	fi
	systemd_update_catalog
}
