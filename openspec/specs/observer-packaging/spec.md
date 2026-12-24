# observer-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакетов `app-admin/observer`, `acct-user/observer` и `acct-group/observer` в оверлее `babylon_5`: как апстримный live-ebuild импортирован и адаптирован, что устанавливается в систему, как USE-флаги `systemd` и `test` меняют состав сборки, какие пользователь/группа/пути обеспечивает пакет и как система конфигурации защищена от подмены при обновлениях. Сеть в рантайме — штатное назначение пакета (доставка в Telegram API, приём Grafana-webhook); загрузок моделей/данных в рантайме пакет не выполняет (конвенция оверлея).

## Requirements

### Requirement: Пакеты доступны из оверлея

Оверлей `babylon_5` SHALL предоставлять live-пакет `app-admin/observer-9999` (`git-r3`, `EGIT_REPO_URI` на апстрим, `KEYWORDS=""`, `PROPERTIES="live"`, `LICENSE="GPL-3"`) и компаньоны `acct-user/observer-0` и `acct-group/observer-0` с `KEYWORDS="~amd64"`; каталог `app-admin/observer` SHALL содержать `metadata.xml` с `<remote-id type="github">Sheridan/observer</remote-id>` и дословный набор `files/` апстрима.

#### Scenario: Установка из оверлея

- **WHEN** пользователь с подключённым оверлеем `babylon_5` принимает ключевые слова `app-admin/observer-9999` и выполняет `emerge app-admin/observer`
- **THEN** Portage клонирует исходники апстрима по `EGIT_REPO_URI`, подтягивает `acct-user/observer`/`acct-group/observer` из оверлея и python-зависимости из `::gentoo`, и установка завершается без ошибок

#### Scenario: Контроль Manifest'ов

- **WHEN** Manifest'ы трёх каталогов (`app-admin/observer`, `acct-user/observer`, `acct-group/observer`) обработаны Portage
- **THEN** записи EBUILD соответствуют файлам эбилдов, расхождений хешей нет

### Requirement: Состав устанавливаемых файлов

Пакет `app-admin/observer` SHALL устанавливать: модуль `observer` в site-packages python3.14; launcher `/usr/bin/observer`, работающий с исключённым каталогом скрипта из import path (safe-path флаг `-P` в shebang); документацию (README, `doc/`, `examples/`); конфигурацию `/etc/observer/config.yaml` и шаблоны `/etc/observer/templates/`; каталог состояния `/var/lib/observer/storage` (keepdir); systemd-юнит — только при `USE=systemd`.

#### Scenario: Проверка состава после сборки

- **WHEN** после `emerge --buildpkgonly` архив binpkg inspected (состав установки сверен с этим требованием)
- **THEN** в составе присутствуют: launcher `/usr/bin/observer` (обёртка `runpy.run_module` с safe-path флагом `-P` в shebang под `EPYTHON`); дерево модуля в site-packages; документация — README апстрима, набор `doc/` и `examples/`; `/etc/observer/config.yaml` с правами 0640 и группой `observer`; 4 шаблона `/etc/observer/templates/` (`default.j2`, `default_header.j2`, `default_footer.j2`, `telegram/new_session.j2`); каталог `/var/lib/observer/storage` с владельцем `observer:observer`; и (при `USE=systemd`) юнит `/usr/lib/systemd/system/observer.service`

#### Scenario: Launcher запускается на системе с wrapper'ами в /usr/bin

- **GIVEN** система, в `/usr/bin` которой присутствуют python-exec2 wrapper-скрипты (например, `bottle.py` от `dev-python/bottle`)
- **WHEN** установленный launcher выполняется как `ExecStart` сервиса
- **THEN** импорты observer резолвятся из site-packages, а не из `/usr/bin`, и сервис запускается, а не завершается с exit-127 wrapper'а

### Requirement: Сервисный пользователь и группа

Оверлей SHALL предоставлять пользователя `observer` (`acct-user/observer`) и группу `observer` (`acct-group/observer`) с динамическими id; `acct-user/observer` SHALL зависеть от `acct-group/observer` и `acct-group/systemd-journal`; `app-admin/observer` SHALL объявлять `acct-user/observer` в RDEPEND и BDEPEND.

