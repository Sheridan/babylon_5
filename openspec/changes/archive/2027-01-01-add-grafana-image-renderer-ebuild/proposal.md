# Proposal

## Why

[grafana-image-renderer](https://github.com/grafana/grafana-image-renderer) (v5.12.15, Apache-2.0) — standalone-сервис рендеринга панелей и дашбордов Grafana в PNG/PDF через headless Chromium; нужен grafana для скриншотов алертов (`[rendering] server_url` → `imageURL` в webhook-payload). Пакета нет ни в `::gentoo` (там только `www-apps/grafana-bin` — основное приложение Grafana, и acct-пакеты для него), ни в оверлее, ни в guru; апстрим поставляет только бинарники/Docker (старый Node-плагин 4.x деприкейчен апстримом — «only support the latest version of the service»). Потребитель — роль standalone-сервиса на хосте gate (repo home-it, change `grafana-image-renderer`: нативный systemd-сервис на loopback, без контейнеров; конфиг рендерит downstream-роль). Пакет в оверлее ставит сервис под portage-учёт с юнитом и конфигурационной заглушкой.

## What Changes

- Новый пакет `app-admin/grafana-image-renderer-5.12.15` (релиз v5.12.15, 2026-12-14):
  - `app-admin/grafana-image-renderer/grafana-image-renderer-5.12.15.ebuild` — установка готового бинарника из release-assets апстрима (`grafana-image-renderer-linux-amd64`, sha256 `da32040d92e4d3df074d1765ec48c721d3701f02477660eaecb1adf28f3f9e97`, статически слинкованный ELF, уже stripped) — паттерн `::gentoo` www-apps/grafana-bin и `app-ai/opencode-bin`/`app-ai/openspec-bin` оверлея; `RESTRICT="strip"`. Сборка из исходников отклонена: go-модули требуют сеть в build-фазе, а `network-sandbox` (дефолт portage) её закрывает — экспериментально проверено на хосте (тестовый go-ebuild: `go mod download` в `src_compile` падает; fetch-фаза качает нормально); исходниковый путь потребовал бы deps-тарбол с внешним хостингом.
  - `app-admin/grafana-image-renderer/metadata.xml` — remote-id `grafana/grafana-image-renderer`, longdescription, мейнтейнер по конвенции оверлея. USE-флагов нет (`IUSE` пуст: опций сборки у пребилд-пакета нет), `profiles/use.local.desc` не правится.
  - `files/grafana-image-renderer.service` — системный юнит: `User`/`Group=grafana-image-renderer`, `WorkingDirectory=/etc/grafana-image-renderer` (сервис читает `config.yaml` из рабочей директории — флага `--config` у апстрима нет, проверено в исходниках `pkg/config/cli.go`), `Environment=HOME=/var/lib/grafana-image-renderer` (Chromium держит профиль в HOME), `ExecStart=/usr/bin/grafana-image-renderer server`, `Restart=on-failure`; авто-включения нет — включает downstream-роль.
  - `files/config.yaml` — конфигурационная заглушка в `/etc/grafana-image-renderer/` (CONFIG_PROTECTED, 0640, группа сервиса — прецедент `app-admin/observer`): safe-дефолты `server.addr: "127.0.0.1:8001"` (loopback; апстримовский дефолт `:8081` биндит ВСЕ интерфейсы), `server.auth-token: "-"` (дефолтный токен; совпадает с дефолтом `[rendering] renderer_token` у Grafana — дефолт-дефолт согласован), `browser.path: /usr/bin/google-chrome-stable` (entry point пакета google-chrome). Фактические значения рендерит downstream-роль; поверхность (путь + YAML dot-separated ключи) стабильна и описана в README.gentoo.
  - `files/README.gentoo` через `dodoc` (конвенция оверлея): включение, конфигурационная поверхность (CWD-поиск конфига), loopback-биндинг, browser.path/BROWSER_PATH, healthcheck, примечания про chrome-sandbox и cups.
- Компаньоны: `acct-user/grafana-image-renderer` + `acct-group/grafana-image-renderer` (пары `ACCT_*_ID=-1`, nologin, home `/var/lib/grafana-image-renderer` — прецеденты strata/maya/observer/basalt; `acct-user/grafana` из `::gentoo` занят основным Grafana и не переиспользуется). Каталог `/var/lib/grafana-image-renderer` создаётся пакетом (`keepdir`/`fowners`).
- Зависимости: `RDEPEND="www-client/google-chrome acct-user/grafana-image-renderer"` — headless-рендерингу нужен браузер; google-chrome бинарный, в его RDEPEND нет X-сервера/Wayland/WM (ограничение оператора проверено), но есть жёсткий `net-print/cups` — побочная находка для отчёта оператору. `BDEPEND="acct-user/grafana-image-renderer"` (fowners в src_install резолвит пользователя на этапе сборки — конвенция оверлея).
- `README.md`: строка пакета в таблицу состава + обновление строки acct-user/acct-group (правило context).
- `profiles/` не правится: категория `app-admin` уже есть в дереве (как mcp-gentoo/observer — в `profiles/categories` не добавлялась), USE-флагов нет.

## Capabilities

### New Capabilities

- `grafana-image-renderer-packaging`: наблюдаемое поведение пакета `app-admin/grafana-image-renderer` в оверлее `babylon_5` — доступность из оверлея (бинарник из release-assets под закреплённым хешем), состав устанавливаемых файлов (бинарник, юнит, заглушка конфига, доки, лицензии), интеграция с системой (пользователь/группа, HOME-каталог, WorkingDirectory-поиск конфига), конфигурационная поверхность для downstream, зависимости (браузер, acct-*), ограничения распространения (пребилд-бинарник, RESTRICT strip). Имя по конвенции существующих `*-packaging` спецификаций.

### Modified Capabilities

(нет — правки `README.md` не затрагивают требования существующих спецификаций)

## Impact

- Новые файлы: `app-admin/grafana-image-renderer/{grafana-image-renderer-5.12.15.ebuild,metadata.xml,Manifest,files/{grafana-image-renderer.service,config.yaml,README.gentoo}}`, `acct-user/grafana-image-renderer/{acct-user-grafana-image-renderer-0.ebuild,Manifest}`, `acct-group/grafana-image-renderer/{acct-group-grafana-image-renderer-0.ebuild,Manifest}`; правки: `README.md`.
- Дистиллы: ~19.7 МБ (linux-amd64 asset) + LICENSE с дерева тега; `RESTRICT="mirror"` не нужен (github.com маршрутизируем — как у opencode-bin/openspec-bin).
- Зависимости на целевом хосте: `www-client/google-chrome` (~350 МБ с X11-клиентскими библиотеками, gtk+, mesa; жёстко тянет `net-print/cups` — принт-демон headless-хосту не нужен, решение об включении — за оператором/хостом). X-сервер/Wayland/WM/DE не тянутся (проверено по RDEPEND google-chrome).
- Ресурсы: апстрим рекомендует 16 GiB RAM / 4 ядра для тяжёлого рендеринга; целевой gate слабее (13 Gi available) — рендер скриншотов лёгких панелей алертов в бюджет укладывается (расхождение зафиксировано в отчёте).
- Существующие пакеты оверлея не затронуты; installed-клон `/var/db/repos/babylon_5` не модифицируется (доктрина context).
- Out of scope: сборка из исходников (go-модули/песочница — см. What Changes), `~arm64` (asset существует, KEYWORDS оставлены `~amd64` по конвенции оверлея и потребности gate), настройка grafana `[rendering]` (downstream home-it), docker-вариант (исключён оператором), USE-флаги браузерного бэкенда (единственный поддерживаемый рантайм-браузер — системный chrome/chromium).
