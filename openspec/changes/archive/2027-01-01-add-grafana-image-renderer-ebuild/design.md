# Design

## Context

Мотивация — в proposal.md (Why). Здесь — состояние и ограничения, которые формируют подход. Мотивационная канва: потребитель — downstream-роль home-it (change `grafana-image-renderer`): standalone-сервис на хосте gate (amd64, 8 ядер, 15Gi RAM / 13Gi available), только loopback, нативный systemd-сервис без контейнеров (решение оператора 2026-12-31), фактические значения конфига рендерит роль, порт — переменная роли (кандидат 8001, D4 home-it). Ограничения оператора: RDEPEND MUST NOT вводить X-сервер (x11-base/xorg-server), Wayland, WM/DE; X11-клиентские библиотеки/gtk+/mesa/AT-libs допустимы.

Факты разведки (проверено 2026-12-31, `gh` + эксперименты на хосте):

- Релиз v5.12.15 (2026-12-14, не prerelease): assets — собранные бинарники linux-amd64 (~19.7 МБ), linux-arm64, windows ×2; LICENSE-asset'а нет (берётся с дерева тега, как у opencode-bin).
- `grafana-image-renderer-linux-amd64`: sha256 `da32040d92e4d3df074d1765ec48c721d3701f02477660eaecb1adf28f3f9e97`, ELF x86-64, статически слинкован (CGO_ENABLED=0, как в Dockerfile/Makefile апстрима), уже stripped.
- Конфигурация: CLI-флаги / env / файл `config.json|yaml|yml`; флага `--config` НЕТ — файл ищется в рабочей директории процесса (`pkg/config/cli.go`: altsrc `StringSourcer("config.yaml")` → `os.ReadFile` от CWD; проверено в исходниках). Дефолт `--server.addr=":8081"` — все интерфейсы. `--browser.path` default `"chromium"` (резолвится по PATH; env `BROWSER_PATH`). Подкоманда `healthcheck` существует.
- Песочница portage: `network-sandbox` в эффективном FEATURES хоста (дефолт portage 3.0.83); экспериментально — `go mod download` в `src_compile` тестового go-ebuild'а падает (новое сетевое пространство имён, пустая таблица маршрутов), fetch-фаза качает дистиллы нормально. Исходниковая сборка через portage требует deps-тарбола с внешним хостингом (паттерн consul-template/dev.gentoo.org) — отклонено решение оператора в пользу бинарника.
- `::gentoo`: пакета нет (только `www-apps/grafana-bin` — прецедент паковки бинарников апстрима: `dobin bin/grafana*`, `QA_PREBUILT`, `RESTRICT="mirror"`); `www-client/google-chrome` 158/159 — бинарный, RDEPEND: X11-клиентские библиотеки, gtk+, mesa, alsa, dbus, nss, **жёсткий `net-print/cups`**; X-сервера/Wayland/WM/DE в RDEPEND нет (grep: 0). Bundled-эбилдов у апстрима нет (дерево master, `*.ebuild` пусто) → ветка WRITE.
- Прецеденты оверлея: бинарные пакеты — `app-ai/opencode-bin`, `app-ai/openspec-bin` (SRC_URI на asset тега, `RESTRICT="strip"`, LICENSE с дерева тега); сервисные пакеты — `app-admin/observer` (юнит, `/etc`-конфиг 0640 группа сервиса, acct-пара, keepdir+keepstate), `app-admin/mcp-gentoo` (безусловный `systemd_dounit`, `pkg_postinst` с elug-указаниями).

## Goals / Non-Goals

**Goals:**

- Пакет `app-admin/grafana-image-renderer` под portage-учётом: бинарник, systemd-юнит, конфигурационная заглушка с safe-дефолтами (loopback), companion acct-пара, документация.
- Стабильная конфигурационная поверхность для downstream-роли: путь `/etc/grafana-image-renderer/config.yaml` + YAML dot-separated ключи (значение рендерит роль).
- Проверка валидности без merge: Manifest, pkgcheck, `emerge --buildpkgonly`, инспекция binpkg против спека.

**Non-Goals:**

- Сборка из исходников (отклонено: песочница/deps-тарбол — см. proposal).
- `~arm64`/elibc-условия (asset существует, но KEYWORDS `~amd64` — конвенция оверлея и потребность gate).
- Настройка grafana `[rendering]`, включение сервиса, выбор порта/токена (downstream home-it).
- Docker-вариант, USE-флаги браузерных бэкендов (рантайм-браузер один — системный).

## Decisions

### D1: источник — release-asset апстрима, не сборка из исходников

