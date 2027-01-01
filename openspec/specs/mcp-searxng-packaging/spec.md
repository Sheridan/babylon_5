# mcp-searxng-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакета `app-admin/mcp-searxng` (MCP-сервер приватного веб-поиска через SearXNG) в оверлей-репозитории `babylon_5`: какая версия пакета доступна из оверлея и из каких источников она берётся, каков состав устанавливаемых файлов (скомпилированное приложение + npm-замыкание зависимостей + wrapper), какое рантайм-требование объявлено, какова конфигурационная поверхность (в stdio-режиме — env-переменные MCP-клиента, без юнита и `/etc`-конфига; при USE-флаге `http` — HTTP-транспорт как systemd-сервис с `/etc`-конфигом) и как пакет документирует интеграцию с `net-misc/searxng`. Пакет versioned (`2.16.0`): апстрим публикует теги и релизы в npm registry.

## Requirements

### Requirement: Пакет доступен из оверлея

Оверлей `babylon_5` SHALL предоставлять `app-admin/mcp-searxng-2.16.0` — versioned-эбилд (`SLOT="0"`, `LICENSE="MIT"`, `IUSE="http"`, `KEYWORDS="~amd64 ~arm64"`); `SRC_URI` SHALL включать npm-тарбол приложения из npm registry и tag-тарбол `v2.16.0` с GitHub; обе DIST-записи SHALL присутствовать в Manifest с верными дайджестами.

_Источник версии_: релиз `v2.16.0` (30.12.2026) репозитория `ihor-sokoliuk/mcp-searxng`; npm-пакет `mcp-searxng` с соответствующей версией.

#### Scenario: Установка из оверлея

- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge --pretend app-admin/mcp-searxng`
- **THEN** в транзакции присутствует `app-admin/mcp-searxng-2.16.0` из `babylon_5` и `net-libs/nodejs` из `::gentoo`; разрешение завершается без ошибок

#### Scenario: Контроль Manifest

- **WHEN** Manifest каталога `app-admin/mcp-searxng` обработан Portage
- **THEN** запись EBUILD соответствует эбилду, DIST-записи двух тарболов совпадают с фактическими файлами; расхождений нет

#### Scenario: Правило предыдущей версии

- **WHEN** оверлей обновлён до следующей версии апстрима
- **THEN** каталог содержит эбилды текущего PV и `mcp-searxng-2.16.0.ebuild` (правило «ровно одна предыдущая версия» — context в `openspec/config.yaml`), и pkgcheck finding `RedundantVersion` для 2.16.0 является by-design

### Requirement: Состав устанавливаемых файлов

Пакет SHALL устанавливать: дерево приложения `/usr/lib/mcp-searxng/` (скомпилированный `dist/`, `package.json`, `package-lock.json` и `node_modules/` — runtime-замыкание зависимостей); wrapper `/usr/bin/mcp-searxng` (исполняет приложение системным Node.js); документацию `README.gentoo` и LICENSE в `/usr/share/doc/${PF}/`. Без USE-флага `http` пакет MUST NOT устанавливать systemd-юнит, файлы в `/etc` и заводить сервисного пользователя или группу (сервер — stdio-процесс MCP-клиента, не демон).

#### Scenario: Проверка состава после сборки

- **WHEN** после `emerge --buildpkgonly` (дефолтная сборка, USE `http` выключен) архив binpkg inspected (состав установки сверен с этим требованием)
- **THEN** присутствуют `/usr/lib/mcp-searxng/dist/cli.js`, `package.json`, `package-lock.json`, `node_modules/`, wrapper `/usr/bin/mcp-searxng`, README.gentoo и LICENSE в doc-каталоге; systemd-юнитов и файлов в `/etc` нет; `acct-user`/`acct-group` в зависимостях нет

#### Scenario: Состав при USE=http

- **WHEN** после `emerge --buildpkgonly --use=http` архив binpkg inspected
- **THEN** дополнительно к stdio-составу присутствуют: юнит `/usr/lib/systemd/system/mcp-searxng.service`, конфиг `/etc/mcp-searxng/mcp-searxng.conf` (0600 root:root), каталог `/var/lib/mcp-searxng` (владелец `mcp-searxng:mcp-searxng`); в метаданных зависимостей — пара `acct-user/mcp-searxng` и `acct-group/mcp-searxng`; symlinks авто-включения юнита отсутствуют

### Requirement: Запуск и рантайм-требование

Wrapper `/usr/bin/mcp-searxng` SHALL исполнять `/usr/lib/mcp-searxng/dist/cli.js` интерпретатором `node` из `net-libs/nodejs`; пакет SHALL объявлять `RDEPEND`/`BDEPEND` на `net-libs/nodejs >= 24` (минимальная версия 24 в `::gentoo` при контракте апстрима `engines: node >=22`). Приложение SHALL работать на stdio-транспорте (дефолт апстрима) и требовать env-переменную `SEARXNG_URL` (единственная обязательная); флаги `--version`/`--help` SHALL работать без `SEARXNG_URL`.

#### Scenario: Версия приложения

- **WHEN** пакет установлен и выполнен `mcp-searxng --version`
- **THEN** на вывод выведена версия `2.16.0` без ошибок резолва модулей (замыкание на месте)

#### Scenario: Подключение MCP-клиента

- **GIVEN** `SEARXNG_URL` указан в конфиге MCP-клиента (например, `http://127.0.0.1:8888` — оверлейный `net-misc/searxng`)
- **WHEN** клиент запускает `mcp-searxng` и выполняет MCP-handshake по stdio
- **THEN** сервер отвечает на `initialize` и регистрирует инструменты поиска; процесс завершается с сообщением о требуемой конфигурации при отсутствии `SEARXNG_URL`

