# Proposal

## Why

Апстрим KDE/kcachegrind — последний тег `v26.12.0` (версионирование KDE YY.MM; GitHub-релизов у репозитория нет — категория «теги»). Эбилд оверлея стоит на 24.05.2 (добавлен 18.07.2024, коммит `c2b3ffa` «qcachegrid»). Оператор подтвердил bump 24.05.2 → 26.12.0 по отчёту проверки обновлений (finding «обновление», ветка BUMP — у апстрима нет собственных ebuilds; проверено по `/git/trees/v26.12.0`: только CMakeLists/`.pro`, ebuilds отсутствуют). Пакет в `::gentoo` отсутствует (ни `kcachegrind`, ни `callgrind` в `dev-util` актуального дерева) — оверлей единственный поставщик; семейство = один пакет (grep upstream-URL — единственный эбилд, lockstep-пинов нет).

Дайджест changelog (диапазон v24.05.2…v26.12.0; источник — журнал коммитов `gh api repos/KDE/kcachegrind/compare/v24.05.2...v26.12.0`: 252 коммита, журнал усечён (compare API — не более 250); GitHub-релизов нет (0); файл `ChangeLog` в тарболе устарел — последняя запись 2011):

- **Qt6-порт** (влияет на эбилд): «snapcraft: Initial qt6 port», «CI: Add linux-qt6-next build», «Remove Qt 4 version checks» (02.2025, `ce360cc`); CI-шаблоны — только linux-qt6/linux-qt6-next/freebsd-qt6 (`.kde-ci.yml`, `.gitlab-ci.yml`), Qt5 CI не тестируется. Код использует Qt6-only API без гардов (`QMouseEvent::position()` в `libviews/treemap.cpp` — в Qt5 это `localPos()`; `QProcess::startCommand` с QT_VERSION-гардом в `kcachegrind/toplevel.cpp`) → **сборка против Qt5 невозможна**, DEPEND переносится на Qt6. qmake-путь (`qcg.pro`) сохранён и заявлен как «does not require KDE in any way (neither at build nor run time)» (последняя содержательная правка `.pro` — 02.2025).
- **Визуализация control-flow graphs** («implement a tool to visualize control-flow graphs»), **Intel-style disassembly** («Add Support for Intel-Style Disassembly», цитирование аргумента objdump, GraphViz через stdin) — функциональные additions, на эбилд не влияют.
- **doctools стали опциональными** («Make optional doctools», «Fixed building when DocTools is disabled») — касается только CMake-пути (подкаталог `doc/` строится лишь при найденном KF6DocTools); в qmake-сборку не входит → на эбилд не влияет.
- appstream-правки («Fix appstream data», «Fix version in appstream file») — относятся к KDE-приложению (подкаталог `kcachegrind/`), в qmake-сборку не входят.
- Остальное (~224 из 252) — синхронизационный шум GIT_SILENT/SVN_SILENT.

Находки, влияющие на план правки эбилда:

