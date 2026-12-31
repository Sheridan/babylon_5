# Design

## Context

Решения приняты на разведке change'а (диалог с оператором) и проверены по исходникам апстрима (клон master, 29.12.2026) и эбилдам guru. Факты-основания:

- Апстрим: без тегов/релизов (GitHub API: 0 и 0), без файла VERSION; `setup.py` берёт `VERSION_TAG` из `searx/version.py`, который вычисляет версию из `git describe` (fallback `1.0.0`). Приложение — Flask WSGI (`searx.webapp:app`), console-script `searxng-run` → `searx.webapp:run` → Flask dev-сервер (`app.run()`; докстринген: «Do not use in a production setting»). Штатный production-путь апстрима (container/entrypoint.sh) — `granian searx.webapp:app`.
- Сетевой слой жёстко завязан на `curl_cffi` (`searx/network/client.py`: `AsyncSession`, `CurlOpt`) — это TLS-фингерпринт-имперсонация; fallback'ов нет.
- Зависимости из `requirements.txt` (master) сверены с реальными импортами в `searx/`: все импортируемые модули покрыты RDEPEND guru-эбилда; `httpx`/`httpx-socks` не импортируются нигде в репозитории; `isodate` запинен апстримом, но прямых импортов в `searx/` не найдено (оставлен в RDEPEND как часть контракта `requirements.txt`).
- `certifi` запинен апстримом, прямых импортов нет — включён в RDEPEND по контракту `requirements.txt` (в `::gentoo` есть).
- Загрузка настроек (`searx/settings_loader.py:get_user_cfg_folder`): 1) `SEARXNG_SETTINGS_PATH` (каталог или файл) — документированный путь; 3) fallback `/etc/searxng` — в коде помечен «exclusively for internal testing purposes… not documented». Guru-ный юнит env-переменную не задаёт — конфиг берется недокументированным fallback'ом.
- `init()` (`searx/webapp.py`) при незаменённом `server.secret_key == 'ultrasecretkey'` в non-debug режиме делает `sys.exit(1)` — safe-failure, но guru-ный `pkg_postinst` не предупреждает.
- Зависимости, отсутствующие в `::gentoo`: `net-misc/curl-impersonate` (только guru: 2.2.3, 2.3.1), `dev-python/curl-cffi` (guru: 0.16.3, 0.17.0), `dev-python/whitenoise` (guru: 6.12.0). При `masters = gentoo` импортируются в оверлей.
- Хост: `PYTHON_TARGETS="python3_11 … python3_14"`, `PYTHON_SINGLE_TARGET="python3_13"`, systemd. `dev-python/curl-cffi` guru поддерживает `python3_{13..14}`, `dev-python/whitenoise` — `python3_{13..15}`.
- Оверлей: live-прецеденты `KEYWORDS=""` + `PROPERTIES="live"` (mcp-gentoo, observer); OpenRC-инитд'ы не ставятся (observer/strata/mcp-gentoo/grafana — только systemd); дефолты USE — через `profiles/package.use` (gpu-unlock, observer, strata, basalt); `profiles/categories` — 7 категорий, `net-misc` в ней нет.

## Decisions

### D1. Live-эбилд 9999 вместо пина по коммиту

Апстрим без тегов/релизов/VERSION-файла → PV-пин не из чего вывести (прецедент gpu-unlock читает VERSION-файл — здесь его нет; синтетический PV вида `0_p<дата>` искусственен, апстрим движется ежедневно). Live-форма: `git-r3`, `PROPERTIES="live"`, `KEYWORDS=""` — конвенция оверлея (mcp-gentoo, observer), правило context про «одну предыдущую версию» на 9999 не распространяется (исключение). Guru-ный эбилд — та же форма; наш пишется заново (WRITE-ветка: bundled-эбилдов у апстрима нет).

### D2. Категория `net-misc` — новая строка в `profiles/categories`

Совпадает с размещением в guru и природой приложения (сетевой сервис). По рецепту add-package §6 новая категория добавляется строкой в `profiles/categories` (прецедент `sys-kernel`). Предсуществующая несогласованность (в файле нет app-admin/app-portage/dev-python при наличии каталогов) — вне scope, фиксируется в отчёте.

### D3. Строгая развилка WSGI-сервера: `IUSE="gunicorn uwsgi"`, `REQUIRED_USE="^^ ( gunicorn uwsgi )"`, дефолт gunicorn

Решение оператора («берём строгую развилку, по умолчанию gunicorn»). Дефолт — через `profiles/package.use` (в EAPI 8 нет IUSE_DEFAULTS — комментарий в стиле strata-эбилда; прецеденты gpu-unlock/observer). `RDEPEND`: `gunicorn? ( www-servers/gunicorn )`, `uwsgi? ( www-servers/uwsgi )` — оба в `::gentoo` (gunicorn 26.2.0/27.x, uwsgi 2.0.23-r1). Флаги описываются в `profiles/use.local.desc` и `<use>` в `metadata.xml`.

### D4. Сервис — WSGI-приложение, не dev-сервер

