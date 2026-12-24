# Recipe — разведка апстрима пакета оверлея babylon_5

Общее ядро разведки для обоих workflow: `add-package` (добавление нового пакета) и `update-package` (обновление). Читается по пути из SKILL.md соответствующего скилла — единый источник процедуры, чтобы разведка не расходилась между workflow. Специфичные части остаются инлайн в скиллах: update — changelog-диапазон и целевая версия; add — «что за приложение», размещение, runtime-потребности.

Язык пересказов и артефактов — русский (конвенция проекта). Команды GitHub API и сверки `::gentoo` заимствуются из `../update-package/references/recipes.md` (§1 «Разведка (GitHub API)», §3 «Сверка с ::gentoo») — по ссылке, без дублирования фактов машины; факты машины (DISTDIR, лимиты API, пути репозиториев) — там же, в шапке того файла.

Результат разведки — таблица зависимостей с источниками разрешения, layout, система сборки, лицензия/RESTRICT и гипотеза USE-флагов; всё это предъявляется пользователю на чекпоинте до любой правки файлов оверлея.

## 1. Зависимости апстрима с источниками разрешения

Собрать зависимости апстрима целевой версии, затем для каждой определить источник разрешения в гентовской системе:

**Источники зависимостей апстрима** (что читать в репозитории/тарболе):

- импорты кода (Python: `import …` в модулях; C/C++: `#include`, находимые библиотеки);
- манифесты пакетирования: `pyproject.toml` (`[project] dependencies`, `[project.optional-dependencies]`), `requirements*.txt`, `setup.py`/`setup.cfg`;
- CMake-компоненты и опциональные библиотеки (`find_package`, `find_library`);
- бинарные/внешние инструменты, вызываемые из кода (вызовы системных утилит).

**Источники разрешения** (проверять по порядку; рецепт сверки `::gentoo` — `../update-package/references/recipes.md` §3):

```bash
# Есть ли зависимость в ::gentoo и какие версии поставляет
ls -d /var/db/repos/gentoo/<cat>/<pkg> 2>/dev/null && ls /var/db/repos/gentoo/<cat>/<pkg>

# Есть ли зависимость в оверлее babylon_5 (рабочее дерево или установленный клон)
ls -d <cat>/<pkg> 2>/dev/null; ls -d /var/db/repos/babylon_5/<cat>/<pkg> 2>/dev/null
```

| Источник разрешения | Что означает | Действие в плане |
|---|---|---|
| `::gentoo` | пакет есть в gentoo в версии, удовлетворяющей пину/потребностям | в план не дублируется; пин ebuild'а — на `::gentoo` |
| `babylon_5` | пакет уже в оверлее | ссылка на существующий пакет оверлея |
| «нет — нужно вендорить/импортировать» | нет ни там, ни там | вендорить (bundled-код в `files/`) или импортировать ebuild апстрима (ветка IMPORT); в план правки включается |

Версии, удовлетворяющие пину, смотреть по именам ebuild'ов в каталоге пакета `::gentoo` (рецепт `../update-package/references/recipes.md` §3). Для update-workflow дополнительно: сравнить с `RDEPEND`/`DEPEND` всех ebuild'ов семейства — новые и удалённые зависимости (инлайн-часть update-package, SKILL.md §5).

## 2. Layout тарбола

Сверить структуру распакованного тарбола целевой версии с путями, на которые ссылается эбилд (для update — эбилд предыдущей версии; команды — `../update-package/references/recipes.md` §4 «Layout тарбола»):

```bash
curl -sL "<SRC_URI целевой версии>" -o /tmp/opencode/<pkg>-<PV>.tar.gz
# если distfile уже в DISTDIR — сверка хешей вместо перекачивания:
sha256sum /tmp/opencode/<pkg>-<PV>.tar.gz /storage/ceph/gentoo/distfiles/<distfile>
tar -tzf /tmp/opencode/<pkg>-<PV>.tar.gz | head        # корень распаковки
tar -tzf /tmp/opencode/<pkg>-<PV>.tar.gz | grep -E "<пути, на которые ссылается эбилд>"
```

Расхождения layout (переименованные/перенесённые ассеты, иной корень распаковки) — на чекпоинт, молча не переписывать эбилд.

## 3. Идентификация системы сборки