- **Зависимости**: Qt6 ≥ 6.5 (минимум CMake-пути; qmake-путь — по факту кода) → `dev-qt/qtbase:6` из `::gentoo` (актуальное дерево `/storage/ceph/gentoo/portage`, sync 16.12.2026: qtbase-6.11.3-r2/6.12.1-r2; на хосте смержен qtbase-6.11.3-r2). Модули Qt для qmake-сборки (сверено по Makefile, сгенерированному host qmake6): Core, Gui, Widgets, DBus → `dev-qt/qtbase:6[dbus,gui,widgets]`. Старые `qtnetwork`/`qtsql` из DEPEND 24.05.2 — в исходниках qmake-сборки не используются (ни в 24.05.2, ни в 26.12.0: QNetwork/QSql-импортов нет) → удалены. KF6/ECM — нужны только CMake-пути (полное KDE-приложение KCachegrind); пакет оверлея — QCachegrind (Qt-only вариант) → не нужны (решение 1 в design.md).
- **Layout**: корень тарбола `kcachegrind-26.12.0/` ≠ дефолтного `S="${WORKDIR}/${P}"` (PN=qcachegrind) → нужен явный `S=` (в старом эбилде отсутствует — дефект, решение 6 в design.md); `README.md` → `README` (переименован — путь `dodoc`); списки исходников qmake-целостны (`libcore.pri`/`libviews.pri` ↔ файлы, diff пуст; `qcachegrind.qrc` на месте); `INSTALLS` в `.pro` нет → `emake install` — no-op (сверено: цель `install` сгенерированного Makefile пуста) → бинарники ставятся вручную `dobin` (`emake INSTALL_ROOT="${D}" install` старого эбилда не устанавливает ничего — дефект).
- **Лицензия**: `qcachegrind/qtcolorbutton.{h,cpp}` — LGPL-2.1-only (SPDX) и входит в qmake-сборку → `LICENSE="GPL-2 LGPL-2.1"` (старый эбилд декларировал только GPL-2 — неполно; остальные 105 файлов исходников qmake-сборки — GPL-2.0-only).
- Тарбол скачан и проверен: sha256 `f2b58523273fafe3cae8d93477adaee37b4cc9204251ce6eeafc5b2fcd61dbc5`, 2 171 261 Б; qmake6 хоста успешно генерирует Makefile из `qcg.pro` (dbus-модуль распознан — `QT_DBUS_SUPPORT`, include QtDBus, libQt6DBus; `TARGET = qcachegrind`, DESTDIR пуст).

## What Changes

- Новый эбилд `dev-util/qcachegrind/qcachegrind-26.12.0.ebuild` — на базе копии 24.05.2 с Qt6-портом (решения — в design.md): EAPI 7→8; `S="${WORKDIR}/kcachegrind-${PV}"`; `inherit qmake-utils` + `eqmake6` (вместо `eqmake5`); DEPEND `dev-qt/qtbase:6[dbus,gui,widgets]` (вместо Qt5-расщеплённых qtcore/qtgui/qtnetwork/qtsql/qtwidgets); `LICENSE="GPL-2 LGPL-2.1"`; `src_install` — `dobin cgview/cgview`, `dobin qcachegrind/qcachegrind`, `dodoc README` (инсталл-целей у qmake-сборки апстрима нет); избыточный `src_prepare() { default }` удалён (поведенчески нейтрален).
- Эбилд 24.05.2 **остаётся** (правило оверлея — ровно одна предыдущая версия рядом; откат `emerge =dev-util/qcachegrind-24.05.2` формально возможен). Дефекты старого эбилда (отсутствующий `S=`, no-op install, неполная лицензия) **не правятся на месте** — вне scope bump'а; наблюдение — в отчёте (решение 6 в design.md).
- Manifest: `DIST qcachegrind-26.12.0.tar.gz` + `EBUILD`-записи обеих версий; distfile положить в DISTDIR (`/storage/ceph/gentoo/distfiles/`, portage:portage 0664).
- Версионно-зависимых файлов нет (`files/` у пакета отсутствует) — версионный каталог не заводится.
- Новых USE-флагов нет: у qmake-пути апстрим не предлагает опций сборки (doctools — только CMake-путь; desktop/appstream — не часть qmake-сборки). `IUSE=""` без изменений; metadata.xml у пакета нет (as-is); `profiles/use.local.desc`/`package.use` не меняются.
- Семейства нет — пакет единственный (lockstep-пинов нет); другие пакеты оверлея не затронуты.

## Capabilities

### New Capabilities

- `qcachegrind-packaging`: пин версии пакета (26.12.0, исходный тег `v26.12.0`), правило хранения предыдущей версии, система сборки (qmake/Qt6, без KDE Frameworks), состав установки (бинарники `cgview`/`qcachegrind` + README), лицензия (GPL-2 + LGPL-2.1).

### Modified Capabilities

(нет — у пакета нет действующих спек-требований)