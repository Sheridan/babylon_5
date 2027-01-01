# Proposal

## Why

Пакет `app-admin/mcp-searxng` (добавлен change'ом `add-mcp-searxng-ebuild`, версия 2.16.0) паковался как stdio-сервер — один процесс на MCP-клиент; HTTP-транспорт как сервис был явным Non-Goal дизайна (D6 того change'а). Меж тем апстрим полностью поддерживает HTTP-режим (express-стек уже входит в production-замыкание пакета; smoke-проверка в рамках change'а: `MCP_HTTP_PORT` → сервер на loopback отвечает на MCP `initialize` по HTTP 200 OK), и оператор решил добавить сетевой режим: единственный разделяемый HTTP-сервис для клиентов вместо порождения процесса каждым клиентом. Не хватает только сервисной формы: systemd-юнита, конфигурационной поверхности и сервисного пользователя.

## What Changes

- `app-admin/mcp-searxng-2.16.0` (правка на месте, **без bump'а PV** — пакет добавлен сегодня, ни на одном хосте не смержен (VDB пуст), а дефолтная сборка (`http` выключен) даёт образ, побайтово эквивалентный текущему binpkg в PKGDIR; правило «одна предыдущая версия» про PV и не срабатывает):
  - новый USE-флаг `http` — **по умолчанию выключен** (opt-in демон; stdio остаётся основным документированным режимом; оверлейного дефолта в `profiles/package.use` нет — семантика portage: флаг без `+` выключен);
  - при `http`: systemd-юнит `mcp-searxng.service` (`User/Group=mcp-searxng`, `EnvironmentFile=/etc/mcp-searxng/mcp-searxng.conf`, `ExecStart=/usr/bin/mcp-searxng`, `Restart=on-failure`, порядок после `network-online.target`, **без авто-включения** — конвенция оверлея);
  - при `http`: конфиг-заглушка `/etc/mcp-searxng/mcp-searxng.conf` (0600 root:root, CONFIG_PROTECT) — env-формат KEY=VALUE (конфигурация апстрима только env-переменными → маппинг 1:1 в systemd `EnvironmentFile`): дефолты `SEARXNG_URL=http://127.0.0.1:8888` (loopback оверлейного `net-misc/searxng`), `MCP_HTTP_PORT=8800` (8888 занят searxng, 8001 — grafana-image-renderer), `MCP_HTTP_HOST=127.0.0.1` (явный loopback — конвенция оверлея; у апстрима дефолт тоже loopback), закомментированный блок hardening (`MCP_HTTP_HARDEN` + `MCP_HTTP_AUTH_TOKEN` + `MCP_HTTP_ALLOWED_ORIGINS/HOSTS` + `MCP_HTTP_TRUST_PROXY`) с guidance `openssl rand -hex 32`;
  - при `http`: компаньоны `acct-user/mcp-searxng` + `acct-group/mcp-searxng` (новые пакеты оверлея, шаблон `acct-*/strata`: nologin, home `/var/lib/mcp-searxng`, динамические id) — конвенция демонов оверлея (searxng, grafana-image-renderer); `RDEPEND`/`BDEPEND` под `http?` (BDEPEND — `fowners` резолвит пользователя на сборке, прецедент searxng); `keepdir` + `fowners` home-каталога;
  - `pkg_postinst`: elog (путь конфига, `systemctl enable --now`, loopback-дефолт, guidance hardening для сетевого доступа);
  - `files/README.gentoo`: раздел HTTP-режима (включение, конфиг, loopback-дефолт, сетевой доступ через hardening+bearer, OAuth — только документирование со ссылкой на апстрим, URL клиента `http://127.0.0.1:8800/mcp`, `/health`);
  - `metadata.xml`: `<use><flag name="http">`; `profiles/use.local.desc`: описание флага (конвенция согласованности); `README.md`: строка пакета уточняется, строка acct-user/acct-group дополняется `mcp-searxng`;
  - stdio-режим не затрагивает: wrapper и `/usr/lib/mcp-searxng` не меняются, оба режима сосуществуют (разные процессы; stdio-клиент запускает wrapper сам, сервис — юнит со своим `EnvironmentFile`).
- Аутентификация: loopback-дефолт без токена (модель апстрима: «local HTTP evaluation on loopback — keep the service local»); для сетевого доступа — hardening + статический bearer-токен (safe-failure апстрима: hardening без companion-настроек — отказ старта); **OAuth-режим (`MCP_HTTP_AUTH_MODE=oauth`) не пакуется** — требует внешнего IdP (решение деплоя; прецедент: searxng не тянет valkey-сервер), только документирование.

## Capabilities

### New Capabilities

(нет — новое поведение относится к существующей capability `mcp-searxng-packaging`)

### Modified Capabilities

- `mcp-searxng-packaging`: требования «Пакет доступен из оверлея» (IUSE="http", согласованность metadata.xml ↔ use.local.desc), «Состав устанавливаемых файлов» (условный состав при `http`: юнит, `/etc`-конфиг, acct-зависимости, home-каталог; MUST NOT сохраняется для `http` выключенного), «Конфигурационная поверхность» (HTTP-режим добавляет `/etc`-конфиг сервиса; stdio-поверхность не меняется) + новое требование «HTTP-транспорт как сервис (USE=http)» (юнит без авто-включения, дефолты конфига, loopback-дефолт, hardening-guidance, деградация без `SEARXNG_URL` и строгий отказ hardening без companion-настроек).

## Impact

- Новые файлы: `acct-user/mcp-searxng/{ebuild,metadata.xml,Manifest}`, `acct-group/mcp-searxng/{ebuild,metadata.xml,Manifest}`; правки: `app-admin/mcp-searxng/{mcp-searxng-2.16.0.ebuild,metadata.xml,Manifest}`, `app-admin/mcp-searxng/files/{mcp-searxng.service,mcp-searxng.conf,README.gentoo}`, `profiles/use.local.desc`, `README.md`.
- Зависимости: только внутренние компаньоны оверлея (acct-пара под `http?`); внешних зависимостей нет — express-стек уже в замыкании; бэкенд-варианты nodejs не трогаются.
- Безопасность: дефолт — только loopback, без токена (локальная модель апстрима); токен — credential в 0600 root-конфиге (прецедент mcp-gentoo); авто-включения юнита нет; публичный bind — только явной правкой конфига + hardening (иначе отказ старта).
- Версионные риски: еженедельные релизы апстрима → bump'и должны сохранять http-поверхность (юнит/конфиг — файлы оверлея, от апстрима не зависят; контракт env-переменных — `CONFIGURATION.md` апстрима; пайплайн update-package).
- pkgcheck: для флага `http` без оверлейного дефолта возможен finding `RequiredUseDefaults` — by-design (прецедент strata: «дефолты USE оверлей не выставляет — выбор за хостом»), в отчёт как есть.
- Существующие пакеты не затронуты; установленный клон `/var/db/repos/babylon_5` не модифицируется (доктрина context); `profiles/categories` не правится (все три категории существуют).
- Out of scope: OAuth-режим как сервис (внешний IdP — решение деплоя); reverse-proxy/TLS-конфигурация (только guidance в README.gentoo, прецедент searxng); Docker-форма; bump версии апстрима (пайплайн update-package).