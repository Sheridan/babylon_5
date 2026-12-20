# @ECLASS: strata-engine.eclass
# @MAINTAINER:
# Maxim Gorlov <gorlov.maxim@gmail.com>
# @BLURB: Shared build surface of the Strata engine component packages
# @DESCRIPTION:
# Everything the engine component packages (app-ai/strata-engine,
# app-ai/strata-engine-q4-lite) share on top of the engine tree: the host GPU
# capability detection and the CUDA/HIP architecture selection, the CUDA host
# compiler range, the user flags for the host side of the GPU kernels, the
# hipBLASLt tuning staging, the runtime-library closure and license paperwork
# of a component staging, the package_engine.py call with its integrity
# verification, and the estrip-aware manifest refresh.  The eclass inherits
# cmake and multiprocessing, so the engine ebuilds do not repeat the build
# tools in BDEPEND.  What stays in the ebuilds: the metadata, the backend
# IUSE/DEPEND, the cmake project and geometry choice, the component root, the
# vision-reader staging into the own component, the diagnostic utilities and
# the postinst text.
#
# The eclass defines the pkg_pretend and pkg_preinst hooks; an engine ebuild
# that needs its own version of either must call into the functions below.
#
# library_check.py and manifest-refresh are embedded here rather than shipped
# as aux files: the engine ebuilds do not see the files/ of the app-ai/strata
# package, and the two engine packages must not own one installed path.  The
# manifest-refresh text is synced with the copy app-ai/strata installs as
# /usr/lib/strata/manifest-refresh (the administrative copy for unpacked
# binary packages).

inherit cmake multiprocessing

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

