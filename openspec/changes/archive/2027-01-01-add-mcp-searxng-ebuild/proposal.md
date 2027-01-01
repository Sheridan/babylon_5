# Proposal

## Why

[mcp-searxng](https://github.com/ihor-sokoliuk/mcp-searxng) (MIT) — MCP-сервер приватного веб-поиска через SearXNG: даёт любому MCP-клиенту (Claude, Cursor и т.п.) инструменты поиска (`web_search`), чтения URL, подсказок и сведений об инстансе; подключается к уже работающему SearXNG-инстансу по `SEARXNG_URL` (единственная обязательная env-переменная). Естественное дополнение уже имеющегося в оверлее `net-misc/searxng` (приватный поисковый бэкенд, loopback `127.0.0.1:8888`): AI-стек оверлея получает приватный поиск без утечки запросов в публичные API. Пакета нет ни в `::gentoo`, ни в оверлее; bundled-эбилдов у апстрима нет (0 совпадений `*.ebuild` в дереве `main`) → ветка WRITE. Апстрим активно развивается: еженедельные релизы, latest `v2.16.0` (30.12.2026).

## What Changes

- Новый пакет `app-admin/mcp-searxng-2.16.0` — versioned-эбилд (у апстрима есть теги и релизы — в отличие от live-form'ы searxng/mcp-gentoo/observer; категория `app-admin` по прецеденту `app-admin/mcp-gentoo`). Первый Node.js-пакет оверлея; стратегия упаковки выбрана на разведке (design D1–D2): npm-тарбол приложения не самодостаточен (только скомпилированный `dist/`; runtime-замыкание — 104 пакета / 41MB по lockfile), а в `::gentoo` нет ни `dev-nodejs/*`-пакетов (каталог пуст), ни npm-eclass. Стратегия B (решение оператора): `SRC_URI` = npm-тарбол приложения (тарбола `dist/`, дайджест в Manifest) + tag-тарбол GitHub (`package-lock.json`); `npm ci --omit=dev --ignore-scripts` на этапе сборки (cache в `${T}`), целостность замыкания — integrity-хеши lockfile самого апстрима (как в release-стадии Dockerfile апстрима).
  - Раскладка: `/usr/lib/mcp-searxng/{dist,package.json,package-lock.json,node_modules}`; wrapper `/usr/bin/mcp-searxng` → `exec node .../dist/cli.js` (node резолвит `node_modules` upward от каталога скрипта — проверено probe'ом: `node dist/cli.js --version` → `2.16.0`).
  - Без systemd-юнита и acct-пары: сервер — stdio-транспорт для MCP-клиентов (HTTP-транспорт — out of scope); конфигурация только env-переменными (`SEARXNG_URL`), `/etc`-поверхности нет.
  - `RDEPEND`/`BDEPEND` на `net-libs/nodejs` (`>=24`: апстрим требует `engines: node >=22`, в `::gentoo` доступны 24/26, 22 нет), `KEYWORDS="~amd64 ~arm64"` (конвенция оверлея), `RESTRICT="test"` (e2e-набор апстрима требует живой SearXNG), `LICENSE="MIT"`.
  - `files/README.gentoo` (через `dodoc`, на английском по прецеденту): пример конфиг-записи MCP-клиента (`SEARXNG_URL=http://127.0.0.1:8888`), guidance интеграции с `net-misc/searxng` (`search.formats` c `json` для полного JSON-пути либо `SEARXNG_HTML_FALLBACK=true` для html-only инстанса — оба пути задокументированы апстримом), указатели на `CONFIGURATION.md` апстрима.
- `README.md`: строка `app-admin/mcp-searxng` в таблицу состава (правило context).

## Capabilities

### New Capabilities

- `mcp-searxng-packaging`: наблюдаемое поведение пакета `app-admin/mcp-searxng` в оверлей-репозитории `babylon_5` — доступность из оверлея (versioned-эбилд, SRC_URI из npm registry и GitHub-тега), состав устанавливаемых файлов (`dist` + npm-замыкание + wrapper), рантайм-требование (Node.js), конфигурационная поверхность (только env-переменные, без юнита/демона и `/etc`-конфига), контракт замыкания зависимостей (npm-установка по lockfile апстрима на этапе сборки) и guidance интеграции с `net-misc/searxng`. Имя по конвенции существующих `*-packaging` спецификаций; не сливается с `mcp-packaging` — та описывает Python-семейство `dev-python/mcp`/`mcp-types` и `app-admin/mcp-gentoo` (иной рантайм, иное происхождение эбилдов).

### Modified Capabilities

(нет — правка `README.md` не затрагивает требования существующих спецификаций; деплой и конфигурация searxng-инстанса — отдельный проект вне scope этого change'а, решение оператора)

## Impact

- Новые файлы: `app-admin/mcp-searxng/{mcp-searxng-2.16.0.ebuild,metadata.xml,Manifest,files/README.gentoo}`; правки: `README.md`.
- Дистфайлы: 2 (npm-тарбол `mcp-searxng-2.16.0.tgz` ~100KB + tag-тарбол `v2.16.0` ~482KB); runtime-замыкание (104 пакета, ~7MB по сети) скачивается на этапе сборки и в Manifest не попадает — целостность по lockfile-integrity (design D1, риски).
- Ресурсы: сборка требует сети (`npm ci` внутри portage-sandbox); binpkg ~40MB unpacked (node_modules — цена npm-модели апстрима); рантайм — один node-процесс на MCP-клиент, демонов нет.
- Версионные риски: еженедельные релизы апстрима → частые bump'и (пайплайн update-package; правило «ровно одна предыдущая версия» будет активно действовать).
- Риск сборки: доступность npm registry на этапе сборки; если registry когда-нибудь удалит версию пакета, старый ebuild сломается (иммутабельность npm-версий — стандартное допущение, как у DIST-зеркал).
- Существующие пакеты оверлея не затронуты; установленный клон `/var/db/repos/babylon_5` не модифицируется (доктрина context). `profiles/` не правится: USE-флагов нет; `app-admin` в `profiles/categories` отсутствует предсуществующе (зафиксировано в change'е add-searxng как вне scope — каталог в дереве есть, пакетаю ничего не добавляется).
- Out of scope: деплой и конфигурация searxng (`search.formats: json` — другой проект оператора); HTTP-транспорт как сервис (express + OAuth у апстрима есть — не пакуется); bundling зависимостей апстримом (`bundleDependencies` — при желании отдельный issue); dev-зависимости и тест-набор апстрима; live-форма `9999` (у апстрима стабильные теги — versioned-форма уместнее).
