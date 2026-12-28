# Design

## Context

См. proposal.md — Why. Ключевые факты, проверенные по дереву апстрима (коммит `7eb51bc`, VERSION=2.0.0) и системе сборки:

- Модуль — обычный out-of-tree Kbuild (`kernel/gpu_unlock/Kbuild`: `obj-m += gpu_unlock.o`, 10 объектов); обёрточный `kernel/gpu_unlock/Makefile` принимает `KDIR` (по умолчанию `/lib/modules/$(uname -r)/build`) и цели `all`/`clean`.
- Firmware не входит в исходники: цель `make firmware` Makefile-а апстрима распаковывает source-тарбол NVIDIA и запускает `firmware/extract_gsp.py` (на .run-инсталляторе, нужен `zstd`) и `firmware/extract_boot_assets.py`; имена входов в `INPUTS`-каталоге совпадают с именами distfiles (`NVIDIA-kernel-module-source-610.43.03.tar.xz`, `NVIDIA-Linux-x86_64-610.43.03-no-compat32.run`), sha256 зафиксированы в `packaging/arch/PKGBUILD`.
- Цели установки Makefile-а параметризуемы: `DESTDIR`, `FWDIR` (по умолчанию `/usr/lib/firmware/gpu-unlock/610.43.03`), `LICENSEDIR`, `PKG` — `install-firmware`, `install-licenses`, `install-dracut` переиспользуются как есть.
- На целевой системе: ядро `6.18.52-gentoo`, `/lib → /usr/lib` (usrmerge); ядро ищет firmware в `/lib/firmware[...]` (`fw_path[]` в `drivers/base/firmware_loader/main.c`, аварийный путь — `firmware_class.path=`).
- `linux-mod.eclass` в дереве gentoo УДАЛЁН; его преемник `linux-mod-r1.eclass` (EAPI 8, используется всем current-деревом, включая nvidia-drivers 595+/620+) поддерживает модули в подкаталогах: `modlist=( name=libdir:srcdir:objdir:target )` и `modargs=( VAR=value )` локальными массивами в `src_compile` (старые `MODULE_NAMES`/`BUILD_PARAMS`/`BUILD_TARGETS`/`MODULESD_*` в r1 запрещены — `_modules_check_migration` на них падает; `CONFIG_CHECK` по-прежнему проверяется через linux-info в `linux-mod-r1_pkg_setup`, предупреждения для `~`). `linux-mod-r1_pkg_postinst` выполняет depmod; регистрации в базе module-rebuild у r1 нет (у старой оболочки она была), а инструмент module-rebuild на целевой машине не установлен. `linux-mod-r1_src_install` дополнительно запускает `einstalldocs` (ставит `README*` из `${S}`).
- В licence-каталоге дерева gentoo нет группы `all-nvidia-runs`; `x11-drivers/nvidia-drivers` использует `NVIDIA-r2` («License For Customer Use of NVIDIA Software»).
- У апстрима нет тегов версий (только `unraid`), поэтому источник пинится коммитом.

## Goals / Non-Goals

**Goals:**
- Пакет `sys-kernel/gpu-unlock-2.0.0`, собираемый portage-ем против текущего ядра, с генерацией firmware из закреплённых входов NVIDIA под `USE=firmware`.
- Установка, совпадающая по составу с upstream-пакетами (модуль + 16 firmware + drop-in dracut + лицензии + документация), без DKMS и без патчей исходников апстрима.
- Честные лицензионные метаданные (`NVIDIA-r2` на firmware, `RESTRICT="mirror bindist"`).

**Non-Goals:**
- Автоматическая правка kernel cmdline / пересборка initramfs из ebuild (только указания в `pkg_postinst`/README).
- Поддержка genkernel/mkinitcpio-конфигурации кодом (только документирование в README.gentoo).
- DKMS-вариант, прочие архитектуры (инсталлятор NVIDIA — x86_64-only), локальные патчи под новые ядра.

## Decisions

1. **Источник — GitHub-архив закреплённого коммита.** `SRC_URI="https://github.com/Zagitta/gpu-unlock/archive/<full-sha>.tar.gz -> gpu-unlock-${PV}.tar.gz"`, `PV=2.0.0` (из файла VERSION апстрима), `S="${WORKDIR}/gpu-unlock-<full-sha>"`. Альтернативы: релизный тарбол (отсутствует — тегов нет), `inherit git-r3` (избыточен для фиксированной версии и ломает Manifest-проверки). Архив GitHub содержит и `debian/`, `packaging/`, `tests/` — безвредно, `make dist`-фильтрация не нужна.

