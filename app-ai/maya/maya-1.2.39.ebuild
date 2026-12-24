# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# python3_13/14 only: both targets are the profile default on amd64, and the
# upstream floor (3.10) leaves the newer ones plenty of room.
PYTHON_COMPAT=( python3_{13..14} )
inherit cmake multiprocessing python-single-r1 systemd

DESCRIPTION="Run the biggest open MoE models on your own GPUs: C++ engines, local web server"
HOMEPAGE="https://github.com/mw00/project-maya"
# The engine's ggml comes from a llama.cpp checkout at the commit Maya pins
# (third_party/ggml/VERSION.txt); without -DMAYA_GGML_DIR CMake FetchContent-
# clones it at configure time, which the sandbox forbids - so it is a distfile.
LLAMA_COMMIT="3cf03257f219afbe7334045ff7c6a06ac68c627d"
SRC_URI="
	https://github.com/mw00/project-maya/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	https://github.com/ggml-org/llama.cpp/archive/${LLAMA_COMMIT}.tar.gz -> llama.cpp-${PV}.tar.gz
"
S="${WORKDIR}/project-maya-${PV}"
LLAMA_S="${WORKDIR}/llama.cpp-${LLAMA_COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"
IUSE="cuda hip vision"
REQUIRED_USE="
	?? ( cuda hip )
	${PYTHON_REQUIRED_USE}
"

DEPEND="
	${PYTHON_DEPS}
	acct-group/maya
	cuda? ( >=dev-util/nvidia-cuda-toolkit-12.8 sys-devel/gcc )
	hip? ( >=dev-util/hip-6 )
