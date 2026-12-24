# paho-mqtt-c-packaging Spec Delta

## Purpose

Определяет наблюдаемое поведение пакета `net-libs/paho-mqtt-c` (Eclipse Paho MQTT C Client Library) в оверлей-репозитории `babylon_5`: какая версия пакета доступна из оверлея, как обеспечивается откат на предыдущую версию, как USE-флаг `ssl` управляет SSL-сборкой и что устанавливается в систему.

## ADDED Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `net-libs/paho-mqtt-c` версии 1.3.17 (исходный тег `v1.3.17`, апстрим `https://github.com/eclipse/paho.mqtt.c`) с корректным Manifest, лицензией EPL-2.0, KEYWORDS `~amd64 ~x86` и SRC_URI — архив тега GitHub; сборка из исходников через CMake без бинарных поставок.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge net-libs/paho-mqtt-c`
- **THEN** Portage находит пакет `net-libs/paho-mqtt-c-1.3.17`, скачивает исходный архив по SRC_URI и установка завершается без ошибок

#### Scenario: Совместимость с paho-mqtt-cpp
- **WHEN** на хосте установлен `net-libs/paho-mqtt-cpp` с пином `>=net-libs/paho-mqtt-c-1.3.8`
- **THEN** установка 1.3.17 удовлетворяет пину и не блокирует разрешение `paho-mqtt-cpp` (ABI-совместимость patch-релизов 1.3.x)

### Requirement: Оверлей хранит ebuild предыдущей версии
Оверлей SHALL хранить рядом с эбилдом 1.3.17 эбилд 1.3.8 — откат `emerge =net-libs/paho-mqtt-c-1.3.8` должен оставаться возможным (правило оверлея, `context` в `openspec/config.yaml`). Manifest SHALL содержать записи обоих ebuild и обоих distfile.

#### Scenario: Два ebuild после bump'а
- **WHEN** в оверлей выпущена новая версия пакета
- **THEN** каталог `net-libs/paho-mqtt-c/` содержит `paho-mqtt-c-1.3.8.ebuild` и `paho-mqtt-c-1.3.17.ebuild`, а `Manifest` — записи обоих ebuild и обоих distfile; удалением старого эбилда это не нарушается

### Requirement: USE-флаг ssl управляет SSL-сборкой
Пакет SHALL иметь USE-флаг `ssl`; оверлей дефолт не выставляет — выбор за хостом. При включённом флаге сборка SHALL получать `-DPAHO_WITH_SSL=ON`, а DEPEND/RDEPEND SHALL включать `dev-libs/openssl:0=`; при выключенном — `-DPAHO_WITH_SSL=OFF` и зависимость от OpenSSL не требуется.

#### Scenario: Сборка с USE=ssl
- **WHEN** пакет merge-ится с `USE=ssl`
- **THEN** собираются и устанавливаются SSL-варианты библиотек (`paho-mqtt3cs`, `paho-mqtt3as`), скомпонованные против `dev-libs/openssl`

#### Scenario: Сборка без USE=ssl
- **WHEN** пакет merge-ится с `USE=-ssl`
- **THEN** библиотеки собираются без SSL-поддержки, SSL-варианты не устанавливаются, `dev-libs/openssl` не требуется

### Requirement: Состав установки — библиотеки и заголовки
Пакет SHALL устанавливать разделяемые библиотеки клиента — синхронный `paho-mqtt3c` и асинхронный `paho-mqtt3a` (при `USE=ssl` — SSL-варианты `paho-mqtt3cs`/`paho-mqtt3as`), публичные заголовочные файлы (`MQTTClient.h`, `MQTTAsync.h` и остальные) в каталог include и CMake-config export (`eclipse-paho-mqtt-cConfig.cmake`/`ConfigVersion.cmake`).

#### Scenario: Инспекция binpkg при USE=ssl
- **WHEN** бинарный пакет 1.3.17 inspected (распаковка `.tbz2` из PKGDIR)
- **THEN** в дереве установки присутствуют `libpaho-mqtt3c.so*`, `libpaho-mqtt3a.so*`, `libpaho-mqtt3cs.so*`, `libpaho-mqtt3as.so*`, заголовки в `usr/include/`, CMake-config в `usr/lib*/cmake/eclipse-paho-mqtt-c/`; статических `.a`-библиотек нет

### Requirement: Сопутствующие артефакты установки
Пакет SHALL устанавливать утилиту `MQTTVersion` в каталог бинарников и документацию с исходниками примеров в doc-каталог пакета (ветка CPack — `PAHO_ENABLE_CPACK` ON по умолчанию апстрима). Статические библиотеки и программы-примеры MUST NOT собираться как артефакты установки (`PAHO_BUILD_STATIC`/`PAHO_BUILD_SAMPLES` — OFF по умолчанию апстрима, эбилд их не включает).

#### Scenario: Утилита и документация в binpkg
- **WHEN** бинарный пакет 1.3.17 inspected
- **THEN** в `usr/bin/` присутствует `MQTTVersion`, в doc-каталоге пакета — README, лицензионные файлы (`epl-v20`, `edl-v10`, `notice.html`) и исходники примеров