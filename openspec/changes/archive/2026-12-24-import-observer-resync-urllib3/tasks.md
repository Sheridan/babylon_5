# Tasks

## 1. Разведка

- [x] 1.1 Диапазон апстрима: тегов/релизов нет → live-ресинхронизация (ветка IMPORT); точка импорта `d44bd0d` (change `import-observer-resync-safe-path`), HEAD `3706765` (24.12.2026) — 1 коммит «Archive preferred-ip-protocol and sync its specs» (журнал коммитов, релизов нет)
- [x] 1.2 Дайджест: апстрим-изменение `preferred-ip-protocol` — BREAKING: удалена опция `ipv4` telegram-вывода (конфиг с ней падает на старте); добавлена `preferred_protocol` (`ipv6`/`ipv4`, дефолт `ipv6`, A/AAAA-резолв + fallback, лог попыток); monkey-patch urllib3 заменён подклассированием extension points (валидировано против urllib3 2.8.1 / requests 2.34.2); новый модуль `src/observer/familytransport.py` + тесты; новая прямая зависимость `urllib3>=2,<3` (pyproject.toml). Bundled-эбилд: +3 строки (комментарий + `dev-python/urllib3` в RDEPEND) — влияющее на план; остальные зависимости/layout/USE — без изменений (источник: compare `d44bd0d...3706765`, proposal апстрим-изменения)
- [x] 1.3 Сверка дословности: diff bundled-эбилда апстрима `3706765` с эбилдом оверлея — единственное расхождение +3 строки urllib3 (blob апстрима `ec3aaf0…` ≠ текущий `c0c2e52…`); `files/`, `metadata.xml`, `acct-user`/`acct-group` — без изменений в диапазоне (compare); опция `ipv4` отсутствует в `files/config.yaml` оверлея и в `/etc/observer/config.yaml` хоста
- [x] 1.4 Чекпоинт: changelog-пересказ, находки по зависимостям (urllib3-2.8.1 на хосте, ::gentoo-клон устарел — в отчёт), план правки — подтверждены пользователем 24.12.2026

## 2. Реализация (IMPORT)

- [x] 2.1 `app-admin/observer/observer-9999.ebuild` — дословная копия `packaging/gentoo/app-admin/observer/observer-9999.ebuild` апстрима `3706765`; проверка: `git hash-object` == blob-hash апстрима `ec3aaf043b699c7049ac2ad9a18fc453ca5b7446`, diff с апстримом пуст — выполнено 24.12.2026
- [x] 2.2 Manifest `app-admin/observer` перегенерирован (`ebuild ... clean manifest`); проверка: diff Manifest'а — изменена только запись EBUILD (3082→3198 Б), AUX-записи нетронуты — выполнено 24.12.2026
- [x] 2.3 `files/`, `metadata.xml`, `acct-user/observer`, `acct-group/observer`, `profiles/package.use` не тронуты; проверка: `git status --porcelain` показывает только `app-admin/observer/{observer-9999.ebuild,Manifest}` (и артефакты change'а) — подтверждено 24.12.2026

## 3. Проверка валидности (скилл build-package, рецепты по пути `../../build-package/references/recipes.md`)

- [x] 3.1 `sudo pkgcheck scan app-admin/observer` — rc=0, ERROR-находок нет; findings как есть — те же три, что на прошлом импорте (`NoFinalNewline`/`PythonMissingDeps`/`PythonRuntimeDepInAnyR1` — импорт-производные/дизайн апстрима, IMPORT-доктрина: не чинить) — выполнено 24.12.2026
- [x] 3.2 `sudo emerge --color=n --buildpkgonly app-admin/observer` через `PORTDIR_OVERLAY=<рабочее дерево>` (предупреждение о дубле repo_name штатное): rc 0, `>>> Creating binpkg >>> Done`, `/storage/hdd/portage/packages/app-admin/observer-9999.tbz2` (68279 Б); merge не выполнялся; bytecode-предупреждения python-эclass'ов штатные — выполнено 24.12.2026
- [x] 3.3 Инспекция binpkg `app-admin/observer` со сверкой состава с требованием «Состав устанавливаемых файлов» спека `observer-packaging` — состав соответствует полностью: launcher `/usr/bin/observer` 0755 (shebang `#!/usr/bin/python3.14 -P`, runpy-обёртка), дерево модуля в site-packages (включая новый `familytransport.py`), документация (README, `doc/` ×10 с обновлёнными `configuration.md`/`output-telegram.md`, `examples/basic/`), `/etc/observer/config.yaml` (0640 root:observer, placeholder-токен `AAAAA:BBBBB`, без `ipv4`/`preferred_protocol`), 4 шаблона `/etc/observer/templates/`, `/var/lib/observer/storage` (observer:observer, keepdir), юнит `/usr/lib/systemd/system/observer.service` (USE=systemd: User/Group=observer, ExecStart, Restart=on-failure, после network-online). эбилд в xpak-сегменте binpkg побайтово равен эбилду рабочего дерева (`dev-python/urllib3` в RDEPEND на месте, `PROPERTIES="live"`, `DEFINED_PHASES` включает compile) — выполнено 24.12.2026

## 4. Follow-up

- [x] 4.1 Отчёт пользователю: изменённые файлы, результаты проверок (manifest/pkgcheck/buildpkgonly/инспекция), findings как есть — выполнено 24.12.2026
- [ ] 4.2 Коммит оверлея (push — по решению пользователя) → штатный sync установленного клона (`emerge --sync babylon_5`); ревью и архивация change'а владельцем (после архивации — commit+push по lifecycle-хуку)
- [ ] 4.3 Установка на хост (`emerge app-admin/observer`) — за пользователем (доктрина no-merge); BREAKING: при наличии `ipv4` в кастомном `/etc/observer/config.yaml` — миграция на `preferred_protocol`