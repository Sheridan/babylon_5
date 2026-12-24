# Recipes — добавление нового пакета в оверлей babylon_5

Команды, специфичные для добавления пакета (SKILL.md §2–§6). Все команды выполняются из корня рабочего дерева оверлея (`/home/sheridan/development/babylon_5`), если не сказано иное. Пути `<…>` — подстановки.

**Не дублируются здесь (ссылки по пути, единый источник):**

- GitHub API (релизы/теги/деревья репозитория) и сверка `::gentoo` — `../../update-package/references/recipes.md` §1 «Разведка (GitHub API)» и §3 «Сверка с ::gentoo» (факты машины — там же, в шапке: DISTDIR, лимит 60 req/h, пути репозиториев);
- ядро разведки (зависимости с источниками разрешения, layout тарбола, система сборки, лицензия/RESTRICT, гипотеза USE-флагов) — `../../_shared/package-recon.md`;
- проверка валидности (manifest/pkgcheck/`emerge --buildpkgonly`/инспекция binpkg) — `../../build-package/references/recipes.md`.

## 1. Предпроверка: пакет в оверлее

```bash
# Пакеты, чьи HOMEPAGE/SRC_URI ссылаются на upstream-URL целевого репозитория
grep -rl "github.com/<owner>/<repo>" --include="*.ebuild" .
# пример: grep -rl "github.com/Niko1221/Strata" --include="*.ebuild" .
#   → ./app-ai/strata/… ./app-ai/strata-engine/… ./app-ai/strata-engine-q4-lite/…

# Поиск по имени пакета (каталог оверлея = <cat>/<pkg>)
ls -d */<pkg> 2>/dev/null
find . -maxdepth 2 -type d -name "<pkg>*"
```

Найден пакет с тем же upstream → handoff в `update-package` (SKILL.md §2.1), не дублировать.

## 2. Предпроверка: `::gentoo` и bundled-эбилды апстрима

```bash
# Пакет в ::gentoo? Какие версии поставляет (удовлетворяют ли пину/потребностям апстрима)
ls -d /var/db/repos/gentoo/<cat>/<pkg> 2>/dev/null && ls /var/db/repos/gentoo/<cat>/<pkg>
# пример: ls -d /var/db/repos/gentoo/dev-python/mcp 2>/dev/null || echo "нет в ::gentoo"

# Bundled-эбилды апстрима (ветка IMPORT vs WRITE): дерево репозитория + поиск *.ebuild
curl -s https://api.github.com/repos/<owner>/<repo> | grep '"default_branch"'
curl -s "https://api.github.com/repos/<owner>/<repo>/git/trees/<branch>?recursive=1" \
  | grep -oE '"path": *"[^"]*"' | grep -iE '\.ebuild'
# пример (Sheridan/mcp-gentoo, master): deployment/gentoo/app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild,
#   deployment/gentoo/dev-python/mcp/mcp-2.4.0.ebuild, … → ветка IMPORT
# ВНИМАНИЕ: пустой результат — не доказательство отсутствия ebuild'ов: при неверной
# <branch> API отдаёт 404 и grep молча печатает 0 совпадений (ложный вывод «ветка WRITE»).
# Пусто → сначала сверить <branch> с default_branch выше (пример: Zagitta/gpu-unlock → main).
```

Полный рецепт `/git/trees` и fallback при rate-limit — `../../update-package/references/recipes.md` §1.

## 3. Целевая версия

Рецепты GitHub API `/releases`, `/tags` и правило «стабильный vs prerelease» — `../../update-package/references/recipes.md` §1 (без дублирования). Специфика добавления:

```bash
# Апстрим без тегов: full SHA коммита и файл VERSION (прецедент gpu-unlock)
git ls-remote https://github.com/<owner>/<repo> HEAD
curl -sL "https://github.com/<owner>/<repo>/archive/<sha>.tar.gz" -o /tmp/opencode/<repo>-<sha>.tar.gz
tar -xzf /tmp/opencode/<repo>-<sha>.tar.gz -C /tmp/opencode/ <корень>/VERSION   # PV из VERSION проекта
```

