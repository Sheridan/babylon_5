# grafana-image-renderer-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакета `app-admin/grafana-image-renderer` и его компаньонов `acct-user/grafana-image-renderer` / `acct-group/grafana-image-renderer` в оверлее `babylon_5`: что устанавливается из готового бинарника release-assets апстрима, какая конфигурационная поверхность предоставляется downstream-роли, какие пользователь/группа/пути обеспечивает пакет, как ограничена сетевая видимость сервиса по умолчанию и какие зависимости (браузер) объявляет пакет. Сборки из исходников пакет не выполняет (пребилд-упаковка).

## Requirements

### Requirement: Пакеты доступны из оверлея

Оверлей `babylon_5` SHALL предоставлять пакет `app-admin/grafana-image-renderer-5.12.15` (`~amd64`, `Apache-2.0`, `SLOT="0"`, `RESTRICT="strip"`) с `SRC_URI` на release-asset бинарника тега `v5.12.15` апстрима и компаньоны `acct-user/grafana-image-renderer-0`, `acct-group/grafana-image-renderer-0`; `metadata.xml` пакета SHALL содержать `<remote-id type="github">grafana/grafana-image-renderer</remote-id>`.

#### Scenario: Установка из оверлея

- **WHEN** пользователь с подключённым оверлеем `babylon_5` принимает ключевые слова `app-admin/grafana-image-renderer` и выполняет `emerge app-admin/grafana-image-renderer`
- **THEN** Portage скачивает бинарник asset'а и LICENSE с дерева тега, подтягивает acct-пару (оверлей) и `www-client/google-chrome` (`::gentoo`), и установка завершается без ошибок

#### Scenario: Контроль Manifest'ов и хеша бинарника

- **WHEN** Manifest'ы трёх каталогов обработаны Portage
- **THEN** записи EBUILD/DIST соответствуют файлам; DIST-запись бинарника совпадает с release-asset (в Manifest закреплены BLAKE2B/SHA512; контрольный sha256 `da32040d92e4d3df074d1765ec48c721d3701f02477660eaecb1adf28f3f9e97` сверен при разведке), расхождений хешей нет

### Requirement: Состав устанавливаемых файлов

Пакет SHALL устанавливать: бинарник `/usr/bin/grafana-image-renderer` (без хостовых преобразований); `/etc/grafana-image-renderer/config.yaml` (0640, группа сервиса, CONFIG_PROTECTED); systemd-юнит; каталог `/var/lib/grafana-image-renderer` (keepdir, владелец — сервисный пользователь); документацию `README.gentoo` и `LICENSE`.

#### Scenario: Проверка состава после сборки

- **WHEN** после `emerge --buildpkgonly` архив binpkg inspected (состав установки сверен с этим требованием)
- **THEN** присутствуют: `/usr/bin/grafana-image-renderer` (ELF, исполняемый); `/etc/grafana-image-renderer/config.yaml` (0640, группа `grafana-image-renderer`); `/usr/lib/systemd/system/grafana-image-renderer.service`; `/var/lib/grafana-image-renderer` (владелец `grafana-image-renderer:grafana-image-renderer`); `README.gentoo` и `LICENSE` в `/usr/share/doc/${PF}/`

### Requirement: Безопасная конфигурация по умолчанию и стабильная поверхность для downstream

Заглушка `/etc/grafana-image-renderer/config.yaml` SHALL содержать safe-дефолты: слушатель только loopback (`127.0.0.1:8001`; апстримовский дефолт `:8081` MUST NOT использоваться), дефолтный токен `-` (клиент шлёт `X-Auth-Token`; совпадает с дефолтом `[rendering] renderer_token` у Grafana), путь браузера `/usr/bin/google-chrome-stable`. Файл SHALL быть под CONFIG_PROTECT: правки downstream-роли выживают обновления пакета.

#### Scenario: Сервис слушает только loopback при дефолтном конфиге

- **GIVEN** пакет установлен, заглушка не изменена downstream'ом; юнит задаёт `WorkingDirectory=/etc/grafana-image-renderer` и `Environment=HOME=/var/lib/grafana-image-renderer` (апстрим ищет конфиг в рабочей директории процесса; флага `--config` нет)
- **WHEN** сервис запущен и с соседнего хоста сети выполняется подключение к порту 8001 хоста
- **THEN** соединение отклоняется; запрос к `http://127.0.0.1:8001` с того же хоста succeeds

#### Scenario: Правки downstream-роли выживают обновление пакета

- **WHEN** downstream-роль перезаписала `/etc/grafana-image-renderer/config.yaml`, затем пакет обновлён
- **THEN** изменённый файл сохранён (CONFIG_PROTECT), сервис при следующем старте использует его значения

### Requirement: Зависимость браузера без display-сервера

Пакет SHALL объявлять `www-client/google-chrome` в RDEPEND. Дерево зависимостей пакета MUST NOT вводить X-сервер (`x11-base/xorg-server`), Wayland, WM/DE — ограничение оператора; X11-клиентские библиотеки, gtk+, mesa, AT-libs допустимы. `net-print/cups` (жёсткий RDEPEND google-chrome) — побочная находка к сведению оператора; merge пакета MUST NOT включать принт-демон.

#### Scenario: Проверка дерева зависимостей

- **WHEN** выполняется `emerge -pv app-admin/grafana-image-renderer`
- **THEN** в транзакции присутствуют `www-client/google-chrome` и acct-пара; `x11-base/xorg-server`, `dev-libs/wayland*`, `x11-wm/*`, `gui-apps/*` отсутствуют

### Requirement: Сервисный пользователь и группа

Оверлей SHALL предоставлять пользователя `grafana-image-renderer` (shell `/sbin/nologin`, home `/var/lib/grafana-image-renderer`, динамический id) и группу `grafana-image-renderer` (динамический id); `acct-user` SHALL зависеть от `acct-group`; основной пакет SHALL объявлять `acct-user` в RDEPEND и BDEPEND.

#### Scenario: Атрибуты пользователя

- **WHEN** установлены `acct-user/grafana-image-renderer` и `acct-group/grafana-image-renderer`
- **THEN** пользователь имеет shell `/sbin/nologin`, home `/var/lib/grafana-image-renderer`, входит в группу `grafana-image-renderer`; каталог `/var/lib/grafana-image-renderer` принадлежит `grafana-image-renderer:grafana-image-renderer` и доступен на запись процессу сервиса (профиль Chromium)

### Requirement: Юнит устанавливается, но не включается автоматически

Юнит SHALL запускать сервис от `grafana-image-renderer:grafana-image-renderer` с `ExecStart=/usr/bin/grafana-image-renderer server`, `Restart=on-failure`, порядком после сети и `WantedBy=multi-user.target`. Пакет MUST NOT включать юнит в автозагрузку и MUST NOT запускать сервис. `pkg_postinst` SHALL выводить путь конфига и команду включения.

#### Scenario: Установка без запуска

- **WHEN** пакет merge-ится (или binpkg установлен)
- **THEN** юнит присутствует и не enabled, процесс сервиса не запущен; вывод `pkg_postinst` содержит путь `/etc/grafana-image-renderer/config.yaml` и команду `systemctl enable --now grafana-image-renderer`
