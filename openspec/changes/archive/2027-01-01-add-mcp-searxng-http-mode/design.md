# Design

## Context

Мотивация — в proposal.md (Why). Факты-основания (разведка change'а, 01.01.2027):

- Апстрим `ihor-sokoliuk/mcp-searxng` v2.16.0: HTTP-транспорт включается `MCP_HTTP_PORT` (дефолт транспорта — STDIO); стек (express, rate-limit, `http-server.js`, `oauth-http.js`) — production-зависимости, уже в замыкании пакета (`npm ci --omit=dev`); smoke-проверка (change `add-mcp-searxng-ebuild`, задачи вне спек): `MCP_HTTP_PORT=18080 node dist/cli.js` → сервер на `127.0.0.1:18080`, POST `initialize` на `/mcp` → HTTP 200 (SSE, `mcp-session-id`, rate-limit), `/health` — аутентифицируемый endpoint со своим rate-limit'ом (JSON `status/server/version/transport`).
- Модель аутентификации апстрима (`docs/http-server.md`): (1) loopback-оценка — bind `127.0.0.1` по умолчанию, токен не нужен («keep the service local»); (2) сетевой сервис — `MCP_HTTP_HARDEN=true` + `MCP_HTTP_AUTH_TOKEN` + `MCP_HTTP_ALLOWED_ORIGINS/HOSTS` (+ `MCP_HTTP_TRUST_PROXY` под прокси); (3) OAuth — `MCP_HTTP_AUTH_MODE=oauth` + внешний authorization server (подписанные JWT; логин/регистрация — на провайдере). Hardening без companion-настроек — отказ старта («hardening requires its companion settings»). `MCP_HTTP_HOST`: дефолт `127.0.0.1` (breaking change от v1.2.1, где был `0.0.0.0`).
- Конфигурация апстрима — только env-переменные (`CONFIGURATION.md`; `/etc`-формата у апстрима нет) → маппинг в systemd `EnvironmentFile` (KEY=VALUE) 1:1.
- Прецеденты оверлея:
  - `app-admin/mcp-gentoo` — MCP-демон: юнит (`Type=exec`, `User=root` — ему нужен Portage, `Restart=on-failure`, `RestartSec=5`, `Wants/After=network-online.target`), конфиг `/etc/portage/mcp-gentoo.toml` 0600 (bearer-токен — credential; server fails to start без конфига — safe-failure), генерация токена в `pkg_postinst` (keygen), без авто-включения;
  - `net-misc/searxng` / `app-admin/grafana-image-renderer` — демоны с выделенным пользователем: `User/Group=<pkg>`, юниты без авто-включения, acct-пара оверлея в `RDEPEND`+`BDEPEND` (BDEPEND — `fowners` резолвит пользователя на этапе сборки; инвариант оверлея — change `acct-group-fowners-depend`), `keepdir`+`fowners` home, `insinto /etc/<pkg>` (searxng settings.yml — 0640 root:searxng, CONFIG_PROTECT); bind loopback (`--bind 127.0.0.1:8888` / `server.addr: 127.0.0.1:8001`);
  - USE-флаги: `IUSE` + описания в `metadata.xml` ↔ `profiles/use.local.desc` (searxng gunicorn/uwsgi); оверлейный дефолт — через `profiles/package.use` (searxng gunicorn); strata: флаги без дефолта — finding `RequiredUseDefaults` by-design («выбор за хостом»);
  - acct-шаблоны: `acct-*/strata` (`ACCT_GROUP_ID=-1`; `ACCT_USER_ID=-1`, `ACCT_USER_HOME=/var/lib/<pkg>`, `ACCT_USER_SHELL=/sbin/nologin`, `acct-user_add_deps`);
  - порты, занятые в оверлей-стеке: 8888 (searxng), 8001 (grafana-image-renderer).
- Текущее состояние пакета: `mcp-searxng-2.16.0.ebuild` — stdio-only по спек-требованию «Состав устанавливаемых файлов» (MUST NOT юнит/`/etc`/acct), wrapper `/usr/bin/mcp-searxng` (`exec node .../dist/cli.js "$@"` — env-переменные проходят транзитом, `MCP_HTTP_PORT` из `EnvironmentFile` дойдёт до приложения), бинпkg в PKGDIR (5.55 МБ), VDB пуст (ни на одном хосте не смержен).

## Goals / Non-Goals

**Goals:**

- HTTP-режим как сервис оверлея: opt-in USE-флаг `http`, юнит без авто-включения, выделенный пользователь, env-конфиг 1:1 с поверхностью апстрима.
- Безопасные дефолты: loopback-only bind, токен не требуется для локальной модели; сетевой доступ — только через hardening+bearer с safe-failure апстрима.
- Сохранение stdio-режима и дефолтной сборки: образ при выключенном `http` эквивалентен текущему binpkg.

**Non-Goals:**

- OAuth-режим как сервис (внешний IdP — решение деплоя; только documentation-ссылка в README.gentoo).
- Reverse-proxy/TLS-конфигурация (guidance в README.gentoo; прецедент searxng — nginx-конфиг вне оверлея).
- Docker-форма, авто-включение юнита, публичный bind по умолчанию.
- Изменение wrapper'а/`/usr/lib`-раскладки (stdio и HTTP — один и тот же артефакт).
- Bump версии апстрима (пайплайн update-package).

## Decisions

### D1. Форма: `IUSE="http"` на существующем эбилде, дефолт выключен

Opt-in USE-флаг на `mcp-searxng-2.16.0`; оверлейного дефолта в `profiles/package.use` нет (portage: флаг без `+` — выключен). stdio остаётся основным режимом спек-спеки; демон — явное решение оператора.

Альтернативы:
- **Юнит всегда** — отклонено: неожиданный слушатель и пользователь у всех, кому нужен только stdio; ломает MUST NOT-требование действующего спек без USE-развилки.
- **Отдельный пакет** (`mcp-searxng-http`?) — отклонено: апстрим поставляет один артефакт, режимы — env-переменные одного бинарника (split-семейство strata — для РАЗНЫХ артефактов апстрима); дублирование замыкания (41 МБ node_modules) недопустимо.

Finding `RequiredUseDefaults` (если pkgcheck его выдаст флагу без дефолта) — by-design, по прецеденту strata, в отчёт как есть.

### D2. Сервисный пользователь: выделенная acct-пара `mcp-searxng`

`acct-user/mcp-searxng` + `acct-group/mcp-searxng` (шаблон `acct-*/strata`: nologin, `ACCT_USER_HOME=/var/lib/mcp-searxng`, динамические id); `keepdir` + `fowners mcp-searxng:mcp-searxng`; в `RDEPEND` и `BDEPEND` под `http?` (BDEPEND — fowners-инвариант оверлея, прецедент searxng).

Альтернатива: `User=root` (прецедент mcp-gentoo) — отклонено: mcp-gentoo требует root по природе (Portage, fs-инструменты); mcp-searxng-HTTP — обычный сетевой сервис без привилегированных нужд → least privilege + конвенция демонов оверлея (searxng, grafana, strata, maya, basalt — все с acct-парой).

### D3. Конфигурационная поверхность: `/etc/mcp-searxng/mcp-searxng.conf`, 0600 root:root, CONFIG_PROTECT

systemd `EnvironmentFile` (KEY=VALUE — 1:1 с env-поверхностью апстрима). Дефолты заглушки:
- `SEARXNG_URL=http://127.0.0.1:8888` — loopback оверлейного `net-misc/searxng` (работает «из коробки» с инстансом оверлея; без `SEARXNG_URL` сервер стартует в деградированном режиме — вызовы поисковых инструментов возвращают «Configuration Issues: SEARXNG_URL not set» (в stdio-TTY-ветке есть и startup-диагностика) — поведение апстрима v2.16.0, проверено рантайм-смоком);
- `MCP_HTTP_PORT=8800` — свободный порт (8888 — searxng, 8001 — grafana-image-renderer);
- `MCP_HTTP_HOST=127.0.0.1` — явный loopback (дефолт апстрима тот же; явность документирует намерение и страхует от изменений апстрима);
- закомментированный hardening-блок: `MCP_HTTP_HARDEN`, `MCP_HTTP_AUTH_TOKEN`, `MCP_HTTP_ALLOWED_ORIGINS`, `MCP_HTTP_ALLOWED_HOSTS`, `MCP_HTTP_TRUST_PROXY` + guidance `openssl rand -hex 32`.

Права: 0600 root:root — конфиг читает только systemd (от root, до drop privileges); токен — credential (прецедент mcp-gentoo 0600); CONFIG_PROTECT — правки администратора переживают апгрейды (прецедент searxng settings.yml; тот же принцип «конфиг — файл пакета под protect»).

Альтернативы: 0640 root:mcp-searxng (прецедент searxng settings — там файл читает приложение от searxng; здесь не нужно); `/etc/mcp-searxng/` env-стиль без Extensions — отклонено (формат `EnvironmentFile` — единственный штатный для env-конфига в systemd).

### D4. Аутентификация: loopback-дефолт без токена; сетевой доступ — hardening + bearer; OAuth — только документирование

Дефолт-конфиг (loopback, без токена) — локальная модель апстрима («keep the service local»; MCP-клиенты оператора на том же хосте). Сетевой доступ — явная правка конфига: `MCP_HTTP_HOST=0.0.0.0` (или конкретный IP) + `MCP_HTTP_HARDEN=true` + `MCP_HTTP_AUTH_TOKEN=$(openssl rand -hex 32)` + origins/hosts; safe-failure апстрима: hardening без companion-настроек — отказ старта (юнит не поднимется — «missing configuration can never degrade into an open API», принцип mcp-gentoo).

OAuth (`MCP_HTTP_AUTH_MODE=oauth`) — не пакуется: требует внешнего authorization server (решение деплоя; прецедент: searxng не тянет valkey-сервер); README.gentoo — ссылка на `docs/http-server.md`/`CONFIGURATION.md` апстрима.

Альтернатива: авто-генерация токена в `pkg_postinst` (прецедент mcp-gentoo keygen) — отклонено: токен нужен только для сетевого доступа; для loopback-дефолта он не требуется апстримом, а авто-включение hardening поменяло бы модель аутентификации дефолта. Генерация — по команде оператора в guidance.

### D5. Юнит: `files/mcp-searxng.service` — конвенция демонов оверлея

`User/Group=mcp-searxng`; `ExecStart=/usr/bin/mcp-searxng` (wrapper; порт/host — из `EnvironmentFile`); `EnvironmentFile=/etc/mcp-searxng/mcp-searxng.conf` — строгий (без `-` префикса: отсутствие конфига = видимый отказ юнита, а не тихий старт без `SEARXNG_URL`); `Restart=on-failure`, `RestartSec=5`; `Wants/After=network-online.target` (сервер делает outbound-запросы к инстансу и может биннить не-loopback по выбору администратора — прецеденты searxng/grafana/mcp-gentoo); `WantedBy=multi-user.target`; `systemd_dounit` (без авто-включения — конвенция оверлея); комментарии в юните — английские (конвенция D9 предыдущего change'а).

### D6. Без bump'а PV: правка 2.16.0 на месте

Пакет добавлен сегодня (change `add-mcp-searxng-ebuild`, заархивирован), VDB пуст — ни на одном хосте не смержен; дефолтная сборка (`http` выключен) не добавляет в образ ничего (юнит/конфиг/acct-зависимости — под `http?`) → binpkg в PKGDIR остаётся валидным представителем stdio-состава 2.16.0. Правило «ровно одна предыдущая версия» (context) регулирует PV-бампы и здесь не срабатывает. Прецедент правки на месте: ресинхронизация AUX `mcp-gentoo-0.8.0` (контент 0.8.0 менялся без нового PV).

### D7. Документация и метаданные

`files/README.gentoo` — раздел «HTTP mode (USE=http)»: включение (`emerge --ask app-admin/mcp-searxng http` → `systemctl enable --now mcp-searxng`), путь конфига, loopback-дефолт + URL клиента `http://127.0.0.1:8800/mcp` и `/health`, сетевой доступ (hardening+bearer+origins/hosts, guidance токена), OAuth — ссылка на апстрим, интеграция с `net-misc/searxng` (общий для обоих режимов раздел уже есть). `metadata.xml`: `<use><flag name="http">`; `profiles/use.local.desc`: согласованное описание (конвенция add-package §6); `README.md`: уточнение строки пакета (stdio или HTTP-сервис) + `mcp-searxng` в строку acct-user/acct-group.

### D8. Компаньоны: acct-пара как отдельные пакеты оверлея

`acct-group/mcp-searxng` + `acct-user/mcp-searxng` — по конвенции «пары создаются вместе» (прецеденты strata/maya/searxng/grafana); `KEYWORDS="~amd64"` (конвенция acct-пакетов оверлея); описания в `DESCRIPTION`; **без `metadata.xml`** (конвенция acct-пакетов оверлея: у `acct-*/{strata,searxng,grafana-image-renderer}` только `Manifest` + ebuild — у оверлейных acct-пакетов нет апстрим-репозитория для remote-id); `Manifest` перегенерировать.

## Risks / Trade-offs

- **Еженедельные релизы апстрима** → bump'и (update-package) должны сохранять http-поверхность: юнит/конфиг — файлы оверлея (от апстрима не зависят), контракт — env-переменные `CONFIGURATION.md` (переименование/удаление `MCP_HTTP_*` сломает конфиг — ловится дельта-докой bump'а).
- **Токен в открытом виде** в 0600 root-конфиге — стандартный класс для этой формы (mcp-gentoo); доступ только root; в README.gentoo — предупреждение о правах.
- **Порт 8800** — chosen-дефолт может конфликтовать с чужим сервисом на хосте → правится в конфиге (документировано); CONFIG_PROTECT сохраняет.
- **`RequiredUseDefaults` у pkgcheck** (флаг `http` без оверлейного дефолта) — by-design (прецедент strata), в отчёт как есть.
- **Два режима в одном пакете** — когнитивная нагрузка (stdio-клиент и сервис одновременно); митигация: README.gentoo явно разделяет режимы, `MCP_HTTP_PORT` в окружении stdio-клиента не задаётся (предупреждение апстрима учтено в README).
- **Smoke сетевого hardening-режима** (401/403 без токена и т.п.) — в задачи проверки включён safe-failure-сценарий (hardening без companion-настроек → отказ старта); полный набор сетевых проверок апстрима (OAuth, origins) — вне scope (Non-Goals).