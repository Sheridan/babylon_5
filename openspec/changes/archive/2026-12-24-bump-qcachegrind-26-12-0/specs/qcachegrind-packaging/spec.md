# qcachegrind-packaging Spec Delta

## Purpose

Определяет наблюдаемое поведение пакета `dev-util/qcachegrind` (QCacheGrind — графический браузер calltree/DAG-профиля вывода Valgrind Callgrind) в оверлей-репозитории `babylon_5`: какая версия пакета доступна из оверлея, как обеспечивается откат на предыдущую версию, какая система сборки используется и что устанавливается в систему.

## ADDED Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `dev-util/qcachegrind` версии 26.12.0 (исходный тег `v26.12.0`, апстрим `https://github.com/KDE/kcachegrind`) с корректным Manifest, лицензией `GPL-2 LGPL-2.1`, KEYWORDS `~amd64 ~x86` и SRC_URI — архив тега GitHub; сборка из исходников через qmake (Qt6), без бинарных поставок. Пакет в `::gentoo` отсутствует — оверлей единственный поставщик.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge dev-util/qcachegrind`
- **THEN** Portage находит пакет `dev-util/qcachegrind-26.12.0`, скачивает исходный архив по SRC_URI и установка завершается без ошибок

### Requirement: Оверлей хранит ebuild предыдущей версии
Оверлей SHALL хранить рядом с эбилдом 26.12.0 эбилд 24.05.2 — откат `emerge =dev-util/qcachegrind-24.05.2` должен оставаться возможным (правило оверлея, `context` в `openspec/config.yaml`). Manifest SHALL содержать записи обоих ebuild и обоих distfile.

#### Scenario: Два ebuild после bump'а
- **WHEN** в оверлей выпущена новая версия пакета
- **THEN** каталог `dev-util/qcachegrind/` содержит `qcachegrind-24.05.2.ebuild` и `qcachegrind-26.12.0.ebuild`, а `Manifest` — записи обоих ebuild и обоих distfile; удалением старого эбилда это не нарушается

### Requirement: Сборка Qt6 без KDE Frameworks
Эбилд SHALL собирать Qt-only вариант QCachegrind через qmake (`eqmake6`, проект `qcg.pro`: подкаталоги `cgview`, `qcachegrind`) против `dev-qt/qtbase:6[dbus,gui,widgets]`. KDE Frameworks и extra-cmake-modules MUST NOT быть зависимостями сборки (они требуются только CMake-пути апстрима — KDE-приложению KCachegrind, отдельному продукту).

#### Scenario: Разрешение зависимостей
- **WHEN** Portage разрешает `dev-util/qcachegrind-26.12.0`
- **THEN** зависимость сборки ограничена `dev-qt/qtbase:6` (USE dbus, gui, widgets) и инструментами тулчейна; KDE Frameworks не требуются

### Requirement: Состав установки — бинарники и документация
Пакет SHALL устанавливать бинарники `cgview` и `qcachegrind` в каталог бинарников и README апстрима в doc-каталог пакета. Инсталл-цели у qmake-сборки апстрима нет (в `.pro` апстрима отсутствует `INSTALLS`) — установка выполняется вручную (`dobin`/`dodoc`), а не через `emake install`.

#### Scenario: Инспекция binpkg
- **WHEN** бинарный пакет 26.12.0 inspected (распаковка `.tbz2` из PKGDIR)
- **THEN** в дереве установки присутствуют `usr/bin/cgview` и `usr/bin/qcachegrind`, README — в doc-каталоге пакета; разделяемые библиотеки или прочие дата-файлы не устанавливаются