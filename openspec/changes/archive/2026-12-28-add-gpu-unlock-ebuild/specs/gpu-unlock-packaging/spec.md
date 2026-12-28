# gpu-unlock-packaging Spec Delta

## Purpose

Определяет наблюдаемое поведение пакета `sys-kernel/gpu-unlock` в оверлее `babylon_5`: как собираются ядерный модуль и генерируемый NVIDIA firmware при разных состояниях USE-флага `firmware`, что устанавливается в систему, какая интеграция с initramfs и kernel cmdline требуется после установки и как лицензионные ограничения апстрима отражены в метаданных пакета.

## ADDED Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `sys-kernel/gpu-unlock` версии 2.0.0 (исходный коммит `7eb51bc`; тегов версий у апстрима нет) с корректным Manifest, KEYWORDS `~amd64` и SRC_URI: архив коммита GitHub plus закреплённые входы NVIDIA 610.43.03 при `USE=firmware`.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge sys-kernel/gpu-unlock`
- **THEN** Portage находит пакет, скачивает исходный архив и (с `USE=firmware`) оба NVIDIA-дистилла по SRC_URI, и установка завершается без ошибок

#### Scenario: Контрольные суммы входов NVIDIA
- **WHEN** Manifest пакета обработан Portage
- **THEN** sha256 source-тарбола NVIDIA-kernel-module-source-610.43.03 и .run-инсталлятора NVIDIA-Linux-x86_64-610.43.03 совпадают со значениями, зафиксированными апстримом в PKGBUILD

### Requirement: Ядерный модуль собирается нативно против текущего ядра
Пакет SHALL собирать модуль `gpu_unlock` из Kbuild-источников апстрима (`kernel/gpu_unlock`) против текущего ядра, без DKMS; опции ядра `CONFIG_PCI` и `CONFIG_FW_LOADER` SHALL проверяться через CONFIG_CHECK как предупреждение (соответствие `BUILD_EXCLUSIVE_CONFIG` апстримского dkms.conf).

#### Scenario: Сборка против текущего ядра
- **WHEN** пакет merge-ится на системе с ядром 6.x
- **THEN** `gpu_unlock.ko` собирается для версии этого ядра и устанавливается в `/lib/modules/<KV>/`

#### Scenario: Отсутствие опций ядра
- **WHEN** ядро сборки не включает `CONFIG_FW_LOADER`
- **THEN** сборка сопровождается предупреждением CONFIG_CHECK, но не прерывается

### Requirement: Firmware генерируется из закреплённых входов NVIDIA при USE=firmware
При включённом `USE=firmware` пакет SHALL скачать закреплённые входы NVIDIA 610.43.03, сгенерировать 16 firmware-файлов скриптами апстрима (`extract_gsp.py`, `extract_boot_assets.py`; зависимости `app-arch/zstd` и python3) и установить их в `/lib/firmware/gpu-unlock/610.43.03/` — путь поиска ядра и конвенция Gentoo; на usrmerge-системах это тот же каталог, что апстримовский `/usr/lib/firmware`.

#### Scenario: Сборка с флагом
- **WHEN** пакет merge-ится с `USE=firmware`
- **THEN** в `/lib/firmware/gpu-unlock/610.43.03/` присутствуют все 16 `.bin`-файлов, объявленных модулем через `MODULE_FIRMWARE()`

### Requirement: Без USE=firmware устанавливается только модуль
При выключенном `USE=firmware` NVIDIA-дистиллы MUST NOT скачиваться, зависимости генерации firmware (`app-arch/zstd`, python3) MUST NOT запрашиваться, и устанавливается только модуль.

#### Scenario: Сборка без флага
- **WHEN** пакет merge-ится с `-firmware`
- **THEN** NVIDIA-дистиллы не скачиваются, `app-arch/zstd` и python3 не запрашиваются, устанавливается только модуль

### Requirement: Флаг firmware включён по умолчанию
Флаг `firmware` SHALL быть включён по умолчанию строкой в `profiles/package.use` оверлея (по образцу `app-ai/strata monitor`) и SHALL быть описан в `profiles/use.local.desc`.

#### Scenario: Флаг по умолчанию
- **WHEN** пользователь с подключённым оверлеем `babylon_5` устанавливает пакет без изменения USE
- **THEN** флаг `firmware` включён (строка в `profiles/package.use`)

