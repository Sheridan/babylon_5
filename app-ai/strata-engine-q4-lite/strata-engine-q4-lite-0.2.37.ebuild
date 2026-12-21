EAPI=8

# python3_13/14 only, the same pin as app-ai/strata: the engine's packaging
# tools (package_engine.py, stage_tuning.py) run on the profile default.
PYTHON_COMPAT=( python3_{13..14} )
inherit cmake multiprocessing python-single-r1 strata-engine

DESCRIPTION="Strata's q4_lite shape engine component (Qwen4-35B-A3B)"
HOMEPAGE="https://github.com/Niko1221/Strata"
# The whole strata family builds from the one release tarball; the distfile
# keeps the base package's name so DISTDIR holds a single copy for
# app-ai/strata, app-ai/strata-engine and app-ai/strata-engine-q4-lite (the
# three Manifests reference the same strata-${PV}.tar.gz).
SRC_URI="https://github.com/Niko1221/Strata/archive/refs/tags/v${PV}.tar.gz -> strata-${PV}.tar.gz"
S="${WORKDIR}/Strata-${PV}"

# The engine component folder embeds runtime libraries copied from the GPU
# toolkits. The NVIDIA ones are prebuilt binaries under the CUDA EULA, hence
# the NVIDIA-CUDA license; dev-util/nvidia-cuda-toolkit declares the same.
# The ROCm side (dev-util/hip and friends) builds from source and is MIT
# licensed, already covered by the unconditional MIT, so the HIP side needs
# no extra license identifier (AMD-GPU-PRO-EULA would be wrong: it covers
# AMD's binary PRO distribution, not these packages).
LICENSE="MIT cuda? ( NVIDIA-CUDA )"
SLOT="0"
KEYWORDS="~amd64"
IUSE="cuda hip vision"
# The EULA licensed CUDA runtime libraries the component folder embeds
# forbid binary redistribution and distfile mirroring; the MIT ROCm side
# carries no such restriction.
RESTRICT="cuda? ( bindist mirror )"
# Exactly one GPU backend: an engine package without one is pointless. The
# block in RDEPEND keeps the two engine packages mutually exclusive — "one
# engine at a time" (owner decision 20.12); the base package's
# REQUIRED_USE="^^ ( main-engine q4lite )" picks which one merges.
REQUIRED_USE="
	^^ ( cuda hip )
	${PYTHON_REQUIRED_USE}
"

DEPEND="
	${PYTHON_DEPS}
	cuda? ( >=dev-util/nvidia-cuda-toolkit-12.8 sys-devel/gcc )
	hip? ( >=dev-util/hip-6 )
"
# ${PYTHON_DEPS}: the python-single-r1 convention (as in app-ai/strata) — the
# eclass expects the pinned interpreter in RDEPEND. The block keeps the sibling
# engine package from sitting next to this one ("one engine at a time").
RDEPEND="
	${PYTHON_DEPS}
	!app-ai/strata-engine
"

CMAKE_USE_DIR="${S}/engine"
VISION_BUILD="${WORKDIR}/${P}_vision_build"

src_prepare() {
	# Two one-line upstream bugs of 0.2.37, patched until upstream picks the
	# fixes up (both still present on main as of 2026-12-21; reported):
	#   ngram-immintrin.patch        - the new __AVX2__ branch of
	#       bf16_dequant_row uses intrinsics while <immintrin.h> is only
	#       included under __AVX__ && !__AVX2__ (does not compile under
	#       the user's -march=native);
	#   attn-pre75-probe-args.patch - attn_pf_dev probes the PF instance
	#       with <1, 8, false, 16>, putting the literal on the bool
	#       template parameter (gcc 14/15/16 refuse; the canonical
	#       <1, 8, false, false, 16> is the launch site's own form).
	# STRATA_ATTN_PRE75_BUILT is defined for every CUDA build, so both
	# engine packages carry both patches.
	eapply "${FILESDIR}"/0.2.37/ngram-immintrin.patch
	eapply "${FILESDIR}"/0.2.37/attn-pre75-probe-args.patch
	cmake_src_prepare
}