2. **Сборка модуля — `linux-mod-r1` + linux-info (через него), без ручного emake.** Проверено по eclass (актуальное дерево: `linux-mod.eclass` удалён, см. Context):
   - `modlist=( gpu_unlock=extra:kernel/gpu_unlock:kernel/gpu_unlock:all )` — libdir `extra` (конвенция out-of-tree модулей; depmod сканирует всё дерево, dracut находит через `modules.dep`), явная цель `all` у обёрточного Makefile модуля (знает только `all`/`clean`; авто-подбор целей r1 нашёл бы её сам, но явная цель документирует зависимость от обёртки);
   - `modargs=( KDIR="${KV_OUT_DIR}" )` — обёрточный Makefile модуля принимает `KDIR` (цели `all`/`clean`; дефолтного `clean module` у eclass-а r1 там нет);
   - `CONFIG_CHECK="~PCI ~FW_LOADER"` проверяется в `pkg_setup` через `linux-mod-r1_pkg_setup` → `linux-info_pkg_setup` (соответствие `BUILD_EXCLUSIVE_CONFIG` dkms.conf; предупреждение, не hard-fail);
   - `MODULESD_gpu_unlock_ENABLED=no` НЕ нужно и даже невозможно (r1 вообще не генерирует modprobe.d/modules-load.d, а на `MODULESD_*` r1 падает): модуль и так не будет автозагружаться из rootfs — его смысл в загрузке из initramfs до привязки `nvidia`;
   - `linux-mod-r1_pkg_setup/src_compile/src_install/pkg_postinst` — depmod + `modules_post_process` (strip/sign/compress) бесплатно; eclass-овские IUSE (`dist-kernel modules-compress modules-sign +strip`) и зависимости (`virtual/linux-sources`, `sys-apps/kmod[tools]`, `dev-util/pahole`) подмешиваются portage-ем автоматически.
   Альтернатива — ручной `emake -C … KDIR=` + `insinto` + свой depmod: отклонена, eclass даёт то же самое со своей обработкой тулчейна и strip.

3. **Firmware — один пакет, генерация целями Makefile-а апстрима.** `USE=firmware` (решение владельца: флаг, включён по умолчанию через `profiles/package.use`):
   - `src_compile`: `linux-mod_src_compile`, затем при флаге `emake INPUTS="${DISTDIR}" ASSETS="${WORKDIR}/assets" firmware` — имена входов в `${DISTDIR}` уже совпадают с ожиданиями Makefile-а, дублировать логику extraction-скриптов в ebuild не нужно;
   - `src_install`: `emake DESTDIR="${D}" ASSETS="${WORKDIR}/assets" FWDIR="${EPREFIX}/lib/firmware/gpu-unlock/${NV}" LICENSEDIR="${EPREFIX}/usr/share/licenses" install-firmware` (16 `.bin` + `NVIDIA-LICENSE` + `NOTICE.md` в `gpu-unlock-firmware/`), затем `emake DESTDIR="${D}" PKG="${PF}" LICENSEDIR="${EPREFIX}/usr/share/licenses" install-licenses`;
   - условные `SRC_URI`/`BDEPEND`/`LICENSE` (`firmware? ( app-arch/zstd dev-lang/python )` — слот не пинится: у `dev-lang/python` слоты `${PYVER}`, общего `:3` нет; `LICENSE="GPL-2 firmware? ( NVIDIA-r2 )"`).
   Альтернативы: раздельные бинарные пакеты module/firmware (как deb/rpm у апстрима) — усложнение без выгоды; `firmware` как обязательная часть — отклонено решением владельца.

4. **Путь firmware — `/lib/firmware/gpu-unlock/610.43.03/`, а не апстримовский `/usr/lib/firmware/…`.** Ядро ищет строго `/lib/firmware` (+`updates/`), это конвенция Gentoo (`sys-kernel/linux-firmware`). На usrmerge-системах (`/lib → /usr/lib`, как на целевой машине) путь идентичен апстримовскому; на не-usrmerge-системах апстримовский путь ядро бы не нашло. Аварийный вариант без переусборки — `firmware_class.path=` на cmdline (упомянуть в README).

5. **Initramfs — только dracut drop-in.** `packaging/boot/dracut.conf` (`force_drivers+=" gpu_unlock "`) устанавливается в `/usr/lib/dracut/dracut.conf.d/gpu-unlock.conf`; все 16 путей объявлены `MODULE_FIRMWARE()`, поэтому dracut кладёт firmware в образ автоматически. Drop-in'ы mkinitcpio/initramfs-tools не устанавливаются (чужие дистрибутивы); genkernel-путь — инструкция в README.gentoo. `pkg_postinst` напоминает о пересборке образа.

