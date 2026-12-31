# searxng-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакета `net-misc/searxng` и его компаньонов (`net-misc/curl-impersonate`, `dev-python/curl-cffi`, `dev-python/whitenoise`, `acct-user/searxng`, `acct-group/searxng`) в оверлее `babylon_5`: что устанавливается из git-исходников апстрима, какой WSGI-сервер исполняет приложение и как выбирается, какая конфигурационная поверхность и безопасные дефолты предоставляются (loopback, CONFIG_PROTECT, secret_key), какие пользователь/группа/пути обеспечивает пакет, как ограничен состав зависимостей (ровно один WSGI-сервер, демонобразных бэкендов нет). Пакет live (9999): апстрим не поставляет тегов, релизов и VERSION-файла.

## Requirements

### Requirement: Пакеты доступны из оверлея

Оверлей `babylon_5` SHALL предоставлять live-пакет `net-misc/searxng-9999` (`KEYWORDS=""`, `PROPERTIES="live"`, `SLOT="0"`, `LICENSE="AGPL-3+"`, `git-r3` на апстрим `searxng/searxng`) и компаньоны, отсутствующие в `::gentoo`: `net-misc/curl-impersonate-2.3.1`, `dev-python/curl-cffi-0.17.0`, `dev-python/whitenoise-6.12.0` (импорт из guru дословно).

#### Scenario: Установка из оверлея

- **WHEN** пользователь с подключённым оверлеем `babylon_5` принимает ключевые слова live-эбилда (конвенция `KEYWORDS=""`) и выполняет `emerge net-misc/searxng`
- **THEN** Portage клонирует апстрим, подтягивает компаньоны из `babylon_5` (curl-impersonate, curl-cffi, whitenoise), acct-пара из оверлея и Python-зависимости из `::gentoo`; установка завершается без ошибок

#### Scenario: Контроль Manifest'ов

- **WHEN** Manifest'ы всех шести каталогов (searxng, curl-impersonate, curl-cffi, whitenoise, acct-user, acct-group) обработаны Portage
- **THEN** записи EBUILD/DIST соответствуют файлам; DIST-записи импортированных компаньонов совпадают с исходниками guru; расхождений нет

### Requirement: Метаданные пакета

`metadata.xml` пакета SHALL содержать `<remote-id type="github">searxng/searxng</remote-id>` и описания USE-флагов `gunicorn`/`uwsgi`, согласованные с `profiles/use.local.desc`.

#### Scenario: Проверка метаданных

- **WHEN** `metadata.xml` обработан (`xmllint --noout`, pkgcheck)
- **THEN** remote-id соответствует апстриму, описания флагов совпадают с записями `profiles/use.local.desc`

### Requirement: Варианты сборки — строгая развилка WSGI-сервера

Пакет SHALL объявлять `IUSE="gunicorn uwsgi"` (плюс `test` от `distutils_enable_tests pytest`) и `REQUIRED_USE="^^ ( gunicorn uwsgi )"`; оверлей SHALL задавать дефолт `gunicorn` в `profiles/package.use`. При `gunicorn` RDEPEND SHALL включать `www-servers/gunicorn`, при `uwsgi` — `www-servers/uwsgi`; ровно один из них MUST присутствовать в транзакции. Комбинации «оба» и «ни одного» MUST отклоняться на разрешении USE.

#### Scenario: Дефолтная сборка

- **WHEN** выполняется `emerge --pretend net-misc/searxng` без явных USE-флагов
- **THEN** в транзакции присутствует `www-servers/gunicorn`, `www-servers/uwsgi` отсутствует

#### Scenario: Выбор uwsgi

- **WHEN** пользователь ставит `net-misc/searxng uwsgi` (или `-gunicorn uwsgi` в use-flags)
- **THEN** в транзакции присутствует `www-servers/uwsgi`, `www-servers/gunicorn` отсутствует

#### Scenario: Некорректная комбинация отклоняется

- **WHEN** пользователь пытается установить пакет с `USE="gunicorn uwsgi"` или `USE="-gunicorn -uwsgi"`
- **THEN** Portage отклоняет разрешение с сообщением о требовании `^^ ( gunicorn uwsgi )`

### Requirement: Состав устанавливаемых файлов

Пакет SHALL устанавливать: Python-модуль `searx` (site-packages) и console-script `/usr/bin/searxng-run` (entry-point апстрима; сервисом не используется — юнит исполняет WSGI-приложение через выбранный сервер); `/etc/searxng/settings.yml` (0640, группа `searxng`, CONFIG_PROTECT); systemd-юнит; каталог `/var/lib/searxng` (keepdir, владелец `searxng:searxng`); документацию `README.gentoo` и LICENSE. Каталог `/var/log/searxng` пакет MUST NOT создавать (логирование в journald).

#### Scenario: Проверка состава после сборки

- **WHEN** после `emerge --buildpkgonly` архив binpkg inspected (состав установки сверен с этим требованием)
- **THEN** присутствуют: Python-модули `searx` и console-script `searxng-run`; `/etc/searxng/settings.yml` (0640, группа `searxng`); юнит `searxng.service`; `/var/lib/searxng` (владелец `searxng:searxng`); `README.gentoo` и LICENSE в `/usr/share/doc/${PF}/`; `/var/log/searxng` отсутствует

### Requirement: Приложение исполняется WSGI-сервером, юнит указывает путь настроек

