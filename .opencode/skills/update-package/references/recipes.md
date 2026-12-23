# Recipes — команды обновления пакетов оверлея babylon_5

Все команды выполняются из корня рабочего дерева оверлея (`/home/sheridan/development/babylon_5`), если не сказано иное. Пути `<…>` — подстановки; примеры с реальными ebuild'ами оверлея даны для сверки формата.

Факты машины, на которые опираются рецепты (проверено 24.12.2026):

- `ebuild` — команда `sys-apps/portage` (`/usr/bin/ebuild`), работает из корня рабочего дерева («Appending … to PORTDIR_OVERLAY»);
- `pkgcheck` — `/usr/bin/pkgcheck`; без sudo падает на root-owned `/etc/portage/repos.conf/aimerge-test*.conf` (mode 600) → в рецептах всегда sudo;
- DISTDIR — `/storage/ceph/gentoo/distfiles` (владелец `portage:portage`, world-readable): чтение кэшированных distfile без root, запись (fetch) — только под sudo;
- портage-tmpdir — `/storage/hdd/tmp` (`PORTAGE_TMPDIR` в make.conf); sandbox-IMAGE `ebuild`-команда сама кладёт в `/storage/hdd/tmp/portage/<cat>/<PF>/image` (в стандартном Gentoo — `/var/tmp/portage/…`; специфика машины, смысл не меняется: IMAGE временный, система не затрагивается);
- `/var/db/repos/gentoo` и `/var/db/repos/babylon_5` присутствуют; GitHub API доступен без авторизации (лимит 60 req/h).

## 1. Разведка (GitHub API)

```bash
# Дефолтная ветка репозитория (нужна для /git/trees/<ref>)
curl -s https://api.github.com/repos/<owner>/<repo> | grep '"default_branch"'
# пример: Sheridan/mcp-gentoo → master; Niko1221/Strata → main

# Релизы: tag_name + body (changelog/release notes); последний стабильный — первый не-prerelease
curl -s "https://api.github.com/repos/<owner>/<repo>/releases?per_page=10"
curl -s "https://api.github.com/repos/<owner>/<repo>/releases/latest"

# Теги — если релизов нет
curl -s "https://api.github.com/repos/<owner>/<repo>/tags?per_page=15"
```

Стабильный тег vs prerelease: у `/releases` есть флаг `prerelease` (целевой — первый релиз с `"prerelease": false`); если только теги — тег без маркеров `rc`/`alpha`/`beta` (`v1.2.3` стабилен, `v1.3.0-rc1` — нет). Пример: `Niko1221/Strata`, 24.12.2026 — `/releases/latest` → `v0.2.41`.

```bash

# Дерево репозитория: поиск bundled-ebuild'ов и CHANGELOG
curl -s "https://api.github.com/repos/<owner>/<repo>/git/trees/<branch>?recursive=1" \
  | grep -oE '"path": *"[^"]*"' | grep -iE '\.ebuild|CHANGELOG'
# пример (Sheridan/mcp-gentoo, master):
#   deployment/gentoo/app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild
#   deployment/gentoo/dev-python/mcp/mcp-2.4.0.ebuild
#   deployment/gentoo/dev-python/mcp-types/mcp-types-2.4.0.ebuild
#   deployment/gentoo/dev-python/sse-starlette/sse-starlette-3.7.1.ebuild
```

Fallback при rate-limit или недоступности API — webfetch страниц релизов:

```bash
curl -sI "https://github.com/<owner>/<repo>/releases" | head -1   # проверка доступности → HTTP/2 200
```

## 2. Пакет и семейство в оверлее

```bash
# Пакеты, чьи HOMEPAGE/SRC_URI ссылаются на upstream-URL целевого репозитория
grep -rl "github.com/Niko1221/Strata" --include="*.ebuild" .
# пример вывода (семейство strata — 3 пакета):
#   ./app-ai/strata/strata-{0.2.32,0.2.35,0.2.37}.ebuild
#   ./app-ai/strata-engine/strata-engine-{0.2.35,0.2.37}.ebuild
#   ./app-ai/strata-engine-q4-lite/strata-engine-q4-lite-{0.2.35,0.2.37}.ebuild

# Lockstep-пины ~${PV} в RDEPEND — какие пакеты связаны с целевым
grep -rnE '~[a-z0-9-]+/[a-zA-Z0-9+-]+-\$\{PV\}' --include="*.ebuild" .
# пример вывода:
#   ./app-ai/strata/strata-0.2.37.ebuild:51: main-engine? ( ~app-ai/strata-engine-${PV} )
#   ./app-ai/strata/strata-0.2.37.ebuild:52: q4lite? ( ~app-ai/strata-engine-q4-lite-${PV} )

# Текущие версии пакета в оверлее (предыдущий ebuild хранится рядом — не удалять)
ls app-ai/strata/*.ebuild
# пример: strata-0.2.32.ebuild  strata-0.2.35.ebuild  strata-0.2.37.ebuild
```

