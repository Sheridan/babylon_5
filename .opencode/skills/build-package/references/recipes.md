# Recipes — проверка валидности пакетов оверлея babylon_5

Команды лестницы проверки (SKILL.md §2–§5). Все команды выполняются из корня рабочего дерева оверлея (`/home/sheridan/development/babylon_5`), если не сказано иное. Пути `<…>` — подстановки; примеры с реальными пакетами оверлея даны для сверки формата.

Факты машины, на которые опираются рецепты (проверено 24.12.2026):

- `ebuild` — команда `sys-apps/portage` (`/usr/bin/ebuild`), работает из корня рабочего дерева («Appending … to PORTDIR_OVERLAY»);
- `pkgcheck` — `/usr/bin/pkgcheck`; без sudo падает на root-owned `/etc/portage/repos.conf/aimerge-test*.conf` (mode 600) → в рецептах всегда sudo;
- DISTDIR — `/storage/ceph/gentoo/distfiles` (владелец `portage:portage`, world-readable): чтение кэшированных distfile без root, запись (fetch) — только под sudo;
- PKGDIR — `/storage/hdd/portage/packages` (binpkg'и оверлея уже лежат там — `app-ai/strata-*.tbz2`; world-readable `644`, формат `.tbz2`, `tar tjf`/`tar xjf` раскрывают дерево установки; каталог `app-ai/` root-owned → запись под sudo);
- портage-tmpdir — `/storage/hdd/tmp` (`PORTAGE_TMPDIR` в make.conf): sandbox IMAGE emerge сам размещает в `/storage/hdd/tmp/portage/<cat>/<PF>/image` (в стандартном Gentoo — `/var/tmp/portage/…`; специфика машины, смысл не меняется);
- `/var/db/repos/gentoo` и `/var/db/repos/babylon_5` присутствуют; GitHub API доступен без авторизации (лимит 60 req/h).

## 1. Digest Manifest'ов

```bash
# Из корня оверлея; rc 0, Manifest перегенерирован (записи старых ebuild'ов сохраняются)
ebuild dev-python/mcp-types/mcp-types-2.3.0.ebuild clean manifest

# Новый distfile (fetch пишет в DISTDIR portage:portage) — под sudo:
sudo ebuild app-ai/strata/strata-0.2.38.ebuild clean manifest
# после прогона владельцы в DISTDIR выставляет portage сам (root-файлов не остаётся)
```

Проверка идемпотентности на нетронутом ebuild: `git status --porcelain <pkg>/` после `manifest` — пусто, если ebuild и distfile не менялись.

## 2. pkgcheck

```bash
# sudo обязателен: root-owned /etc/portage/repos.conf/aimerge-test*.conf (mode 600)
sudo pkgcheck scan app-ai/strata
sudo pkgcheck scan dev-python/mcp dev-python/mcp-types

# By-design findings семейства strata — НЕ «чинить» (спека strata-packaging):
#   RedundantVersion   — предыдущие ebuild'ы хранятся рядом («Оверлей хранит ebuild предыдущей версии»)
#   RequiredUseDefaults — дефолты USE оверлей не выставляет (^^ ( main-engine q4lite ), выбор за хостом)
# Preexisting (например PythonCompatUpdate python3_15 у движков) — в отчёт как есть.
```

## 3. Сборка без merge: `emerge --buildpkgonly`

```bash
# Оценка объёма — что будет строиться (Dependencies уже смержены → только целевой пакет)
emerge --color=n --pretend --buildpkgonly dev-python/mcp-types

# Сборка binpkg в PKGDIR без merge (sudo — запись в PKGDIR/portage-tmpdir):
sudo emerge --color=n --buildpkgonly dev-python/mcp-types
# пример на 24.12.2026: rc 0, ">>> Creating binpkg / >>> Done",
#   /storage/hdd/portage/packages/dev-python/mcp-types-2.3.0.tbz2 (457093 Б, 139 записей);
#   merge не выполнялся — система не затронута
```

Оговорка man'а portage (`--buildpkgonly`, `-B`): «Creates binary packages for all ebuilds processed without actually merging the packages. This comes with the caveat that **all build-time dependencies must already be emerged on the system**» — при несмерженных BDEPEND emerge отказывает в разрешении → fallback (SKILL.md §4): статика + `ebuild <file> clean unpack`, пометка в отчёт, зависимости на хост по собственной инициативе не ставятся.

**Тяжёлые сборки** (`app-ai/strata-engine*`, `app-ai/maya` — CUDA/HIP, десятки минут, зависят от USE/GPU машины): запуск только после явного разрешения пользователя на этой машине (гейт — SKILL.md §3).

## 4. Инспекция binpkg

```bash
# Список записей архива (дерево установки читается без распаковки):
tar tjf /storage/hdd/portage/packages/app-ai/strata-0.2.37.tbz2 | head
# пример на 24.12.2026: 2077 записей; ./usr/bin/strata, ./etc/strata/… — дерево установки видно

# Распаковка в временный каталог — для сверки состава со спек-требованием (SKILL.md §5):
mkdir -p /tmp/opencode/binpkg-inspect/<PF>
tar xjf /storage/hdd/portage/packages/<cat>/<PF>.tbz2 -C /tmp/opencode/binpkg-inspect/<PF>
# предупреждение bzip2 «trailing garbage after EOF ignored» — штатное: к binpkg
# присоединён VDB-запись portage после tar-потока; распаковка при этом полная
find /tmp/opencode/binpkg-inspect/<PF> -type f | sort   # список файлов для сверки
```

Спек пакета для сверки читается самим build-package: `openspec/specs/<pkg>-packaging/spec.md` (требование о составе установки / layout установки). Спек (или требование) отсутствует — список файлов в отчёт без сверки. Временный каталог инспекции — убрать после проверки.

## 5. Факты машины (сводка)

| Факт | Значение |
|---|---|
| PKGDIR | `/storage/hdd/portage/packages` (запись — sudo; binpkg world-readable `644`) |
| DISTDIR | `/storage/ceph/gentoo/distfiles` (fetch — sudo; владельцы выставляет portage) |
| PORTAGE_TMPDIR | `/storage/hdd/tmp` (sandbox IMAGE: `/storage/hdd/tmp/portage/<cat>/<PF>/image`) |
| Формат binpkg | `.tbz2`, каталог `<cat>/` внутри PKGDIR; tar-поток + присоединённый VDB |
| sudo для pkgcheck | обязателен (root-owned `/etc/portage/repos.conf/aimerge-test*.conf`) |
