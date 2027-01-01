# Spec Delta

## MODIFIED Requirements

### Requirement: Управление моделями по образцу app-ai/basalt
Инструменты `basalt-ampere-{list-available,download-model,list-installed,models-inspect,rm-model}`
SHALL работать с каталогом `/opt/basalt-ampere/docs/models/models.json` установленного дерева
(хелпер `basalt-catalog`) и маркером скомпилированных архитектур
`/usr/lib/basalt-ampere/built-models`, который пишет эбилд из USE-флагов при merge;
скачивание pack'ов — curl с resume и `HF_TOKEN`; репозитории хаба
вне каталога — по явному запросу (`--live`/`--packs` списка, `<owner/name>|URL`).

#### Scenario: Полный список с отметкой BUILT
- **WHEN** администратор выполняет `basalt-ampere-list-available`
- **THEN** вывод содержит все 15 записей каталога с отметкой `BUILT` по маркеру
  `/usr/lib/basalt-ampere/built-models` и завершается кодом 0

#### Scenario: Гейт незалинкованной архитектуры
- **WHEN** выполняется `basalt-ampere-download-model <id>` для модели, архитектура которой
  исключена из сборки (USE-флаг выключен)
- **THEN** скрипт отклоняет скачивание с сообщением о необходимости пересборки пакета —
  до каких-либо сетевых запросов и создания каталогов

#### Scenario: Имена pack'ов вне каталога
- **WHEN** запись каталога не несёт поля `packs` (каталог форка 0.12.0 несёт его у 14 из 15
  моделей; без поля — например, GLM-5.3-Flash), а у модели есть репозиторий Hugging Face
- **THEN** `basalt-ampere-download-model` перечисляет `*.basalt`-файлы репозитория через
  tree API хаба (от меньшего к большему) и применяет тот же выбор, resume и токен; явный
  `--pack FILE` принимается даже при сбое перечисления

#### Scenario: Список хаба с --live
- **WHEN** администратор выполняет `basalt-ampere-list-available --live [фильтр]`
- **THEN** вывод содержит секцию каталога и секцию хаба (поиск `Basalt`, top-100 по числу
  загрузок, один запрос): каждый репозиторий с `.basalt`-файлами — REPO, SLUG, BASE
  (каталожная модель или `-`), BUILT по её архитектуре, число PACKS, VARIANT
  (abliterated/uncensored/stq/unbound), INSTALLED; репозитории каталога не дублируются;
  фильтр применяется к обеим секциям; rc 1 — только если ничего не нашлось ни там, ни там

#### Scenario: Имена паков с --packs
- **WHEN** список запускается с `--packs` (с `--live` или без)
- **THEN** под каждой строкой печатаются имена pack-файлов с отступом (каталог — из
  models.json, хаб — из уже полученного списка запроса; повторных запросов к хабу нет)

#### Scenario: Хаб недоступен в режиме --live
- **WHEN** запрос к хабу не удался (нет сети, 429, ошибка API)
- **THEN** инструмент печатает предупреждение в stderr, выводит секцию каталога и
  завершается кодом 0

#### Scenario: Установка из репозитория Hugging Face
- **WHEN** выполняется `basalt-ampere-download-model <owner>/<name>` (или URL репозитория)
- **THEN** инстанс живёт в `/var/lib/basalt-ampere/<slug>/`, slug производен от имени
  репозитория (trailing-токен `-basalt` срезан); BUILT `no` отклоняет до скачивания
  (сообщение с USE-флагом пересборки), `?` — предупреждает и продолжает (движок
  проверяет пак при загрузке); выбор pack'ов, resume и токен — как для каталожных
  моделей; при совпавшем BASE serving-дефолты (kv/context) берутся из рекомендаций
  каталога этой модели

#### Scenario: Инстанс и сервис
- **WHEN** pack скачан (`basalt-ampere-download-model <id>` или `<owner>/<name>`)
- **THEN** инстанс живёт в `/var/lib/basalt-ampere/<slug>/` (pack + свой run-конфиг), env-файл
  в `/etc/basalt-ampere/<slug>/daemon.conf`, юнит `basalt-ampere@<slug>` merge'ом не включается
  и не запускается (доктрина no-auto-enable)