## 3. Сверка с ::gentoo

```bash
# Есть ли пакет в ::gentoo вообще
ls -d /var/db/repos/gentoo/<cat>/<pkg> 2>/dev/null || echo "нет в ::gentoo"
# пример: ls -d /var/db/repos/gentoo/dev-python/mcp 2>/dev/null || echo "нет в ::gentoo"
#   → нет в ::gentoo  (dev-python/mcp, mcp-types, sse-starlette в ::gentoo отсутствуют)

# Каталог есть — какие версии поставляет ::gentoo (удовлетворяют ли пину приложения)
ls /var/db/repos/gentoo/dev-python/pydantic
# пример: Manifest  files  metadata.xml  pydantic-<версии>.ebuild
```

Версии, удовлетворяющие пину, смотреть по именам ebuild'ов в каталоге пакета.

## 4. Layout тарбола (разведка BUMP)

До правки эбилда — сверить структуру тарбола целевой версии с путями эбилда (SRC_URI из эбилда предыдущей версии, `${PV}` подставлен):

```bash
# Скачать тарбол (пример: SRC_URI из app-ai/strata/strata-0.2.37.ebuild)
curl -sL "https://github.com/Niko1221/Strata/archive/refs/tags/v0.2.37.tar.gz" -o /tmp/opencode/strata-0.2.37.tar.gz

# Если distfile уже в DISTDIR — сверка хешей вместо перекачивания
sha256sum /tmp/opencode/strata-0.2.37.tar.gz /storage/ceph/gentoo/distfiles/strata-0.2.37.tar.gz

# Layout: корень распаковки и пути, на которые ссылается эбилд
tar -tzf /tmp/opencode/strata-0.2.37.tar.gz | head
tar -tzf /tmp/opencode/strata-0.2.37.tar.gz | grep -E "terminal/setup.py|engine/CMakeLists.txt|tools/packaging"
```

Пример для 0.2.37 (проверено 24.12.2026): sha256 совпал с копией DISTDIR (`fff7b248f979a398…`, 58 838 014 Б); дерево содержит `Strata-0.2.37/{engine/CMakeLists.txt,terminal/setup.py,tools/packaging/…}` — пути эбилда на месте.

Расхождения layout с путями эбилда (переименованные/перенесённые ассеты, иной корень распаковки) — на чекпоинт (SKILL.md п. 6), молча не переписывать эбилд.

## 5. Импорт (ветка IMPORT)

