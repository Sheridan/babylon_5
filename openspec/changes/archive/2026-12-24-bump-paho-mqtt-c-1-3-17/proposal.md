# Proposal

## Why

Апстрим eclipse/paho.mqtt.c выпустил серию стабильных релизов 1.3.9–1.3.17 (целевой `v1.3.17` от 14.12.2026 — последний стабильный); эбилд оверлея стоит на 1.3.8 (27.12.2020). Оператор подтвердил bump 1.3.8 → 1.3.17 по отчёту проверки обновлений (finding «обновление», ветка BUMP — у апстрима нет собственных ebuilds). Пакет в `::gentoo` отсутствует (там есть только `dev-python/paho-mqtt` — другой клиент), оверлей — единственный поставщик.

Дайджест changelog (диапазон 1.3.9…1.3.17; источник — release notes GitHub, `gh api repos/eclipse/paho.mqtt.c/releases`):

- **v1.3.9–v1.3.13** — сервисные релизы (фиксы; v1.3.10 — внутренняя замена select на poll, внешних изменений нет; v1.3.12 — фикс краша checkEyecatchers).
- **v1.3.14** — поддержка Unix domain sockets (опция `PAHO_WITH_UNIX_SOCKETS`, default OFF); HTTP-proxy через переменные окружения (`PAHO_C_CLIENT_USE_HTTP_PROXY`, нижний регистр `http_proxy`, `no_proxy`); минимальный CMake повышен до 3.5 (PR #1428).
- **v1.3.15** — IPv6-резолвинг хостнеймов через getaddrinfo; поддержка префикса `tls://`.
- **v1.3.16** — минимальный CMake повышен до **3.12** (PR #1637); **TCP_NODELAY включён по умолчанию** (опция `PAHO_NO_TCP_NODELAY` для отключения); снижение латентности connect (PR #1642).
- **v1.3.17** — верификация hostname при **OpenSSL 4.1+ только по SAN** (изменение самого OpenSSL, не Paho; host — OpenSSL 3.5.10, не затронут); `persistQoS0` читается начиная с `struct_version` 3 (при пересборке приложений против новых заголовков); async-клиент — outstanding-запросы падают с `MQTTASYNC_OPERATION_INCOMPLETE` при потере соединения (фикс роста памяти); macOS — экспортируется только публичный API.

Влияние на план правки ebuild'ов:

- **Layout не менялся** — корень тарбола `paho.mqtt.c-1.3.17` (совпадает с `S="${WORKDIR}/paho.mqtt.c-${PV}"`), `CMakeLists.txt` в корне, опция `PAHO_WITH_SSL` на месте (эбилд-путь не правится); tarbol скачан и проверен: sha256 `514d7a689ff22b2c026d404af10d49dfad27886a00c77b024eab2c0b7f89a65d`, 1 271 995 Б.
- **Минимальный CMake 3.12** — хост: `dev-build/cmake-4.3.6` (смержен), требование удовлетворяется (CMake 4 отвергает только `<3.5`).
- **Зависимости не менялись** — ssl-ветка по-прежнему `dev-libs/openssl:0=` (CMake `find_package(OpenSSL)`, цели `OpenSSL::SSL/Crypto`; смержен `dev-libs/openssl-3.5.10`); новых runtime/build-зависимостей нет.
- **Новые CMake-опции** (`PAHO_NO_TCP_NODELAY` — v1.3.16, `PAHO_WITH_UNIX_SOCKETS`/`PAHO_USE_SELECT` — v1.3.14/1.3.10) — default-значения апстрима (TCP_NODELAY ON, unix-sockets OFF, poll ON) рабочие; **новых USE-флагов не вводится** (минимальный bump в подтверждённом объёме, `IUSE="ssl"` без изменений; прецедент оверлея — дефолты «выбор за хостом» не выставляются). Гипотеза флага `tcp-nodelay` (обратная `PAHO_NO_TCP_NODELAY`) — follow-up по желанию владельца, вне scope.
- Breaking-изменений, противоречащих подтверждённому объёму, нет: переименований артефактов/путей установки нет (библиотеки `paho-mqtt3{c,a}{,s}`, заголовки, CMake-config export — та же схема, что в 1.3.8).

## What Changes

- Новый эбилд `net-libs/paho-mqtt-c/paho-mqtt-c-1.3.17.ebuild` — копия `paho-mqtt-c-1.3.8.ebuild`; тело эбилда версионно-независимо (`${PV}` в SRC_URI/S), правок содержания не требует (diff против 1.3.8 — пустой).
- Эбилд 1.3.8 **остаётся** (правило оверлея — ровно одна предыдущая версия рядом; откат `emerge =net-libs/paho-mqtt-c-1.3.8` возможен; `context` в `openspec/config.yaml`).
- Manifest: `DIST paho-mqtt-c-1.3.17.tar.gz` + `EBUILD`-записи обеих версий; distfile — в DISTDIR (`/storage/ceph/gentoo/distfiles/`).
- Версионно-зависимых файлов нет (`files/` у пакета отсутствует) — версионный каталог не заводится.
- Новые USE-флаги не вводятся: `profiles/use.local.desc` и `profiles/package.use` не меняются (у пакета нет и metadata.xml — as-is).
- `net-libs/paho-mqtt-cpp` — **вне scope** этого change'а (отдельный саб-агент): его пин `>=net-libs/paho-mqtt-c-1.3.8` удовлетворяется 1.3.17, совместимость не ломается; ABI-совместимость patch-релизов 1.3.x апстримом сохраняется.
- keywords: `~amd64 ~x86` в эбилде; `/etc/portage/package.accept_keywords/net-libs` уже содержит `net-libs/paho-mqtt-c ~amd64` — принимает обе версии.

## Capabilities

### New Capabilities

- `paho-mqtt-c-packaging`: у пакета не было спека; дельта этого change'а фиксирует состояние после bump'а — доступность версии 1.3.17 из оверлея, хранение ebuild 1.3.8 рядом, маппинг `ssl` → `PAHO_WITH_SSL`, состав установки (для инспекции binpkg в build-package).

### Modified Capabilities

(нет)

## Impact

- `net-libs/paho-mqtt-c/paho-mqtt-c-1.3.17.ebuild` (новый), `net-libs/paho-mqtt-c/Manifest` (обновление).
- DISTDIR: `paho-mqtt-c-1.3.17.tar.gz` (~1.3 МБ).
- Спека `paho-mqtt-c-packaging` — дельта в этом change; синхронизация при архивации.
- Проверка валидности — `emerge --buildpkgonly` из рабочего дерева через `PORTDIR_OVERLAY` (прецедент — change `add-observer-ebuild`: установленный клон `/var/db/repos/babylon_5` пакет новой версии ещё не содержит; ручной rsync/копий в клон запрещены — `context` в `openspec/config.yaml`). Сборка лёгкая (C-библиотека, ~минуты) — гейт тяжёлых сборок не применяется.
- Merge/установка на хост — никогда (доктрина no-merge); установка, коммит оверлея и архивация change'а — follow-up'ы пользователя.