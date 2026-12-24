# Design

## Контекст

Апстрим `Sheridan/observer` не выпускает тегов и релизов; в репозитории есть готовый portage-оверлей `packaging/gentoo/` (live-ebuild `9999` + `acct-user`/`acct-group` компаньоны + files/: конфиг, юнит, шаблоны). По SKILL add-package это ветка IMPORT: ebuild'ы копируются дословно, адаптация — только пины зависимостей. На чекпоинте пользователь подтвердил план и три отклонения от дословности; решения зафиксированы здесь.

## Решения

1. **Live-ebuild `9999`, ветка IMPORT.** Тегов/релизов нет; апстрим сам пакетирует live-ebuild'ом (`git-r3`, `EGIT_REPO_URI`, `KEYWORDS=""`) — прецедент оверлея `app-admin/mcp-gentoo` (тоже IMPORT из `Sheridan/mcp-gentoo`). Probe-сборка апстрима не требуется (ebuild'ы апстрима уже собраны апстримом — SKILL §9).

2. **Адаптация `PROPERTIES="live"` у `app-admin/observer`.** В bundled-ebuild'е отсутствует; SKILL §3 и конвенция оверлея (mcp-gentoo) требуют `PROPERTIES="live"` для live-ebuild'ов. Подтверждено пользователем.

3. **`KEYWORDS="~amd64"` у `acct-user/observer` и `acct-group/observer`.** В bundled-ebuild'ах KEYWORDS нет → пакеты keyword-masked, чистый `emerge app-admin/observer` невозможен без ручного accept_keywords для компаньонов. Конвенция оверлея (strata/maya) — `~amd64`. Подтверждено пользователем.

4. **`ACCT_USER_SHELL=/sbin/nologin` у `acct-user/observer`.** В bundled-ebuild'е не задано, хотя `doc/packaging.md` апстрима декларирует «The user has a non-login shell». Добавление приводит эбилд в соответствие документированному намерению апстрима и конвенции оверлея (strata/maya — `/sbin/nologin`). Подтверждено пользователем.

5. **Дефолт `systemd` через `profiles/package.use`.** Апстрим проектирует оба флага opt-in (`doc/packaging.md`); пользователь на чекпоинте выбрал дефолт `systemd` — сервисная форма (юнит + journal-биндинги) основная для оверлея; прецеденты — `app-ai/strata monitor`, `sys-kernel/gpu-unlock firmware`. Флаг `test` остаётся opt-in. `use.local.desc` не правится: оба флага стандартные (описания в `metadata.xml` не нужны — там описываются только нестандартные флаги; у bundled metadata.xml тегов `<use>` нет и не требуется).

6. **Пакеты `::gentoo` не импортируются.** Все python-зависимости (`dev-lang/python`, `jinja2`, `bottle`, `requests`, `pyyaml`, `python-systemd`, `pytest`) и группа `systemd-journal` разрешаются из `::gentoo`; дублирование в оверлее затенило бы gentoo (правило IMPORT). Факт — в отчёт.

7. **Пины не ослабляются.** `dev-lang/python:3.14=` (жёсткий пин слота), отсутствие `${PYTHON_USEDEP}` у python-зависимостей (решение апстрима; PYTHON_COMPAT единственный — python3_14) — остаются как в апстриме.

## Риски

- **Старый локальный снапшот `::gentoo`** (timestamp 2022-03-19, `dev-lang/python` ≤ 3.11): при проверке `emerge --buildpkgonly` пин `dev-lang/python:3.14=` может не разрешиться из старой базы. Действие на шаге проверки: штатный sync `::gentoo` (с подтверждением пользователя — затрагивает системное состояние) либо fallback по рецептам `build-package` с пометкой в отчёт. На хосте при этом python3.14.10 установлен — фазам ebuild'а интерпретатор нужен.
- **Live-ebuild в проверке**: `--buildpkgonly` требует git-доступа к апстриму (доступ есть) и сборки python-зависимостей из базы репозиториев — при старом `::gentoo` это те же риски разрешения, что выше.