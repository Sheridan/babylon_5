EAPI=8

# python3_13/14 only: dev-python/textual (USE=monitor) supports nothing else,
# and both targets are the profile default on amd64.
PYTHON_COMPAT=( python3_{13..14} )
inherit cmake multiprocessing python-single-r1 systemd

DESCRIPTION="Local-first LLM workstation: C++ inference engine, CLI and local web server"
HOMEPAGE="https://github.com/Niko1221/Strata"
SRC_URI="https://github.com/Niko1221/Strata/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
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
# monitor is enabled by default through profiles/package.use of this overlay
# (EAPI 8 has no IUSE_DEFAULTS).
IUSE="cuda hip vision monitor"
# The EULA licensed CUDA runtime libraries the component folder embeds
# forbid binary redistribution and distfile mirroring; the MIT ROCm side
# carries no such restriction.
RESTRICT="cuda? ( bindist mirror )"
REQUIRED_USE="
	?? ( cuda hip )
	${PYTHON_REQUIRED_USE}
"

DEPEND="
	${PYTHON_DEPS}
	acct-group/strata
	cuda? ( >=dev-util/nvidia-cuda-toolkit-12.8 sys-devel/gcc )
	hip? ( >=dev-util/hip-6 )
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
"

CMAKE_USE_DIR="${S}/engine"
VISION_BUILD="${WORKDIR}/${P}_vision_build"
# The engine of the q4_lite shape (Qwen4-35B-A3B) needs one more build, only
# when a GPU backend is enabled (drift audit 1.2a): the main tree configured
# for the shape's geometry (program `strata`, the qwen4exp engine every Qwen4
# case runs on).  Upstream's one-engine decision (owner, 2026-12-14, release
# 0.2.32): on cuda every Qwen4 case - the .strata tiers and the GGUF builds
# alike - runs on that `strata` (the .strata tiers through its Q4S main route),
# and a cuda q4_lite package must not hold the standalone host: upstream's
# package_engine.py refuses one there (Q4LITE_PACKAGE_BACKENDS), as
# build_cuda_linux.sh stopped building it (Q4LITE_IN_CUDA_PACKAGE=0).  The
# standalone project engine/src/q4lite (program `strata-q4-lite`, the host of
# the .strata builds; the main tree's CMake never builds it) is built for hip
# only, where the shape component still carries it.  One binary cannot serve
# both geometries: the kernels are compiled per shape.
Q4LITE_BUILD="${WORKDIR}/${P}_q4lite_build"
Q4HOST_BUILD="${WORKDIR}/${P}_q4host_build"

strata_hip_archs_space() {
	local a="${STRATA_HIP_ARCHS:-gfx1100 gfx1201}"
	echo "${a//;/ }"
}

STRATA_GPU_CAP_FILE="${T%/*}/strata-gpu-cap"

strata_gpu_caps_read() {
	# the compute capabilities of this PC's GPUs, one per line ("120"); empty
	# when the GPU cannot be read.  Only pkg_pretend may call this: the phases
	# it hands over to run as the portage user inside the sandbox, where
	# nvidia-smi answers "Failed to initialize NVML: Insufficient Permissions"
	# and cuInit returns 304 (both measured on a host with a visible RTX 5080)
	local caps=""
	if command -v nvidia-smi >/dev/null 2>&1; then
		caps="$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>/dev/null \
			| tr -d '. \r' | grep -E '^[0-9]+$')"
	fi
	if [[ -z ${caps} ]] && command -v python3 >/dev/null 2>&1; then
		caps="$(python3 - <<'PY' 2>/dev/null
import ctypes
try:
	cu = ctypes.CDLL("libcuda.so.1")
except OSError:
	cu = None
if cu is not None and cu.cuInit(0) == 0:
	count = ctypes.c_int()
	cu.cuDeviceGetCount(ctypes.byref(count))
	for i in range(count.value):
		major, minor = ctypes.c_int(), ctypes.c_int()
		one = cu.cuDeviceGetAttribute(ctypes.byref(major), 75, i)
		two = cu.cuDeviceGetAttribute(ctypes.byref(minor), 76, i)
		if one == 0 and two == 0:
			print(major.value * 10 + minor.value)
PY
)"
	fi
	[[ -n ${caps} ]] && echo "${caps}" | sort -un
}

