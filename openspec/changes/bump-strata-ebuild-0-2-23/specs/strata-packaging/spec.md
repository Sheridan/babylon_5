# Spec Delta

## Modified Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/strata` версии 0.2.23 (исходный тег `v0.2.23`) с корректным Manifest, лицензией MIT и KEYWORDS `~amd64`, собираемый из исходников GitHub без бинарных поставок.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/strata`
- **THEN** Portage находит пакет `app-ai/strata-0.2.23`, скачивает исходный архив по SRC_URI и установка завершается без ошибок

### Requirement: Документация согласована с комплектом и обновлением
README пакета MUST NOT противоречить устанавливаемому комплекту: описание сервиса соответствует `strata@.service` и per-instance `daemon.conf`; упоминания несуществующих файлов и удалённых статических артефактов (общий `strata.service`, `/etc/strata/strata.json`) в настоящем времени отсутствуют; пути-примеры соответствуют устанавливаемым; поведение `/etc/strata` при обновлении (CONFIG_PROTECT, новые варианты как `._cfg*`) описано.

#### Scenario: Кросс-проверка документов
- **WHEN** сопоставить README.gentoo с установленным `strata@.service`, `/etc/strata/instances.d/model-instance.conf` и устанавливаемыми model-инструментами (`strata-list-available`, `strata-download-model`, `strata-list-installed`, `strata-models-inspect`, `strata-rm-model`, `/usr/lib/strata/engine-register`)
- **THEN** адреса, порты, пути конфигов и каталогов инстансов описаны одинаково, ссылки на несоздаваемые файлы отсутствуют

#### Scenario: Раздел про сервис описывает инстансы моделей
- **WHEN** открыть в README.gentoo раздел про systemd-сервис
- **THEN** описаны инстанс `strata@<id>`, `EnvironmentFile` инстанса `/etc/strata/<id>/daemon.conf`, ран-конфиг `/var/lib/strata/<id>/strata-<id>.json` и то, что пакет ничего не включает и не запускает сам; `systemctl`-команды упоминают только инстансы (`strata@…`)

#### Scenario: Удалённые артефакты не выдаются за установленные
- **WHEN** найти в README.gentoo упоминания `strata.service`, `/etc/strata/strata.json` и `STRATA_CONFIG`
- **THEN** ни одно из них не описывается как устанавливаемый файл (ссылка допустима только как заметка о миграции со старой установки)

#### Scenario: Пути-примеры соответствуют версии пакета
- **WHEN** сравнить примеры путей лицензий и документации в README.gentoo с фактическим `PF` пакета
- **THEN** номер версии в примерах совпадает с версией эбилда (каталог вида `/usr/share/licenses/strata-<PV>/`)

#### Scenario: Сохранение правок при обновлении
- **WHEN** пользователь отредактировал `/etc/strata/instances.d/model-instance.conf` и затем обновил пакет
- **THEN** отредактированный файл сохранён, новый вариант установлен рядом как `._cfg*`, README описывает процедуру слияния через `etc-update`/`dispatch-conf`