### Requirement: Замыкание зависимостей по lockfile апстрима

Runtime-замыкание в `node_modules/` SHALL являться результатом `npm ci --omit=dev` строго по `package-lock.json` тега `v2.16.0` (104 пакета); dev-зависимости MUST NOT попадать в `node_modules/`; целостность каждого пакета замыкания SHALL контролироваться npm по integrity-хеши lockfile (Manifest дайджесты замыкания не покрывает — trade-off strategy B, design D1). Сборка SHALL требовать сети (npm registry) на этапе установки замыкания.

#### Scenario: Состав замыкания в binpkg

- **WHEN** inspected binpkg `app-admin/mcp-searxng-2.16.0`
- **THEN** в `node_modules/` присутствуют ключевые production-зависимости апстрима (`express`, `zod`, `undici`, `@modelcontextprotocol/core`, `@modelcontextprotocol/server`), а dev-зависимости (`typescript`, `tsx`, `eslint`, `supertest`) отсутствуют

#### Scenario: Сборка без сети завершается ошибкой

- **WHEN** сборка пакета выполняется в окружении без доступа к npm registry
- **THEN** сборка завершается с ошибкой на фазе установки замыкания (сеть — явное требование формы сборки; для воспроизводимости вне сети — DISTDIR/DIST-MIRROR с тарболами замыкания вне scope пакета)

### Requirement: Конфигурационная поверхность — env-переменные, интеграция с searxng задокументирована

В stdio-режиме MUST NOT предоставлять файловую конфигурацию (`/etc`) и MUST NOT менять окружение вне MCP-клиента: конфигурация (включая обязательный `SEARXNG_URL`) задаётся env-переменными в конфиге MCP-клиента. В HTTP-сервисе (`http`) — `/etc/mcp-searxng/mcp-searxng.conf` (0600 root:root, CONFIG_PROTECT, `EnvironmentFile` юнита). `README.gentoo` SHALL документировать пример клиентского конфига и пути интеграции с `net-misc/searxng`; конфигурация инстанса — решение деплоя, вне scope оверлея.

#### Scenario: Проверка поверхности конфигурации

