# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit linux-mod-r1

DESCRIPTION="Ampere pre-driver hardware unlock: full tensor-core speed on GeForce RTX 20/30/40"
HOMEPAGE="https://github.com/Zagitta/gpu-unlock"

# Upstream carries no version tags (only an "unraid" tag), so the source is
# pinned to this commit; its VERSION file reads 2.0.0.
COMMIT="7eb51bccae0a0b7e599e084d971170e9a1e82d0c"
# The NVIDIA driver version the generated firmware belongs to. The driver is
# only an input: its sources are unpacked locally to extract the firmware
# assets, and the installer is never run. Upstream pins both inputs (URLs and
# sha256) in packaging/arch/PKGBUILD.
NV="610.43.03"

SRC_URI="
	https://github.com/Zagitta/gpu-unlock/archive/${COMMIT}.tar.gz -> ${P}.tar.gz
	firmware? (
		https://download.nvidia.com/XFree86/NVIDIA-kernel-module-source/NVIDIA-kernel-module-source-${NV}.tar.xz
		https://download.nvidia.com/XFree86/Linux-x86_64/${NV}/NVIDIA-Linux-x86_64-${NV}-no-compat32.run
	)
"
S="${WORKDIR}/gpu-unlock-${COMMIT}"

# The module is GPL-2.0-only. The firmware generated from the NVIDIA installer
# is covered by the NVIDIA license (the same group x11-drivers/nvidia-drivers
# uses for its .run packages); only needed when the firmware is built.
LICENSE="GPL-2 firmware? ( NVIDIA-r2 )"
SLOT="0"
KEYWORDS="~amd64"
# Enabled by default through profiles/package.use of this overlay
# (EAPI 8 has no IUSE defaults). Without it only the module is built; the
# module without its firmware cannot unlock anything.
IUSE="firmware"
# download.nvidia.com forbids mirroring, and the upstream firmware NOTICE.md
# explicitly claims no right to redistribute the generated assets.  strip and
# binchecks: two of the generated firmware files are RISC-V ELF containers
# (the GSP-RM firmware runs on the RISC-V cores inside the GPU); the host's
# strip/scanelf cannot process them and QA-notice them on every build, and
# firmware blobs must not be stripped anyway - the same reason
# sys-kernel/linux-firmware restricts both.  The module itself is still
# stripped by linux-mod-r1 through its own USE=+strip.
RESTRICT="mirror bindist strip binchecks"

BDEPEND="
	firmware? (
		app-arch/zstd
		dev-lang/python
	)
"

# BUILD_EXCLUSIVE_CONFIG of the upstream dkms.conf; with the "~" prefix these
# are warnings, not hard failures. linux-mod-r1 checks them through linux-info
# in pkg_setup (and adds MODULES itself).
CONFIG_CHECK="~PCI ~FW_LOADER"

pkg_setup() {
	linux-mod-r1_pkg_setup
}

src_compile() {
	# gpu_unlock.ko comes from the wrapper Makefile in kernel/gpu_unlock,
	# whose only targets are all/clean - hence the explicit "all" target and
	# KDIR for that Makefile. Note the module deliberately gets no
	# modules-load.d/modprobe.d entry (linux-mod-r1 generates none): the
	# whole point of gpu_unlock is to run from the initramfs, before nvidia
	# binds the cards, not to autoload from the rootfs.
	local modlist=( gpu_unlock=extra:kernel/gpu_unlock:kernel/gpu_unlock:all )
	local modargs=( KDIR="${KV_OUT_DIR}" )

	linux-mod-r1_src_compile

	if use firmware; then
		# Generate the firmware assets with the upstream Makefile's own
		# firmware target: it unpacks the NVIDIA source tarball and runs
		# the two extraction scripts. The input file names in ${DISTDIR}
		# are exactly what the target expects (SRC_URI keeps the upstream
		# names), so nothing needs copying or re-implementing here.
		emake INPUTS="${DISTDIR}" ASSETS="${WORKDIR}/assets" firmware \
			|| die "firmware generation failed"
	fi
}

src_install() {
	# Installs the module into /lib/modules/<KV>/extra (linux_domodule),
	# post-processes it (strip/sign/compress per USE) and runs einstalldocs,
	# which picks up the upstream README.md from ${S}.
	linux-mod-r1_src_install

	if use firmware; then
		# The 16 firmware .bin files plus the NVIDIA license and the
		# upstream NOTICE.md, through the upstream Makefile's own install
		# target. /lib/firmware is where the kernel looks for firmware and
		# the Gentoo convention; on usrmerge systems it is the very
		# directory of the upstream /usr/lib/firmware/gpu-unlock path.
		emake DESTDIR="${D}" \
			ASSETS="${WORKDIR}/assets" \
			FWDIR="${EPREFIX}/lib/firmware/gpu-unlock/${NV}" \
			LICENSEDIR="${EPREFIX}/usr/share/licenses" \
			install-firmware \
			|| die "firmware install failed"
	fi

	# The package's own license texts (from the source tree, independent of
	# the NVIDIA inputs) and the dracut drop-in that force-includes the
	# module into the initramfs; both are installed in every configuration.
	emake DESTDIR="${D}" \
		LICENSEDIR="${EPREFIX}/usr/share/licenses" \
		PKG="${PF}" \
		install-licenses \
		|| die "license install failed"
	emake DESTDIR="${D}" install-dracut \
		|| die "dracut drop-in install failed"

	dodoc "${FILESDIR}/README.gentoo"
}

pkg_postinst() {
	linux-mod-r1_pkg_postinst

	einfo "The module does nothing until the kernel command line names the"
	einfo "cards to unlock, for example:"
	einfo "  gpu_unlock.targets=all"
	einfo "or a comma-separated list of PCI addresses, e.g."
	einfo "  gpu_unlock.targets=0000:01:00.0,0000:02:00.0"
	einfo "The module has to load from the initramfs, before the nvidia"
	einfo "driver binds the cards: rebuild your initramfs (dracut -f; the"
	einfo "drop-in /usr/lib/dracut/dracut.conf.d/gpu-unlock.conf is already"
	einfo "installed) and reboot. Full instructions:"
	einfo "  /usr/share/doc/${PF}/README.gentoo"

	if ! use firmware; then
		ewarn "Built without USE=firmware: no NVIDIA firmware was generated,"
		ewarn "so the module has nothing to load and cannot unlock anything."
		ewarn "Rebuild with USE=firmware for the working package."
	fi
}