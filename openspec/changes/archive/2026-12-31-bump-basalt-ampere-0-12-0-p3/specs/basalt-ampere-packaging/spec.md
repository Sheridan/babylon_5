# Spec Delta

## MODIFIED Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/basalt-ampere` версии `0.12.0_p3`
(исходный тег апстрима-форка `v0.12.0-ampere.3`; маппинг `<base>_p<rev>` ↔
`v<base>-ampere.<rev>` документируется в эбилде) с корректным Manifest, лицензией
`MIT NVIDIA-CUDA`, `RESTRICT="bindist mirror"` и `KEYWORDS="~amd64"`, собираемый из исходников
GitHub без бинарных поставок.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/basalt-ampere`
- **THEN** Portage находит пакет `app-ai/basalt-ampere-0.12.0_p3`, скачивает исходный архив тега
  `v0.12.0-ampere.3` по SRC_URI и установка завершается без ошибок

### Requirement: Набор моделей выбирается USE-флагами
Пакет SHALL передавать включённые USE-флаги моделей (`qwen4exp`, `deepseek41`, `qwen35`,
`qwen35moe`, `hy4flash`, `inkling2`, `ernie55`, `gemma4`, `glm5next`, `mistral5`, `museglimmer`)
в `BASALT_MODELS` сборки CMake; имя каждого флага совпадает с id модели апстрима-форка.
Оверлей SHALL включать все флаги по умолчанию через `profiles/package.use`, КРОМЕ `qwen35moe`
(deprecated; преемник `qwen4exp`). Peer-флаги (`peer-ada`, `peer-ampere`) в пакет НЕ вводятся:
сборки форка идут только под sm_86.

#### Scenario: Дефолтная сборка
- **WHEN** пакет собирают без правок `package.use`
- **THEN** компилируются 10 архитектур (все кроме deprecated `qwen35moe`), а запись каталога
  Qwen3.6-35B-A3B несёт отметку своего преемника (Qwen4-35B-A3B)

#### Scenario: Урезанный набор
- **WHEN** пользователь выставляет `app-ai/basalt-ampere -deepseek41` в своём `package.use`
- **THEN** сборка завершается быстрее (источники DeepSeek не компилируются), а pack архитектуры
  `deepseek41` при запуске отклоняется движком с указанием пересобрать без этого флага

#### Scenario: Явное включение deprecated-архитектуры
- **WHEN** пользователь выставляет `app-ai/basalt-ampere qwen35moe` в своём `package.use`
- **THEN** архитектура Qwen3.6-35B-A3B компилируется (апстрим принимает deprecated-модели
  явным списком `BASALT_MODELS`), маркер `/usr/lib/basalt-ampere/built-models` её содержит и
  `basalt-ampere-download-model Qwen3.6-35B-A3B` проходит гейт BUILT

### Requirement: Управление моделями по образцу app-ai/basalt
Инструменты `basalt-ampere-{list-available,download-model,list-installed,models-inspect,rm-model}`
SHALL работать с каталогом `/opt/basalt-ampere/docs/models/models.json` установленного дерева
(хелпер `basalt-catalog`) и маркером скомпилированных архитектур
`/usr/lib/basalt-ampere/built-models`, который пишет эбилд из USE-флагов при merge;
скачивание pack'ов с Hugging Face — curl с resume и `HF_TOKEN`.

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

#### Scenario: Инстанс и сервис
- **WHEN** pack скачан (`basalt-ampere-download-model <id>`)
- **THEN** инстанс живёт в `/var/lib/basalt-ampere/<slug>/` (pack + свой run-конфиг), env-файл
  в `/etc/basalt-ampere/<slug>/daemon.conf`, юнит `basalt-ampere@<slug>` merge'ом не включается
  и не запускается (доктрина no-auto-enable)