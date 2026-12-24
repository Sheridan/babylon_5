# Proposal

## Why

Апстрим eclipse/paho.mqtt.cpp выпустил серию стабильных релизов 1.3.0–1.7.0 (целевой `v1.7.0` от 18.12.2026 — последний стабильный); эбилд оверлея стоит на 1.2.0 (27.12.2020). Оператор подтвердил bump 1.2.0 → 1.7.0 по отчёту проверки обновлений (finding «обновление», ветка BUMP — у апстрима нет собственных ebuilds; пакет в `::gentoo` отсутствует — оверлей единственный поставщик, как и для `net-libs/paho-mqtt-c`). Совместно подтверждён пин на `net-libs/paho-mqtt-c`: в 1.7.0 требуется Paho C ≥ 1.3.17; обновлённый `paho-mqtt-c-1.3.17` уже в рабочем дереве (change `bump-paho-mqtt-c-1-3-17`), пин разрешим из оверлея.

Дайджест changelog (диапазон 1.3.0…1.7.0; источник — release notes GitHub, `gh api repos/eclipse/paho.mqtt.cpp/releases`):

- **v1.3.0–v1.3.2** — фиксы и малые фичи (`topic_filter`/`topic_matcher`, лицензия EPL-2.0 — в эбилде уже `EPL-2.0`; Catch2 v3 для тестов — тесты эбилд не собирает).
- **v1.4.0** — **реорганизация дерева исходников** (подтверждено оператором): заголовки перенесены в верхнеуровневый `include/`, `src/samples/` → верхнеуровневый `examples/`, `src/externals/` → верхнеуровневый `externals/`; удалён `FindPahoMqttC.cmake` — Paho C находится напрямую через `find_package(eclipse-paho-mqtt-c)`; опция `PAHO_WITH_MQTT_C` (сборка bundled Paho C из git-submodule, default **OFF**).
- **v1.4.1–v1.4.2** — фиксы сборки (1.4.2 — бэкпорт CMake из 1.5.x с сохранением C++11, фикс сборки под CMake 4).
- **v1.5.0** — **обязателен C++17** (подтверждено оператором): `CXX_STANDARD 17 CXX_STANDARD_REQUIRED ON` на целях библиотеки (src/CMakeLists.txt:138–139); минимальный CMake повышен до 3.13.
- **v1.5.1–v1.5.3** — фиксы (путь установки lib, Windows DLL, C23-компиляторы для bundled C).
- **v1.6.0** — bundled Paho C → 1.3.16; в CMake выставлена минимальная версия Paho C (issue #80); производительность (lower latency).
- **v1.7.0** — **требование Paho C ≥ 1.3.17** (подтверждено оператором): CMakeLists.txt:106 — `find_package(eclipse-paho-mqtt-c 1.3.17 REQUIRED)` (поднимается с 1.3.14 из 1.6.0); набор поведенческих изменений API (consumer queue при connect, reconnect/connected-handler, валидация topic/topic filter с `mqtt::exception`, `connection_lost` при MQTT v5 DISCONNECT) — **влияют на пользователей библиотеки** (семантика connect/reconnect), на упаковку не влияют; фиксы use-after-free/утечек (WebSocket-заголовки, `mqtt::property`, consumer queue, token getters).

Влияние на план правки ebuild'ов:

- **Layout не ломает эбилд** — корень тарбола `paho.mqtt.cpp-1.7.0` (совпадает с `S="${WORKDIR}/paho.mqtt.cpp-${PV}"`), `CMakeLists.txt` в корне; реорганизация 1.4.0 внутри дерева на пути эбилда не влияет (эбилд не ссылается на внутренние пути). Тарбол скачан и проверен: sha256 `3ff35a0040d5c31466646d8765466112a66b8fe529c4b0bd44762dee5dcd53e2`, 299 110 Б; `include/`, `src/`, `examples/`, `externals/` (пустой submodule-каталог — архив тега submodule не содержит), `cmake/`, лицензионные файлы (`LICENSE`, `epl-v20`, `edl-v10`, `NOTICE`) на месте.
- **C++17** — хост: `gcc 16.2.1` (стандарт поддерживается), `cmake 4.3.6` (минимум 3.13 удовлетворяется; CMake 4 отвергает только `<3.5`). Правки эвилд-инструментов не требуется: `inherit cmake` уже есть, стандарт выставляет апстрим на целях.
- **Пин Paho C поднят до `>=net-libs/paho-mqtt-c-1.3.17`** (подтверждённый пункт): требование апстрима `find_package(eclipse-paho-mqtt-c 1.3.17 REQUIRED)`; резолвится из оверлея — `paho-mqtt-c-1.3.17` (change `bump-paho-mqtt-c-1-3-17`), его CMake-config экспортирует namespace `eclipse-paho-mqtt-c::` и цели `paho-mqtt3a`/`paho-mqtt3as` (src/CMakeLists.txt:409 paho.mqtt.c 1.3.17) — ровно те, что линкуют cpp-цели (`eclipse-paho-mqtt-c::paho-mqtt3as` при SSL, `::paho-mqtt3a` иначе, CMakeLists.txt:61–63).
- **Новая зависимость сборки — OpenSSL при SSL-сборке**: у апстрима `PAHO_WITH_SSL` default **ON** для не-Windows (CMakeLists.txt:38), при этом верхний уровень выполняет `find_package(OpenSSL REQUIRED)` (CMakeLists.txt:60). В 1.2.0-эбилде SSL-обработки не было (`IUSE=""`). План: `IUSE="ssl"` + маппинг `-DPAHO_WITH_SSL=$(usex ssl ON OFF)` + `ssl? ( dev-libs/openssl:0= )` — конвенция соседнего `net-libs/paho-mqtt-c` (тот же флаг, то же отображение в `PAHO_WITH_SSL`); оверлей дефолт не выставляет — выбор за хостом (на хосте `ssl` в USE). Дополнительно, чтобы избежать рассинхрона USE (`paho-mqtt-cpp[ssl]` + `paho-mqtt-c[-ssl]` → цель `paho-mqtt3as` отсутствует при линковке), пин в ssl-ветке получает USE-ограничение `[ssl]`.
- **Бundled Paho C не используется** — `PAHO_WITH_MQTT_C` default OFF, submodule-каталог `externals/paho.mqtt.c` в архиве тега пуст; сборка идёт против системной Paho C (единственный путь, совместимый с оверлеем).
- **Опции апстрима, которые эбилд не включает** (default-значения апстрима рабочие): `PAHO_BUILD_STATIC` OFF (shared ON — конвенция), `PAHO_BUILD_SAMPLES`/`PAHO_BUILD_EXAMPLES`/`PAHO_BUILD_TESTS` (Catch2)/`PAHO_BUILD_DOCUMENTATION` (Doxygen) — OFF, `PAHO_ENABLE_CPACK` ON (влияет только на `make package`, на установку не влияет). **Новых USE-флагов, кроме `ssl`, не вводится.**
- Breaking-изменений, противоречащих подтверждённому объёму, нет: переименований артефактов установки нет (библиотека `libpaho-mqttpp3.so*`, заголовки `mqtt/`, CMake-config export `PahoMqttCpp` — та же схема, что и в 1.2.0); все зависимости разрешимы из оверлея/`::gentoo`/хоста.

## What Changes

- Новый эбилд `net-libs/paho-mqtt-cpp/paho-mqtt-cpp-1.7.0.ebuild` — копия `paho-mqtt-cpp-1.2.0.ebuild` с правками: `IUSE="ssl"`, `DEPEND` — пин `>=net-libs/paho-mqtt-c-1.3.17` + `ssl? ( dev-libs/openssl:0= >=net-libs/paho-mqtt-c-1.3.17[ssl] )`, `src_configure` — `-DPAHO_WITH_SSL=$(usex ssl ON OFF)`; год в copyright-заголовке.
- Эбилд 1.2.0 **остаётся** (правило оверлея — ровно одна предыдущая версия рядом; откат `emerge =net-libs/paho-mqtt-cpp-1.2.0` возможен; `context` в `openspec/config.yaml`).
- Manifest: `DIST paho-mqtt-cpp-1.7.0.tar.gz` + `EBUILD`-записи обеих версий; distfile — в DISTDIR (`/storage/ceph/gentoo/distfiles/`).
- Версионно-зависимых файлов нет (`files/` у пакета отсутствует) — версионный каталог не заводится; flat-`files/` нет.
- `net-libs/paho-mqtt-c` — **вне scope правки** этого change'а: `paho-mqtt-c-1.3.17.ebuild` уже добавлен change'ом `bump-paho-mqtt-c-1-3-17` (его дельта спеки `paho-mqtt-c-packaging` содержит сценарий совместимости с пином cpp `>=1.3.8` — новый пин `>=1.3.17` его не нарушает, а усиливает).
- keywords: `~amd64 ~x86` в эбилде; `/etc/portage/package.accept_keywords/net-libs` уже содержит `net-libs/paho-mqtt-cpp ~amd64` — принимает новую версию.

## Capabilities

### New Capabilities

- `paho-mqtt-cpp-packaging`: у пакета не было спека; дельта этого change'а фиксирует состояние после bump'а — доступность версии 1.7.0 из оверлея, хранение ebuild 1.2.0 рядом, пин `>=net-libs/paho-mqtt-c-1.3.17`, маппинг `ssl` → `PAHO_WITH_SSL` с USE-ограничением `[ssl]` на пине, состав установки (для инспекции binpkg в build-package).

### Modified Capabilities

(нет)

## Impact

- `net-libs/paho-mqtt-cpp/paho-mqtt-cpp-1.7.0.ebuild` (новый), `net-libs/paho-mqtt-cpp/Manifest` (обновление).
- DISTDIR: `paho-mqtt-cpp-1.7.0.tar.gz` (~300 КБ).
- Спека `paho-mqtt-cpp-packaging` — дельта в этом change; синхронизация при архивации.
- Проверка валидности — `emerge --buildpkgonly` из рабочего дерева через `PORTDIR_OVERLAY` (прецедент — change `bump-paho-mqtt-c-1-3-17`: установленный клон `/var/db/repos/babylon_5` пакет новой версии ещё не содержит; ручной rsync/копий в клон запрещены — `context` в `openspec/config.yaml`). **Ограничение**: configure cpp выполняет `find_package(eclipse-paho-mqtt-c 1.3.17 REQUIRED)` по живому дереву, а `net-libs/paho-mqtt-c` на хосте не смержен (доктрина no-merge; в PKGDIR лежит лишь binpkg 1.3.17) — полная сборка `--buildpkgonly` заблокирована до merge `paho-mqtt-c` пользователем; fallback по SKILL build-package §4 (статика + `ebuild … clean unpack`) с пометкой в отчёте. Сборка сама по себе лёгкая (C++-библиотека, ~минуты) — гейт тяжёлых сборок не применяется.
- Merge/установка на хост — никогда (доктрина no-merge); установка (сначала `paho-mqtt-c`, затем `paho-mqtt-cpp`), коммит оверлея и архивация change'а — follow-up'ы пользователя.