- **WHEN** inspected binpkg дефолтной сборки (USE `http` выключен) и `README.gentoo` из него
- **THEN** в binpkg нет `/etc`-файлов пакета; README.gentoo упоминает обязательный `SEARXNG_URL`, пример клиентского конфига, `search.formats` c `json` и `SEARXNG_HTML_FALLBACK=true`, указатель на `CONFIGURATION.md` апстрима

#### Scenario: Конфигурация HTTP-сервиса

- **WHEN** binpkg собран с USE `http` и его `/etc/mcp-searxng/mcp-searxng.conf` inspected
- **THEN** конфиг содержит `SEARXNG_URL`, `MCP_HTTP_PORT` и `MCP_HTTP_HOST=127.0.0.1` (loopback-дефолт), права 0600 root:root, файл под CONFIG_PROTECT; README.gentoo описывает HTTP-режим (включение, конфиг, сетевой доступ через `MCP_HTTP_HARDEN` + `MCP_HTTP_AUTH_TOKEN`)

### Requirement: HTTP-транспорт как сервис (USE=http)

При включённом USE-флаге `http` (дефолт выключен) пакет SHALL предоставлять HTTP-транспорт как сервис: systemd-юнит `mcp-searxng.service` (пользователь `mcp-searxng`, конфиг через `EnvironmentFile`, перезапуск при отказе, без авто-включения), конфиг-заглушку с безопасными дефолтами (loopback-bind, обязательный `SEARXNG_URL`) и компаньонов `acct-user/mcp-searxng` + `acct-group/mcp-searxng` в зависимостях; сеть — только явной правкой конфига (`MCP_HTTP_HARDEN` + `MCP_HTTP_AUTH_TOKEN`).

#### Scenario: Установка сервиса

- **WHEN** `emerge --buildpkgonly` с USE `http` выполнен и результат inspected
- **THEN** присутствуют юнит `mcp-searxng.service` (`User`/`Group=mcp-searxng`, `EnvironmentFile=/etc/mcp-searxng/mcp-searxng.conf`, `Restart=on-failure`) и его конфиг-заглушка с `SEARXNG_URL`, `MCP_HTTP_PORT`, `MCP_HTTP_HOST=127.0.0.1`; юнит не включён автоматически

#### Scenario: Запуск HTTP-сервиса

- **WHEN** сервер запущен из дерева сборки с упакованным конфигом (USE `http`)
- **THEN** сервер слушает loopback-порт из конфига; `/health` отвечает 200 с JSON (`status`, `server`, `version`, `transport`); POST `initialize` на `/mcp` отвечает 200

#### Scenario: Деградация без SEARXNG_URL

- **WHEN** сервер запущен без `SEARXNG_URL` в конфигурации
- **THEN** сервер стартует в деградированном режиме (поведение апстрима v2.16.0): `/health` и `initialize` отвечают, а вызовы поисковых инструментов возвращают ошибку конфигурации («SEARXNG_URL not set»); строгий отказ запуска — только hardening без companion-настроек

#### Scenario: Hardening без companion-настроек

- **WHEN** в конфигурации задан `MCP_HTTP_HARDEN=true` без `MCP_HTTP_AUTH_TOKEN`
- **THEN** сервер отказывается запускаться — открытое API без аутентификации не поднимается

#### Scenario: stdio-режим не затронут

- **WHEN** wrapper `/usr/bin/mcp-searxng` выполнен без `MCP_HTTP_PORT` в окружении (пакет с USE `http`)
- **THEN** сервер работает в STDIO-режиме; stdio-процессы MCP-клиентов и HTTP-сервис сосуществуют

#### Scenario: Документация USE-флага

- **WHEN** `metadata.xml` и `profiles/use.local.desc` пакета inspected
- **THEN** оба содержат описание флага `http` (HTTP-транспорт как сервис, по умолчанию выключен); в `profiles/package.use` записи для `app-admin/mcp-searxng` нет (дефолт portage: флаг выключен)
