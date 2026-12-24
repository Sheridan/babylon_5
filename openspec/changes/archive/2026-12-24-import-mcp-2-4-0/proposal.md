# Proposal

## Why

Апстрим [Sheridan/mcp-gentoo](https://github.com/Sheridan/mcp-gentoo) в PR #22 `upgrade-mcp-sdk` (коммит `51c3c39`, merge `771cff1`, 2026-12-20) поднял пин mcp до `>=2.4` и положил в bundled-дерево `deployment/gentoo/` новые ebuild'ы `dev-python/mcp/mcp-2.4.0.ebuild` и `dev-python/mcp-types/mcp-types-2.4.0.ebuild` («the mcp floor moves to >=2.4 — SDK 2.4.0 in the venv and the lock, new 2.4.0 overlay ebuilds with regenerated Manifests, and the emerge/integration tiers re-verified in the QEMU VM» — архив коммита). Оверлей `babylon_5` содержит семейство на 2.3.0 (импорт 15.12, коммит `07bb75f`); live-ebuild `app-admin/mcp-gentoo-9999` был ресинхронизирован тогда же с ослабленным пином `>=dev-python/mcp-2.3` (на момент импорта 2.4.0 ещё не существовало). Ре-импорт подтверждён оператором по отчёту проверки обновлений (finding «ре-импорт», ветка IMPORT), включая приведение пина `app-admin/mcp-gentoo-9999` к апстрим-значению `>=dev-python/mcp-2.4`.

### Changelog-дайджест (модельный апстрим SDK: `modelcontextprotocol/python-sdk`, v2.3.0 → v2.4.0)

Источник — release notes GitHub `v2.4.0` (2026-12-18); у live-репозитория `Sheridan/mcp-gentoo` релизов нет, пересказ по журналу коммитов (PR #22) и release notes модельного апстрима.

- **Новое**: OAuth-клиент `mcp.client.oauth` (#4136); расширение Agent Skills (SEP-2640, `mcp[skills]` extra, payload pyyaml) (#3485, #4138, #4085); публичные точки расширения и middleware (SEP-3371) (#4137, #4164); поддержка Python 3.15.
- **Breaking (апстрим)**: Python 3.10 снят (requires `>=3.11`) — на план правки не влияет: `PYTHON_COMPAT=( python3_{12..15} )` у эбилдов оверлея; изменения поведения протокола (compact JSON-сериализация, HTTP 200 для ошибок handler'ов, 405 на stateless GET и т.п.) — runtime-поведение, packaging-план не затрагивают.
- **Влияющее на план правки ebuild'ов**: lockstep-пин `mcp-types==2.4.0` (отражён в bundled-эбилде как `=dev-python/mcp-types-2.4.0`); флур pydantic поднят до `>=2.14.0` на python3_15 (в bundled-эбилде через `python_gen_cond_dep`; разрешается `::gentoo` — pydantic 2.14.4); новый extra `skills` (pyyaml) **не пакуется** by design апстрима («its pyyaml payload lands with the change that packages skills support» — комментарий bundled-эбилда).
- **Заметка вне объёма**: у модельного апстрима вышел `v2.4.1` (2026-12-21), но bundled-эбилдов 2.4.1 у `Sheridan/mcp-gentoo` нет — целевая версия подтверждения (2.4.0) не меняется; 2.4.1 — кандидат на следующий цикл обновления, когда апстрим запакует его.

### Находки по зависимостям (mcp 2.4.0 и mcp-types 2.4.0)

Источник — METADATA sdist PyPI (сверено с bundled-эбилдами: совпадение полное) и каталоги репозиториев хоста. Фактический `::gentoo` хоста — `/storage/ceph/gentoo/portage` (rsync; снапшот `/var/db/repos/gentoo` устарел — март 2022, в отчётах не используется как источник разрешения).

| Зависимость | Пин 2.4.0 | Источник разрешения |
|---|---|---|
| dev-python/mcp-types | `=2.4.0` (lockstep) | оверлей (импортируется этим change'ом) |
| dev-python/pydantic | `>=2.12.0` (<3.15) / `>=2.14.0` (3.15) | `::gentoo` (2.14.4) |
| dev-python/anyio | `>=4.9` / `>=4.10` (3.14+) | `::gentoo` (4.16.0) |
| dev-python/httpx2 | `>=2.10.0` | `::gentoo` (2.18.1) |
| dev-python/jsonschema | `>=4.20.0` | `::gentoo` (4.26.0) |
| dev-python/opentelemetry-api | `>=1.28.0` | `::gentoo` (1.46.1) |
| dev-python/pyjwt + cryptography | `>=2.10.1` (crypto extra) | `::gentoo` (2.15.1 / 51.0.1) |
| dev-python/python-multipart | `>=0.0.9` | `::gentoo` (0.0.34) |
| dev-python/sse-starlette | `>=3.0.0` | оверлей (3.7.1, без изменений — bundled-эбилд апстрима не менялся) |
| dev-python/starlette | `>=0.27` / `>=0.48.0` (3.14+) | `::gentoo` (1.10.0) |
| dev-python/typing-extensions | `>=4.13.0` | `::gentoo` (4.16.0) |
| dev-python/typing-inspection | `>=0.4.1` | `::gentoo` (0.4.4) |
| dev-python/uvicorn | `>=0.31.1` | `::gentoo` (0.57.0) |
| dev-python/uv-dynamic-versioning | BDEPEND mcp-types | `::gentoo` (0.14.1) |

Новых/удалённых зависимостей относительно 2.3.0 нет — только два изменения внутри-set'а (lockstep-пин mcp-types, флур pydantic на 3.15). `mcp`, `mcp-types`, `sse-starlette` в `::gentoo` отсутствуют → импорт в оверлей корректен, затенения gentoo не возникает. Distfile `mcp-2.4.0.tar.gz` / `mcp_types-2.4.0.tar.gz` уже в DISTDIR, sha256 сверены с PyPI (совпадают).

Layout/сборка: PEP 517 sdist с PyPI (`inherit distutils-r1 pypi`, hatchling), перестановок layout нет. Гипотеза USE-флагов: новых опций сборки нет — extra `skills`/`cli`/`rich` не пакуется by design, `IUSE` не меняется; у `app-admin/mcp-gentoo` правка только пин-а, `IUSE` не меняется.

## What Changes

Ветка **IMPORT** (апстрим поставляет собственные ebuild'ы):

- `dev-python/mcp/mcp-2.4.0.ebuild` — дословная копия bundled-эбилда `Sheridan/mcp-gentoo` (master, `deployment/gentoo/dev-python/mcp/mcp-2.4.0.ebuild`);
- `dev-python/mcp-types/mcp-types-2.4.0.ebuild` — дословная копия bundled-эбилда;
- `app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild` — ресинхронизация на месте: пин `>=dev-python/mcp-2.3` → `>=dev-python/mcp-2.4` (единственное расхождение с upstream HEAD; результат побайтово совпадёт с bundled-эбилдом апстрима);
- перегенерация Manifest'ов `dev-python/mcp` и `dev-python/mcp-types`;
- эбилды 2.3.0 **не удаляются** (правило оверлея: ровно одна предыдущая версия рядом с текущей).

## Impact

- Новые файлы: `dev-python/mcp/mcp-2.4.0.ebuild`, `dev-python/mcp-types/mcp-types-2.4.0.ebuild`; правки: `app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild` (одна строка), Manifest'ы двух каталогов.
- Проверка валидности — лестница `build-package` из рабочего дерева через `PORTDIR_OVERLAY` (установленный клон `/var/db/repos/babylon_5` новых версий ещё не содержит; ручные копирования в него запрещены — `context` оверлея): manifest → pkgcheck → `emerge --buildpkgonly` (merge не выполняется — доктрина no-merge) → инспекция binpkg. Все три пакета (включая live `app-admin/mcp-gentoo-9999`) собраны `--buildpkgonly` успешно — гейт «dependencies merged» относится к BDEPEND, RDEPEND-пины разрешаются в дереве; фактический `::gentoo` хоста — `/storage/ceph/gentoo/portage` (rsync-дерево), а не устаревший снапшот `/var/db/repos/gentoo`.
- Тяжёлых C++-сборок нет (python-пакеты) — гейт разрешения не требуется.
- Out of scope: версия 2.4.1 (нет bundled-эбилда у апстрима — follow-up), merge/установка на хост, синхронизация установленного клона оверлея (commit/push — за пользователем).