### Requirement: Состав устанавливаемых файлов
Пакет SHALL устанавливать: модуль в `/lib/modules/<KV>/`; firmware (при флаге) в `/lib/firmware/gpu-unlock/610.43.03/`; dracut drop-in `/usr/lib/dracut/dracut.conf.d/gpu-unlock.conf`; лицензионные тексты `GPL-2.0.txt`, `CMP40HX-MIT.txt`, `NVIDIA-MIT.txt` в каталоге лицензий пакета, а `NVIDIA-LICENSE` и `NOTICE.md` в `/usr/share/licenses/gpu-unlock-firmware/`; документацию — README апстрима и `README.gentoo`. Drop-in'ы mkinitcpio и initramfs-tools MUST NOT устанавливаться.

#### Scenario: Проверка состава после merge
- **WHEN** после установки с `USE=firmware` выполнить `qlist -v sys-kernel/gpu-unlock`
- **THEN** вывод включает модуль, все firmware-файлы, dracut-конфиг, лицензионные тексты обоих каталогов и оба документа

### Requirement: Интеграция с initramfs через dracut
Dracut drop-in SHALL принудительно включать модуль `gpu_unlock` в initramfs (`force_drivers`); поскольку модуль объявляет все пути firmware через `MODULE_FIRMWARE()`, dracut SHALL подтягивать firmware-файлы в образ автоматически. `pkg_postinst` SHALL напоминать о пересборке образа initramfs.

#### Scenario: Firmware попадает в initramfs
- **WHEN** после установки пользователь пересобирает initramfs средствами dracut
- **THEN** образ содержит `gpu_unlock.ko` и все `.bin`-файлы из `/lib/firmware/gpu-unlock/610.43.03/`

#### Scenario: Указания после установки
- **WHEN** merge пакета завершается успешно
- **THEN** `pkg_postinst` печатает указание добавить `gpu_unlock.targets=` в kernel cmdline и пересобрать initramfs, а при `-firmware` дополнительно предупреждает, что модуль без firmware не работает

### Requirement: Документация описывает встраивание модуля
Установленный `README.gentoo` SHALL описывать: включение через kernel cmdline (`gpu_unlock.targets=all` или список PCI-адресов), пересборку initramfs, проверку результата (`journalctl -k -b | grep gpu_unlock`, `lspci -nnk`), поведение после suspend (`gpu_unlock.resume=`), отключение и последствия сборки без `USE=firmware`. Пути, параметры и команды в документации MUST соответствовать фактической установке.

#### Scenario: Кросс-проверка с установкой
- **WHEN** сопоставить пути и параметры из `README.gentoo` с `qlist` пакета и `modinfo gpu_unlock`
- **THEN** все упомянутые пути, параметры модуля (`targets`, `resume`) и команды в документации точны

#### Scenario: Модуль инертен без cmdline-параметра
- **WHEN** после установки пакет загружен без `gpu_unlock.targets=` в kernel cmdline
- **THEN** модуль инициализируется как no-op (в журнале ядра нет записей об unlock), а README.gentoo объясняет этот порядок

### Requirement: Лицензионные ограничения распространения отражены в метаданных
Пакет SHALL объявлять `LICENSE="GPL-2 firmware? ( NVIDIA-r2 )"` и `RESTRICT`, содержащий `mirror` и `bindist`: URL `download.nvidia.com` не подлежит зеркалированию, а `NOTICE.md` апстрима не гарантирует право распространения извлечённого firmware. RESTRICT также содержит `strip` и `binchecks` (по конвенции `sys-kernel/linux-firmware`): два сгенерированных firmware-файла — ELF-контейнеры RISC-V (прошивка GSP-RM выполняется на RISC-V-ядрах внутри GPU), хостовые strip/scanelf не способны их обработать и шумят QA-уведомлениями при каждой сборке, а firmware-блобы не подлежат strip-у; модуль при этом strip-ится самим `linux-mod-r1` через свой `USE=+strip`.

#### Scenario: Метаданные пакета
- **WHEN** проверить ebuild пакета
- **THEN** `LICENSE` содержит `NVIDIA-r2` под условием флага `firmware`, `RESTRICT` содержит `mirror` и `bindist`

#### Scenario: Лицензионные тексты установлены
- **WHEN** после merge проверить каталоги лицензий
- **THEN** тексты GPL-2.0, CMP40HX-MIT и NVIDIA-MIT присутствуют в каталоге лицензий пакета, а `NVIDIA-LICENSE` и `NOTICE.md` — в `/usr/share/licenses/gpu-unlock-firmware/`