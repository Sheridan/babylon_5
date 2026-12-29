# Proposal

## Why

Апстрим [Sheridan/mcp-gentoo](https://github.com/Sheridan/mcp-gentoo) 29.12.2026 выпустил первый формальный релиз `v0.8.0` (GitHub release, 19:11 UTC) и положил в bundled-дерево `deployment/gentoo/` первый versioned-эбилд `app-admin/mcp-gentoo/mcp-gentoo-0.8.0.ebuild` (PR #33 `release-0.8.0-ebuild`, коммит `c357855`, merge `e737a4d` — «Versioned ebuild 0.8.0 — the release's install path: … mcp-gentoo-0.8.0.ebuild from the tag tarball with ~amd64 ~arm64 keywords, Manifest regenerated in the QEMU VM …»). Ре-импорт подтверждён оператором по отчёту проверки обновлений: versioned-эбилд `mcp-gentoo-0.8.0.ebuild` из bundled-дерева + ресинхронизация устаревшего AUX-файла `files/mcp-gentoo.service` с перегенерацией Manifest; live-`9999` остаётся по правилу проекта.

**Нюанс источника (зафиксирован в design.md, решение 1):** тег `v0.8.0` (sha `b1a7776`, cut 18:46 UTC) был создан **до** мержа PR #33 (19:21 UTC) — в дереве тега versioned-эбилда нет (тарбол тега содержит bundled-дерево только с `9999` и старым AUX). Эбилд существует на master (HEAD `e737a4d`); формулировка подтверждения «(тег v0.8.0)» уточняется как «master; версия из тега v0.8.0 (SRC_URI эбилда — тарбол тега)». План правки не меняется.

### Changelog-дайджест (0.8.0 — первый формальный релиз)

Источник — `CHANGELOG.md` тега `v0.8.0` (идентичен телу GitHub release `v0.8.0`): запись суммирует всю историю проекта по доменам возможностей, не является хронологическим списком изменений.

- **Breaking-изменений для плана правки ebuild'ов нет**: оверлейный `mcp-gentoo-9999.ebuild` побайтово совпадает с bundled-эбилдом master HEAD (diff пуст); versioned-эбилд — новый путь установки, а не замена live.
- **Влияющее на план правки ebuild'ов**: (1) новый versioned-эбилд `mcp-gentoo-0.8.0.ebuild` в `deployment/gentoo/` (master, PR #33) — импортируется дословно; SRC_URI — тарбол тега `v0.8.0`, `KEYWORDS="~amd64 ~arm64"`. (2) AUX `files/mcp-gentoo.service` устарел: после архива `wildcard-bind-addresses` комментарий юнита в апстриме сократился на 3 байта (1540 → 1537) архивом `wildcard-bind-addresses` (ADR 0037/0038 — bind-address на выбор администратора, wildcard-словарь `all`/`0.0.0.0`/`::`/interface); апстрим перегенерировал свой Manifest (коммит `fc43acb`: «the AUX entry for mcp-gentoo.service is stale … regenerate»). Оверлейный AUX (1531 Б) ещё старше — содержит «loopback-only binding» вместо «bind-address validation» → ресинхронизация с bundled-файлом (1537 Б).
- **Runtime-поведение** (ADR 0037/0038 wildcard-bind, 0029/0039 shutdown drain, 0023 portage-compat gate и пр.) — на packaging-план не влияет.
- **Процесс релизов** (ADR 0040): tag → GitHub release → versioned-ebuild PR — объясняет порядок «тег без versioned-эбилда».

### Находки по зависимостям (mcp-gentoo 0.8.0)

Источник — RDEPEND bundled-эбилда `mcp-gentoo-0.8.0.ebuild` (master); сверен с RDEPEND оверлейного `9999` — **наборы идентичны**, новых/удалённых зависимостей нет:

| Зависимость | Пин | Источник разрешения |
|---|---|---|
| sys-apps/pciutils, sys-apps/dmidecode | hard | `::gentoo` |
| dev-python/mcp | `>=2.4`, `<3` | оверлей (`mcp-2.4.0`) |
| dev-python/pydantic, dev-python/starlette, dev-python/mcp-types | — | `::gentoo` / оверлей (`mcp-types-2.4.0`) |
| usb? (usbutils), smartctl? (smartmontools), btrfs?/zfs?/xfs?/ext2? | USE-условные | `::gentoo` |

`dev-python/{mcp,mcp-types,sse-starlette}` в `::gentoo` отсутствуют → оверлейные эбилды remain; дрейфа нет (все пять bundled-эбилдов dev-python 2.3.0/2.4.0/3.7.1 побайтово совпадают с оверлейными — diff пуст, повторному импорту не подлежат).

Layout тарбола тега `v0.8.0` (2 299 040 Б): корень `mcp-gentoo-0.8.0/`, пути эбилда на месте — `README.md`, `INSTALL.md`, `DEVELOPMENT.md`, `docs/` (79 файлов), `deployment/config.example.toml`, `pyproject.toml` (PEP 517, hatchling). BLAKE2B/SHA512 тарбола **совпали с записями DIST** Manifest'а апстрима master (`617a82cf…`/`162a5fe3…`) — дистрибутив аутентифицирован.

Гипотеза USE-флагов: новых опций сборки нет — `IUSE` versioned-эбилда идентичен `9999` (`usb smartctl btrfs zfs xfs ext2`), `IUSE` не меняется.

## What Changes

Ветка **IMPORT** (апстрим поставляет собственные ebuild'ы):

- `app-admin/mcp-gentoo/mcp-gentoo-0.8.0.ebuild` — дословная копия bundled-эбилда `Sheridan/mcp-gentoo` (master, `deployment/gentoo/app-admin/mcp-gentoo/mcp-gentoo-0.8.0.ebuild`);
- `app-admin/mcp-gentoo/files/mcp-gentoo.service` — ресинхронизация с bundled-файлом апстрима (master; 1531 → 1537 Б, комментарий «loopback-only binding» → «bind-address validation»);
- перегенерация Manifest `app-admin/mcp-gentoo` (новая пара EBUILD 0.8.0 + DIST тарбола тега; новый AUX-digest; записи `9999`/`metadata.xml` сохраняются);
- `mcp-gentoo-9999.ebuild` **не правится и не удаляется** (побайтово совпадает с upstream HEAD; live-эбилд остаётся по правилу проекта — исключение из правила «одна предыдущая версия»);
- эбилды `dev-python/*` не трогаются (дрейфа нет).

## Impact

- Новые файлы: `app-admin/mcp-gentoo/mcp-gentoo-0.8.0.ebuild`; правки: `app-admin/mcp-gentoo/files/mcp-gentoo.service` (комментарий), `app-admin/mcp-gentoo/Manifest`.
- Проверка валидности — лестница `build-package` из рабочего дерева через `PORTDIR_OVERLAY` (установленный клон `/var/db/repos/babylon_5` нового эбилда не содержит; ручные копирования в него запрещены — `context` оверлея): manifest → pkgcheck → `emerge --buildpkgonly` (merge не выполняется — доктрина no-merge) → инспекция binpkg. Distfile `mcp-gentoo-0.8.0.tar.gz` в DISTDIR отсутствует → fetch под sudo при генерации Manifest.
- Тяжёлых C++-сборок нет (Python-пакет, сборка быстрая) — гейт разрешения не требуется.
- Out of scope: merge/установка на хост; синхронизация установленного клона оверлея (commit/push — за пользователем); `dev-python`-семейство (дрейфа нет).