Юнит SHALL исполнять WSGI-приложение `searx.webapp:app` через сервер, выбранный USE-флагом (при `gunicorn` — воркеры gthread с threads; gevent-воркеры MUST NOT использоваться), с bind только на loopback `127.0.0.1:8888`, и SHALL задавать `Environment=SEARXNG_SETTINGS_PATH=/etc/searxng`. Dev-сервер (`searx.webapp:run`) MUST NOT быть точкой входа юнита.

#### Scenario: ExecStart соответствует выбранному серверу

- **WHEN** пакет установлен с дефолтным `gunicorn`
- **THEN** `ExecStart` юнита исполняет `gunicorn` с приложением `searx.webapp:app`, bind `127.0.0.1:8888`, воркеры gthread; при `uwsgi` — исполняет `uwsgi` с тем же приложением и bind

#### Scenario: Настройки читаются из /etc/searxng

- **WHEN** сервис запущен юнитом
- **THEN** приложение загружает настройки из `/etc/searxng` через `SEARXNG_SETTINGS_PATH` (не через недокументированный fallback и не из CWD)

#### Scenario: Атрибуты юнита

- **WHEN** inspected установленный юнит `searxng.service`
- **THEN** присутствуют `User`/`Group=searxng`, `WorkingDirectory=/var/lib/searxng`, `Restart=on-failure`, порядок после сети (`After=network-online.target`), `WantedBy=multi-user.target`

### Requirement: Безопасная конфигурация по умолчанию и стабильная поверхность

Заглушка `/etc/searxng/settings.yml` SHALL содержать `use_default_settings: true`, плейсхолдер `server.secret_key` с комментарием и `server.limiter: false`, и SHALL быть под CONFIG_PROTECT. Пакет MUST NOT генерировать секрет при сборке и MUST NOT править конфиг в `pkg_postinst`; `pkg_postinst` SHALL предупреждать о незаменённом `secret_key` и приводить команду генерации ключа.

#### Scenario: Правки конфига выживают обновление пакета

- **WHEN** пользователь отредактировал `/etc/searxng/settings.yml`, затем пакет обновлён
- **THEN** изменённый файл сохранён (CONFIG_PROTECT), сервис при следующем старте использует его значения

#### Scenario: Предупреждение про secret_key

- **WHEN** пакет merge-ится (или binpkg установлен)
- **THEN** вывод `pkg_postinst` содержит путь `/etc/searxng/settings.yml`, предупреждение о незаменённом `secret_key` и команду генерации ключа

#### Scenario: Safe-failure при незаменённом ключе

- **GIVEN** `settings.yml` с плейсхолдером `ultrasecretkey`, сервис не модифицировался
- **WHEN** выполнен запуск сервиса в таком состоянии
- **THEN** процесс завершается с понятной ошибкой (`init()` апстрима отказывается стартовать), а не стартует с дефолтным секретом

### Requirement: Сервисный пользователь и группа

Оверлей SHALL предоставлять пользователя `searxng` (shell `/sbin/nologin`, home `/var/lib/searxng`, динамический id) и группу `searxng` (динамический id); `acct-user` SHALL зависеть от `acct-group`; основной пакет SHALL объявлять `acct-user/searxng` в RDEPEND и BDEPEND (fowners резолвит пользователя на этапе сборки).

#### Scenario: Атрибуты пользователя

- **WHEN** установлены `acct-user/searxng` и `acct-group/searxng`
- **THEN** пользователь имеет shell `/sbin/nologin`, home `/var/lib/searxng`, входит в группу `searxng`; каталог `/var/lib/searxng` принадлежит `searxng:searxng`

### Requirement: Юнит устанавливается, но не включается автоматически

Пакет MUST NOT включать юнит в автозагрузку и MUST NOT запускать сервис. `pkg_postinst` SHALL выводить команду включения (`systemctl enable --now searxng`), путь конфига и указатель на `README.gentoo` (включая пример nginx vhost).

#### Scenario: Установка без запуска

- **WHEN** пакет merge-ится (или binpkg установлен)
- **THEN** юнит присутствует и не enabled, процесс сервиса не запущен; вывод `pkg_postinst` содержит команду включения и путь конфига

### Requirement: Дерево зависимостей без демонобразных бэкендов

RDEPEND пакета SHALL покрывать контракту `requirements.txt` апстрима плюс условный WSGI-сервер; MUST NOT включать демоны-бэкенды (`dev-db/valkey`, `dev-db/redis`, серверы СУБД) и MUST NOT объявлять не импортируемые кодом зависимости (`httpx`, `httpx-socks`).

#### Scenario: Проверка дерева зависимостей

- **WHEN** выполняется `emerge --pretend net-misc/searxng`
- **THEN** в транзакции присутствуют acct-пара, trio компаньонов (curl-impersonate, curl-cffi, whitenoise) из `babylon_5` и ровно один WSGI-сервер; `dev-db/valkey`, `dev-db/redis`, серверы СУБД, `dev-python/httpx`, `dev-python/httpx-socks` отсутствуют

#### Scenario: Кэш приложения не требует внешнего сервера

- **GIVEN** пакет установлен, `limiter: false` в настройках
- **THEN** кэш движков и фавиконок работает на SQLite (стандартный модуль Python), valkey-сервер для работы приложения не нужен