src_configure() {
	local cuda_cmake="" cuda_host="" cuda_host_flags=""
	if use cuda; then
		# nvcc refuses host compilers newer than the toolkit was built for; the
		# boundary is read from the toolkit itself instead of a fixed slot
		local ceiling
		ceiling="$(strata_cuda_gcc_ceiling)"
		local host_gcc
		host_gcc="$(strata_cuda_host_gcc "${ceiling}")" \
			|| die "no ${CHOST}-gcc <= ${ceiling} found (nvcc accepts that range; STRATA_CUDA_HOST_GCC selects one)"
		local cuda_host="${CHOST}-gcc-${host_gcc}"
		command -v "${cuda_host}" >/dev/null 2>&1 \
			|| die "nvcc host compiler ${cuda_host} not found (set STRATA_CUDA_HOST_GCC)"
		# build the whole tree with the same gcc nvcc hosts to, so that
		# libstdc++ symbols line up at link time (cmake.eclass takes CC/CXX
		# from tc-getCC/tc-getCXX which honour these exports)
		export CC="${cuda_host}"
		export CXX="${CHOST}-g++-${host_gcc}"
		strata_cuda_archs_setup
		# read once: a later phase run by hand must fall back loudly rather than
		# build from a capability file of some earlier build
		rm -f "${STRATA_GPU_CAP_FILE}" || die
		cuda_cmake="$(strata_cuda_cmake_archs)"
		cuda_host_flags="$(strata_cuda_host_flags)"
	fi

	local mycmakeargs=(
		-DSTRATA_BUILD_TESTS=OFF
		-DSTRATA_PORTABLE=ON
		-DSTRATA_ENABLE_CUDA="$(usex cuda ON OFF)"
		-DSTRATA_ENABLE_HIP="$(usex hip ON OFF)"
		# $ORIGIN travels into the engine folder so the bundled libraries resolve
		# without LD_LIBRARY_PATH; it must cover shared objects and modules too,
		# not just the executable — the copied .so files import each other
		"-DCMAKE_EXE_LINKER_FLAGS=${LDFLAGS} -Wl,-rpath,'\$ORIGIN' -Wl,--enable-new-dtags"
		"-DCMAKE_SHARED_LINKER_FLAGS=${LDFLAGS} -Wl,-rpath,'\$ORIGIN' -Wl,--enable-new-dtags"
		"-DCMAKE_MODULE_LINKER_FLAGS=${LDFLAGS} -Wl,-rpath,'\$ORIGIN' -Wl,--enable-new-dtags"
		# upstream's shape build rule (build_cuda_linux.sh passes this triple
		# to every configure of a SHAPE run): the engine binaries must carry
		# $ORIGIN as their RUNPATH and nothing else - with only the linker
		# flags above, CMake would additionally add the toolkit folder it
		# found the runtime libraries in (/opt/cuda/...), and 0.2.28's
		# packager refuses such entries (tools/packaging/elf_check.py). The
		# runtime libraries themselves are bundled into the component, so
		# nothing has to be reachable through the build machine's folders.
		"-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON"
		"-DCMAKE_SKIP_BUILD_RPATH=OFF"
		"-DCMAKE_INSTALL_RPATH=\$ORIGIN"
	)
	use cuda && mycmakeargs+=(
		"-DCMAKE_CUDA_ARCHITECTURES=${cuda_cmake}"
		"-DCMAKE_CUDA_HOST_COMPILER=${cuda_host}"
	)
	# the user's optimisation flags for the host side of the kernels; empty
	# CXXFLAGS leaves the option out rather than handing nvcc an empty
	# -Xcompiler
	if use cuda && [[ -n ${cuda_host_flags} ]]; then
		mycmakeargs+=( "-DCMAKE_CUDA_FLAGS=${cuda_host_flags}" )
	fi

	if use hip; then
		local hip_archs
		hip_archs="$(strata_hip_archs_space)"
		hip_archs="${hip_archs// /;}"
		mycmakeargs+=( "-DCMAKE_HIP_ARCHITECTURES=${hip_archs}" )
		local rocm="${EPREFIX}/usr/lib/llvm/roc"
		if [[ -x "${rocm}/bin/clang++" ]]; then
			mycmakeargs+=(
				"-DCMAKE_HIP_COMPILER=${rocm}/bin/clang++"
				"-DCMAKE_HIP_COMPILER_ROCM_ROOT=${EPREFIX}/usr"
				"-DCMAKE_HIP_FLAGS=--rocm-path=${EPREFIX}/usr --rocm-device-lib-path=${rocm}/lib/llvm/amdgcn/bitcode"
			)
		fi
	fi

	# the shape's geometry: the same engine tree configured for q4_lite
	# (upstream's SHAPE=q4_lite build — shape_cmake on top of the arguments
	# above, the same archs, host compiler and $ORIGIN rpath rule as the main
	# build; the shape package carries no RUNPATH of this machine, only the
	# libraries beside the program).  This is the package's whole point: the
	# main tree's default geometry (flash_next) belongs to app-ai/strata-engine.
	mycmakeargs+=( -DSTRATA_GEOMETRY=q4_lite )

	cmake_src_configure

	if use vision; then
		mkdir -p "${VISION_BUILD}" || die
		local vargs=(
			-S "${S}/terminal/tools/vision"
			-B "${VISION_BUILD}"
			-G Ninja
			-DCMAKE_BUILD_TYPE=Release
			-DCMAKE_INSTALL_PREFIX="${EPREFIX}/usr"
			-DCMAKE_C_FLAGS="${CFLAGS}"
			-DCMAKE_CXX_FLAGS="${CXXFLAGS}"
			-DCMAKE_EXE_LINKER_FLAGS="${LDFLAGS} -Wl,-rpath,\$ORIGIN -Wl,--enable-new-dtags"
			-DCMAKE_SHARED_LINKER_FLAGS="${LDFLAGS} -Wl,-rpath,\$ORIGIN -Wl,--enable-new-dtags"
			-DCMAKE_MODULE_LINKER_FLAGS="${LDFLAGS} -Wl,-rpath,\$ORIGIN -Wl,--enable-new-dtags"
			# the same $ORIGIN rule as the main build (see above): the reader
			# links the CUDA runtime too, and the packager refuses a RUNPATH
			# into /opt/cuda
			-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
			-DCMAKE_SKIP_BUILD_RPATH=OFF
			-DCMAKE_INSTALL_RPATH=\$ORIGIN
			-DSTRATA_PORTABLE=ON
			-DSTRATA_VISION_METAL=OFF
			-DSTRATA_VISION_ORACLES=OFF
			-DSTRATA_VISION_CUDA="$(usex cuda ON OFF)"
			-DSTRATA_VISION_HIP="$(usex hip ON OFF)"
		)
		use cuda && vargs+=(
			"-DCMAKE_CUDA_ARCHITECTURES=${cuda_cmake}"
			"-DCMAKE_CUDA_HOST_COMPILER=${cuda_host}"
		)
		if use cuda && [[ -n ${cuda_host_flags} ]]; then
			vargs+=( "-DCMAKE_CUDA_FLAGS=${cuda_host_flags}" )
		fi
		use hip && vargs+=( "-DSTRATA_VISION_HIP_ARCHS=${hip_archs}" )
		cmake "${vargs[@]}" || die "vision configure failed"
	fi
}