`SRC_URI` на `grafana-image-renderer-linux-amd64` тега v5.12.15 (`-> ${P}-linux-amd64`), хеш asset'а закреплён в Manifest (BLAKE2B+SHA512; контрольный sha256 — в задачах разведки change'а). Альтернатива (исходники + go-module eclass) отклонена: build-фаза portage изолирована от сети (`network-sandbox`, доказано экспериментом), а `vendor/` у апстрима нет — потребовался бы deps-тарбол с внешним хостингом (релизы оверлея/dev-space). Бинарник апстрима — та же статическая сборка, что в их Dockerfile/Makefile (`CGO_ENABLED=0 -ldflags '-s -w -extldflags "-static"'`). Прецеденты: `::gentoo` grafana-bin, оверлей opencode-bin/openspec-bin. `RESTRICT="strip"` (пребилд уже stripped; хостовый strip не требуется и нежелателен).

### D2: версия 5.12.15

Последний стабильный релиз (проверено `gh release view`: не prerelease, 2026-12-14). Правило «одна предыдущая версия» к добавлению не применяется (предыдущей нет).

### D3: категория app-admin, SLOT 0, KEYWORDS ~amd64

Прецедент standalone-сервисов оверлея: app-admin/observer, app-admin/mcp-gentoo. `profiles/categories` не правится — `app-admin` уже в дереве и там же не числится (прецедент mcp-gentoo/observer; наблюдение — расхождение с `profiles/categories` преемственно, вне scope change'а). `~arm64` не вводится (asset linux-arm64 существует — возможное будущее расширение, без изменения спек).

### D4: браузер — RDEPEND www-client/google-chrome

Headless-рендерингу нужен Chromium/Chrome; кандидат на gate — `www-client/google-chrome` (бинарный; `www-client/chromium` в дереве gate нет — факт home-it). Ограничение оператора выполнено: в RDEPEND google-chrome нет xorg-server/wayland/WM/DE (только клиентские библиотеки — допустимы). Побочная находка (в отчёт): жёсткий `net-print/cups` — принт-демон headless-хосту не нужен, merge его не включает (решение за хостом). Альтернатива «браузер ставит потребитель отдельно» отклонена: пакет без рантайм-браузера из коробки нерабоч, portage-учёт неполон. Путь браузера задаётся конфигом (`browser.path: /usr/bin/google-chrome-stable` — entry point пакета google-chrome; дефолт апстрима `"chromium"` по PATH в системе с google-chrome отсутствует), не env.

### D5: сервисный пользователь — новая пара acct-user/acct-group

Конвенция оверлея: пара на каждый сервис (strata, maya, observer, basalt). `::gentoo` `acct-user/grafana` занят основным Grafana — не переиспользуем. `ACCT_USER_ID=-1`, `ACCT_USER_SHELL=/sbin/nologin`, `ACCT_USER_HOME=/var/lib/grafana-image-renderer`, `ACCT_USER_GROUPS=( grafana-image-renderer )`; группа `ACCT_GROUP_ID=-1`. HOME-каталог нужен Chromium (профиль браузера под HOME; апстримовский Docker-образ тоже даёт рантайм-пользователю home) — создаётся пакетом (`keepdir` + `fowners`), юнит проставляет `Environment=HOME=…`. Компаньон объявлен в `RDEPEND` и `BDEPEND` (fowners резолвит пользователя на этапе сборки — конвенция оверлея, change `acct-group-fowners-depend`).

### D6: конфигурация — заглушка /etc + WorkingDirectory

Факт апстрима: конфиг-файл ищется в CWD (флага `--config` нет). Решение: пакет ставит `/etc/grafana-image-renderer/config.yaml` — safe-дефолты: `server.addr: "127.0.0.1:8001"` (loopback; апстримовский дефолт `:8081` биндит все интерфейсы — недопустимо по ограничению оператора; 8001 — кандидат порта роли home-it D4), `server.auth-token: "-"` (дефолтный токен апстрима; render-API не бывает без аутентификации — клиент шлёт заголовок X-Auth-Token; дефолт grafana `[rendering] renderer_token` тоже `"-"`, т.е. дефолт-дефолт согласован; харденинг — общий нетривиальный токен с обеих сторон), `browser.path: /usr/bin/google-chrome-stable`. Файл: CONFIG_PROTECTED (`insinto /etc`), `0640`, группа `grafana-image-renderer` (прецедент observer — в файл будет попадать токен). Юнит: `WorkingDirectory=/etc/grafana-image-renderer`. Downstream-роль перезаписывает файл реальными значениями; правки выживают обновления (CONFIG_PROTECT). Поверхность (путь + формат) описана в README.gentoo. Альтернативы (только флаги в юните; EnvironmentFile) отклонены оператором на чекпоинте.

### D7: юнит — минимальный, по образцу observer

`User`/`Group=grafana-image-renderer`, `ExecStart=/usr/bin/grafana-image-renderer server` (сервисная команда апстрима; ENTRYPOINT/CMD Dockerfile — то же), `Restart=on-failure`, `After/Wants=network-online.target` (в рантайме renderer качает URL панелей с grafana — на gate это возможно hairpin через публичный DNS, home-it D5), `[Install] WantedBy=multi-user.target`. Авто-включения НЕТ (включает downstream-роль; требование home-it «active и enabled при загрузке» закрывается её `systemctl enable`). Без hardening-опций (конвенция оверлея: observer/mcp-gentoo — минимальные юниты).

### D8: IUSE пуст, profiles не правятся

Опций сборки нет (пребилд-пакет, `src_compile` no-op). USE-флагов нет → `profiles/package.use` и `profiles/use.local.desc` не меняются; `metadata.xml` без секции `<use>`.

### D9: files/README.gentoo — на английском, через dodoc

Конвенция оверлея (gpu-unlock, strata — оба на английском). Содержание: назначение; layout установки; конфигурационная поверхность (CWD-поиск! ключи server.*/browser.*/log.*); loopback-дефолт и запрет на `:8081`; включение (`systemctl enable --now`); браузер (RDEPEND google-chrome, entry point `/usr/bin/google-chrome-stable`, `browser.path`/`BROWSER_PATH`, cups-примечание); chrome-sandbox (renderer сам передаёт браузеру `--no-sandbox` по умолчанию — `browser.sandbox` default false; включение песочницы браузера требует unprivileged userns для nonroot-сервиса); `healthcheck`-подкоманда и `/healthz`; ресурсы (рекомендация апстрима 16 GiB/4 ядра vs лёгкий рендер скриншотов алертов); пример `[rendering] server_url` для grafana.

### D10: состав установки (для сверки binpkg в build-package)

- `/usr/bin/grafana-image-renderer` — бинарник (`exeinto` + `newexe` из `${DISTDIR}` под именем сервиса; asset — один файл, не тарбол);
- `/etc/grafana-image-renderer/config.yaml` — 0640 `grafana-image-renderer:grafana-image-renderer`;
- `/usr/lib/systemd/system/grafana-image-renderer.service` — `systemd_dounit` (безусловно, прецедент mcp-gentoo);
- `/var/lib/grafana-image-renderer` — keepdir, `grafana-image-renderer:grafana-image-renderer`;
- `/usr/share/doc/${PF}/README.gentoo` — `dodoc`;
- `/usr/share/doc/${PF}/LICENSE` — `newdoc "${DISTDIR}/${P}-LICENSE"` (asset'а LICENSE у релиза нет — с дерева тега `v${PV}`, прецедент opencode-bin);
- `pkg_postinst`: elog-указания (путь конфига, команда включения, loopback-дефолт) — прецедент mcp-gentoo.

## Risks / Trade-offs

- [Премодифицированный бинарник: качество сборки непроверяемо на хосте] → хеш asset'а закреплён в Manifest (BLAKE2B+SHA512; контрольный sha256 `da32040d…` сверен при разведке); тег GitHub-релиза неизменяем (assets тега апстрим молча не пересобирает); `RESTRICT="strip"` — хостовые transform'ы исключены; smoke-тест бинарника (`--help`/`print-config`) выполнен до написания эбилда (задача 1.1).
- [google-chrome тянет net-print/cups (жёсткий RDEPEND)] → зафиксировано как побочная находка в отчёте оператору; merge не включает демоны (решение хоста); альтернативы браузеру в деревьях gate нет.
- [Chrome-sandbox под nonroot-сервисом: renderer по умолчанию сам передаёт браузеру `--no-sandbox` (`browser.sandbox` default false) — старт не блокируется; включение песочницы браузера (`browser.sandbox: true`) требует unprivileged userns для nonroot] → семантика задокументирована в README.gentoo; рантайм-смоук-тест на хосте (задача 1.1/доп.) подтвердил рендер под обычным пользователем; e2e под сервисным пользователем — на gate.
- [Апстримовский дефолт `:8081` биндит все интерфейсы] → заглушка пинит loopback явно; README.gentoo запрещает убирать `server.addr`-биндинг; downstream-роль рендерит адрес.
- [Ресурсы: апстрим рекомендует 16 GiB RAM / 4 ядра, gate слабее (13 Gi available)] → рендер лёгких панелей алертов (1000×500…3000×3000 viewport) в бюджет укладывается; расхождение — в отчёт; при тяжёлом рендеринге — OOM-риск за пределами сценария потребления.
- [CONFIG_PROTECT-заглушка: при обновлении пакета новая версия дефолтов не накладывается на изменённый downstream'ом файл] → by-design (прецедент observer/mcp-gentoo); поверхность стабильна, новые ключи добавляются Rolle'й явно.

## Migration Plan

Новый пакет — миграция не требуется. Откат: unmerge (система не затрагивалась — доктрина no-merge: проверка только `emerge --buildpkgonly`). Установка на целевой хост (gate) — решение оператора через mcp-gentoo (правило MCP-first home-it), вне этого change'а.

## Open Questions

- `~arm64`/elibc-условия SRC_URI — отложены (asset существует; потребность amd64); не меняют спек/подход.
- Значение `server.auth-token` и итоговый порт — за downstream-ролью (поверхность пакета от этого не зависит).