"
# the engines link CUDA::cudart / the ROCm runtime dynamically (nothing is
# bundled, unlike strata's component): the toolkit must also be present at
# runtime, at least at the version range the engines were built against
RDEPEND="
	${PYTHON_DEPS}
	$(python_gen_cond_dep '
		dev-python/jinja2[${PYTHON_USEDEP}]
		dev-python/jsonschema[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/regex[${PYTHON_USEDEP}]
		dev-python/requests[${PYTHON_USEDEP}]
		dev-python/tqdm[${PYTHON_USEDEP}]
	')
	acct-user/maya
	cuda? ( >=dev-util/nvidia-cuda-toolkit-12.8 )
	hip? ( >=dev-util/hip-6 )
"

# The program's tree is installed whole (see README.gentoo): maya.py derives its
# paths from its own location and expects to find the engine builds, the ggml
# sources it fingerprints (setup.py source_hash) and its tooling below it.
MAYA_DIR="/opt/maya"
VISION_BUILD="${WORKDIR}/${P}_vision_build"

maya_hip_archs_space() {
	local a="${MAYA_HIP_ARCHS:-gfx1100 gfx1201}"
	echo "${a//;/ }"
}

# The CUDA architecture machinery is the one app-ai/strata measures on this
# kind of host: pkg_pretend reads the GPU (the sandboxed phases cannot - as
# the portage user NVML answers "Insufficient Permissions" and cuInit 304),
# nvcc refuses host compilers past its documented ceiling, and the user's
# flags only reach kernel files through -Xcompiler.
MAYA_GPU_CAP_FILE="${T%/*}/maya-gpu-cap"

maya_gpu_caps_read() {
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
	[[ -n ${MAYA_CUDA_ARCHS:-} ]] && return 0
	local caps
	caps="$(maya_gpu_caps_read)"
	if [[ -z ${caps} ]]; then
		ewarn "Could not read a compute capability from this PC's GPUs."
		ewarn "Set MAYA_CUDA_ARCHS (e.g. in /etc/portage/package.env) to build"
		ewarn "for this GPU only; otherwise a fallback list of architectures is used."
	fi
	if [[ -w ${T%/*} ]]; then
		addwrite "${T%/*}"
		printf '%s\n' "${caps:-unknown}" > "${MAYA_GPU_CAP_FILE}" || die
	fi
}

maya_cuda_archs_setup() {
	# writes ${T}/cuda-arch (one numeric arch per line) and ${T}/cuda-ptx
	local -a archs=( )
	if [[ -n ${MAYA_CUDA_ARCHS:-} ]]; then
		local a
		for a in ${MAYA_CUDA_ARCHS//;/ }; do archs+=( "${a#compute_}" ); done
	elif [[ -s ${MAYA_GPU_CAP_FILE} && $(head -n 1 "${MAYA_GPU_CAP_FILE}") != "unknown" ]]; then
		mapfile -t archs < "${MAYA_GPU_CAP_FILE}"
	else
		ewarn "MAYA_CUDA_ARCHS is unset and no NVIDIA GPU was visible to the"
		ewarn "build; compiling for the list 80;86;89;120 instead of this PC's"
		ewarn "card. Set MAYA_CUDA_ARCHS (e.g. in /etc/portage/package.env)"
		ewarn "to build for this card only."
		archs=( 80 86 89 120 )
	fi
	printf '%s\n' "${archs[@]}" > "${T}/cuda-arch" || die
	printf '%s\n' "${MAYA_CUDA_PTX:-no}" > "${T}/cuda-ptx" || die
}

maya_cuda_cmake_archs() {
	# every arch gets "-real" (SASS only) unless MAYA_CUDA_PTX=yes asks for PTX
	local a ptx out=""
	[[ -s ${T}/cuda-ptx ]] && ptx="$(head -n 1 "${T}/cuda-ptx")"
	for a in $(cat "${T}/cuda-arch"); do
		[[ ${ptx} == yes ]] || a="${a}-real"
		out+="${out:+;}${a}"
	done
	echo "${out}"
}

maya_cuda_gcc_ceiling() {
	# the newest GNU C++ the installed nvcc accepts (its host_config.h guard)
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
		ewarn "assuming gcc <= ${ceiling}. Override with MAYA_CUDA_HOST_GCC."
	fi
	echo "${ceiling}"
}

maya_cuda_host_gcc() {
	local ceiling="$1" n
	if [[ -n ${MAYA_CUDA_HOST_GCC:-} ]]; then
		command -v "${CHOST}-gcc-${MAYA_CUDA_HOST_GCC}" >/dev/null 2>&1 || return 2
		echo "${MAYA_CUDA_HOST_GCC}"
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

maya_cuda_host_flags() {
	# CXXFLAGS tokens wrapped for nvcc (optimisation and ISA flags only)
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

src_prepare() {
	# the pin is kept in two upstream places and in the distfile name; a bump
	# that forgets one would silently build a ggml the kernels were not
	# validated against
	local pinned="$(sed -n 's/^\([0-9a-f]\{40\}\).*/\1/p' "${S}/third_party/ggml/VERSION.txt")"
	local setup_commit="$(sed -n 's/^LLAMA_CPP_COMMIT = "\([0-9a-f]\{40\}\)".*/\1/p' "${S}/setup.py")"
	[[ ${pinned} == "${LLAMA_COMMIT}" ]] \
		|| die "third_party/ggml/VERSION.txt pins ${pinned}, the ebuild ships ${LLAMA_COMMIT}"
	[[ ${setup_commit} == "${LLAMA_COMMIT}" ]] \
		|| die "setup.py pins ${setup_commit}, the ebuild ships ${LLAMA_COMMIT}"
	[[ -f ${LLAMA_S}/ggml/CMakeLists.txt && -d ${LLAMA_S}/gguf-py ]] \
		|| die "the llama.cpp distfile does not unpack to ${LLAMA_S} with ggml/ and gguf-py/"

	# CUDA 13 dropped cuda_profiler_api.h from its headers while keeping the
	# two functions the sources call for nsys capture windows (cudaProfiler-
	# Start/Stop, still exported by libcudart.so.13); a CUDA 12 toolkit needs
	# no help and gets no shim. The header lives in ${T}, so the upstream
	# tree - which setup.py fingerprints - keeps its released bytes.
	if use cuda; then
		local cuda_include header=""
		for cuda_include in \
			"$(dirname "$(command -v nvcc 2>/dev/null || echo /dev/null)")/../include" \
			"${EPREFIX}/opt/cuda/include" "${EPREFIX}/usr/local/cuda/include"
		do
			[[ -f ${cuda_include}/cuda_profiler_api.h ]] && header=${cuda_include}/cuda_profiler_api.h
		done
		if [[ -z ${header} ]]; then
			mkdir -p "${T}/cuda13-compat" || die
			cat > "${T}/cuda13-compat/cuda_profiler_api.h" <<'EOF' || die
/* Gentoo ebuild shim: CUDA 13 removed this header, but libcudart still
exports the two functions the Maya sources call inside MAYA_GLM_NSYS
capture windows (and CUDA 12's own header declares them the same way). */
#pragma once
#include <cuda_runtime_api.h>
#if defined(__cplusplus)
extern "C" {
#endif
extern cudaError_t cudaProfilerStart(void);
extern cudaError_t cudaProfilerStop(void);
#if defined(__cplusplus)
}
#endif
EOF
			# (the plain-compiler .cpp engines get the -I in src_configure:
			# phase exports do not cross into the next phase's process)
		fi
	fi
	cmake_src_prepare
}

src_configure() {
	local cuda_cmake="" cuda_host="" cuda_host_flags=""
	if use cuda; then
		local ceiling
		ceiling="$(maya_cuda_gcc_ceiling)"
		local host_gcc
		host_gcc="$(maya_cuda_host_gcc "${ceiling}")" \
			|| die "no ${CHOST}-gcc <= ${ceiling} found (nvcc accepts that range; MAYA_CUDA_HOST_GCC selects one)"
		local cuda_host="${CHOST}-gcc-${host_gcc}"
		command -v "${cuda_host}" >/dev/null 2>&1 \
			|| die "nvcc host compiler ${cuda_host} not found (set MAYA_CUDA_HOST_GCC)"
		export CC="${cuda_host}"
		export CXX="${CHOST}-g++-${host_gcc}"
		maya_cuda_archs_setup
		rm -f "${MAYA_GPU_CAP_FILE}" || die
		cuda_cmake="$(maya_cuda_cmake_archs)"
		cuda_host_flags="$(maya_cuda_host_flags)"
		# the CUDA 13 profiler shim of src_prepare: nvcc reads its own flags,
		# not CXXFLAGS, so the include dir goes into CMAKE_CUDA_FLAGS as well;
		# cmake.eclass hands the CFLAGS/CXXFLAGS below to CMake's host lines,
		# where the .cpp engines (mm3, ds4) pick it up
		if [[ -f ${T}/cuda13-compat/cuda_profiler_api.h ]]; then
			export CFLAGS="${CFLAGS} -I${T}/cuda13-compat"
			export CXXFLAGS="${CXXFLAGS} -I${T}/cuda13-compat"
			cuda_host_flags+="${cuda_host_flags:+ }-I${T}/cuda13-compat"
		fi
	fi

	local mycmakeargs=(
		-DMAYA_BUILD_TESTS=OFF
		# ggml gets the AVX2 baseline, not this machine's instruction set
		# (Maya's own AVX-512 kernels dispatch at run time either way), so a
		# binary package runs on any supported x86-64 PC
		-DMAYA_PORTABLE=ON
		-DMAYA_ENABLE_CUDA="$(usex cuda ON OFF)"
		-DMAYA_ENABLE_HIP="$(usex hip ON OFF)"
		# the GLM prompt path multiplies its experts with MMQ: a HIP build
		# without it does not link (upstream FATAL_ERRORs on the combination)
		"-DMAYA_PREFILL_MMQ=$(usex hip ON OFF)"
		"-DMAYA_GGML_DIR=${LLAMA_S}"
	)
	use cuda && mycmakeargs+=(
		"-DCMAKE_CUDA_ARCHITECTURES=${cuda_cmake}"
		"-DCMAKE_CUDA_HOST_COMPILER=${cuda_host}"
	)
	if use cuda && [[ -n ${cuda_host_flags} ]]; then
		mycmakeargs+=( "-DCMAKE_CUDA_FLAGS=${cuda_host_flags}" )
	fi

	if use hip; then
		local hip_archs
		hip_archs="$(maya_hip_archs_space)"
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
		# maya-vision is llama.cpp's mtmd with Maya's vision towers patched in
		# (tools/vision/*.patch.py, idempotent) - the patches go to a copy of
		# the checkout, the engine's ggml dir stays the pristine distfile
		cp -a "${LLAMA_S}" "${WORKDIR}/llama.cpp-vision" || die
		"${PYTHON}" "${S}/tools/vision/glm5next_patch.py" "${WORKDIR}/llama.cpp-vision" \
			|| die "glm5next_patch.py failed"
		"${PYTHON}" "${S}/tools/vision/inkling2v_patch.py" "${WORKDIR}/llama.cpp-vision" \
			|| die "inkling2v_patch.py failed"
		mkdir -p "${VISION_BUILD}" || die
		local vargs=(
			-S "${S}/tools/vision"
			-B "${VISION_BUILD}"
			-G Ninja
			-DCMAKE_BUILD_TYPE=Release
			-DCMAKE_C_FLAGS="${CFLAGS}"
			-DCMAKE_CXX_FLAGS="${CXXFLAGS}"
			-DCMAKE_EXE_LINKER_FLAGS="${LDFLAGS}"
			-DCMAKE_SHARED_LINKER_FLAGS="${LDFLAGS}"
			"-DLLAMA_DIR=${WORKDIR}/llama.cpp-vision"
			-DMAYA_VISION_CUDA="$(usex cuda ON OFF)"
			-DMAYA_VISION_HIP="$(usex hip ON OFF)"
		)
		if use cuda; then
			local cuda_archs_joined
			cuda_archs_joined="$(tr '\n' ';' < "${T}/cuda-arch" | sed 's/;$//')"
			vargs+=(
				"-DCMAKE_CUDA_ARCHITECTURES=${cuda_archs_joined}"
				"-DCMAKE_CUDA_HOST_COMPILER=${cuda_host}"
				"-DCMAKE_CUDA_COMPILER=$(command -v nvcc)"
			)
		fi
		use hip && vargs+=(
			"-DMAYA_VISION_HIP_TARGETS=${hip_archs}"
			"-DAMDGPU_TARGETS=${hip_archs}"
			"-DCMAKE_HIP_ARCHITECTURES=${hip_archs}"
		)
		cmake "${vargs[@]}" || die "vision configure failed"
	fi
}

src_compile() {
	# only the shipped programs: the tree carries a crowd of dev tools that
	# upstream never installs (parity harnesses, probes - peer_probe does not
	# even link against a plain gcc-16 driver), and which engine binaries
	# CMake configures follows the backend and the arch floors upstream
	# guards (e.g. maya-ling needs sm_70+, maya-glm-helper is the HIP side's),
	# so the wanted list is intersected with the targets the build system
	# actually offers
	local -a wanted=( maya maya-ds4 maya-mm3 maya-hy4 maya-ik2 maya-ling
		maya-glm-helper strata-gguf strata-dequant strata-plan )
	# Qwen4 and NemoChonk (v1.2.x) are configured upstream even without a GPU
	# backend (their CPU lanes); the overlay builds engines only for a selected
	# GPU backend - as the six above - so the two join the list with cuda/hip
	if use cuda || use hip; then
		wanted+=( maya-qwen4moe maya-nemochonk )
	fi
	local configured t
	local -a targets=( )
	configured="$(ninja -C "${BUILD_DIR}" -t targets all | cut -d: -f1 | sort -u)"
	for t in "${wanted[@]}"; do
		printf '%s\n' "${configured}" | grep -qx "${t}" && targets+=( "${t}" )
	done
	[[ ${#targets[@]} -gt 0 ]] || die "no engine targets configured (USE=-cuda -hip?)"
	cmake_src_compile "${targets[@]}"

	if use vision; then
		cmake --build "${VISION_BUILD}" --parallel "$(makeopts_jobs)" \
			--target maya-vision || die "vision build failed"
	fi
}

src_install() {
	# The tree goes in whole: setup.py source_hash() fingerprints
	# CMakeLists.txt, cmake/, src/, include/ and third_party/ggml/ at every
	# --setup and rebuilds the engines when they changed, so the installed
	# tree must carry the very bytes that were compiled.
	insinto "${MAYA_DIR}"
	doins -r "${S}"/.

	# the pinned ggml + gguf-py, where setup.py and tools/_paths.py look for
	# them (their presence is also what keeps --setup from downloading the
	# llama.cpp zip); the full checkout stays in the build, tools only need
	# these two folders
	insinto "${MAYA_DIR}/third_party/llama.cpp"
	doins -r "${LLAMA_S}"/ggml "${LLAMA_S}"/gguf-py
	insinto "${MAYA_DIR}/third_party/llama.cpp"
	doins "${LLAMA_S}"/LICENSE

	# the engine binaries, where exe_for_target() looks for them
	exeinto "${MAYA_DIR}/build"
	local u found
	for u in maya maya-ds4 maya-mm3 maya-hy4 maya-ik2 maya-ling maya-glm-helper \
		maya-qwen4moe maya-nemochonk strata-gguf strata-dequant strata-plan; do
		found="$(find "${BUILD_DIR}" -maxdepth 1 -name "${u}" -type f -perm -u+x | head -n 1)"
		[[ -n ${found} ]] && newexe "${found}" "${u}"
	done
	if use vision; then
		exeinto "${MAYA_DIR}/build-vision/bin"
		newexe "${VISION_BUILD}/bin/maya-vision" maya-vision
	fi

	# A pip-free venv with the system's site-packages, the way maya.sh would
	# make one - and seeded with upstream's own "these packages are installed"
	# stamp, so the setup's pip step answers "already installed" and never
	# touches PyPI (the packages are RDEPENDs). Without the venv, maya.py under
	# a system Python re-execs through maya.sh, which builds its own .venv and
	# pip-installs into it.
	"${PYTHON}" -m venv --without-pip --system-site-packages \
		"${ED}${MAYA_DIR}/.venv" || die "venv creation failed"
	# python3.13's venv keeps site-packages empty here (--system-site-packages),
	# and Portage strips empty dirs from the image - which would leave the
	# venv's lib64 -> lib symlink dangling (QA Notice at merge). keepdir keeps
	# the tree intact and owned like the rest of the package.
	KEEPDIR_OWNER=root KEEPDIR_GROUP=maya \
		keepdir "${MAYA_DIR}/.venv/lib/${EPYTHON}/site-packages"

	# The build stamps, written with the program's own fingerprint function so
	# the format is never guessed: build_step() skips the compile when the exe
	# exists, the stamped "src" equals setup.py source_hash() of the installed
	# tree and the PC's archs are a subset of the stamped ones. The helper is
	# indented with tabs and free of double blank lines because it lives
	# inside an ebuild, which is linted for whitespace rather than for PEP 8.
	cat > "${T}/maya-seed-stamps" <<'SEED' || die
#!/usr/bin/env python3
"""Seed the prebuilt-engine stamps of an installed Maya tree.

usage: maya-seed-stamps <staged root> <runtime root> <cuda|hip> <cuda archs,> <hip archs,> <vision yes|no>

Writes <staged>/build/MAYA-BUILD.json (and build-vision/MAYA-BUILD.json) with
the fields build_step()/vision_step() compare against (src, archs, targets,
and the HIP "rocm"), using the installed setup.py's own source_hash() - so the
stamp says exactly what a freshly compiled stamp would say for these bytes and
maya.py answers "engine already compiled" instead of starting a compiler. The
<runtime root> is where the tree will live (/opt/maya) and is what the stamp's
"llama" path is written as: the staged ${ED} path would send --setup
--rebuild looking for a llama.cpp that is not there. The pip stamp of the
bundled venv is written the same way, from setup.py's own PY_PACKAGES list
(see the tokenizers note below).
"""

import json
import os
import sys
import time

def main(argv):
	if len(argv) != 7:
		sys.exit("usage: maya-seed-stamps <staged> <runtime> <cuda|hip> <cuda archs,> <hip archs,> <vision yes|no>")
	root, runtime, backend, cuda_archs, hip_archs, vision = argv[1:7]
	sys.path.insert(0, root)
	import setup as S  # the installed installer helpers; importing runs nothing

	src = S.source_hash(S.ENGINE_SOURCES)
	build = os.path.join(root, "build")
	exes = os.listdir(build) if os.path.isdir(build) else []
	targets = sorted(name for name in exes if "." not in name and not name.startswith("CMake"))
	meta = {
		"src": src,
		"targets": targets,
		"gpu_ids": [],
		"llama": os.path.join(runtime, "third_party", "llama.cpp"),
		"date": time.strftime("%Y-%m-%d %H:%M"),
	}
	if backend == "hip":
		meta["backend"] = "hip"
		meta["archs"] = [a for a in hip_archs.split(",") if a]
		# what pc["rocm"] answers on a distribution ROCm: the prefix whose
		# llvm tree holds clang++ (hip_clang's search roots)
		rocm = next((p for p in ("/usr", "/opt/rocm")
		             if os.path.exists(os.path.join(p, "llvm", "bin", "clang++"))
		             or os.path.isdir(os.path.join(p, "lib", "llvm"))
		             or os.path.isdir(os.path.join(p, "lib64", "rocm"))), "/usr")
		meta["rocm"] = rocm
	else:
		meta["archs"] = [int(a) for a in cuda_archs.split(",") if a]
		meta["nvcc"] = None
		meta["host_compiler"] = None
		meta["lib_dirs"] = []
	with open(os.path.join(build, "MAYA-BUILD.json"), "w", encoding="utf-8") as handle:
		json.dump(meta, handle, indent=1)
		handle.write("\n")

	if vision == "yes":
		# vision_step() fingerprints a different tree slice than build_step()
		# (S.source_hash(("tools/vision",)) at maya.py:5023), so the vision
		# stamp carries its own src - the engine hash would never match and a
		# multimodal model would start a compiler at run time
		vsrc = S.source_hash(("tools/vision",))
		vmeta = {"src": vsrc, "archs": meta["archs"], "llama": meta["llama"],
		         "backend": "hip" if backend == "hip" else "cuda",
		         "date": meta["date"]}
		vbuild = os.path.join(root, "build-vision")
		os.makedirs(vbuild, exist_ok=True)
		with open(os.path.join(vbuild, "MAYA-BUILD.json"), "w", encoding="utf-8") as handle:
			json.dump(vmeta, handle, indent=1)
			handle.write("\n")

	# note: "tokenizers" (the DeepSeek packer's Engram token map) is NOT in the
	# stamp and not in RDEPEND: the module has no ebuild in ::gentoo or ::guru
	# yet, so a deepseek-* download stops early at the pip step with a clear
	# error instead of finishing a hundreds-of-GB download and failing at the
	# import (README.gentoo says the same)
	pip_stamp = sorted(set(S.PY_PACKAGES))
	venv = os.path.join(root, ".venv")
	if not os.path.isdir(venv):
		sys.exit("%s is missing: the venv must exist before the stamps are seeded" % venv)
	with open(os.path.join(venv, ".strata-pip.json"), "w", encoding="utf-8") as handle:
		json.dump(pip_stamp, handle, indent=1)
	print("seeded stamps for %d target(s): %s" % (len(targets), ", ".join(targets)))
	return 0

if __name__ == "__main__":
	sys.exit(main(sys.argv))
SEED

	"${PYTHON}" "${T}/maya-seed-stamps" "${ED}${MAYA_DIR}" "${EPREFIX}${MAYA_DIR}" \
		"$(usex cuda cuda hip)" "$(cat "${T}/cuda-arch" 2>/dev/null | paste -sd, -)" \
		"$(maya_hip_archs_space | tr ' ' ,)" \
		"$(usex vision yes no)" || die "stamping the prebuilt engines failed"

	# The interpreter this package was built for is the one the venv symlinks
	# to; /usr/bin/maya runs maya.py with it (sys.prefix != sys.base_prefix,
	# so no maya.sh re-exec and no pip anywhere).
	cat > "${T}/maya" <<'EOF' || die
#!/bin/sh
exec /opt/maya/.venv/bin/python /opt/maya/maya.py "$@"
EOF
	dobin "${T}/maya"

	# The host-facing tools (model management, spec maya-model-management);
	# maya-catalog is their helper and is not run by hand, so it sits in the
	# libdir.
	exeinto /usr/lib/maya
	doexe "${FILESDIR}/maya-catalog"
	exeinto /usr/bin
	doexe "${FILESDIR}/maya-list-available"
	doexe "${FILESDIR}/maya-download-model"
	doexe "${FILESDIR}/maya-list-installed"
	doexe "${FILESDIR}/maya-models-inspect"
	doexe "${FILESDIR}/maya-rm-model"
	doexe "${FILESDIR}/maya-model-calibrate"

	# pkgcheck bans '@' in files/ names, so the packaged template unit is
	# stored without it and installed under the name systemd expects.
	systemd_newunit "${FILESDIR}/maya.template.service" maya@.service

	# The tree belongs to root with the service's group on it; only data/
	# opens to the group - the server writes its measurement files there
	# (serve/server.py: data/hy4-*, data/ik2-*) and nothing else may change.
	fowners -R root:maya "${MAYA_DIR}"
	fperms 0775 "${MAYA_DIR}/data"

	dodoc README.md "${FILESDIR}/README.gentoo"
	# the program's own MIT text, plus the model licenses its repo carries as
	# information (they license the downloads, not this package); LICENSES.md
	# is upstream's index of all of them. The qwen4moe/nemochonk engine folders
	# (v1.2.x) carry the Project Maya Attribution License 1.0 - MIT plus an
	# attribution condition - in their own LICENSE files, installed with the
	# tree above (see files/README.gentoo)
	insinto /usr/share/licenses/${PF}
	doins "${S}/LICENSE"
	dodoc "${S}"/LICENSE.* "${S}"/LICENSES.md
}

pkg_postinst() {
	if use cuda || use hip; then
		elog "The engines were compiled at merge time and stamped, so Maya's"
		elog "setup only downloads models - it never compiles, pip-installs"
		elog "or fetches llama.cpp. Serving this host is three explicit steps"
		elog "(exposure, resource use):"
		elog "  1. maya-list-available [filter]      - what can be installed"
		elog "  2. maya-download-model <setup-id>    - download + instance"
		elog "  3. systemctl start maya@<setup-id>   - logs: journalctl -u maya@<id>"
		elog "Models are large (tens to hundreds of GB) and are not shipped."
	else
		ewarn "Built without USE=cuda or USE=hip: Maya has no CPU-only engine."
		ewarn "Enable one of them to run models."
	fi
	if ! use vision; then
		elog "Without USE=vision the picture reader (maya-vision) is absent;"
		elog "models still answer text requests."
	fi
	if [[ -d ${ROOT}/run/systemd/system ]]; then
		systemctl daemon-reload -q 2>/dev/null \
			|| ewarn "could not reach systemd; run: systemctl daemon-reload"
	fi
}