src_compile() {
	# only the shipped targets, not the bench/parity programs
	local targets=( strata-gguf strata-dequant strata-plan )
	if use cuda || use hip; then
		targets+=( strata )
	fi
	cmake_src_compile "${targets[@]}"

	if use vision; then
		local vtarget=strata-vision
		use hip && vtarget=strata-vision-hip
		# the engine goes through cmake_src_compile which honours MAKEOPTS;
		# this manual second build needs --parallel or CMake compiles one file at a time
		cmake --build "${VISION_BUILD}" --parallel "$(makeopts_jobs)" \
			--target "${vtarget}" || die "vision build failed"
	fi
}

src_install() {
	# The engine-side utilities, built in every configuration: diagnostics the
	# runtime does not call (owner decision 20.12 — both engine packages carry
	# them; the RDEPEND block keeps the two from sitting next to each other, so
	# the shared /usr/bin paths never collide).
	local u found
	for u in strata-gguf strata-dequant strata-plan; do
		found="$(find "${BUILD_DIR}" -maxdepth 2 -name "${u}" -type f -perm -u+x | head -n 1)"
		[[ -n ${found} ]] && dobin "${found}"
	done

	local engine_pv
	engine_pv="$(strata_engine_pv)"

	local src="${T}/engine-component-src"
	mkdir -p "${src}" || die
	local engine_bin
	engine_bin="$(find "${BUILD_DIR}" -maxdepth 2 -name strata -type f -perm -u+x | head -n 1)"
	[[ -n ${engine_bin} ]] || die "engine binary 'strata' not found in ${BUILD_DIR}"
	cp "${engine_bin}" "${src}/strata" || die
	# bundle shared objects the build produced (rpath $ORIGIN resolves them)
	find "${BUILD_DIR}" -maxdepth 2 \( -name '*.so' -o -name '*.so.*' \) -type f \
		-exec cp -t "${src}/" {} + 2>/dev/null

	local vision_field=none
	if use vision; then
		local vtarget=strata-vision vbin
		use hip && vtarget=strata-vision-hip
		vbin="$(find "${VISION_BUILD}" -maxdepth 2 -name "${vtarget}" -type f -perm -u+x | head -n 1)"
		[[ -n ${vbin} ]] || die "strata-vision binary not found in ${VISION_BUILD}"
		cp "${vbin}" "${src}/" || die
		find "${VISION_BUILD}" -maxdepth 2 \( -name '*.so' -o -name '*.so.*' \) -type f \
			-exec cp -t "${src}/" {} + 2>/dev/null
		vision_field="$(usex cuda gpu "$(usex hip gpu cpu)")"
	fi

	# the transitive library closure and the license paperwork, one procedure
	# for the component staging (see strata_stage_prepare in the eclass)
	if use cuda; then
		local -a num_archs=( )
		local archs_json="" a
		# one arch per line, as strata_cuda_archs_setup wrote it
		mapfile -t num_archs < "${T}/cuda-arch"
		for a in "${num_archs[@]}"; do
			archs_json+="${archs_json:+,}${a}"
		done
		local cuda_ver ptx_field=false
		cuda_ver="$(nvcc --version | sed -n 's/.*release \([0-9.]*\).*/\1/p')"
		# what the component really carries: CMake embeds compute_XX PTX
		# next to the SASS unless the arch list asked for "-real"
		[[ "$(head -n 1 "${T}/cuda-ptx")" == yes ]] && ptx_field=true
		# the reader ships built for the very archs the engine was
		# compiled for; package_engine.py refuses the pair otherwise
		local vision_archs_json=""
		use vision && vision_archs_json="${archs_json//,/;}"
		cat > "${src}/BUILD.json" <<EOF || die
{
"version": "${engine_pv}",
"source": "portage",
"archs": [${archs_json}],
"ptx": ${ptx_field},
"cuda": "${cuda_ver}",
"vision": "${vision_field}",
"vision_archs": "${vision_archs_json}",
"portable": true
}
EOF
	else
		local gfx_json=""
		for a in $(strata_hip_archs_space); do
			gfx_json+="${gfx_json:+,}\"${a}\""
		done
		cat > "${src}/BUILD.json" <<EOF || die
{
"version": "${engine_pv}",
"source": "portage",
"archs": [${gfx_json}],
"vision": "${vision_field}",
"portable": true
}
EOF
	fi

	strata_stage_prepare "${src}"

	# upstream's own build check: the staged engine must admit the shape's
	# geometry (the q4_lite package's whole point)
	strata_geometry_check "${src}" q4_lite

	# package the shape component and verify it (--shape q4_lite stamps the
	# manifest's shape field and the feature words; the eclass wrapper
	# assembles the backend/arch/min-driver/search arguments, stages the hip
	# tuning first and runs package_engine.py --verify on what it wrote).  The
	# component lands in the shape's own root, the layout upstream's hand
	# install expects (shape_engine scans <components>/shapes/<shape>/engine/).
	strata_package_engine "${src}" "${ED}/usr/lib/strata/shapes/q4_lite/engine" --shape q4_lite

	# Gentoo convention: the license texts of everything the package
	# installs live under /usr/share/licenses/${PF}; the component folder
	# carries the same files for machines it gets copied to.
	dodir /usr/share/licenses/${PF}
	cp "${src}"/LICENSE* "${ED}/usr/share/licenses/${PF}/" || die
}

pkg_postinst() {
	elog "Strata's q4_lite shape engine (Qwen4-35B-A3B) was installed as a"
	elog "component folder under"
	elog "  ${EPREFIX}/usr/lib/strata/shapes/q4_lite/engine/"
	elog "With the base package (app-ai/strata) installed, its strata@.service"
	elog "registers the newest of those folders before a Qwen4 instance starts,"
	elog "whenever it is not the one registered yet (helper"
	elog "/usr/lib/strata/engine-register); other users can register it with:"
	elog "  strata components add-build ${EPREFIX}/usr/lib/strata/shapes/q4_lite/engine/<folder>"
	elog "Without app-ai/strata the component stays inert: instances need the"
	elog "base package to resolve an engine."
	elog "One engine per host: this package and app-ai/strata-engine block each"
	elog "other; switch by emerging app-ai/strata with the other engine's USE"
	elog "flag (main-engine or q4lite)."
}