#### Scenario: Атрибуты пользователя

- **WHEN** установлены `acct-user/observer` и `acct-group/observer`
- **THEN** пользователь `observer` имеет shell `/sbin/nologin`, home `/var/lib/observer`, входит в группы `observer` и `systemd-journal`; зависимости `acct-group/observer` (оверлей) и `acct-group/systemd-journal` (`::gentoo`, через `acct-user_add_deps`) разрешаются; каталог `/var/lib/observer/storage` принадлежит `observer:observer`

### Requirement: USE=systemd управляет юнитом и journal-биндингами

При `USE=systemd` пакет SHALL устанавливать systemd-юнит `observer.service` и тянуть `dev-python/python-systemd` в RDEPEND; при `-systemd` юнит и биндинги MUST NOT устанавливаться/запрашиваться. Юнит только устанавливается — автозапуск MUST NOT выполняться (`systemctl enable` — за администратором).

#### Scenario: Сборка с флагом

- **WHEN** пакет merge-ится с `USE=systemd`
- **THEN** `/usr/lib/systemd/system/observer.service` установлен (запуск от `observer:observer`, `ExecStart=/usr/bin/observer /etc/observer/config.yaml`, `Restart=on-failure`, после сети), `dev-python/python-systemd` в RDEPEND транзакции, юнит не включён в автозапуск

#### Scenario: Сборка без флага

- **WHEN** пакет merge-ится с `USE=-systemd`
- **THEN** юнит не установлен, `dev-python/python-systemd` не запрашивается; journald-input сообщает об отсутствующих биндингах в рантайме (поведение апстрима), остальной функционал работает

### Requirement: Флаг systemd включён по умолчанию

Флаг `systemd` SHALL быть включён по умолчанию строкой `app-admin/observer systemd` в `profiles/package.use` оверлея (по образцу `app-ai/strata monitor`); отключение — `app-admin/observer -systemd` в package.use пользователя.

#### Scenario: Флаг по умолчанию

- **WHEN** пользователь с подключённым оверлеем `babylon_5` устанавливает пакет без изменения USE
- **THEN** флаг `systemd` включён (строка в `profiles/package.use` оверлея)

### Requirement: USE=test управляет набором модульных тестов

При `USE=test` пакет SHALL тянуть `dev-python/pytest` в BDEPEND и запускать в `src_test` `pytest tests/unit` с `PYTHONPATH=${S}/src`; при `-test` фаза тестов MUST быть отключена (`RESTRICT="!test? ( test )"`), pytest MUST NOT запрашиваться.

#### Scenario: Тесты включены

- **WHEN** пакет merge-ится с `USE=test`
- **THEN** `pytest tests/unit` выполняется на python3.14 и все тесты проходят

#### Scenario: Тесты выключены

- **WHEN** пакет merge-ится с `USE=-test`
- **THEN** фаза src_test пропущена, pytest в транзакции отсутствует

### Requirement: Конфигурация не содержит секретов и защищена от подмены

`/etc/observer/config.yaml` SHALL устанавливаться с placeholder-токеном бота (`AAAAA:BBBBB`), правами 0640 и группой `observer` (файл будет содержать реальный токен), с абсолютными путями состояния (`/var/lib/observer/storage`) и шаблонов (`/etc/observer/templates`); реальные секреты MUST NOT содержаться в пакете. `/etc` — CONFIG_PROTECTED: отредактированная администратором конфигурация SHALL сохраняться при обновлениях пакета.

#### Scenario: Замена placeholder-токена

- **WHEN** администратор заменяет placeholder-токен на реальный и позже обновляет пакет
- **THEN** Portage не подменяет отредактированный `/etc/observer/config.yaml` молча (сообщает об изменении, файл остаётся)

#### Scenario: В пакете нет секретов

- **WHEN** содержимое `/etc/observer/config.yaml` и `files/` пакета просматривается
- **THEN** реальных bot-токенов и паролей прокси нет — только placeholder-значения апстрима