strata_stage_prepare() {
	# Prepare one component staging for packaging: the transitive library
	# closure and the license paperwork, identical for the main engine and
	# the shape component. binary_deps only accepts glibc/libstdc++ and
	# driver libraries as "OS provided", so every other imported runtime
	# (CUDA/ROCm) must travel inside the component; the closure is copied
	# from the toolkits, in rounds, until the check (library_check.py, the
	# same notion of "OS provided" as package_engine.py's --verify) is clean.
	local src="$1"
	local -a lib_roots=( )
	use cuda && lib_roots+=( "/opt/cuda/targets/${CHOST%%-*}-linux/lib" /opt/cuda/lib64 )
	use hip && lib_roots+=( /opt/rocm/lib /opt/rocm/lib/llvm/lib )
	local missing name dir round
	for round in 1 2 3 4 5 6 7 8; do
		missing="$( "${PYTHON}" "${FILESDIR}/library_check.py" "${S}/tools/packaging" "${src}" )" \
			|| die "library coverage check failed"
		[[ -z ${missing} ]] && break
		while IFS= read -r name; do
			[[ -n ${name} ]] || continue
			local hit=""
			for dir in "${lib_roots[@]}"; do
				[[ -e ${dir}/${name} ]] && { hit="${dir}/${name}"; break; }
			done
			[[ -n ${hit} ]] || die "cannot bundle ${name}: not under ${lib_roots[*]}"
			cp -L --remove-destination "${hit}" "${src}/${name}" || die
		done <<< "${missing}"
		[[ ${round} -eq 8 ]] && die "library closure did not converge"
	done

	# License paperwork. The closure copied EULA/MIT runtime libraries into
	# the component, and package_engine.py packages top-level LICENSE* files,
	# so the texts travel inside the component folder (it may be copied to
	# other machines). ${src}/LICENSE-BUNDLED.txt inventories every .so:
	# built in-tree (MIT) or copied from a toolkit (its license group).
	cp "${S}/LICENSE" "${src}/LICENSE.txt" || die
	local -a notice_stems=( )
	local notice stem
	for notice in "${S}"/tools/packaging/notices/*.txt; do
		stem="$(basename "${notice}" .txt)"
		# upstream notice only when that library is actually bundled
		local -a notice_hits=( "${src}/${stem}".so* )
		if [[ -e ${notice_hits[0]} ]]; then
			cp "${notice}" "${src}/LICENSE-${stem}.txt" || die
			notice_stems+=( "${stem}" )
		fi
	done
	local -a bundled_own=( ) bundled_cuda=( ) bundled_rocm=( ) bundled_notice=( )
	local so origin name hit
	for so in "${src}"/*.so*; do
		# *.so* also matches versioned SONAMEs such as libcublas.so.13
		[[ -e ${so} ]] || continue
		name="$(basename "${so}")"
		origin=""
		for dir in "${lib_roots[@]}"; do
			[[ -e ${dir}/${name} ]] && { origin="${dir}"; break; }
		done
		hit=""
		for stem in "${notice_stems[@]}"; do
			[[ ${name} == "${stem}".so* ]] && { hit=${stem}; break; }
		done
		if [[ -n ${hit} ]]; then
			bundled_notice+=( "${name} (see LICENSE-${hit}.txt)" )
		elif [[ -z ${origin} ]]; then
			bundled_own+=( "${name}" )
		elif use cuda; then
			bundled_cuda+=( "${name} (from ${origin})" )
		else
			bundled_rocm+=( "${name} (from ${origin})" )
		fi
	done
	{
		echo "Contents of this Strata engine component folder:"
		echo
		echo "Strata engine, helpers and own shared libraries - MIT license"
		# one printf: with an empty array a bare format would print a tab
		printf '\t%s\n' 'LICENSE.txt' "${bundled_own[@]}"
		if [[ ${#bundled_cuda[@]} -gt 0 ]]; then
			echo
			echo "Shared libraries copied from dev-util/nvidia-cuda-toolkit -"
			echo "NVIDIA CUDA EULA (license group NVIDIA-CUDA), full text in"
			echo "LICENSE-CUDA-EULA.txt:"
			printf '\t%s\n' "${bundled_cuda[@]}"
		fi
		if [[ ${#bundled_rocm[@]} -gt 0 ]]; then
			echo
			echo "Shared libraries copied from the ROCm packages (dev-util/hip"
			echo "and friends), built from source and MIT licensed:"
			printf '\t%s\n' "${bundled_rocm[@]}"
		fi
		if [[ ${#bundled_notice[@]} -gt 0 ]]; then
			echo
			echo "System libraries bundled for portability, carrying their"
			echo "upstream notices (written by the toolkit's packaging tools):"
			printf '\t%s\n' "${bundled_notice[@]}"
		fi
	} > "${src}/LICENSE-BUNDLED.txt" || die
	if use cuda; then
		# the EULA text of the very toolkit that built the libraries; the
		# fallback keeps the component carrying a pointer if a toolkit
		# variant ever stops shipping the file
		if [[ -r /opt/cuda/EULA.txt ]]; then
			cp /opt/cuda/EULA.txt "${src}/LICENSE-CUDA-EULA.txt" || die
		else
			ewarn "dev-util/nvidia-cuda-toolkit shipped no /opt/cuda/EULA.txt;"
			ewarn "the component only carries a reference to the NVIDIA-CUDA"
			ewarn "license text managed by the license-tools eclasses."
			{
				echo 'The bundled CUDA runtime libraries are licensed under the'
				echo 'NVIDIA CUDA EULA, license group "NVIDIA-CUDA" of the Gentoo'
				echo 'license manager; the full text ships with the Gentoo'
				echo 'repository under licenses/NVIDIA-CUDA.'
			} > "${src}/LICENSE-CUDA-EULA.txt" || die
		fi
	fi
}

strata_hip_tuning() {
	# 0.2.28's package_engine.py refuses an AMD package (any shape but the
	# custom runners) whose BUILD.json does not name its hipBLASLt or whose
	# tuning/ tables do not match: tools/packaging/stage_tuning.py reads the
	# version from the ROCm tree's hipblaslt header, copies the tables
	# upstream's tools/hip carries for that version and the archs into
	# <stage>/tuning/ and stamps hipblaslt_version into <stage>/BUILD.json.
	# An architecture without a table keeps plain hipBLAS, as upstream's own
	# release builds do (no --expect). Call after BUILD.json is written.
	local root rocm=""
	for root in "${EPREFIX}/usr" /opt/rocm "${EPREFIX}/usr/lib/llvm/roc"; do
		[[ -r "${root}/include/hipblaslt/hipblaslt-version.h" ]] && { rocm="${root}"; break; }
	done
	[[ -n ${rocm} ]] || die "no include/hipblaslt/hipblaslt-version.h under"
		"${EPREFIX}/usr or /opt/rocm (dev-libs/hipblaslt?)"
	local stage
	for stage in "$@"; do
		"${PYTHON}" "${S}/tools/packaging/stage_tuning.py" \
			--stage "${stage}" \
			--archs "$(strata_hip_archs_space)" \
			--rocm "${rocm}" || die "stage_tuning failed for ${stage}"
	done
}

pkg_pretend() {
	use cuda || return 0
	# an explicit list is the answer already; nothing to detect
	[[ -n ${STRATA_CUDA_ARCHS:-} ]] && return 0
	# the value has to travel out of this phase, and ${T} itself will be
	# recreated before src_unpack, so it goes one level up: the build folder
	# lives until the merge is over
	local caps
	caps="$(strata_gpu_caps_read)"
	if [[ -z ${caps} ]]; then
		ewarn "Could not read a compute capability from this PC's GPUs."
		ewarn "Set STRATA_CUDA_ARCHS (e.g. in /etc/portage/package.env) to build"
		ewarn "for this card only; otherwise a fallback list of architectures is used."
	fi
	if [[ -w ${T%/*} ]]; then
		addwrite "${T%/*}"
		printf '%s\n' "${caps:-unknown}" > "${STRATA_GPU_CAP_FILE}" || die
	fi
}

strata_cuda_archs_setup() {
	# writes ${T}/cuda-arch (one numeric arch per line) and ${T}/cuda-ptx
	# ("yes" when PTX code ships next to the SASS of every arch)
	local -a archs=( )
	if [[ -n ${STRATA_CUDA_ARCHS:-} ]]; then
		local a
		for a in ${STRATA_CUDA_ARCHS//;/ }; do archs+=( "${a#compute_}" ); done
	elif [[ -s ${STRATA_GPU_CAP_FILE} && $(head -n 1 "${STRATA_GPU_CAP_FILE}") != "unknown" ]]; then
		# read by pkg_pretend, where the GPU is reachable
		mapfile -t archs < "${STRATA_GPU_CAP_FILE}"
	else
		ewarn "STRATA_CUDA_ARCHS is unset and no NVIDIA GPU was visible to the"
		ewarn "build; compiling for the list 80;86;89;120 instead of this PC's"
		ewarn "card. Set STRATA_CUDA_ARCHS (e.g. in /etc/portage/package.env)"
		ewarn "to build for this card only."
		archs=( 80 86 89 120 )
	fi
	printf '%s\n' "${archs[@]}" > "${T}/cuda-arch" || die
	printf '%s\n' "${STRATA_CUDA_PTX:-no}" > "${T}/cuda-ptx" || die
}

strata_cuda_cmake_archs() {
	# the -DCMAKE_CUDA_ARCHITECTURES value for the archs of ${T}/cuda-arch:
	# every arch gets "-real" (SASS only, no PTX) unless STRATA_CUDA_PTX=yes
	# asks for it — a bare arch makes CMake embed compute_XX PTX next to the
	# SASS, which is code this PC never runs
	local a ptx out=""
	[[ -s ${T}/cuda-ptx ]] && ptx="$(head -n 1 "${T}/cuda-ptx")"
	for a in $(cat "${T}/cuda-arch"); do
		[[ ${ptx} == yes ]] || a="${a}-real"
		out+="${out:+;}${a}"
	done
	echo "${out}"
}

strata_cuda_gcc_ceiling() {
	# the newest GNU C++ the installed nvcc accepts: nvcc refuses host
	# compilers past a version it was built against, and states that version
	# in its own header ("#error unsupported GNU version" guard)
	local header ceiling=""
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
		ewarn "assuming gcc <= ${ceiling}. Override with STRATA_CUDA_HOST_GCC."
	fi
	echo "${ceiling}"
}

strata_cuda_host_gcc() {
	# the installed ${CHOST}-gcc to hand nvcc: the newest one the toolkit
	# accepts, so a machine with only a newer gcc slot still builds
	local ceiling="$1" n
	if [[ -n ${STRATA_CUDA_HOST_GCC:-} ]]; then
		command -v "${CHOST}-gcc-${STRATA_CUDA_HOST_GCC}" >/dev/null 2>&1 || return 2
		echo "${STRATA_CUDA_HOST_GCC}"
		return 0
	fi
	for (( n = ceiling; n >= 11; n-- )); do
		if command -v "${CHOST}-gcc-${n}" >/dev/null 2>&1; then
			echo "${n}"
			return 0
		fi
	done
	return 1
}

strata_cuda_host_flags() {
	# CXXFLAGS tokens wrapped for nvcc: nvcc reads its own flags, not CXXFLAGS,
	# and rejects "-march=native" outright ("Unknown option"), so the user's
	# flags travel inside -Xcompiler.  Optimisation and instruction-set flags
	# only: linker flags, LTO and anything else nvcc's driver does not forward
	# would break the compile, and upstream keeps its own ISA floor for the
	# host side of the kernels (it appends its -Xcompiler list after ours)
	local f out=""
	for f in ${CXXFLAGS}; do
		case "${f}" in
			-flto*|-fuse-ld*|-Wl,*) continue ;;
			-march*|-mtune*|-O*|-pipe|-f*) ;;
			*) continue ;;
		esac
		out+="${out:+,}${f}"
	done
	[[ -n ${out} ]] && printf '%s\n' "-Xcompiler=${out}"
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

	if use cuda || use hip; then
		# The engine of the q4_lite shape: the main tree again, configured for
		# the shape's geometry (upstream's SHAPE=q4_lite build: shape_cmake
		# plus the same archs, host compiler and $ORIGIN rpath rule as the
		# main build - the shape package carries no RUNPATH of this machine,
		# only libraries beside the program). mycmakeargs already holds every
		# argument the two trees share.
		mkdir -p "${Q4LITE_BUILD}" || die
		cmake -G Ninja -DCMAKE_BUILD_TYPE=Release \
			-S "${S}/engine" -B "${Q4LITE_BUILD}" \
			"${mycmakeargs[@]}" -DSTRATA_GEOMETRY=q4_lite \
			|| die "q4_lite engine configure failed"
	fi

	if use hip; then
		# The standalone host of the .strata builds (engine/src/q4lite: its own
		# CMake project), built for hip only: the one-engine decision keeps it
		# out of every other backend's package, and package_engine.py refuses
		# it in one (see the Q4LITE_BUILD comment above). The bundled zstd
		# decoder and the STRATA_GGUF_MAIN_DISABLED define are what upstream's
		# release passes (a second main() from gguf_reader.cpp would otherwise
		# link in).
		local host_args=(
			-S "${S}/engine/src/q4lite"
			-B "${Q4HOST_BUILD}"
			-G Ninja
			-DCMAKE_BUILD_TYPE=Release
			-DQ4LITE_VENDORED_ZSTD=ON
			-DCMAKE_C_FLAGS="${CFLAGS}"
			"-DCMAKE_CXX_FLAGS=${CXXFLAGS} -DSTRATA_GGUF_MAIN_DISABLED=1"
			"-DCMAKE_EXE_LINKER_FLAGS=${LDFLAGS} -Wl,-rpath,\$ORIGIN -Wl,--enable-new-dtags"
			"-DCMAKE_SHARED_LINKER_FLAGS=${LDFLAGS} -Wl,-rpath,\$ORIGIN -Wl,--enable-new-dtags"
			# the same $ORIGIN rule as the main build (see above): upstream
			# passes the triple to its standalone q4lite configure too
			-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
			-DCMAKE_SKIP_BUILD_RPATH=OFF
			-DCMAKE_INSTALL_RPATH=\$ORIGIN
			# the same sources through the hip_compat shim (Q4LITE_HIP sets
			# CMAKE_HIP_ARCHITECTURES from Q4LITE_HIP_ARCH)
			-DQ4LITE_HIP=ON "-DQ4LITE_HIP_ARCH=${hip_archs}"
		)
		local rocm="${EPREFIX}/usr/lib/llvm/roc"
		if [[ -x "${rocm}/bin/clang++" ]]; then
			host_args+=(
				"-DCMAKE_HIP_COMPILER=${rocm}/bin/clang++"
				"-DCMAKE_HIP_COMPILER_ROCM_ROOT=${EPREFIX}/usr"
				"-DCMAKE_HIP_FLAGS=--rocm-path=${EPREFIX}/usr --rocm-device-lib-path=${rocm}/lib/llvm/amdgcn/bitcode"
			)
		fi
		cmake "${host_args[@]}" || die "strata-q4-lite configure failed"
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
		# the main engine goes through cmake_src_compile which honours MAKEOPTS;
		# this manual second build needs --parallel or CMake compiles one file at a time
		cmake --build "${VISION_BUILD}" --parallel "$(makeopts_jobs)" \
			--target "${vtarget}" || die "vision build failed"
	fi

	if use cuda || use hip; then
		# the shape engine (`strata` at the q4_lite geometry), the one program
		# the cuda shape component carries (one engine)
		cmake --build "${Q4LITE_BUILD}" --parallel "$(makeopts_jobs)" \
			--target strata || die "q4_lite engine build failed"
	fi

	if use hip; then
		# the standalone host, the second program the hip shape component
		# carries (upstream keeps it for AMD alone)
		cmake --build "${Q4HOST_BUILD}" --parallel "$(makeopts_jobs)" \
			--target strata-q4-lite || die "strata-q4-lite build failed"
	fi
}

src_install() {
	# the Terminal: CLI, Control, the API server and its web assets.
	# The whole tree ships: strata.py and serve/ reach into tools/ and
	# data/ at runtime, so trimming needs upstream guarantees we lack.
	insinto /usr/share/strata
	doins -r "${S}"/terminal/.
	fperms 0755 /usr/share/strata/bin/strata

	cat > "${T}/strata" <<EOF || die
#!/bin/sh
# Gentoo wrapper for Strata's launcher: pin the interpreter to the one
# selected by PYTHON_TARGETS unless the user overrides STRATA_PYTHON.
STRATA_PYTHON="\${STRATA_PYTHON:-${PYTHON}}"
export STRATA_PYTHON
exec "${EPREFIX}/usr/share/strata/bin/strata" "\$@"
EOF
	dobin "${T}/strata"

	# engine-side utilities, built in every configuration
	local u found
	for u in strata-gguf strata-dequant strata-plan; do
		found="$(find "${BUILD_DIR}" -maxdepth 2 -name "${u}" -type f -perm -u+x | head -n 1)"
		[[ -n ${found} ]] && dobin "${found}"
	done

	if use cuda || use hip; then
		local engine_pv
		engine_pv="$(sed -n 's/^project(strata VERSION \([0-9.]*\).*/\1/p' "${S}/engine/CMakeLists.txt")"
		[[ -n ${engine_pv} ]] || die "could not read the engine version from engine/CMakeLists.txt"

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

		# the transitive library closure and the license paperwork, one
		# procedure for both component stagings (see strata_stage_prepare)
		strata_stage_prepare "${src}"

		local -a arch_args=( ) min_driver=( )
		local backend=cuda archs_json="" a
		if use cuda; then
			local -a num_archs=( )
			# one arch per line, as strata_cuda_archs_setup wrote it
			mapfile -t num_archs < "${T}/cuda-arch"
			for a in "${num_archs[@]}"; do
				arch_args+=( --arch "sm_${a}" )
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
			# floor for the NVIDIA driver the component needs; override per
			# machine with STRATA_NVIDIA_DRIVER (e.g. in /etc/portage/env/) when
			# the component is built against a newer CUDA userland than default
			# (upstream's own 0.1.81 packages record 580.65 for cuda13 and 575.51
			# for cuda12; the default stays the R570 floor this package has carried)
			min_driver=( --min-driver "nvidia=${STRATA_NVIDIA_DRIVER:-570.124.06}" )
		else
			backend=hip
			local gfx_json=""
			for a in $(strata_hip_archs_space); do
				arch_args+=( --arch "${a}" )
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

		local -a search_args=()
		use cuda && search_args+=( --search "/opt/cuda/targets/${CHOST%%-*}-linux/lib" --search /opt/cuda/lib64 )
		use hip && search_args+=( --search /opt/rocm/lib )

		if use hip; then
			# package_engine.py refuses an AMD package whose BUILD.json does
			# not name its hipBLASLt: stamp it in and copy the tuning tables
			# (strata_hip_tuning), for this staging and the shape's below
			strata_hip_tuning "${src}"
		fi

		"${PYTHON}" "${S}/tools/packaging/package_engine.py" \
			--src "${src}" \
			--backend "${backend}" \
			--version "${engine_pv}" \
			"${arch_args[@]}" \
			"${min_driver[@]}" \
			"${search_args[@]}" \
			--out "${ED}/usr/lib/strata/engine" || die "package_engine.py failed"

		# The shape component (id strata-q4-lite): the Qwen4 engine beside the
		# main one. It lives in its own root, the layout upstream's hand
		# install expects (shape_engine scans <components>/shapes/<shape>/
		# engine/<package>/): the package folder name does not carry the
		# shape, so a shape engine inside the engine root would be both a name
		# collision and one of the mistakes shape_engine.hand_install_note
		# names ("a shape engine in the Strata engine's own folder").
		local src2="${T}/q4lite-component-src"
		mkdir -p "${src2}" || die
		local shape_bin
		shape_bin="$(find "${Q4LITE_BUILD}" -maxdepth 2 -name strata -type f -perm -u+x | head -n 1)"
		[[ -n ${shape_bin} ]] || die "q4_lite engine binary 'strata' not found in ${Q4LITE_BUILD}"
		cp "${shape_bin}" "${src2}/strata" || die
		if use hip; then
			# the standalone host: the second program of the hip shape
			# component (the one-engine decision keeps it out of the cuda one)
			local host_bin
			host_bin="$(find "${Q4HOST_BUILD}" -maxdepth 2 -name strata-q4-lite -type f -perm -u+x | head -n 1)"
			[[ -n ${host_bin} ]] || die "strata-q4-lite binary not found in ${Q4HOST_BUILD}"
			cp "${host_bin}" "${src2}/strata-q4-lite" || die
		fi
		# in-tree shared libraries of the shape engine, as the main staging
		find "${Q4LITE_BUILD}" -maxdepth 2 \( -name '*.so' -o -name '*.so.*' \) -type f \
			-exec cp -t "${src2}/" {} + 2>/dev/null
		# the picture reader rides inside the shape component too: a Qwen4
		# model wants the reader of its own engine (setup.py runs the reader
		# from the shape component), built for the very archs above, as
		# package_engine.py checks
		if use vision; then
			local svtarget=strata-vision svbin
			use hip && svtarget=strata-vision-hip
			svbin="$(find "${VISION_BUILD}" -maxdepth 2 -name "${svtarget}" -type f -perm -u+x | head -n 1)"
			[[ -n ${svbin} ]] || die "strata-vision binary not found in ${VISION_BUILD}"
			cp "${svbin}" "${src2}/" || die
			find "${VISION_BUILD}" -maxdepth 2 \( -name '*.so' -o -name '*.so.*' \) -type f \
				-exec cp -t "${src2}/" {} + 2>/dev/null
		fi
		strata_stage_prepare "${src2}"

		# upstream's own build checks (shape_build.sh): the staged engine must
		# admit the shape's geometry, and the hip staging its host's version
		local said
		said="$(env LD_LIBRARY_PATH="${src2}" "${src2}/strata" --geometry 2>/dev/null | head -n 1)"
		[[ ${said} == q4_lite ]] || die "the staged engine says --geometry '${said}', not q4_lite"
		if use hip; then
			said="$(env LD_LIBRARY_PATH="${src2}" "${src2}/strata-q4-lite" --version 2>/dev/null | head -n 1)"
			[[ ${said} == "strata-q4-lite ${engine_pv}" ]] \
				|| die "strata-q4-lite --version says '${said}', not 'strata-q4-lite ${engine_pv}'"
		fi

		# the same BUILD.json as the main component: the same machine, version
		# and arch list (package_engine.py writes the manifest's "shape" field
		# itself, from --shape below)
		cp "${src}/BUILD.json" "${src2}/BUILD.json" || die
		if use hip; then
			strata_hip_tuning "${src2}"
		fi

		# the host rides along only in the hip package: the one-engine decision
		# keeps it out of the cuda one, and package_engine.py refuses a cuda
		# q4_lite package that holds it (Q4LITE_PACKAGE_BACKENDS)
		local -a shape_include=( )
		use hip && shape_include+=( --include strata-q4-lite )
		"${PYTHON}" "${S}/tools/packaging/package_engine.py" \
			--src "${src2}" \
			--backend "${backend}" \
			--version "${engine_pv}" \
			"${arch_args[@]}" \
			"${min_driver[@]}" \
			"${search_args[@]}" \
			--shape q4_lite \
			"${shape_include[@]}" \
			--out "${ED}/usr/lib/strata/shapes/q4_lite/engine" \
			|| die "shape package_engine.py failed"

		local comp
		for comp in "${ED}"/usr/lib/strata/engine/*/ \
			"${ED}"/usr/lib/strata/shapes/*/engine/*/; do
			"${PYTHON}" "${S}/tools/packaging/package_engine.py" --verify "${comp%/}" \
				|| die "engine component verification failed"
		done

		# Gentoo convention: the license texts of everything the package
		# installs live under /usr/share/licenses/${PF}; the component folder
		# carries the same files for machines it gets copied to.
		dodir /usr/share/licenses/${PF}
		# both stagings carry the same upstream licenses (the same tree):
		# a single cp over both globs would refuse its own duplicates as
		# "will not overwrite just-created", so the shape's files are copied
		# only when they are not there yet
		cp "${src}"/LICENSE* "${ED}/usr/share/licenses/${PF}/" || die
		for l in "${src2}"/LICENSE*; do
			[[ -e "${ED}/usr/share/licenses/${PF}/${l##*/}" ]] \
				|| cp "${l}" "${ED}/usr/share/licenses/${PF}/" || die
		done
	elif use vision; then
		# no engine folder would carry the picture reader, so ship it to a
		# documented system location; copy it into an engine folder to use it
		local vbin
		vbin="$(find "${VISION_BUILD}" -maxdepth 2 -name strata-vision -type f -perm -u+x | head -n 1)"
		[[ -n ${vbin} ]] || die "strata-vision binary not found in ${VISION_BUILD}"
		into /usr/lib/strata/vision
		dobin "${vbin}"
	fi

	# System service: a templated unit (one unit per model instance, started
	# explicitly - the template has no [Install] section), the env file the
	# per-instance copies are made from, and the host-facing model tools.
	# Engine registration is the helper's job (runtime decision), so the unit
	# needs no build-time templating. Deliberately no static strata.service
	# and no /etc/strata/strata.json: which model serves the host is a host
	# decision, and the one host port (8080 by default) can only be held by
	# one instance at a time.
	if use cuda || use hip; then
		# The helper runs as an ExecStartPre of strata@.service, i.e. under
		# User=strata - a sandboxed non-root user cannot execute files under
		# /usr/bin in this configuration (the same reason the engine folder
		# lives under /usr/lib), so it belongs to the libdir, not the bindir.
		#
		# The manifest refresher sits next to it although only root runs it
		# (pkg_preinst, and by hand on a staged image or an unpacked package).
		# It is written here rather than shipped as an aux file on purpose: the
		# only variables pointing at the package directory are ${FILESDIR} and
		# ${EBUILD}, and pkgcheck's EbuildReservedName bans referring to either
		# of them; files/ is also close to the 50 KiB cap pkgcheck enforces on
		# it. This is therefore the one and only copy of the logic - the copy
		# written here is the copy installed and executed. Its indentation is
		# tabs and it has no double blank lines because it lives inside an
		# ebuild, which is linted for whitespace rather than for PEP 8.
		exeinto /usr/lib/strata
		newexe "${FILESDIR}/strata-engine-register" engine-register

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
	fi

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
	# stored without it and installed under the name systemd expects.
	systemd_newunit "${FILESDIR}/strata.template.service" strata@.service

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

	# files/ as a whole is capped by pkgcheck at 50 KiB (TotalSizeViolation) and
	# this package's aux files are close to that limit, so keep this README
	# compact and check `du -b app-ai/strata/files` after growing it.
	dodoc "${S}/README.md" "${FILESDIR}/README.gentoo"
}