Правила (дословно из design-решения change'а `add-update-package-skill`):

1. **Дословная копия** ebuild'ов из bundled-каталога репозитория (`deployment/gentoo/…`), без переписывания под конвенции оверлея.
2. Адаптация — **только пины** зависимостей под импортируемые версии; пин апстрима не ослаблять (апстрим поднял `>=dev-python/mcp-2.4` → импортируем `mcp-2.4.0`, а не ослабляем пин в оверлее).
3. Пакеты, присутствующие в `::gentoo` в версии, удовлетворяющей пину, **не дублировать** в оверлей (рецепт 3); факт дублирования — в отчёт.
4. Перегенерировать Manifest каждого импортированного пакета (рецепт 6.1).
5. Конфликт bundled-эбилда с инвариантами оверлея/спека — вопрос на чекпоинте (SKILL.md п. 6), решение в design.md change'а.

```bash
# Diff bundled-эбилда апстрима с эбилдом оверлея — что изменилось с прошлого импорта
diff <(curl -s "https://raw.githubusercontent.com/Sheridan/mcp-gentoo/master/deployment/gentoo/app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild") \
     app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild
# пример на 24.12.2026: единственное расхождение — пин
#   апстрим:  >=dev-python/mcp-2.4[${PYTHON_USEDEP}]
#   оверлей:  >=dev-python/mcp-2.3[${PYTHON_USEDEP}]   (ослаблен 15.12, когда mcp-2.4.0 ещё не существовал)

# Дословная копия нового bundled-эбилда в оверлей (пакет-каталог создать при импорте нового пакета)
curl -s "https://raw.githubusercontent.com/Sheridan/mcp-gentoo/master/deployment/gentoo/dev-python/mcp/mcp-2.4.0.ebuild" \
     -o dev-python/mcp/mcp-2.4.0.ebuild

# Те же для mcp-types (пин mcp-2.4.0 — =dev-python/mcp-types-2.4.0 — lockstep внутри апстрима)
curl -s "https://raw.githubusercontent.com/Sheridan/mcp-gentoo/master/deployment/gentoo/dev-python/mcp-types/mcp-types-2.4.0.ebuild" \
     -o dev-python/mcp-types/mcp-types-2.4.0.ebuild
```

## 6. Проверка валидности (без установки)

### 6.1 Digest Manifest'ов

```bash
# Из корня оверлея; rc 0, Manifest перегенерирован (записи старых ebuild'ов сохраняются)
ebuild dev-python/mcp-types/mcp-types-2.3.0.ebuild manifest

# Новый distfile (fetch пишет в DISTDIR portage:portage) — под sudo:
sudo ebuild app-ai/strata/strata-0.2.38.ebuild clean manifest
# после прогона владельцы в DISTDIR выставляет portage сам (root-файлов не остаётся)
```

Проверка идемпотентности на нетронутом ebuild: `git status --porcelain <pkg>/` после `manifest` — пусто, если ebuild и distfile не менялись.

### 6.2 pkgcheck

```bash
# sudo обязателен: root-owned /etc/portage/repos.conf/aimerge-test*.conf (mode 600)
sudo pkgcheck scan app-ai/strata
sudo pkgcheck scan dev-python/mcp dev-python/mcp-types

# By-design findings семейства strata — НЕ «чинить» (спека strata-packaging):
#   RedundantVersion   — предыдущие ebuild'ы хранятся рядом («Оверлей хранит ebuild предыдущей версии»)
#   RequiredUseDefaults — дефолты USE оверлей не выставляет (^^ ( main-engine q4lite ), выбор за хостом)
# Preexisting (например PythonCompatUpdate python3_15 у движков) — в отчёт как есть.
```

### 6.3 Sandbox-сборка (без emerge/merge)

```bash
# Фазы clean unpack install; IMAGE команда сама размещает под portage tmpdir
# (на этой машине /storage/hdd/tmp/portage/<cat>/<PF>/image), система не затрагивается
sudo ebuild dev-python/mcp-types/mcp-types-2.3.0.ebuild clean unpack install
# пример на 24.12.2026: rc 0, "Completed installing dev-python/mcp-types-2.3.0 into
#   /storage/hdd/tmp/portage/dev-python/mcp-types-2.3.0/image",installed tree 3640 KiB

# Для бинарных пакетов (opencode-bin, openspec-bin) — тот же формат (практика bump'ов 12.2026):
sudo ebuild app-ai/openspec-bin/openspec-bin-2.4.2.ebuild clean unpack install
```

Тяжёлые C++-сборки (`app-ai/strata-engine*`, CUDA/HIP) — **отдельная задача с вопросом-разрешением перед запуском** (SKILL.md, «Проверка валидности»): дольше и специфична для USE/GPU машины.

### 6.4 Чего скилл не делает никогда

- `emerge`/`merge` — установка только вручную пользователем (follow-up в отчёте);
- правка ebuild'ов/Manifest'ов до подтверждения чекпоинта;
- удаление предыдущих ebuild'ов (требование «Оверлей хранит ebuild предыдущей версии»).

## 7. OpenSpec change

```bash
openspec new change bump-strata-ebuild-0-2-38   # имя: bump-<pkg>-<version> / import-<pkg>, версия через дефисы
# артефакты: proposal.md (пересказ changelog + находки по зависимостям),
#   дельта спек (требования с закреплённой версией → целевая), tasks.md (проверки валидности — рецепты 6.1–6.3)
openspec validate bump-strata-ebuild-0-2-38 --strict
openspec instructions apply --change bump-strata-ebuild-0-2-38 --json   # прогресс и tasks для реализации
```

Референс архивных имён и структуры tasks: `openspec/changes/archive/2026-12-22-bump-strata-ebuild-0-2-37/`, `openspec/changes/archive/2026-12-23-bump-openspec-opencode-ebuilds/`.