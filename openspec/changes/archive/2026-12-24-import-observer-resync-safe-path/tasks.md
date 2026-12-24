# Tasks

## 1. Разведка

- [x] 1.1 Диапазон апстрима: тегов/релизов нет → live-ресинхронизация (ветка IMPORT); точка ресинхронизации `2323e36` (change `import-observer-resync`), HEAD `d44bd0d` (24.12.2026) — 1 коммит «Archive fix-launcher-safe-path and sync its specs» (журнал коммитов, релизов нет)
- [x] 1.2 Дайджест: апстрим-изменение `fix-launcher-safe-path` добавляет в shebang генерируемого launcher'а safe-path флаг `-P` (`#!/usr/bin/${EPYTHON} -P`) — `/usr/bin` не попадает в `sys.path[0]`, python-exec2 wrapper'ы (`bottle.py` от `dev-python/bottle`) не затеняют импорты site-packages (launcher падал с exit 127 — наблюдение апстрима на spc) — влияющее на план; зависимости/USE/layout — без изменений (источник: compare `2323e36...d44bd0d`, proposal.md/design.md апстрим-изменения)
- [x] 1.3 Сверка дословности: `files/` (config.yaml, observer.service, 4 шаблона) и `metadata.xml` оверлея идентичны апстриму `d44bd0d`; `acct-user`/`acct-group` — без изменений в диапазоне
- [x] 1.4 Чекпоинт: changelog-пересказ, находки по зависимостям, план правки — подтверждены пользователем 24.12.2026

## 2. Реализация (IMPORT)

- [x] 2.1 `app-admin/observer/observer-9999.ebuild` — дословная копия `packaging/gentoo/app-admin/observer/observer-9999.ebuild` апстрима `d44bd0d`; проверка: `git hash-object` == blob-hash апстрима `c0c2e52235e604533ba4e603b44b172ba5df92fe`, diff с апстримом пуст
- [x] 2.2 Manifest `app-admin/observer` перегенерирован (`ebuild ... clean manifest`); проверка: diff Manifest'а — изменена только запись EBUILD, AUX-записи нетронуты
- [x] 2.3 `files/`, `metadata.xml`, `acct-user/observer`, `acct-group/observer`, `profiles/package.use` не тронуты; проверка: `git status --porcelain` показывает только `app-admin/observer/{observer-9999.ebuild,Manifest}` и артефакты change'а

## 3. Проверка валидности (скилл build-package, рецепты по пути `../../build-package/references/recipes.md`)

- [x] 3.1 `sudo pkgcheck scan app-admin/observer` — rc=0, ERROR-находок нет; findings как есть, те же три что на прошлом ресинхе (`NoFinalNewline`/`PythonMissingDeps`/`PythonRuntimeDepInAnyR1` — импорт-производные/дизайн апстрима, IMPORT-доктрина: не чинить)
- [x] 3.2 `sudo emerge --color=n --buildpkgonly app-admin/observer` через `PORTDIR_OVERLAY=<рабочее дерево>` (шаг из рабочего дерева — предупреждение о дубле repo_name штатное; на момент шага установленный клон уже содержал вручную скопированный исправленный эбилд и Manifest — см. 4.4): rc 0, `>>> Creating binpkg >>> Done`, `/storage/hdd/portage/packages/app-admin/observer-9999.tbz2` (64397 Б); шаг merge не выполнял; BDEPEND-гейт пройден (компаньоны смержены на хосте); bytecode-предупреждения python-эclass'ов штатные
- [x] 3.3 Инспекция binpkg `app-admin/observer` со сверкой состава с требованием «Состав устанавливаемых файлов» (дельта спек этого change'а) — состав соответствует полностью: launcher `/usr/bin/observer` (shebang `#!/usr/bin/python3.14 -P`, runpy-обёртка — фикс на месте), дерево модуля в site-packages, документация (README, `doc/`, `examples/`), `/etc/observer/config.yaml` (0640 root:observer, placeholder-токен `AAAAA:BBBBB`), 4 шаблона `/etc/observer/templates/`, `/var/lib/observer/storage` (observer:observer, keepdir), юнит `/usr/lib/systemd/system/observer.service` (ExecStart/User/Group/Restart по спеку). эбилд в xpak-сегменте binpkg (`qxpak -x`, репозиторий `babylon_5`) побайтово равен эбилду рабочего дерева

## 4. Follow-up

- [x] 4.1 Отчёт пользователю: изменённые файлы, результаты проверок (manifest/pkgcheck/buildpkgonly/инспекция), findings как есть
- [ ] 4.2 Коммит оверлея (push — по решению пользователя) → штатный sync установленного клона (`emerge --sync babylon_5`); ревью и архивация change'а владельцем (после архивации — commit+push по lifecycle-хуку)
- [x] 4.3 Установка на хост выполнена параллельно с change'ом, вне зоны агента (доктрина no-merge): merge `observer-9999` 24.12.2026 22:18 (emerge.log; первый `--oneshot` в 22:17:52 failed — эбилд скопирован в клон раньше Manifest, digest-расхождение), VDB `/var/db/pkg/app-admin/observer-9999` содержит исправленный эбилд (`-P` в shebang), `/usr/bin/observer` — shebang `#!/usr/bin/python3.14 -P`, `observer.service` enabled и active (running) с 22:18:08 — фикс работает, сервис стартует без exit-127
- [ ] 4.4 После коммита и штатного sync (4.2) убедиться, что установленный клон `/var/db/repos/babylon_5` чист: `git -C /var/db/repos/babylon_5 status --porcelain` — пусто. Сейчас в клоне незакоммиченные ручные копии эбилда и Manifest'а (установка хоста 22:18 шла из них) — состояние нестабильно: следующий sync их затрёт или сконфликтует; если sync не сбросил — вернуть клон в отслеженное состояние git'ом (не ручным копированием)