## 4. Probe-сборка апстрима вне portage (ветка WRITE)

Сборка апстрима «как есть» в `/tmp/opencode/` — до написания ebuild'а (SKILL.md §9). Образец — tasks 1.2 change'а `add-gpu-unlock-ebuild`:

```bash
# Out-of-tree kernel-модуль (прецедент gpu-unlock 2.0.0):
mkdir -p /tmp/opencode/probe && tar -xzf /tmp/opencode/<repo>-<sha>.tar.gz -C /tmp/opencode/probe
emake -C /tmp/opencode/probe/<repo>-<sha>/kernel/<mod> KDIR=/lib/modules/$(uname -r)/build all
# пример: emake -C kernel/gpu_unlock KDIR=/lib/modules/$(uname -r)/build all → собран gpu_unlock.ko

# CMake-проект:
cmake -B /tmp/opencode/probe/build -S /tmp/opencode/probe/<repo>-<sha> \
  -DCMAKE_BUILD_TYPE=Release <опции из разведки, ../../_shared/package-recon.md §3>
cmake --build /tmp/opencode/probe/build

# Python (PEP 517): сборка sdist/wheel во временном venv — на хосте pip/build-модули
# отсутствуют (факт машины, проверено 24.12.2026), venv самодостаточен:
python -m venv /tmp/opencode/probe-venv
/tmp/opencode/probe-venv/bin/pip install build
/tmp/opencode/probe-venv/bin/python -m build --sdist --outdir /tmp/opencode/probe/dist /tmp/opencode/probe/<repo>-<sha>
# установка только в venv под /tmp/opencode — хост не затрагивается
```

Провал probe-сборки — минимальное воспроизведение и report пользователю с вариантами (issue апстриму / патч), локальные патчи молча не применять (SKILL.md §9). Зависимости для probe-сборки на хост по собственной инициативе не ставятся (доктрина no-merge, `context` в `openspec/config.yaml`) — при их отсутствии зафиксировать это в report.

## 5. Размещение пакета

```bash
# Категории оверлея (существующая или новая — строкой в profiles/categories)
cat profiles/categories
# пример (7 категорий на 24.12.2026): acct-group acct-user app-ai dev-util net-libs sys-kernel sys-libs

# Дефолты USE и описания флагов оверлея (согласование use.local.desc ↔ metadata.xml)
grep -n '<pkg>' profiles/package.use profiles/use.local.desc
# пример: profiles/package.use → "sys-kernel/gpu-unlock firmware";
#   profiles/use.local.desc → "sys-kernel/gpu-unlock:firmware - Download the pinned NVIDIA …"

# Шаблон acct-group (пример — acct-group/strata/strata-0.ebuild):
#   EAPI=8; inherit acct-group; DESCRIPTION="Group for the …"; KEYWORDS="~amd64"; ACCT_GROUP_ID=-1
# Шаблон acct-user (пример — acct-user/strata/strata-0.ebuild):
#   EAPI=8; inherit acct-user; DESCRIPTION="User for the …"; KEYWORDS="~amd64";
#   ACCT_USER_ID=-1; ACCT_USER_GROUPS=( <grp> … ); ACCT_USER_HOME=/var/lib/<pkg>;
#   ACCT_USER_SHELL=/sbin/nologin; acct-user_add_deps
# Компаньоны создаются парами acct-user/<pkg> + acct-group/<pkg> (прецеденты — strata, maya)
```

Пакет-компаньон объявляется в `DEPEND` основного ebuild'а, если его пользователь/группа используется в `fowners`/`fperms` (инвариант оверлея — change `acct-group-fowners-depend`, требование спека `strata-packaging`).

## 6. Проверка валидности

**Не дублировать** — лестница и команды в `../../build-package/references/recipes.md` (единый источник процедуры; SKILL.md build-package — порядок и гейты). Для нового пакета спек `<pkg>-packaging` для сверки состава установки — дельта change'а `openspec/changes/add-<pkg>-ebuild/specs/<pkg>-packaging/spec.md` (build-package читает её сам).