По файлам репозитория и тарбола определить, чем собирается апстрим — от этого зависит выбор eclass в ветке WRITE (`add-package`) и проверка фаз в update:

| Признаки в дереве | Система сборки | Эвилд-инструмент |
|---|---|---|
| `CMakeLists.txt` | CMake | `inherit cmake` |
| `setup.py` / `pyproject.toml` (PEP 517) | setuptools/hatchling/flit… | `distutils-r1` (+ `pypi` для sdist с PyPI) |
| `Kbuild` / `Makefile` с `obj-m` | ядро (out-of-tree модуль) | `linux-mod-r1` |
| только `Makefile` | make | `toolchain-funcs` + `emake` в src_compile |
| иное (go, rust, бинарный дистрибутив) | — | по факту: `inherit` соответствующего eclass либо ручные фазы |

```bash
# Признаки по дереву репозитория (curl + grep по /git/trees/<branch>?recursive=1):
curl -s "https://api.github.com/repos/<owner>/<repo>/git/trees/<branch>?recursive=1" \
  | grep -oE '"path": *"[^"]*"' | grep -iE 'CMakeLists.txt|setup.py|pyproject.toml|Kbuild|Makefile|go.mod|Cargo.toml'
```

## 4. Лицензия и RESTRICT

- **LICENSE-файлы апстрима**: `LICENSE`, `LICENSE.txt`, `COPYING`, `NOTICE` в корне и подкаталогах; для bundled-компонентов (вендорированные библиотеки, GPU-runtimes) — их лицензии отдельно (прецедент: `LICENSE="MIT"` у базы strata + NVIDIA-CUDA у движков за bundled CUDA-runtimes — спека `strata-packaging`, change `license-bundled-gpu-runtimes`).
- **Условно-лицензионные части**: если лицензия зависит от USE-флага — запись вида `LICENSE="GPL-2 firmware? ( NVIDIA-r2 )"` (прецедент — `sys-kernel/gpu-unlock`).
- **RESTRICT**: немаршрутизируемые distfile (download.nvidia.com и т.п., запрещающие mirror) → `RESTRICT="mirror"`; бинарные/проприетарные части → `bindist`; специфичные артефакты, которые хостовые strip/scanelf не обрабатывают (прецедент — RISC-V ELF-контейнеры firmware у gpu-unlock) → `strip binchecks` по конвенции `sys-kernel/linux-firmware`. Прочитать LICENSE-текст апстрима на явные запреты распространения/модификации — ограничить план этим.

## 5. Гипотеза USE-флагов

Сформулировать гипотезу `IUSE`/`REQUIRED_USE` по опциям и фичам сборки апстрима:

- **Опции сборки апстрима → кандидаты в IUSE**: CMake `-D<FEATURE>=…`-флаги, extras в `pyproject.toml`, feature-переключатели в коде/конфигах (бэкенды, модули, компиляторы, TUI/CLI-надстройки). Каждой опции — флаг с именем в lower-case и описанием.
- **Взаимоисключающие комбинации → REQUIRED_USE**: апстрим отказывается при одновременной сборке несовместимых опций (прецеденты: `?? ( cuda hip )` у `app-ai/maya` и движков strata — «один GPU-бэкенд за раз»; `^^ ( main-engine q4lite )` у базы strata — «один движок за раз»).
- **Python-пакеты**: `${PYTHON_REQUIRED_USE}` в REQUIRED_USE и `python_gen_cond_dep` в RDEPEND (прецедент — все python-ebuild'ы оверлея).
- **Дефолты**: флаги, которые должны быть включены по умолчанию, — через `profiles/package.use` оверлея (EAPI 8 не имеет IUSE_DEFAULTS) + описание флага в `profiles/use.local.desc` (прецедент — `sys-kernel/gpu-unlock firmware`, `app-ai/strata monitor`). Дефолты, которые остаются на усмотрение хоста, — не выставлять (прецедент: `main-engine`/`q4lite` у strata — «выбор за хостом», by-design finding `RequiredUseDefaults` в pkgcheck не чинится).
- **Описания флагов**: `metadata.xml` (`<use><flag name=…>`) согласован с `profiles/use.local.desc` (конвенция WRITE-ветки `add-package`).

Гипотеза предъявляется на чекпоинте как часть плана; для update-workflow — дополнительно к существующим флагам пакета (новые опции апстрима → новые флаги; удалённые опции → отток флагов).
