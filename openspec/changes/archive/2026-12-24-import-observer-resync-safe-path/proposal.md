# Proposal

## Why

Апстрим `Sheridan/observer` (live-репозиторий, тегов/релизов нет) после точки ресинхронизации `2323e36` (24.12.2026, зафиксирована в change'е `import-observer-resync`) получил один коммит `d44bd0d` — архивацию апстрим-изменения `fix-launcher-safe-path`. Оно чинит запуск сервиса из `/usr/bin`:

- **Launcher `/usr/bin/observer` падал с exit 127 при каждом старте.** Shebang `#!/usr/bin/${EPYTHON}` запускает Python из каталога скрипта, и Python добавляет `/usr/bin` в `sys.path[0]`. В `/usr/bin` лежат python-exec2 wrapper-скрипты других пакетов (в частности `/usr/bin/bottle.py` от `dev-python/bottle`); observer импортирует `bottle` (grafana listener), импорт резолвился в wrapper, тот читал `argv[0]`, не находил реализации python3.14 и завершался с «this Python implementation (python3.14) is not supported by the script» (exit 127), убивая сервис. Наблюдение апстрима на spc при верификации home-it `observer-ebuild-migration`; A/B-проверено вручную: с `-P` launcher работает чисто.
- **Фикс апстрима:** флаг safe-path `-P` (Python ≥ 3.11; эбилд требует 3.14) в shebang генерируемого launcher'а — `#!/usr/bin/${EPYTHON} -P`. Каталог скрипта остаётся вне `sys.path`, все импорты резолвятся из site-packages, ни один wrapper в `/usr/bin` не может их затенить (весь класс shadowing, не только `bottle`). Позиция launcher'а, юнит, зависимости, конфиг, шаблоны — не тронуты.

Зависимости (RDEPEND/BDEPEND), USE-флаги, layout (`files/`, `metadata.xml`), компаньоны `acct-user`/`acct-group` — без изменений в диапазоне (сверено по diff compare `2323e36...d44bd0d`: изменены только bundled-эбилд, `doc/packaging.md` и спек-артефакты апстрима).

## What Changes

- Ветка **IMPORT** (ресинхронизация live-ebuild'а на месте): `app-admin/observer/observer-9999.ebuild` — дословная копия bundled-эбилда `packaging/gentoo/app-admin/observer/observer-9999.ebuild` апстрима `d44bd0d` (blob `c0c2e522…`). Итоговое изменение относительно прошлого состояния: shebang launcher'а `#!/usr/bin/${EPYTHON} -P` + комментарий о shadowing.
- `Manifest` `app-admin/observer` перегенерирован (изменился digest EBUILD; AUX-записи нетронуты).
- НЕ меняются: `files/` (config.yaml, observer.service, 4 шаблона — blob-идентичны апстриму `d44bd0d`), `metadata.xml`, `acct-user/observer`, `acct-group/observer`, `profiles/package.use` (дефолт `systemd` актуален).
- Спек-дельта **требуется**: апстрим изменил спек-поведение своего `gentoo-packaging` (launcher SHALL работать с исключённым каталогом скрипта из import path + сценарий с python-exec2 wrapper'ами). В спек оверлея `observer-packaging` модифицируется требование «Состав устанавливаемых файлов»: launcher с safe-path `-P` + сценарий запуска на системе с wrapper'ами в `/usr/bin`.

## Impact

- Изменённые файлы: `app-admin/observer/{observer-9999.ebuild,Manifest}`, дельта спек `observer-packaging`.
- Live-ebuild: дистиллов нет, fetch — git-клон апстрима; правило «хранить предыдущую версию» к `9999` не применяется (ресинхронизируется на месте).
- Проверка валидности — лестница `build-package` (digest → `sudo pkgcheck scan` → `emerge --buildpkgonly` через `PORTDIR_OVERLAY=<рабочее дерево>`; шаг merge не выполнял — доктрина no-merge). Состояние хоста на момент оформления change'а (emerge.log, VDB, systemctl): установка на хост выполнена параллельно, вне этого change'а — merge `observer-9999` 24.12.2026 22:18 из установленного клона `/var/db/repos/babylon_5`, в который эбилд и Manifest были вручную скопированы из рабочего дерева (незакоммиченные копии); `/usr/bin/observer` на хосте содержит shebang с `-P`, `observer.service` enabled и active (running) — фикс работает. Установленный клон в этом состоянии нестабилен (ручные копии будут затёрты/сконфликтуют при следующем sync): чистота клона после штатного sync — follow-up (tasks 4.4). Сборка лёгкая (чистый Python), тяжёлых C++-фаз нет.
- Существующие пакеты оверлея не затронуты.
- Out of scope: merge/установка на хост (доктрина no-merge), коммит/push и архивация change'а (follow-up пользователя), правка апстрима.