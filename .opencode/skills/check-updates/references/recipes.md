# Recipes — проверка обновлений пакетов оверлея babylon_5

Команды по категориям проверки скилла `check-updates` (SKILL.md §3). Все команды выполняются из корня рабочего дерева оверлея (`/home/sheridan/development/babylon_5`), если не сказано иное. Пути `<…>` — подстановки; примеры с реальными ebuild'ами оверлея даны для сверки формата.

Команды GitHub API — через `gh`: на этой машине аутентифицирован (аккаунт Sheridan, лимит 5000 req/h — полный прогон по всему инвентарю оверлея (все upstream'ы × 2–4 вызова) покрывается с запасом). Факты машины (DISTDIR, portage-tmpdir, пути репозиториев) — в шапке `../../update-package/references/recipes.md`, здесь не дублируются.

**Не дублируются здесь (ссылки по пути, единый источник):**

- инвентарь оверлея: пакеты и семейства (grep upstream-URL в `HOMEPAGE`/`SRC_URI`, lockstep-пины `~${PV}`, текущие версии) — `../../update-package/references/recipes.md` §2 «Пакет и семейство в оверлее»;
- проба дерева upstream-репозитория на `*.ebuild` (ветка IMPORT vs BUMP) и diff с копиями оверлея — `../../update-package/references/recipes.md` §1 «Разведка (GitHub API)» (дерево репозитория) и §5 «Импорт» (diff bundled-эбилда с эбилдом оверлея); форма там — curl, для read-only GET эквивалентна `gh api`;
- полная процедура дайджеста changelog (источники, приоритет, fallback, формат) — `../../_shared/changelog-digest.md`.

## 1. Последний стабильный релиз vs максимальный PV семейства

```bash
# Последний стабильный релиз — первый в списке (новые сверху), НЕ prerelease
gh api "repos/<owner>/<repo>/releases?per_page=10" \
  --jq '[.[] | select(.prerelease == false)][0] | {tag: .tag_name, published: .published_at}'
# пример (Niko1221/Strata, 24.12.2026): {"tag":"v0.2.41","published":"2026-12-23T20:07:16Z"}

# Максимальный PV семейства в оверлее — вторая сторона сравнения «тег > PV»
ls <cat>/<pkg>/*.ebuild | sed 's/.*-\([0-9][0-9.]*\)\.ebuild/\1/' | sort -V | tail -1
# пример: ls app-ai/strata/*.ebuild | … → 0.2.41 (совпадает с тегом → «актуален»);
#         ls dev-python/mcp/*.ebuild | …  → 2.3.0

# Прямой список релизов с флагом prerelease — если нужны все (prerelease — только справка)
gh api "repos/<owner>/<repo>/releases?per_page=10" \
  --jq '.[] | {tag: .tag_name, prerelease: .prerelease, published: .published_at}'
# пример (Niko1221/Strata): v0.2.41, v0.2.40, v0.2.39, v0.2.38, v0.2.37 — все stable.
```

Релизов нет → категория 2 (теги). Стабильный тег без флага `prerelease`: без маркеров `rc`/`alpha`/`beta` (`v1.2.3` стабилен, `v1.3.0-rc1` — нет; prerelease — не finding, только справка в отчёте).

## 2. Список тегов

```bash
gh api "repos/<owner>/<repo>/tags?per_page=15" --jq '.[].name'
# примеры:
#   Niko1221/Strata   → v0.2.41 v0.2.40 v0.2.39 v0.2.38 v0.2.37 …
#   Sheridan/observer → []          (тегов нет — live-репозиторий, категория 5)
#   Sheridan/mcp-gentoo → []        (то же)
#   Zagitta/gpu-unlock → unraid     (moving-тег, не версионный — не finding, справка; категория 6)
```

## 3. Bundled-эбилды: проба дерева и diff — по пути

Проба дерева репозитория на `*.ebuild` — `../../update-package/references/recipes.md` §1 (`/git/trees/<branch>?recursive=1` + grep `\.ebuild`; `<branch>` — `default_branch` репозитория из того же рецепта). Diff bundled-эбилда апстрима с копией оверлея — там же §5. Факты машины — в шапке того файла.

ВНИМАНИЕ (прецедент — `../../add-package/references/recipes.md` §2): пустой результат пробы — не доказательство отсутствия ebuild'ов: при неверной `<branch>` API отдаёт 404 и grep молча печатает 0 совпадений. Пусто → сначала сверить `<branch>` с `default_branch`.

Интерпретация для отчёта `check-updates`:

- bundled-эбилд **новее** копии оверлея либо его содержание **изменилось на стороне апстрима** → finding «кандидат на ре-импорт» (ветка IMPORT `update-package`);
- bundled-эбилд пакета, **отсутствующего в оверлее** → finding «кандидат на добавление пакета» (handoff `add-package`), не ре-импорт;
- расхождение diff — **адаптация оверлея при импорте** (пины; конвенции оверлея, подтверждённые на чекпоинте импорта: `KEYWORDS`, `PROPERTIES="live"`, `ACCT_USER_SHELL`; см. design.md соответствующего change'а) → **справка**, finding на ре-импорт не регистрируется;
- bundled-эбилд **совпадает** с копией оверлея, кроме адаптаций, → finding не регистрируется;
- направление расхождения определить нельзя (изменение апстрима vs адаптация оверлея) → привести diff как есть и спросить оператора; молча ни к тому, ни к другому не относить.

```bash
# пример (Sheridan/mcp-gentoo, master, 24.12.2026) — дерево даёт:
#   deployment/gentoo/app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild
#   deployment/gentoo/dev-python/mcp/{mcp-2.3.0,mcp-2.4.0}.ebuild
#   deployment/gentoo/dev-python/mcp-types/{mcp-types-2.3.0,mcp-types-2.4.0}.ebuild
#   deployment/gentoo/dev-python/sse-starlette/sse-starlette-3.7.1.ebuild
# оверлей: dev-python/mcp — 2.3.0, dev-python/mcp-types — 2.3.0,
#   dev-python/sse-starlette — 3.7.1, app-admin/mcp-gentoo — 9999 (live).
# → findings: mcp и mcp-types 2.3.0 → 2.4.0 (ре-импорт); sse-starlette — совпадает;
#   mcp-gentoo-9999 — live (категория 5), diff по §5 рецептов update-package — расхождение только в пине
#   (апстрим >=dev-python/mcp-2.4, оверлей >=dev-python/mcp-2.3 — справка к finding'у mcp).
#
# пример 2 (Sheridan/observer, master — live + компаньоны): diff с копиями оверлея:
#   app-admin/observer-9999 → + PROPERTIES="live" (адаптация оверлея);
#   acct-user/observer-0    → + KEYWORDS="~amd64", + ACCT_USER_SHELL=/sbin/nologin (адаптации);
#   acct-group/observer-0   → + KEYWORDS="~amd64" (адаптация).
#   Все расхождения — адаптации, подтверждённые на чекпоинте импорта (design.md change'а
#   add-observer-ebuild) → справка, findings на ре-импорт нет.
#   Sheridan/aimerge: diff дословно совпадает → finding нет.
```

## 4. Compare-диапазон для дайджеста

```bash
gh api "repos/<owner>/<repo>/compare/<prev>...<new>" \
  --jq '{total: .total_commits, msgs: [.commits[] | .commit.message | split("\n")[0]]}'
# пример (Niko1221/Strata v0.2.37...v0.2.41): total 195; сообщения вида
#   "[Engine] glimmer: …". compare API отдаёт не более 250 коммитов — бо́льшие
#   диапазоны помечать «журнал усечён».
```

Дайджест changelog по диапазону (источники, приоритет, merge-коммиты → PR, fallback, формат) — **полностью** по `../../_shared/changelog-digest.md`; здесь не дублируется.

## 5. Live-ebuild'ы `9999`

Версионное сравнение **не выполняется** — пакет помечается в отчёте «live — авто-синк» (ресинхронизируется на месте, не удаляется). Проверка «есть ли с чем сравнивать» — теги (категория 2):

```bash
gh api "repos/<owner>/<repo>/tags?per_page=5" --jq '.[].name'
# примеры: Sheridan/observer → []; Sheridan/aimerge → []; Sheridan/mcp-gentoo → [].
# Пусто → сравнивать нечего, finding по версиям не формируется.
```

Bundled-проверка для таких репозиториев выполняется по общему правилу (категория 3): `Sheridan/mcp-gentoo` поставляет bundled-эбилды `dev-python/mcp`/`mcp-types` — finding по ним возможен, хотя сам пакет оверлея live. Upstream live-ebuild'а — `EGIT_REPO_URI`/`HOMEPAGE` ebuild'а (пример — `app-admin/observer/observer-9999.ebuild`, `app-portage/aimerge/aimerge-9999.ebuild`, `app-admin/mcp-gentoo/mcp-gentoo-9999.ebuild`).

## 6. Commit-пины (gpu-unlock) и вторичные пины (maya)

Снапшоты с пином на коммит: **теги/релизы vs PV — finding**; коммиты после запинного COMMIT — **справка**. Вторичные пины зависимостей (maya `LLAMA_COMMIT` → llama.cpp) — только справка, findings не формируют.

```bash
# Запинный COMMIT из ebuild'а
grep -n '^COMMIT=' sys-kernel/gpu-unlock/gpu-unlock-2.0.0.ebuild
# пример: 13:COMMIT="7eb51bccae0a0b7e599e084d971170e9a1e82d0c"

# Теги/релизы vs PV — finding (PV оверлея — 2.0.0)
gh api "repos/Zagitta/gpu-unlock/tags?per_page=15" --jq '.[].name'
# пример (24.12.2026): единственный тег — unraid (moving-тег Unraid,
#   prerelease) → версионных тегов нет, finding не формируется; коммиты — ниже.

# Коммиты после запинного COMMIT — справка (<branch> — default_branch репозитория)
gh api "repos/Zagitta/gpu-unlock/compare/<COMMIT>...<branch>" \
  --jq '{ahead_by: .ahead_by, total: .total_commits}'
# пример (24.12.2026): compare/7eb51bcc…ca...main → {"ahead_by":0,"total":0} —
#   HEAD main совпал с пином: пин актуален, новых коммитов нет.

# Вторичный пин (справка, не finding)
grep -n '^LLAMA_COMMIT=' app-ai/maya/maya-1.1.93.ebuild
# пример: 16:LLAMA_COMMIT="3cf03257f219afbe7334045ff7c6a06ac68c627d"
```

## 7. Fallback: источник недоступен

GitHub API недоступен или лимит исчерпан → webfetch страниц релизов (проверка доступности — `../../update-package/references/recipes.md` §1):

```bash
curl -sI "https://github.com/<owner>/<repo>/releases" | head -1   # → HTTP/2 200
```

Затем содержимое страницы релизов — через webfetch. Сбой источника и здесь → в отчёте пометить **«источник недоступен»**, НЕ трактовать как «актуален»/«обновлений нет» (SKILL.md §4).