strata_hip_archs_space() {
	local a="${STRATA_HIP_ARCHS:-gfx1100 gfx1201}"
	echo "${a//;/ }"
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

strata_stage_prepare() {
	# Prepare one component staging for packaging: the transitive library
	# closure and the license paperwork, identical for the main engine and
	# the shape component. binary_deps only accepts glibc/libstdc++ and
	# driver libraries as "OS provided", so every other imported runtime
	# (CUDA/ROCm) must travel inside the component; the closure is copied
	# from the toolkits, in rounds, until the check (library_check.py, the
	# same notion of "OS provided" as package_engine.py's --verify) is clean.
	local src="$1"
	# library_check.py is embedded here rather than shipped as an aux file:
	# the engine ebuilds do not see the files/ of the app-ai/strata package,
	# and the script is tiny — the same notion of "OS provided" as
	# binary_deps and package_engine.py's --verify
	cat > "${T}/library_check.py" <<'LIBCHECK' || die
import sys
from pathlib import Path

sys.path.insert(1, sys.argv[1])
import binary_deps

print("\n".join(sorted({n for _f, n in binary_deps.uncovered(Path(sys.argv[2]))})))
LIBCHECK
	local -a lib_roots=( )
	use cuda && lib_roots+=( "/opt/cuda/targets/${CHOST%%-*}-linux/lib" /opt/cuda/lib64 )
	use hip && lib_roots+=( /opt/rocm/lib /opt/rocm/lib/llvm/lib )
	local missing name dir round
	for round in 1 2 3 4 5 6 7 8; do
		missing="$( "${PYTHON}" "${T}/library_check.py" "${S}/tools/packaging" "${src}" )" \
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

strata_engine_pv() {
	# the engine version that names the component folder: read from
	# engine/CMakeLists.txt, never hardcoded here
	local pv
	pv="$(sed -n 's/^project(strata VERSION \([0-9.]*\).*/\1/p' "${S}/engine/CMakeLists.txt")"
	[[ -n ${pv} ]] || die "could not read the engine version from engine/CMakeLists.txt"
	echo "${pv}"
}

strata_geometry_check() {
	# upstream's own build check (shape_build.sh): the staged engine must
	# admit the geometry this package is built for (flash_next for the main
	# engine, q4_lite for the shape)
	local src="$1" geometry="$2" said
	said="$(env LD_LIBRARY_PATH="${src}" "${src}/strata" --geometry 2>/dev/null | head -n 1)"
	[[ ${said} == "${geometry}" ]] || die "the staged engine says --geometry '${said}', not ${geometry}"
}

strata_package_engine() {
	# Package one staged component with upstream's package_engine.py: the
	# argument list every component needs (backend, engine version, archs,
	# the min driver floor, the toolkit search roots), then the integrity
	# check strata itself runs before starting the component.  The one-engine
	# decision of upstream (Q4LITE_PACKAGE_BACKENDS empty since 0.2.34) means
	# no component carries the strata-q4-lite host and no --include is ever
	# passed for it.  The hip staging gets its hipBLASLt tuning first
	# (strata_hip_tuning): package_engine.py refuses an AMD package whose
	# BUILD.json does not name its hipBLASLt.
	# usage: strata_package_engine <staging-dir> <component-root-under-ED> [extra package_engine.py args]
	local src="$1" out="$2"
	shift 2
	local backend a
	local -a arch_args=( ) min_driver=( ) search_args=( )
	if use cuda; then
		backend=cuda
		# one arch per line, as strata_cuda_archs_setup wrote it
		local -a num_archs=( )
		mapfile -t num_archs < "${T}/cuda-arch"
		for a in "${num_archs[@]}"; do
			arch_args+=( --arch "sm_${a}" )
		done
		# floor for the NVIDIA driver the component needs; override per
		# machine with STRATA_NVIDIA_DRIVER (e.g. in /etc/portage/env/) when
		# the component is built against a newer CUDA userland than default
		# (upstream's own 0.1.85 packages record 580.65 for cuda13 and 575.51
		# for cuda12 — the same values the 0.1.81 packages recorded; the
		# default stays the R570 floor this package family has carried: the
		# floor CUDA 12.8, the DEPEND minimum, requires)
		min_driver=( --min-driver "nvidia=${STRATA_NVIDIA_DRIVER:-570.124.06}" )
		search_args+=( --search "/opt/cuda/targets/${CHOST%%-*}-linux/lib" --search /opt/cuda/lib64 )
	else
		backend=hip
		for a in $(strata_hip_archs_space); do
			arch_args+=( --arch "${a}" )
		done
		search_args+=( --search /opt/rocm/lib )
		# package_engine.py refuses an AMD package whose BUILD.json does
		# not name its hipBLASLt: stamp it in and copy the tuning tables
		strata_hip_tuning "${src}"
	fi

	"${PYTHON}" "${S}/tools/packaging/package_engine.py" \
		--src "${src}" \
		--backend "${backend}" \
		--version "$(strata_engine_pv)" \
		"${arch_args[@]}" \
		"${min_driver[@]}" \
		"${search_args[@]}" \
		"$@" \
		--out "${out}" || die "package_engine.py failed"

	# the integrity check strata runs before it starts the component
	local comp
	for comp in "${out}"/*/; do
		"${PYTHON}" "${S}/tools/packaging/package_engine.py" --verify "${comp%/}" \
			|| die "engine component verification failed"
	done
}

pkg_preinst() {
	# Portage strips the engine binaries and splits their debug info at the end
	# of the install phase, which is after package_engine.py wrote the component
	# manifest: the recorded sizes and hashes stop describing the bytes that get
	# installed, and strata refuses such a component when it starts it. The
	# manifest is refreshed here rather than in pkg_postinst because the package
	# database digests are taken after this phase, so the installed files, the
	# manifest beside them and /var/db/pkg CONTENTS agree (measured 29.11: a file
	# rewritten in pkg_preinst matches its CONTENTS digest, a file rewritten in
	# pkg_postinst does not). ${ED} at this point already holds the stripped
	# bytes, and splitdebug files are in the image too.
	#
	# The refresher is written here rather than taken from an installed copy:
	# the engine packages merge before the base package and must not depend on
	# its files, and two packages must not own one installed path.  The text is
	# the one synced with the copy app-ai/strata installs as
	# /usr/lib/strata/manifest-refresh.  Each engine package owns exactly one
	# component root (engine/ or shapes/*/engine/), so every root is guarded
	# on its own — there is no early return that could skip the other.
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

	# ${PYTHON} is a build-time value (the eclass sets it in pkg_setup only, and
	# not at all for binary merges); the script needs stdlib json+hashlib, so the
	# interpreter the target system already runs is enough
	local py
	py="$(command -v python3 || true)"
	[[ -n ${py} ]] || py="${EPREFIX}/usr/bin/python3"
	[[ -x ${py} ]] || die "python3 is required to refresh the engine component manifest"

	local engine_dir="${ED}/usr/lib/strata/engine"
	if [[ -d ${engine_dir} ]]; then
		"${py}" "${T}/manifest-refresh" "${engine_dir}" \
			|| die "engine component manifest refresh failed"
	fi

	# the shape components (strata-q4-lite and any later model shape) carry
	# the same estrip problem: one engine root per shape, the same refresh
	local shape_engine_dir
	for shape_engine_dir in "${ED}"/usr/lib/strata/shapes/*/engine; do
		[[ -d ${shape_engine_dir} ]] || continue
		"${py}" "${T}/manifest-refresh" "${shape_engine_dir}" \
			|| die "shape component manifest refresh failed"
	done
}