Юнит исполняет WSGI-приложение `searx.webapp:app` через выбранный сервер (путь апстрима из container/entrypoint.sh — там же granian). `granian` отклонён: нет ни в `::gentoo`, ни в guru, sdist-сборка требует Rust-тулчейн (отдельный пакет не оправдан). Для gunicorn — воркеры gthread с threads: fan-out запросов к движкам идёт через C-libcurl внутри curl_cffi, невидимый для gevent monkey-patching (блокировка hub'а) — gevent/gevent-воркеры не используем. `searxng-run` остаётся в пакете (console-script апстрима) — для отладки, юнитом не исполняется.

### D5. Явный `SEARXNG_SETTINGS_PATH=/etc/searxng` в юните

Документированное правило 1 `get_user_cfg_folder()` вместо guru-ного опоры на недокументированный fallback `/etc/searxng` (правило 3, «internal testing purposes»). Юнит: `Environment=SEARXNG_SETTINGS_PATH=/etc/searxng`, `WorkingDirectory=/var/lib/searxng`.

### D6. Заглушка `settings.yml` — минимальная, safe-дефолты

`use_default_settings: true` + `server.secret_key` (плейсхолдер с комментарием) + `server.limiter: false`; прокси-поверхность (`base_url`, `botdetection.trusted_proxies`, `image_proxy`) — комментариями + раздел в README.gentoo. Файл: `/etc/searxng/settings.yml`, 0640, группа searxng, CONFIG_PROTECT через дефолтный `/etc` (проверено: `portageq envvar CONFIG_PROTECT` включает `/etc`; прецедент observer). Лимитер по умолчанию выключен — личный инстанс за nginx ограничивается на стороне nginx (`limit_req`), valkey-сервер не тащим.

### D7. `secret_key` — не генерировать, а безопасно падать с предупреждением

Генерация в эбилде невозможна (binpkg общий — секрет был бы утечкой); правка CONFIG_PROTECT-конфига в `pkg_postinst` — антипаттерн. Оставляем плейсхолдер: `init()` отказывается стартовать с незаменённым ключом (safe-failure), `pkg_postinst` предупреждает и даёт команду генерации (`openssl rand -hex 32`), README.gentoo дублирует. Это закрывает дыру guru (крэш первого старта без объяснения).

### D8. Компаньоны — дословный импорт из guru

`net-misc/curl-impersonate-2.3.1`, `dev-python/curl-cffi-0.17.0`, `dev-python/whitenoise-6.12.0` — копируются дословно (ebuild + metadata.xml), Manifest'ы перегенерируются; пины не ослабляем. Версии — последние из guru; «ровно одна предыдущая» — правило обновлений собственных пакетов, к первичному импорту не применяется (curl-cffi не пинит версию curl-impersonate — линкуется динамически через `IMPERSONATE_LINK_TYPE=dynamic`). Лицензии: все MIT (проверено по guru-эбилдам).

### D9. `PYTHON_COMPAT=( python3_{13..14} )`

Интерсекция с curl-cffi (guru: `python3_{13..14}`; whitenoise: `python3_{13..15}` — суперсет). SINGLE_TARGET хоста (3.13) и PYTHON_TARGETS (до 3.14) в диапазоне. Guru-ные 3.15 для основного пакета недостижимы из-за curl-cffi.

### D10. Тесты — pytest с deselect'ами guru

`distutils_enable_tests pytest`; `EPYTEST_DESELECT` — robot-тесты (требуют selenium/splinter, которых в BDEPEND нет) и один xpath-тест (deselect guru-ного эбилда — сохраняем как есть). `BDEPEND test?`: aiounittest, mock, parameterized (набор guru). Live-эбилд — тесты исполняются против текущего master.

### D11. Только systemd, юнит без авто-включения

OpenRC-инитд не ставим (конвенция оверлея; хост systemd). `/var/log/searxng` не создаём — логирование в journald (у guru-ного OpenRC-формата файловый лог — часть его формы, не нужна нам). Юнит: `User`/`Group=searxng`, `Restart=on-failure`, `After=network-online.target`, `WantedBy=multi-user.target`; не включается и не запускается пакетом (прецедент grafana).

### D12. Два файла юнита с одинаковым именем в разных каталогах

`files/gunicorn/searxng.service` и `files/uwsgi/searxng.service` — один и тот же юнит-нейм для systemd, тело зависит от USE (`use gunicorn && systemd_dounit "${FILESDIR}/gunicorn/searxng.service"` / `use uwsgi && …`). Альтернатива (шаблон с sed) отклонена как хрупкая; `^^` гарантирует, что установлен будет ровно один.

## Risks / Trade-offs

- **markdown-it-py 4.4.0 (пин апстрима) vs 4.3.0 (::gentoo)**: при несовместимости обнаружится на `--buildpkgonly` (фаза тестов импортирует код) — fallback: перенос markdown-it-py-4.4.0 в оверлей.
- **curl_cffi 0.17.1 (пин) vs 0.17.0 (импорт)**: patch-разница; для live-9999 пины `requirements.txt` не жёсткие — RDEPEND без точного пина.
- **curl-impersonate — тяжёлая сборка** (~10+ минут, 10 дистфайлов): цена импорта; рантайм-тяжести при этом минимальны (одна shared-либа).
- **Live-форма**: воспроизводимость сборки ограничена состоянием master на момент сборки; принятая цена (апстрим без релизов, прецеденты оверлея).