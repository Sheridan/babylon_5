# paho-mqtt-cpp-packaging Spec Delta

## Purpose

Определяет наблюдаемое поведение пакета `net-libs/paho-mqtt-cpp` (Eclipse Paho MQTT C++ Client Library) в оверлей-репозитории `babylon_5`: какая версия пакета доступна из оверлея, как обеспечивается откат на предыдущую версию, как пин на `net-libs/paho-mqtt-c` и USE-флаг `ssl` управляют сборкой и что устанавливается в систему.

## ADDED Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `net-libs/paho-mqtt-cpp` версии 1.7.0 (исходный тег `v1.7.0`, апстрим `https://github.com/eclipse/paho.mqtt.cpp`) с корректным Manifest, лицензией EPL-2.0, KEYWORDS `~amd64 ~x86` и SRC_URI — архив тега GitHub; сборка из исходников через CMake (eclass `cmake`) без бинарных поставок. Библиотека требует C++17-компилятор и CMake ≥ 3.13 (требования апстрима с 1.5.0).

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge net-libs/paho-mqtt-cpp`
- **THEN** Portage находит пакет `net-libs/paho-mqtt-cpp-1.7.0`, скачивает исходный архив по SRC_URI и установка завершается без ошибок

### Requirement: Оверлей хранит ebuild предыдущей версии
Оверлей SHALL хранить рядом с эбилдом 1.7.0 эбилд 1.2.0 — откат `emerge =net-libs/paho-mqtt-cpp-1.2.0` должен оставаться возможным (правило оверлея, `context` в `openspec/config.yaml`). Manifest SHALL содержать записи обоих ebuild и обоих distfile.

#### Scenario: Два ebuild после bump'а
- **WHEN** в оверлей выпущена новая версия пакета
- **THEN** каталог `net-libs/paho-mqtt-cpp/` содержит `paho-mqtt-cpp-1.2.0.ebuild` и `paho-mqtt-cpp-1.7.0.ebuild`, а `Manifest` — записи обоих ebuild и обоих distfile; удалением старого эбилда это не нарушается

### Requirement: Пин на Paho C версии 1.3.17
Пакет SHALL зависеть от `net-libs/paho-mqtt-c` версии ≥ 1.3.17 (DEPEND и RDEPEND) — минимальная версия, требуемая CMake-сборкой апстрима 1.7.0 (`find_package(eclipse-paho-mqtt-c 1.3.17 REQUIRED)`); пин MUST NOT быть ослаблен до 1.3.8 (как в 1.2.0-эбилде) или ниже. Bundled Paho C из submodule (`PAHO_WITH_MQTT_C`) эбилд MUST NOT включать — сборка только против системной Paho C из оверлея.

#### Scenario: Разрешение зависимости из оверлея
- **WHEN** пользователь выполняет `emerge net-libs/paho-mqtt-cpp` при наличии в оверлей-каталоге `net-libs/paho-mqtt-c` версии 1.3.17
- **THEN** Portage разрешает зависимость `>=net-libs/paho-mqtt-c-1.3.17` из оверлея `babylon_5`, а configure cpp-сборки находит CMake-config Paho C и цели `eclipse-paho-mqtt-c::paho-mqtt3a`/`::paho-mqtt3as`

### Requirement: USE-флаг ssl управляет SSL-сборкой
Пакет SHALL иметь USE-флаг `ssl`; оверлей дефолт не выставляет — выбор за хостом. При включённом флаге сборка SHALL получать `-DPAHO_WITH_SSL=ON`, а DEPEND/RDEPEND SHALL включать `dev-libs/openssl:0=` и USE-ограничение `[ssl]` на пине `net-libs/paho-mqtt-c` (SSL-вариант cpp-библиотеки линкуется против `eclipse-paho-mqtt-c::paho-mqtt3as`, существующего только при `USE=ssl` у `paho-mqtt-c`); при выключенном — `-DPAHO_WITH_SSL=OFF` и зависимости от OpenSSL и SSL-варианта Paho C не требуется.

#### Scenario: Сборка с USE=ssl
- **WHEN** пакет merge-ится с `USE=ssl`
- **THEN** cpp-библиотека собирается с `PAHO_WITH_SSL=ON`, линкуется против `eclipse-paho-mqtt-c::paho-mqtt3as`, а Portage гарантирует `USE=ssl` и для `net-libs/paho-mqtt-c` (USE-ограничение `[ssl]` на пине)

#### Scenario: Сборка без USE=ssl
- **WHEN** пакет merge-ится с `USE=-ssl`
- **THEN** cpp-библиотека собирается с `PAHO_WITH_SSL=OFF`, линкуется против `eclipse-paho-mqtt-c::paho-mqtt3a`, `dev-libs/openssl` не требуется

### Requirement: Состав установки — библиотека, заголовки и CMake-config
Пакет SHALL устанавливать разделяемую библиотеку `libpaho-mqttpp3.so*` (VERSION 1.7.0, SOVERSION 1), публичные заголовки в каталог `include/mqtt/` (включая сгенерированный `export.h`) и CMake-config export `PahoMqttCpp` (Config/ConfigVersion/Targets, namespace `PahoMqttCpp::`). Статическая библиотека, примеры, тесты и документация MUST NOT устанавливаться — соответствующие опции `PAHO_BUILD_*` OFF по умолчанию апстрима, эбилд их не включает.

#### Scenario: Инспекция binpkg при USE=ssl
- **WHEN** бинарный пакет 1.7.0 inspected (распаковка `.tbz2` из PKGDIR)
- **THEN** в дереве установки присутствуют `libpaho-mqttpp3.so*` (цепочка symlink `.so → .so.1 → .so.1.7.0`), заголовки в `usr/include/mqtt/` (включая `export.h`), CMake-config в `usr/lib*/cmake/PahoMqttCpp/`; статических `.a`-библиотек нет