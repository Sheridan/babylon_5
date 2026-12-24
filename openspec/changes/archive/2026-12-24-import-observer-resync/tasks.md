# Tasks

## 1. Разведка

- [x] 1.1 Диапазон апстрима: тегов/релизов нет → live-ресинхронизация (ветка IMPORT); точка импорта `408533b` (tasks `add-observer-ebuild` 3.2), HEAD `2323e36` (24.12.2026) — 1 коммит «Archive fix-live-ebuild-merge and sync its specs» (журнал коммитов, релизов нет)
- [x] 1.2 Дайджест: апстрим-изменение `fix-live-ebuild-merge` добавляет в bundled-эбилд `src_compile() { :; }` (защита от `default_src_compile` → `emake` по Makefile с дефолтной целью `start`; отказ под network-sandbox) и `PROPERTIES="live"` с комментарием (адаптация оверлея поглощена апстримом) — влияющее на план; зависимости/layout/USE — без изменений (источник: compare `408533b...2323e36`, design.md апстрим-изменения)
- [x] 1.3 Сверка дословности: `files/` (config.yaml, observer.service, 4 шаблона) и `metadata.xml` оверлея blob-идентичны апстриму `2323e36`; `acct-user`/`acct-group` — без изменений в диапазоне; исходный код приложения между границами диапазона не менялся
- [x] 1.4 Чекпоинт: changelog-пересказ, находки по зависимостям, план правки — подтверждены пользователем 24.12.2026

## 2. Реализация (IMPORT)

- [x] 2.1 `app-admin/observer/observer-9999.ebuild` — дословная копия `packaging/gentoo/app-admin/observer/observer-9999.ebuild` апстрима `2323e36`; проверка: `git hash-object` == blob-hash апстрима `c791c28f82f0eeffcd9b6af31f1ed62c3b368c9a`, diff с апстримом пуст
- [x] 2.2 Manifest `app-admin/observer` перегенерирован (`ebuild ... clean manifest`); проверка: diff Manifest'а — изменена только запись EBUILD, AUX-записи нетронуты
- [x] 2.3 `files/`, `metadata.xml`, `acct-user/observer`, `acct-group/observer`, `profiles/package.use` не тронуты; проверка: `git status --porcelain` показывает только `app-admin/observer/{observer-9999.ebuild,Manifest}` (и артефакты change'а) — подтверждено 24.12.2026

## 3. Проверка валидности (скилл build-package, рецепты по пути `../../build-package/references/recipes.md`)

- [x] 3.1 `sudo pkgcheck scan app-admin/observer` — rc=0, ERROR-находок нет; findings как есть, те же три что на импорте (`NoFinalNewline`/`PythonMissingDeps`/`PythonRuntimeDepInAnyR1` — импорт-производные/дизайн апстрима, IMPORT-доктрина: не чинить)
- [x] 3.2 `sudo emerge --color=n --buildpkgonly app-admin/observer` через `PORTDIR_OVERLAY=<рабочее дерево>` (установленный клон содержит эбилд до фикса; рабочий каталог override'ит его — предупреждение о дубле repo_name штатное): rc 0, `>>> Creating binpkg >>> Done`, `/storage/hdd/portage/packages/app-admin/observer-9999.tbz2` (64057 Б), merge не выполнялся; BDEPEND-гейт пройден (компаньоны смержены); bytecode-предупреждения python-эclass'ов штатные
- [x] 3.3 Инспекция binpkg `app-admin/observer` со сверкой состава с требованием «Состав устанавливаемых файлов» спека `observer-packaging` — состав соответствует полностью: launcher `/usr/bin/observer` (runpy-обёртка python3.14), дерево модуля в site-packages, документация (README, `doc/` ×10, `examples/basic/`), `/etc/observer/config.yaml` (0640 root:observer, placeholder-токен `AAAAA:BBBBB`), 4 шаблона `/etc/observer/templates/`, `/var/lib/observer/storage` (observer:observer, keepdir), юнит `/usr/lib/systemd/system/observer.service` (USE=systemd: ExecStart/User/Group/Restart по спеку). эбилд в xpak-сегменте binpkg (VDB-запись portage; в `/var/db/pkg` записи нет — merge не выполнялся) побайтово равен исправленному эбилду рабочего дерева (`src_compile() { :; }` на месте, `PROPERTIES="live"`, `DEFINED_PHASES` включает compile) — заодно закрыта отложенная инспекция `add-observer-ebuild` task 3.3

## 4. Follow-up

- [x] 4.1 Отчёт пользователю: изменённые файлы, результаты проверок (manifest/pkgcheck/buildpkgonly/инспекция), findings как есть
- [ ] 4.2 Коммит оверлея (push — по решению пользователя) → штатный sync установленного клона (`emerge --sync babylon_5`); ревью и архивация change'а владельцем (после архивации — commit+push по lifecycle-хуку)
- [ ] 4.3 Установка на хост (`emerge app-admin/observer`) — за пользователем (доктрина no-merge)