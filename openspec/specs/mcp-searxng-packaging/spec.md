# mcp-searxng-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакета `app-admin/mcp-searxng` (MCP-сервер приватного веб-поиска через SearXNG) в оверлей-репозитории `babylon_5`: какая версия пакета доступна из оверлея и из каких источников она берётся, каков состав устанавливаемых файлов (скомпилированное приложение + npm-замыкание зависимостей + wrapper), какое рантайм-требование объявлено, какова конфигурационная поверхность (env-переменные MCP-клиента, без юнита и `/etc`-конфига) и как пакет документирует интеграцию с `net-misc/searxng`. Пакет versioned (`2.16.0`): апстрим публикует теги и релизы в npm registry.

## Requirements

### Requirement: Пакет доступен из оверлея

Оверлей `babylon_5` SHALL предоставлять `app-admin/mcp-searxng-2.16.0` — versioned-эбилд (`SLOT="0"`, `LICENSE="MIT"`, `KEYWORDS="~amd64 ~arm64"`); `SRC_URI` SHALL включать npm-тарбол приложения из npm registry и tag-тарбол `v2.16.0` с GitHub; обе DIST-записи SHALL присутствовать в Manifest с верными дайджестами.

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

Пакет SHALL устанавливать: дерево приложения `/usr/lib/mcp-searxng/` (скомпилированный `dist/`, `package.json`, `package-lock.json` и `node_modules/` — runtime-замыкание зависимостей); wrapper `/usr/bin/mcp-searxng` (исполняет приложение системным Node.js); документацию `README.gentoo` и LICENSE в `/usr/share/doc/${PF}/`. Пакет MUST NOT устанавливать systemd-юнит, файлы в `/etc` и заводить сервисного пользователя или группу (сервер — stdio-процесс MCP-клиента, не демон).

#### Scenario: Проверка состава после сборки

- **WHEN** после `emerge --buildpkgonly` архив binpkg inspected (состав установки сверен с этим требованием)
- **THEN** присутствуют `/usr/lib/mcp-searxng/dist/cli.js`, `package.json`, `package-lock.json`, `node_modules/`, wrapper `/usr/bin/mcp-searxng`, README.gentoo и LICENSE в doc-каталоге; systemd-юнитов и файлов в `/etc` нет; `acct-user`/`acct-group` в зависимостях нет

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

Пакет MUST NOT предоставлять файловую конфигурацию (`/etc`) и MUST NOT менять окружение вне MCP-клиента: конфигурация (включая обязательный `SEARXNG_URL`) задаётся env-переменными в конфиге MCP-клиента. `README.gentoo` SHALL документировать пример клиентского конфига и пути интеграции с `net-misc/searxng`; конфигурация инстанса — решение деплоя, вне scope оверлея.

#### Scenario: Проверка поверхности конфигурации

- **WHEN** inspected binpkg и `README.gentoo` из него
- **THEN** в binpkg нет `/etc`-файлов пакета; README.gentoo упоминает обязательный `SEARXNG_URL`, пример клиентского конфига, `search.formats` c `json` и `SEARXNG_HTML_FALLBACK=true`, указатель на `CONFIGURATION.md` апстрима
