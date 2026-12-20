# Proposal

## Why

[gpu-unlock](https://github.com/Zagitta/gpu-unlock) (v2.0.0) — ядерный модуль GPL-2.0, который перед загрузкой проприетарного драйвера NVIDIA снимает аппаратное ограничение скорости tensor cores (FP16/BF16/TF32) у GeForce RTX 20/30/40: до ~2× пропускной способности, +25–55% в LLM-prefill и генерации изображений, без патчей драйвера и VBIOS. Апстрим пакетирует только Arch/Debian/RPM (`makepkg`, `dpkg-buildpackage`, `rpmbuild`) и ручной `make install`; поддержки Gentoo нет. Пакет нужен в оверлее `babylon_5`, чтобы модуль и сгенерированный из него firmware ставились и обновлялись штатным portage.

## What Changes

- Новый пакет `sys-kernel/gpu-unlock-2.0.0` (апом 2.0.0, коммит `7eb51bc`; тегов версий у апстрима нет):
  - `sys-kernel/gpu-unlock/gpu-unlock-2.0.0.ebuild` — нативная сборка модуля из `kernel/gpu_unlock` (Kbuild) против текущего ядра; без DKMS (политика Gentoo — нативная сборка ядерных модулей).
  - `sys-kernel/gpu-unlock/metadata.xml`, `sys-kernel/gpu-unlock/Manifest`.
  - `sys-kernel/gpu-unlock/files/README.gentoo` — инструкция встраивания: kernel cmdline (`gpu_unlock.targets=`), initramfs (dracut drop-in устанавливается автоматически; genkernel — вручную), проверка результата, resume, отключение. Устанавливается через `dodoc` в документацию пакета (конвенция оверлея — как у strata/maya).
- USE-флаг `firmware` (включён по умолчанию через `profiles/package.use`, по образцу `app-ai/strata monitor`):
  - с флагом: скачиваются закреплённые входы NVIDIA 610.43.03 (source-тарбол 26 МБ + .run-инсталлятор 344 МБ, sha256 из PKGBUILD апстрима), генерируются 16 firmware-.bin (`firmware/extract_gsp.py` + `firmware/extract_boot_assets.py`; BDEPEND: `app-arch/zstd`, python3) и устанавливаются в `/lib/firmware/gpu-unlock/610.43.03/` (путь поиска ядра; на usrmerge-системах — тот же каталог, что апстримовский `/usr/lib/firmware`);
  - без флага: NVIDIA-дистиллы не скачиваются, собирается только модуль (без firmware он бесполезен — `pkg_postinst` предупреждает).
- Состав установки: модуль → `/lib/modules/<KV>/…`; firmware → `/lib/firmware/gpu-unlock/610.43.03/`; dracut drop-in → `/usr/lib/dracut/dracut.conf.d/gpu-unlock.conf` (`force_drivers+=" gpu_unlock "`; модуль объявляет все 16 путей через `MODULE_FIRMWARE()`, поэтому dracut сам кладёт firmware в образ); лицензии — `GPL-2.0.txt`, `CMP40HX-MIT.txt`, `NVIDIA-MIT.txt` в каталог пакета и `NVIDIA-LICENSE` + `NOTICE.md` в `/usr/share/licenses/gpu-unlock-firmware/`; документация.
- `LICENSE="GPL-2 firmware? ( NVIDIA-r2 )"`, `RESTRICT="mirror bindist"` — URL `download.nvidia.com` нельзя зеркалить, а `firmware/NOTICE.md` апстрима прямо заявляет «redistribution approval is not claimed». `NVIDIA-r2` — лицензия «License For Customer Use of NVIDIA Software», та же, что использует `x11-drivers/nvidia-drivers` для .run-пакетов этого дерева; группы `all-nvidia-runs` в нём нет.
- `profiles/categories`: добавить `sys-kernel` (категории в оверлее ещё нет).
- `profiles/package.use`: строка `sys-kernel/gpu-unlock firmware`.
- `profiles/use.local.desc`: описание флага `sys-kernel/gpu-unlock:firmware` (конвенция оверлея — как у strata/maya).
- Drop-in'ы mkinitcpio и initramfs-tools НЕ устанавливаются (специфичны другим дистрибутивам); для них в апстриме есть свои пути.

## Capabilities

### New Capabilities

- `gpu-unlock-packaging`: наблюдаемое поведение пакета `sys-kernel/gpu-unlock` в оверлее `babylon_5` — доступность из оверлея, сборка модуля и генерация firmware при `USE=firmware`/без него, состав устанавливаемых файлов, интеграция с initramfs и kernel cmdline, лицензии и ограничения распространения, пост-установочные указания. Имя по конвенции существующих `*-packaging` спецификаций.

### Modified Capabilities

(нет — изменения в `profiles/categories` и `profiles/package.use` не затрагивают требования существующих спецификаций)

## Impact

- Новые файлы: `sys-kernel/gpu-unlock/{gpu-unlock-2.0.0.ebuild,metadata.xml,Manifest,files/README.gentoo}`; правки: `profiles/categories`, `profiles/package.use`, `profiles/use.local.desc`.
- Дистиллы: ~370 МБ с `download.nvidia.com` (pinned 610.43.03), `RESTRICT="mirror"`; сборка в сетевой песочнице Portage невозможна при `USE=firmware` (входы качаются на этапе fetch — это нормально для distfiles, но sandbox-сборка из «чистого» tarболла без кэша потребует ручного `ebuild fetch`/`distfile`).
- Модуль собирается против текущего ядра (`CONFIG_PCI`, `CONFIG_FW_LOADER` — из `BUILD_EXCLUSIVE_CONFIG` апстримского dkms.conf); работает только при `gpu_unlock.targets=` на cmdline и загрузке из initramfs до привязки `nvidia`.
- Существующие пакеты оверлея не затронуты.
- Out of scope: DKMS-вариант, поддержка genkernel/mkinitcpio-конфигурации Beyond документации, автонастройка kernel cmdline из ebuild (только указание в `pkg_postinst`/README), другие архитектуры (инсталлятор NVIDIA — x86_64-only).