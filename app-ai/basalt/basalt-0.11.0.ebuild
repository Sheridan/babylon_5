# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# python3_13/14 only: the upstream floor is 3.12 and its ceiling is <3.15
# (pyproject.toml: the pyyaml and markupsafe wheels in uv.lock stop at 3.14),
# and both targets are the profile default on amd64 - the same pin as
# app-ai/strata and app-ai/maya.
PYTHON_COMPAT=( python3_{13..14} )
inherit cmake python-single-r1 systemd

DESCRIPTION="Local inference engine for large language models on NVIDIA Blackwell GPUs"
HOMEPAGE="https://basaltllm.com"
SRC_URI="https://github.com/jesdga95/basalt/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/basalt-${PV}"

# The engine links the CUDA runtime statically (CUDA::cudart_static): NVIDIA's
# object code travels inside every binary, hence the NVIDIA-CUDA license on
# top of upstream's MIT - the same reasoning as app-ai/strata-engine, which
# carries the runtime libraries as bundled files instead. Nothing else is
# bundled: cuBLAS/cuBLASLt are dlopen'd from the system at first use, so the
# toolkit is an RDEPEND as well.
LICENSE="MIT NVIDIA-CUDA"
SLOT="0"
KEYWORDS="~amd64"
# The model architectures compiled into the engine - upstream's
# BASALT_MODELS ids (cmake/models.cmake), one USE flag each. The overlay
# enables all of them by default through profiles/package.use; a host trims
# the set in its own package.use to cut build time (DeepSeek is the heaviest
# model upstream ships). The peer-arch flags add the expert-tier kernels for
# non-Blackwell cards (upstream defaults: off). ffmpeg only feeds the
# runtime video decode (dlopen'd, nothing on the build side).
IUSE="
	qwen4exp deepseek41 qwen35 qwen35moe hy4flash inkling2 ernie55 gemma4
	glm5next mistral5 museglimmer
	peer-ada peer-ampere ffmpeg
"
# The EULA-licensed CUDA runtime code statically linked into the binaries
# restricts binary redistribution; the NVIDIA-CUDA license group also
# carries the mirror-removal attribute pkgcheck enforces (the same
# RESTRICT set as app-ai/strata-engine), even though the distfile itself
# is plain MIT source.
RESTRICT="bindist mirror"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# upstream's BASALT_BUILTIN_MODELS, verbatim (cmake/models.cmake)
BASALT_MODELS_ALL="qwen4exp deepseek41 qwen35 qwen35moe hy4flash inkling2 ernie55 gemma4 glm5next mistral5 museglimmer"

DEPEND="
	${PYTHON_DEPS}
	>=dev-util/nvidia-cuda-toolkit-13
	sys-devel/gcc
