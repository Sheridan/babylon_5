# Proposal

## Why

Апстрим `Sheridan/observer` (live-репозиторий, тегов/релизов нет) после точки импорта `408533b` (23.12.2026, зафиксирована в change'е `add-observer-ebuild`, task 3.2) получил один коммит `2323e36` — архивацию апстрим-изменения `fix-live-ebuild-merge`. Оно чинит слияние live-ebuild'а:

- **`src_compile() { :; }`** — no-op, блокирующий вызов `default_src_compile`'ом `emake` по репозиторному Makefile. Дефолтная цель Makefile — `start` (запуск сервиса через `uv run`); под `FEATURES="network-sandbox"` фаза compile падала (`uv` требует PyPI: «Failed to download requests … Network is unreachable (os error 101)» — наблюдение апстрима на хосте). Эбилд оверлея этого исправления лишён → тот же режим отказа на системах с network-sandbox.
- **`PROPERTIES="live"` с комментарием** — апстрим вобрал адаптацию оверлея (решение 2 design.md `add-observer-ebuild`) в свой bundled-эбилд; строка на месте, конфликта нет.

Зависимости (RDEPEND/BDEPEND), layout (`files/`, `metadata.xml`), компаньоны `acct-user`/`acct-group` — без изменений в диапазоне (сверено по blob-hash с апстримом `2323e36`). Исходный код приложения между `408533b` и `2323e36` не менялся — ресинхронизация чисто packaging'овая.

## What Changes

- Ветка **IMPORT** (ресинхронизация live-ebuild'а на месте): `app-admin/observer/observer-9999.ebuild` — дословная копия bundled-эбилда `packaging/gentoo/app-admin/observer/observer-9999.ebuild` апстрима `2323e36` (blob `c791c28…`). Поскольку адаптация `PROPERTIES="live"` поглощена апстримом, копия вносится **без собственных адаптаций** — IMPORT-доктрина в чистом виде. Итоговое изменение относительно прошлого состояния: комментарий над `PROPERTIES="live"` + блок `src_compile() { :; }` с комментарием.
- `Manifest` `app-admin/observer` перегенерирован (изменился digest EBUILD; AUX-записи нетронуты).
- НЕ меняются: `files/` (config.yaml, observer.service, 4 шаблона — blob-идентичны апстриму), `metadata.xml`, `acct-user/observer`, `acct-group/observer`, `profiles/package.use` (дефолт `systemd` актуален).
- Спек-дельта не требуется: требований с закреплённой версией нет (live-ebuild `9999` ресинхронизируется на месте — правило проекта), состав устанавливаемых файлов и наблюдаемое поведение пакета не изменились (спека `observer-packaging` актуальна как есть).

## Impact

- Изменённые файлы: `app-admin/observer/{observer-9999.ebuild,Manifest}`.
- Live-ebuild: дистиллов нет, fetch — git-клон апстрима; правило «хранить предыдущую версию» к `9999` не применяется.
- Проверка валидности — лестница `build-package` (digest → `sudo pkgcheck scan` → `emerge --buildpkgonly` через `PORTDIR_OVERLAY=<рабочее дерево>` — установленный клон `/var/db/repos/babylon_5` содержит эбилд до фикса, рабочий каталог override'ит его; merge не выполнялся). Полная сборка в этот раз возможна: компаньоны `acct-user/observer-0` и `acct-group/observer-0` смержены на хосте (BDEPEND-гейт `--buildpkgonly` пройден, в отличие от `add-observer-ebuild` task 3.2).
- Существующие пакеты оверлея не затронуты.
- Out of scope: merge/установка на хост (доктрина no-merge), коммит/push и архивация change'а (follow-up пользователя), правка апстрима.