6. **Лицензии и ограничения.** `LICENSE="GPL-2 firmware? ( NVIDIA-r2 )"` (модуль и payload — GPL-2.0-only; firmware из .run-инсталлятора — лицензия NVIDIA, та же группа, что у nvidia-drivers); `RESTRICT="mirror bindist"` — `download.nvidia.com` нельзя зеркалить, а `firmware/NOTICE.md` прямо заявляет «redistribution approval is not claimed». Дополнительно `strip binchecks` (как у `sys-kernel/linux-firmware`): два firmware-файла (gsp_ga10x.bin, gsp_tu10x.bin) — ELF-контейнеры RISC-V (e_machine=243; GSP-RM — RISC-V-ядра внутри GPU), хостовые estrip/scanelf их не переваривают и дают QA-уведомления при каждой сборке; firmware не strip-ится, модуль strip-ится eclass-ом через свой `USE=+strip`. Тексты лицензий ставятся обоими каталогами, как у апстрима.

7. **Никаких локальных патчей.** Дерево апстрима используется как есть (Kbuild + скрипты extraction). Риск несовместимости с новым ядром (на машине 6.18.52; в коде ветки `LINUX_VERSION_CODE >= 6.0.0`) закрывается проверкой сборки на этапе tasks; при провале — issue апстриму, а не патч в оверлее (иначе пакет уестаревается при каждом релизе ядра).

8. **Профильные правки.** `profiles/categories` += `sys-kernel`; `profiles/package.use` += `sys-kernel/gpu-unlock firmware` (образец: `app-ai/strata monitor`); `profiles/use.local.desc` += описание `sys-kernel/gpu-unlock:firmware` (конвенция оверлея).

9. **Документация.** `files/README.gentoo` (конвенция strata/maya) — на английском: cmdline-включение (`gpu_unlock.targets=all`/адреса), пересборка initramfs (dracut автоматически, genkernel вручную), проверка (`journalctl -k -b | grep gpu_unlock`, `lspci -nnk`), resume (`gpu_unlock.resume=0`), отключение, `-firmware`-последствия, bump NV-версии. `pkg_postinst`: те же ключевые указания + предупреждение при `-firmware`. Устанавливается через `dodoc README.md "${FILESDIR}/README.gentoo"`.

## Risks / Trade-offs

- [Модуль может не собраться на ядре 6.18 (апстрим тестировал на ядрах контейнеров своих CI)] → задача «проблеск-сборка» до финализации ebuild; при провале — воспроизведение в upstream issue; ebuild при этом остаётся полезным (firmware-часть), о недоступности модуля сообщаем в README.
- [eclass-детали (`linux-mod-r1`: `modlist`/`modargs`, авто-подбор целей, `einstalldocs` в `src_install`, подмес IUSE/зависимостей eclass-а)] → проверены чтением eclass и по vdb установленного nvidia-drivers; подтверждаются реальной сборкой в tasks; fallback — ручной `emake`+`linux_domodule`+`depmod` в тех же фазах.
- [370 МБ distfiles без зеркал, network-sandbox] → `RESTRICT="mirror"`; distfiles качаются один раз в distdir, после чего sandbox-сборка проходит (типовое поведение NVIDIA-пакетов).
- [Апстрим пинит NVIDIA 610.43.03; новый драйвер = новые геометрии Booter'ов] → `NV` — именованная переменная ebuild в одном месте; bump = новый SRC_URI+sha256 из обновлённого PKGBUILD апстрима (процедура описана в README.gentoo).
- [bindist ограничивает binhost] →метаданные честные; для личного оверлея не мешает.
- [Привилегированные операции на PCI до загрузки драйвера] → включение только opt-in через cmdline; readback-верификация каждой записи; это дизайн апстрима, ebuild его не расширяет.

## Migration Plan

Пакет новый, миграции нет. Порядок ввода: `emerge sys-kernel/gpu-unlock` → добавить `gpu_unlock.targets=all` (или адреса) в kernel cmdline → пересобрать initramfs (`dracut -f` / эквивалент) → перезагрузка → проверка `journalctl -k -b | grep gpu_unlock`. Откат: `emerge --unmerge sys-kernel/gpu-unlock` (удаляет модуль, firmware, drop-in; оставшийся параметр cmdline инертен — модуля нет).

## Open Questions

- Полный SHA коммита `7eb51bc…` и имя каталога в GitHub-архиве — уточняются при первой загрузке (задача Manifest); на подход не влияет.
- Точный libdir (`extra` vs дефолтный `misc`) — любой рабочий вариант; подтверждается сборкой.