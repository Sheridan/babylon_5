# Recipe — дайджест changelog пакета оверлея babylon_5

Общий рецепт changelog-разведки для обоих workflow: `check-updates` (дайджест отчёта по каждому finding'у) и `update-package` (§5.1 «Changelog/release notes»). Читается по пути из SKILL.md соответствующего скилла — единый источник процедуры, чтобы разведка не расходилась между workflow (прецедент — `package-recon.md`). Специфика потребителя остаётся инлайн в скиллах: update — диапазон и акцент «влияющие на план правки ebuild'ов»; check — формат отчёта.

Язык дайджеста и артефактов — русский (конвенция проекта). Команды — через `gh`: на этой машине аутентифицирован (аккаунт Sheridan, лимит GitHub API 5000 req/h — против 60 req/h у анонимного curl). Факты машины (DISTDIR, portage-tmpdir, пути репозиториев) — в шапке `../update-package/references/recipes.md`, здесь не дублируются.

Результат — пересказ на русском с packaging-акцентами и указанием источника; предъявляется пользователю до любой правки файлов (чекпоинт `update-package`) либо включается в отчёт (`check-updates`).

## 1. Диапазон

От текущей версии оверлея (`<prev>` — максимальный PV семейства/пакета) до целевой версии (`<new>`). В тегах префикс обычно `v` (`v<prev>`/`v<new>`), но формат тега проверять по факту — `gh api "repos/<owner>/<repo>/tags?per_page=5" --jq '.[].name'`. Для live-репозиториев без тегов граница — от последней зафиксированной точки синхронизации (sha коммита прошлого импорта) до HEAD.

## 2. Источники и приоритет

Собирать по порядку; источник важнее объёма — чем выше в списке, тем достовернее материал:

**(1) Релизы GitHub за диапазон** — `tag_name` + тело релиза (release notes):

```bash
# Список релизов (новые сверху); в диапазон попадают теги между <prev> и <new>
gh api "repos/<owner>/<repo>/releases?per_page=10" \
  --jq '.[] | {tag: .tag_name, prerelease: .prerelease, published: .published_at}'

# Тело каждого релиза диапазона (с assets — они packaging-релевантны: имена/пути артефактов):
gh release view <tag> --repo <owner>/<repo>
# пример (Niko1221/Strata): v0.2.38…v0.2.41 — 4 релиза; тело содержит список assets
#   (AppImage, dmg, exe + .sig, strata-control-*, strata-dsv41-*-cuda/hip-*) — переименования
#   и смена имён артефактов видны прямо здесь.

# Только текст тела (без блока assets):
gh api "repos/<owner>/<repo>/releases/tags/<tag>" --jq .body
```

**(2) Сообщения коммитов диапазона** — если релизов в диапазоне нет либо тела пусты:

```bash
gh api "repos/<owner>/<repo>/compare/<prev>...<new>" \
  --jq '{total: .total_commits, msgs: [.commits[] | .commit.message | split("\n")[0]]}'
# пример (Niko1221/Strata v0.2.37...v0.2.41): total 195; сообщения вида
#   "[Engine] glimmer: upgrade suffix drafter to exact lossless SAM".
# ВНИМАНИЕ: compare API отдаёт не более 250 коммитов — для бо́льших диапазонов
# пометить в дайджесте «журнал усечён» и не делать выводов о полноте.

# Merge-коммиты → заголовки соответствующих PR (в merge-сообщениях сути часто нет):
gh api "repos/<owner>/<repo>/compare/<prev>...<new>" \
  --jq '[.commits[] | .commit.message | scan("Merge (?:pull request|PR) #([0-9]+)")] | flatten | unique'
gh pr view <N> --repo <owner>/<repo> --json title,state
# пример: в диапазоне Strata v0.2.37...v0.2.41 встречается «Merge PR #10799» →
#   gh pr view 10799 → "[Engine] glimmer: CUDA/vision opts, Ampere sm_86 decode/prefill, …".
```

**(3) Выборочно issues/PR, на которые release notes ссылаются без раскрытия сути** — дотягивать только packaging-релевантное:

```bash
gh pr view <N> --repo <owner>/<repo> --json title,state,body
gh issue view <N> --repo <owner>/<repo> --json title,state,body
# пример (Niko1221/Strata): #10799 (PR, MERGED), #10938 (issue, CLOSED).
```

Ограничение: **не более 5 ссылок на релиз**; packaging-релевантность приоритетнее хронологии (сначала breaking-изменения, зависимости, layout, смена артефактов; cosmetic-issues — опустить).

**Fallback — релизов нет** (репозиторий без релизов и тегов; пример — `Sheridan/mcp-gentoo`, live): пересказать diff тегов или журнал коммитов, **обязательно указав источник** пересказа:

```bash
# Журнал коммитов (свежие сверху) — для live-репозиториев от точки прошлой синхронизации:
gh api "repos/<owner>/<repo>/commits?per_page=10" \
  --jq '.[] | {sha: .sha[0:7], date: .commit.committer.date, msg: (.commit.message | split("\n")[0])}'
# пример (Sheridan/mcp-gentoo): «Merge pull request #25 …»,
#   «Archive wildcard-bind-addresses: widen server.host to all/0.0.0.0/::/interface binds…».
```

## 3. Формат дайджеста

Пересказ на русском, с packaging-акцентами — явно перечислить:

- **breaking-изменения** — пометить как влияющие на план правки ebuild'ов;
- **перестановки layout** — смена структуры дерева/артефактов (влияет на пути эбилда);
- **переименования ассетов** — имена файлов в release assets и `SRC_URI` (влияет на distfile/Manifest);
- **новые зависимости** — runtime и сборки (влияет на RDEPEND/DEPEND).

Каждому блому — **указание источника**: тег релиза, sha коммита или номер PR/issue. Для fallback-журнала коммитов источник («журнал коммитов, релизов нет») обязателен.

## 4. Сбой источника

GitHub недоступен или лимит исчерпан → fallback webfetch страниц релизов (рецепт — `../update-package/references/recipes.md` §1). Источник недоступен и там → в отчёте/пересказе пометить **«источник недоступен»**, НЕ трактовать как «актуален»/«изменений нет».