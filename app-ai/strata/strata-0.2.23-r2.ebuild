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
	')
	monitor? ( $(python_gen_cond_dep 'dev-python/textual[${PYTHON_USEDEP}]') )
	acct-user/strata
"

CMAKE_USE_DIR="${S}/engine"
VISION_BUILD="${WORKDIR}/${P}_vision_build"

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
		# the main engine goes through cmake_src_compile which honours MAKEOPTS;
		# this manual second build needs --parallel or CMake compiles one file at a time
		cmake --build "${VISION_BUILD}" --parallel "$(makeopts_jobs)" \
			--target "${vtarget}" || die "vision build failed"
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

		# binary_deps only accepts glibc/libstdc++ and driver libraries as "OS
		# provided", so every other imported runtime (CUDA/ROCm) must travel
		# inside the component; copy the transitive closure from the toolkits.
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

		# License paperwork. The closure copied EULA/MIT runtime libraries
		# into the component, and package_engine.py packages top-level
		# LICENSE* files, so the texts travel inside the component folder
		# (it may be copied to other machines). ${src}/LICENSE-BUNDLED.txt
		# inventories every .so: built in-tree (MIT) or copied from a
		# toolkit (its license group).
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

		"${PYTHON}" "${S}/tools/packaging/package_engine.py" \
			--src "${src}" \
			--backend "${backend}" \
			--version "${engine_pv}" \
			"${arch_args[@]}" \
			"${min_driver[@]}" \
			"${search_args[@]}" \
			--out "${ED}/usr/lib/strata/engine" || die "package_engine.py failed"
		local comp
		for comp in "${ED}"/usr/lib/strata/engine/*/; do
			"${PYTHON}" "${S}/tools/packaging/package_engine.py" --verify "${comp%/}" \
				|| die "engine component verification failed"
		done

		# Gentoo convention: the license texts of everything the package
		# installs live under /usr/share/licenses/${PF}; the component folder
		# carries the same files for machines it gets copied to.
		dodir /usr/share/licenses/${PF}
		cp "${src}"/LICENSE* "${ED}/usr/share/licenses/${PF}/" || die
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
	# beside the engine helper. Its plain '#!/usr/bin/env python3' shebang is
	# fine: it only parses source files with the stdlib ast module.
	exeinto /usr/lib/strata
	doexe "${FILESDIR}/strata-catalog"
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
