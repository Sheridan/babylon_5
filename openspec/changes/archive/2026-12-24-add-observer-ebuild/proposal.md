# Proposal

## Why

[Observer](https://github.com/Sheridan/observer) — шаблонный many-to-many маршрутизатор сообщений (Python 3.14): следит за системным журналом (journald), logfile'ами и Grafana alert-webhook'ом, сопоставляет события с правилами, рендерит совпадения Jinja2-шаблонами и доставляет их в Telegram-чат-румы (любой input может кормить любой output). Апстрим не выпускает релизов и тегов, но поставляет собственный portage-оверлей в `packaging/gentoo/` (live-ebuild, сервисный пользователь/группа, systemd-юнит) — он не подключён к оверлею `babylon_5`. Пакет нужен в оверлее, чтобы observer ставился и обновлялся штатным portage.

## What Changes

- Ветка **IMPORT** (апстрим поставляет собственные ebuild'ы): три пакета дословно из `packaging/gentoo/` апстрима с адаптациями по конвенции оверлея (решение пользователя на чекпоинте):
  - `app-admin/observer/observer-9999.ebuild` — live-ebuild (`git-r3`, `PYTHON_COMPAT=( python3_14 )`, без сборочной системы: модуль копируется в site-packages интерпретатора, launcher `/usr/bin/observer` через `runpy`), `LICENSE="GPL-3"`, `IUSE="systemd test"`, `RESTRICT="!test? ( test )"`; адаптация — `PROPERTIES="live"` (конвенция оверлея, прецедент `app-admin/mcp-gentoo`);
  - `app-admin/observer/metadata.xml` — дословно (maintainer, `<remote-id type="github">Sheridan/observer</remote-id>`, longdescription);
  - `app-admin/observer/files/` — дословно: `config.yaml` (минимальная системная конфигурация с placeholder-токеном), `observer.service` (systemd-юнит), `templates/` (4 Jinja2-шаблон: `default.j2`, `default_header.j2`, `default_footer.j2`, `telegram/new_session.j2`);
  - `acct-user/observer/observer-0.ebuild` — дословно + `KEYWORDS="~amd64"` (конвенция оверлея strata/maya; без него пакет keyword-masked) + `ACCT_USER_SHELL=/sbin/nologin` (документация апстрима декларирует non-login shell; конвенция strata/maya);
  - `acct-group/observer/observer-0.ebuild` — дословно + `KEYWORDS="~amd64"`;
  - `Manifest` перегенерирован для всех трёх пакетов.
- USE-флаги (по дизайну апстрима оба opt-in): `systemd` — юнит + journal-биндинги `dev-python/python-systemd`; `test` — `src_test` гоняет `pytest tests/unit`, pytest в BDEPEND. Дефолт `systemd` выставлен в `profiles/package.use` (решение пользователя на чекпоинте — сервисная форма основная; по образцу `app-ai/strata monitor`). `use.local.desc` не правится — оба флага стандартные. `profiles/categories` не правится — категория `app-admin` уже есть.
- НЕ импортируются (уже в `::gentoo` в удовлетворяющих версиях; overlay priority затенил бы gentoo): `dev-lang/python`, `dev-python/{jinja2,bottle,requests,pyyaml,python-systemd,pytest}`, `acct-group/systemd-journal` (через `acct-user_add_deps`).

## Impact

- Новые файлы: `app-admin/observer/{observer-9999.ebuild,metadata.xml,Manifest,files/{config.yaml,observer.service,templates/*}}`, `acct-user/observer/{observer-0.ebuild,Manifest}`, `acct-group/observer/{observer-0.ebuild,Manifest}`; правки: `profiles/package.use` (+строка `app-admin/observer systemd`).
- Live-ebuild: дистиллов нет, fetch — git-клон апстрима; `KEYWORDS=""` у `app-admin/observer` — by design (принятие ключевых слов за пользователем, как у `mcp-gentoo`); правило «хранить предыдущую версию» к live `9999` не применяется (ресинхронизируется на месте — `context` оверлея).
- Проверка валидности — лестница `build-package` (`--buildpkgonly`, без merge — доктрина no-merge). Риск: локальный снапшот `::gentoo` от 2022 г. (python ≤ 3.11) — пин `dev-lang/python:3.14=` может не разрешиться из старой базы; на этапе проверки — штатный sync `::gentoo` или fallback по рецептам `build-package` (см. design.md).
- Существующие пакеты оверлея не затронуты.
- Out of scope: версия-релиз ebuild (тегов у апстрима нет), автозапуск сервиса (юнит только устанавливается; `systemctl enable` — за администратором), merge/установка на хост (доктрина no-merge), вендоринг python-зависимостей.