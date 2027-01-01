# Design

## Context

Мотивация — в proposal.md (Why). Факты-основания (разведка change'а, 01.01.2027; материал probe'ов в `/tmp/opencode/mcp-searxng-probe`):

- Апстрим `ihor-sokoliuk/mcp-searxng`: TypeScript/Node.js, MIT, versioned-релизы в GitHub + npm registry (latest `v2.16.0`, 30.12.2026; еженедельный ритм). Bundled-эбилдов нет (0 `*.ebuild` в дереве `main`), в `::gentoo` пакета нет → ветка WRITE.
- npm-тарбол (`files: ["dist"]` в package.json): только скомпилированный `dist/` (69 файлов, ~100KB), без `node_modules` и без `package-lock.json`. Runtime-зависимости объявлены в `dependencies` (15 прямых, включая `@types/cors`/`@types/express` — типы в production-зависимостях; harmless).
- Замыкание production-зависимостей по lockfile `v2.16.0` (замер `npm ci --omit=dev --ignore-scripts`): **104 пакета, 41MB unpacked, ~7MB по сети**; крупнейшие — `@modelcontextprotocol/*` (11MB, включая transitive hono/@opentelemetry), `zod` (8.1MB), `node-html-parser`, `unpdf`, `undici`.
- `::gentoo`: каталог `dev-nodejs` пуст (0 пакетов), npm-eclass отсутствует — путь «упаковать каждую зависимость как dev-nodejs/*» мёртв. `net-libs/nodejs`: 24.22.3/24.24.0/26.13.1/26.15.0 (версии 22 нет).
- Release-стадия Dockerfile апстрима — эталон рантайм-сборки: `COPY dist + package.json + package-lock.json` → `npm ci --ignore-scripts --omit=dev` → `node dist/cli.js`.
- Probe-проверка раскладки: `dist/ + node_modules/ + package.json` в одном каталоге → `node dist/cli.js --version` выводит `2.16.0`, `--help` работает без `SEARXNG_URL`; `--help` подтверждает: STDIO — дефолтный транспорт, `SEARXNG_URL` — единственная обязательная env-переменная.
- Интеграция с SearXNG: JSON-путь требует `search.formats` c `json` (иначе 403); альтернатива — `SEARXNG_HTML_FALLBACK=true` (повторный запрос без `format=json`, разбор HTML — `src/search.ts:113`, `CONFIGURATION.md`, ошибка апстрима: «Enable - json … or set SEARXNG_HTML_FALLBACK=true»). Конфиг инстанса — решение деплоя (другой проект оператора; `/etc/searxng/settings.yml` оверлейного пакета под CONFIG_PROTECT).
- Конвенции оверлея: `app-admin/mcp-gentoo` — прецедент MCP-сервера в `app-admin` (versioned 0.8.0 + live 9999, `KEYWORDS="~amd64 ~arm64"`, `RESTRICT="test"` с обосновывающим комментарием, английские комментарии в эбилде); README.gentoo — на английском (прецедент add-searxng); `profiles/categories` без `app-admin` — предсуществующая несогласованность (вне scope, зафиксирована в add-searxng).

## Goals / Non-Goals

**Goals:**

- Versioned-эбилд `app-admin/mcp-searxng-2.16.0`, дающий полный binpkg (приложение + замыкание + wrapper), устанавливаемый без сети (но-merge доктрина: установка только из binpkg).
- Контракт замыкания: строго lockfile апстрима, dev-зависимости не пакуются.
- Документированная клиентская интеграция (пример MCP-конфига, оба пути совместимости с searxng).

**Non-Goals:**

- HTTP-транспорт как сервис (express + OAuth у апстрима есть — режим демона не пакуется; stdio — единственный).
- Герметичный вендоринг замыкания в DIST (strategy A — отклонена, D1).
- Packaging dev-зависимостей и тест-набора апстрима.
- Правки `net-misc/searxng` (включая settings-стаб `formats`) — конфигурация инстанса относится к деплою (другой проект, решение оператора).
- Live-форма `9999` (у апстрима стабильные теги — versioned-форма уместнее).

## Decisions

### D1. Стратегия B: npm ci по lockfile на этапе сборки (решение оператора)

Замыкание (104 пакета) устанавливается `npm ci --omit=dev` из `package-lock.json` апстрима на этапе сборки; в Manifest идут дайджесты только двух DIST (приложение + tag-тарбол).

Альтернативы:

- **A — герметичный вендоринг**: 105 DIST-тарболов в SRC_URI + скрипт-генератор замыкания по lockfile. Отклонено: цена сопровождения на каждый еженедельный bump (пересборка списка из 105 строк + скачивание новых DIST) не оправдана — целостность замыкания и так обеспечивается npm по integrity-хеши lockfile (sha512 на каждый пакет), а воспроизводимость lockfile'а эквивалентна.
- **C — дождаться bundling'а апстрима** (`bundleDependencies` / self-contained dist): отклонено как блокер — изменение модели публикации апстрима не в нашей плоскости контроля; может стать параллельным issue (Open Questions).

Trade-off принятым: сеть на этапе сборки (~7MB), отсутствие Manifest-дайджестов для замыкания. Оба зафиксированы в спеке (`Замыкание зависимостей по lockfile апстрима`).

### D2. SRC_URI: npm-тарбол + tag-тарбол GitHub

- npm-тарбол (`https://registry.npmjs.org/mcp-searxng/-/mcp-searxng-${PV}.tgz`) — артефакт приложения: `dist/`, собранный апстримом (SLSA-провенанс, npm audit-гигиена в CI). Сборка из исходников tag-тарбола отклонена: `tsc` требует dev-зависимости (typescript 6, tsx и пр. — замыкание заметно больше), а `dist/` апстрима уже готов и подписан.
- tag-тарбол (`archive/refs/tags/v${PV}.tar.gz`) — единственный источник `package-lock.json` (npm-тарбол его не содержит). `npm install` без lockfile отклонён: semver-диапазоны (`^`-спеки) дают недетерминированное замыкание.

Оба DIST дайджестятся Manifest'ом; при bump'е lockfile меняется вместе с тегом — едина точка обновления.

### D3. Раскладка установки: /usr/lib/mcp-searxng + wrapper

`/usr/lib/mcp-searxng/{dist,package.json,package-lock.json,node_modules}` (конвенция app-private дерева в `/usr/lib`), wrapper `/usr/bin/mcp-searxng`: `exec node /usr/lib/mcp-searxng/dist/cli.js "$@"`.

Модульный резолв: node ESM разрешает bare-спецификаторы обходом `node_modules` вверх от каталога скрипта — `/usr/lib/mcp-searxng/node_modules` находится автоматически (probe подтвердил). Отклонены: `NODE_PATH` (в ESM игнорируется), симлинк-ферма `node_modules/*` в системные каталоги (хрупко, рассинхрон с lockfile), `/opt` (не конвенция Gentoo). `package-lock.json` устанавливается — provenance/audit-ценность.

### D4. Фазы сборки: npm ci в src_compile, раскладка в src_install

`src_unpack` разбирает оба тарбола; `src_compile` — `npm ci --omit=dev --ignore-scripts` с `npm_config_cache="${T}/npm-cache"` (cache в ${T}: sandbox portage не должен писать в `~/.npm`; `--ignore-scripts` — по release-стадии Dockerfile апстрима, supply-chain: postinstall-скрипты не исполняются); `src_install` — укладка `dist`/`package.json`/`package-lock.json`/`node_modules` в `/usr/lib/mcp-searxng`, wrapper, docs. Тестовая фаза отключена (D7).

### D5. RDEPEND/BDEPEND: >=net-libs/nodejs-24

Контракт апстрима `engines: node >=22`; в `::gentoo` нет 22 (минимум 24) → пин `>=net-libs/nodejs-24` в RDEPEND и BDEPEND (node нужен и на сборке — npm ci, — и на рантайме). Бэкенд-варианты nodejs не трогаем (дефолтный).

### D6. Без юнита, acct-пары и /etc-конфига

Сервер — stdio-процесс, живущий при MCP-клиенте (по одному на клиента); фоновых сущностей нет. Конфигурация — env-переменные в конфиге клиента (`SEARXNG_URL` обязательна). Это отличает пакет от `mcp-gentoo` (демон с юнитом и auth-конфигом) при той же категории: категория выбрана по природе (MCP-сервер для администрирования/инструментов), не по форме запуска. HTTP-транспорт как демон — вне scope (Non-Goals).

### D7. RESTRICT="test"

Тест-набор апстрима: unit-тесты через `tsx`/`c8` (dev-зависимости, не пакуемые) и e2e против живого SearXNG (в sandbox невозможны). Прецедент формы: `mcp-gentoo` (`RESTRICT="test"` с комментар-обоснованием в эбилде — добавляем аналогичный: e2e требует живой инстанс, unit — devDeps).

### D8. Интеграция с searxng — только документация

README.gentoo фиксирует оба пути (по документации апстрима): полный JSON-путь — `search.formats` c `json` в настройках инстанса (решение деплоя; пакет searxng не правится — settings-стаб под CONFIG_PROTECT, деплой-конфиг инстанса вне scope оверлея, решение оператора); html-only инстанс — `SEARXNG_HTML_FALLBACK=true` в env клиента. Пример клиентского конфига — с `SEARXNG_URL=http://127.0.0.1:8888` (loopback оверлейного searxng).

### D9. Конвенции первого Node.js-пакета

Английские комментарии в эбилде и README.gentoo (единый стиль оверлея); `KEYWORDS="~amd64 ~arm64"` (конвенция versioned-пакетов оверлея, прецедент mcp-gentoo-0.8.0); `metadata.xml` с `<remote-id type="github">ihor-sokoliuk/mcp-searxng</remote-id>` и maintainer'ом по конвенции; `profiles/` не правится (USE-флагов нет; `app-admin` в `profiles/categories` отсутствует предсуществующе — вне scope).

## Risks / Trade-offs

- **Сеть на этапе сборки** (npm registry, ~7MB на каждую сборку; npm-cache не кэшируется portage'ем) → два DIST кэшируются в DISTDIR штатно; повторные сборки без сети невозможны — принято (D1); при необходимости future: DIST-MIRROR с тарболами замыкания (spec-сценарий помечает это вне scope пакета).
- **Нет Manifest-дайджестов замыкания** → integrity-хеши lockfile npm (sha512 на пакет) + апстрим с SLSA-провенанс npm-артефакта; риск сжат до состояния «доверие апстриму» — принято осознанно (D1).
- **Иммутабельность npm-версий**: удаление/ypank версии registry сломает старые ebuild'ы → стандартное допущение всех DIST-пайплайнов (как и у DIST-зеркал); митигация — bump'и при выходных.
- **Еженедельные релизы** → частые bump'и (правило «одна предыдущая версия» активно действует; пайплайн update-package) → lockfile-диффа на bump достаточно (единственная точка изменения замыкания).
- **binpkg ~40MB unpacked** (node_modules) → приемлемо (сравнимо с nodejs-рантаймом); цена npm-модели апстрима, не наш выбор.
- **@types/* в production-зависимостях апстрима** (`@types/cors`, `@types/express`) → входят в замыкание как есть; harmless (типы не исполняются), не фильтруем (фильтр сузил бы lockfile-контракт).

## Open Questions

- Заводить ли апстриму issue про `bundleDependencies`/self-contained dist (сделало бы форму A-лайт возможной в будущем)? Не блокирует: на спек, подход и tasks не влияет.