"
# The server's python packages come from ::gentoo at the tree's versions -
# upstream pins them through uv.lock for its own .venv, which this package
# does not build (BASALT_PYTHON_ENV=OFF); the same arrangement as
# app-ai/strata and app-ai/maya. pypdf reads the PDF documents attached in
# chat (serve/api/documents.py). The toolkit stays for the runtime dlopen of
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
# marker of the management tools are the same list (design D10).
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
	# (the compact form of app-ai/strata-engine's mechanism - basalt builds
	# for one GPU capability, 120 on x86-64, so no card detection is needed:
	# cmake/target_arch.cmake rejects anything else by itself).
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
	# symbols line up at link time (the strata-engine arrangement: the cmake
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
		-DPEER_ADA="$(usex peer-ada ON OFF)"
		-DPEER_AMPERE="$(usex peer-ampere ON OFF)"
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
	# from there (src/program/cli/serve.cpp).
	exeinto /opt/basalt/bin
	doexe "${BUILD_DIR}"/bin/basalt "${BUILD_DIR}"/bin/basalt-bench \
		"${BUILD_DIR}"/bin/basalt-device "${BUILD_DIR}"/bin/basalt-vision

	insinto /opt/basalt
	doins -r serve data docs
	# what the release archive leaves out (package_release.py SKIP_DIRS):
	# the server's tests, the web-only docs folders, the byte-code caches.
	# data/min-driver.txt goes too: a release-tooling input
	# (tools/release_manifest.py), not read at run time, and not in the
	# archive's data set (flags.toml, profiles, draft-vocab, bench).
	rm -rf "${ED}"/opt/basalt/serve/tests || die
	rm -f "${ED}"/opt/basalt/data/min-driver.txt || die
	find "${ED}"/opt/basalt -depth -name '__pycache__' -type d -exec rm -rf {} + || die
	find "${ED}"/opt/basalt/docs -maxdepth 1 -depth \
		\( -name img -o -name community -o -name assets \) -type d -exec rm -rf {} + || die

	insinto /opt/basalt/tools
	doins tools/tokenizer.py tools/model_file.py
	insinto /opt/basalt/tools/migrations
	doins tools/migrations/config_v1_to_v2.py

	insinto /opt/basalt
	doins pyproject.toml uv.lock LICENSE THIRD_PARTY_LICENSES README.md

	# The interpreter `basalt serve` and `basalt doctor` default to:
	# <root>/.venv/bin/python when it is executable (src/platform/system.cpp).
	# A symlink to the ebuild's python - no pyvenv.cfg beside it, so it is
	# not a venv and sys.prefix resolves to the system tree holding the
	# portage-installed dependencies (design D4 of the change). The link is
	# relative (pkgcheck bans the absolute form): from
	# /opt/basalt/.venv/bin four levels up reach the root.
	mkdir -p "${ED}/opt/basalt/.venv/bin" || die
	dosym "../../../../usr/bin/${EPYTHON}" "/opt/basalt/.venv/bin/python"

	# The PATH entry point (the strata convention): the binary computes the
	# tree root from its own resolved path, so a plain exec is enough - no
	# --python juggling, the .venv symlink above answers that. dobin, not
	# dosbin: a user-facing command belongs in /usr/bin, which the default
	# user PATH carries.
	cat > "${T}"/basalt <<EOF || die
#!/bin/sh
# Gentoo wrapper for the Basalt engine tree in /opt/basalt.
exec "${EPREFIX}/opt/basalt/bin/basalt" "\$@"
EOF
	dobin "${T}/basalt"

	# The model management tools (the strata/maya pattern): the five
	# host-facing commands in the bindir, the catalog helper in the libdir
	# (it parses the installed tree, administrators do not run it directly).
	# The catalog reads docs/models/models.json of the tree above and the
	# built-architectures marker below it.
	exeinto /usr/bin
	doexe "${FILESDIR}"/basalt-list-available \
		"${FILESDIR}"/basalt-download-model \
		"${FILESDIR}"/basalt-list-installed \
		"${FILESDIR}"/basalt-models-inspect \
		"${FILESDIR}"/basalt-rm-model
	exeinto /usr/lib/basalt
	doexe "${FILESDIR}"/basalt-catalog
	# The built-architectures marker: exactly the list that went into
	# -DBASALT_MODELS, one arch per line. The management tools answer
	# "compiled in?" with it (BUILT column, the download gate); a rebuild
	# with a trimmed USE set refreshes it at merge (design D10).
	basalt_models_enabled > "${T}"/built-models || die
	insinto /usr/lib/basalt
	doins "${T}"/built-models

	# The service template: one instance per model, nothing enabled or
	# started by the merge (the no-auto-enable doctrine of strata/maya).
	systemd_newunit "${FILESDIR}/basalt.template.service" basalt@.service

	insinto "/usr/share/licenses/${PF}"
	doins LICENSE THIRD_PARTY_LICENSES
	dodoc README.md "${FILESDIR}/README.gentoo"
}

pkg_postinst() {
	elog "Serving this host is three explicit steps (exposure, resource use):"
	elog "  1. basalt-list-available [filter]        - what exists, what this"
	elog "                                             build compiled in (BUILT)"
	elog "  2. basalt-download-model <id> [--pack F] - the pack from Hugging Face"
	elog "                                             (tens of GB, resumable)"
	elog "  3. systemctl enable --now basalt@<slug>  - logs: journalctl -u"
	elog "                                             basalt@<slug>"
	elog "One port is held by one running instance; the model packs are large"
	elog "and are not shipped with the package."
	# the manager must notice the new unit file; the guarded call degrades to
	# a warning when the sandbox blocks the D-Bus/private-socket hop (the
	# strata/maya arrangement)
	if [[ -d ${ROOT}/run/systemd/system ]]; then
		systemctl daemon-reload -q 2>/dev/null \
			|| ewarn "could not reach systemd; run: systemctl daemon-reload"
	fi
	systemd_update_catalog
}