pkg_preinst() {
	# Portage strips the engine binaries and splits their debug info at the end
	# of the install phase, which is after package_engine.py wrote the component
	# manifest: the recorded sizes and hashes stop describing the bytes that get
	# installed, and strata refuses such a component when it starts it. The
	# manifest is refreshed here rather than in pkg_postinst because the package
	# database digests are taken after this phase, so the installed files, the
	# manifest beside them and /var/db/pkg agree (measured 29.11: a file
	# rewritten in pkg_preinst matches its CONTENTS digest, a file rewritten in
	# pkg_postinst does not). ${ED} at this point already holds the stripped
	# bytes, and splitdebug files are in the image too.
	local engine_dir="${ED}/usr/lib/strata/engine"
	[[ -d ${engine_dir} ]] || return 0

	# pkg_* phases get no ${FILESDIR}, so the refresher is the copy this package
	# installs; the cuda|hip condition that installed it is implied by the
	# component folder above being there
	local refresher="${ED}/usr/lib/strata/manifest-refresh"
	[[ -x ${refresher} ]] || die "missing ${refresher##*/} in the installed image"

	# ${PYTHON} is a build-time value (the eclass sets it in pkg_setup only, and
	# not at all for binary merges); the script needs stdlib json+hashlib, so the
	# interpreter the target system already runs is enough
	local py
	py="$(command -v python3 || true)"
	[[ -n ${py} ]] || py="${EPREFIX}/usr/bin/python3"
	[[ -x ${py} ]] || die "python3 is required to refresh the engine component manifest"

	"${py}" "${refresher}" "${engine_dir}" \
		|| die "engine component manifest refresh failed"

	# the shape components (strata-q4-lite and any later model shape) carry
	# the same estrip problem: one engine root per shape, the same refresh
	local shape_engine_dir
	for shape_engine_dir in "${ED}"/usr/lib/strata/shapes/*/engine; do
		[[ -d ${shape_engine_dir} ]] || continue
		"${py}" "${refresher}" "${shape_engine_dir}" \
			|| die "shape component manifest refresh failed"
	done
}

pkg_postinst() {
	if use cuda || use hip; then
		elog "Strata's engine was installed as a component folder under"
		elog "  ${EPREFIX}/usr/lib/strata/engine/"
		elog "strata@.service registers the newest of those folders before an"
		elog "instance starts, whenever it is not the one registered yet"
		elog "(helper /usr/lib/strata/engine-register); other users can"
		elog "register it with:"
		elog "  strata components add-build ${EPREFIX}/usr/lib/strata/engine/<folder>"
		elog "The engine of the Qwen4 shape ships beside it under"
		elog "  ${EPREFIX}/usr/lib/strata/shapes/q4_lite/engine/"
		elog "and is registered the same way when an instance starts."
		if use cuda; then
			elog "Since 0.2.32 that component carries no strata-q4-lite"
			elog "program (upstream's one-engine decision): every Qwen4"
			elog "case - the .strata tiers and the GGUF builds alike -"
			elog "runs on its own strata. A saved instance config that"
			elog "still names the old host keeps running on it until the"
			elog "regular move to the main engine (the first Load, 'strata"
			elog "update'); nothing is downloaded for the move."
		fi
		elog "When upgrading, the previous shape component copy stays in"
		elog "  ${EPREFIX}/var/lib/strata/.local/share/strata/components/shapes/q4_lite/engine/"
		elog "(the newest wins); the old one can be removed by hand."
	else
		elog "Built without the cuda or hip USE flag: Strata has no CPU-only"
		elog "engine upstream. Enable USE=cuda or USE=hip for the local engine,"
		elog "or let 'strata setup' fetch one."
	fi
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
	ewarn "This update drops the static strata.service and the config"
	ewarn "template /etc/strata/strata.json. Configs you edited yourself are"
	ewarn "kept by portage, but if the old service was enabled its enablement"
	ewarn "now points at a removed unit:"
	ewarn "  systemctl disable strata && systemctl daemon-reload"
	ewarn "and serve a model through strata@<model> instead."
	# the manager must notice a replaced unit file; the guarded call degrades
	# to a warning when the sandbox blocks the D-Bus/private-socket hop
	if [[ -d ${ROOT}/run/systemd/system ]]; then
		systemctl daemon-reload -q 2>/dev/null \
			|| ewarn "could not reach systemd; run: systemctl daemon-reload"
	fi
	systemd_update_catalog
}
