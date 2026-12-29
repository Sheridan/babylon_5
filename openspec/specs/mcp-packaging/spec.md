# mcp-packaging Specification

## Purpose

Определяет наблюдаемое поведение семейства `dev-python/mcp` + `dev-python/mcp-types` (клиентская библиотека Model Context Protocol) в оверлей-репозитории `babylon_5`: какая версия семейства доступна из оверлея, как обеспечиваются lockstep-пины семейства и откат на предыдущую версию, каково происхождение эбилдов (bundled-импорт из `Sheridan/mcp-gentoo`) и как разрешаются их зависимости.

## Requirements

### Requirement: Версии семейства mcp

Оверлей `babylon_5` поставляет `dev-python/mcp` и `dev-python/mcp-types` версии 2.4.0; эбилд предыдущей версии 2.3.0 SHALL оставаться в каталоге каждого пакета (правило оверлея «Оверлей хранит ebuild предыдущей версии», `context` в `openspec/config.yaml`) — откат `emerge =<pkg>-2.3.0` должен оставаться возможным.

_Источник версии_: bundled-эбилды `deployment/gentoo/` репозитория `Sheridan/mcp-gentoo` (master); модельный апстрим — `modelcontextprotocol/python-sdk`, тег `v2.4.0`.

#### Scenario: Две версии рядом

- **WHEN** оверлей обновлён до 2.4.0
- **THEN** каталоги `dev-python/mcp` и `dev-python/mcp-types` содержат эбилды `*-2.3.0.ebuild` и `*-2.4.0.ebuild`, и pkgcheck finding `RedundantVersion` для 2.3.0 является by-design

### Requirement: Lockstep-пины семейства mcp

Эбилд `dev-python/mcp` SHALL пинить `=dev-python/mcp-types-${PV}` (семейство на одном PV), а эбилды `app-admin/mcp-gentoo` (live `9999` и versioned `0.8.0`) SHALL пинить `>=dev-python/mcp-2.4` и `<dev-python/mcp-3`; пины разрешаются версиями оверлея, пин апстрима не ослабляется.

#### Scenario: Lockstep-пин разрешается оверлеем

- **WHEN** emerge разрешает `dev-python/mcp-2.4.0`
- **THEN** его зависимость `=dev-python/mcp-types-2.4.0` удовлетворяется эбилдом оверлея того же PV, а пины `>=dev-python/mcp-2.4` эбилдов `app-admin/mcp-gentoo-9999` и `app-admin/mcp-gentoo-0.8.0` — той же версией

### Requirement: Происхождение bundled-импорта

Эбилды `dev-python/mcp`, `dev-python/mcp-types` и versioned-эбилд `app-admin/mcp-gentoo-0.8.0` SHALL быть дословными копиями bundled-эбилдов `Sheridan/mcp-gentoo` (ветка IMPORT; адаптация — только пины зависимостей под импортируемые версии).

#### Scenario: Дословная копия bundled-эбилда

- **WHEN** эбилд оверлея (`dev-python/mcp/mcp-<PV>.ebuild`, `dev-python/mcp-types/mcp-types-<PV>.ebuild` или `app-admin/mcp-gentoo/mcp-gentoo-<PV>.ebuild`) сравнён с bundled-эбилдом `deployment/gentoo/` апстрима `Sheridan/mcp-gentoo` того же PV
- **THEN** diff пуст (эбилд не переписан под конвенции оверлея; pkgcheck-находки, производные от дословного импорта — например `NoFinalNewline`, — приводятся в отчёт как есть, ebuild не правится)

### Requirement: Дизайн зависимостей семейства mcp

Набор зависимостей эбилда SHALL зеркалить METADATA `Requires-Dist` апстрима соответствующей версии; зависимости SHALL разрешаться из `::gentoo` или оверлея; extras `cli`, `rich`, `skills` (payload pyyaml) и требование `pywin32` SHALL не паковаться (дизайн апстрима); пакеты SHALL иметь `RESTRICT="test"` и `KEYWORDS="~amd64 ~arm64"`.

#### Scenario: Зависимости разрешаются без дублирования gentoo

- **WHEN** RDEPEND `dev-python/mcp-2.4.0` разрешается на хосте
- **THEN** все зависимости удовлетворяются `::gentoo` (фактический репозиторий хоста — `/storage/ceph/gentoo/portage`) или оверлеем (`sse-starlette` 3.7.1), и ни один из них не импортируется в оверлей повторно (`dev-python/{mcp,mcp-types,sse-starlette}` в `::gentoo` отсутствуют)

### Requirement: Версия app-admin/mcp-gentoo

Оверлей `babylon_5` поставляет `app-admin/mcp-gentoo` версии `0.8.0` — первый versioned-эбилд пакета; источник — bundled-эбилд из `deployment/gentoo/app-admin/mcp-gentoo/` репозитория `Sheridan/mcp-gentoo` (master; смержен PR #33 после cut тега `v0.8.0`), SRC_URI — тарбол тега `v0.8.0`. Live-ebuild `9999` SHALL оставаться в каталоге (ресинхронизируется на месте, не удаляется — исключение live-`9999` из правила проекта, `context` в `openspec/config.yaml`).

#### Scenario: Versioned-эбилд рядом с live-ebuild

- **WHEN** оверлей обновлён до 0.8.0
- **THEN** каталог `app-admin/mcp-gentoo` содержит эбилды `mcp-gentoo-0.8.0.ebuild` и `mcp-gentoo-9999.ebuild` (live-ebuild не удалён), и оба эбилда используют общий AUX `files/mcp-gentoo.service`

### Requirement: Синхронизация AUX app-admin/mcp-gentoo

AUX-файл `files/mcp-gentoo.service` пакета `app-admin/mcp-gentoo` SHALL побайтово совпадать с bundled-файлом `deployment/gentoo/app-admin/mcp-gentoo/files/mcp-gentoo.service` апстрима `Sheridan/mcp-gentoo` (master); запись AUX в Manifest SHALL соответствовать digest'у синхронизированного файла.

#### Scenario: AUX-файл синхронизирован с апстримом

- **WHEN** оверлейный `app-admin/mcp-gentoo/files/mcp-gentoo.service` сравнён с bundled-файлом апстрима (master)
- **THEN** diff пуст, а Manifest содержит AUX-запись с digest'ом синхронизированного файла (старая digest-запись перегенерирована)
