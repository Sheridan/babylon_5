# basalt-ampere-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакета `app-ai/basalt-ampere` в оверлее `babylon_5`: сборка
C++-движка и Python-сервера форка Basalt-Ampere из исходников с фиксированной CUDA-архитектурой
sm_86 и выбором моделей USE-флагами, офлайн-сборка без uv/pip, размещение дерева
`/opt/basalt-ampere` в layout релизного архива форка, параллельное соседство с `app-ai/basalt`
(отдельные пути, без blocker'ов), управление моделями (`basalt-ampere-*` инструменты, инстансы,
сервис `basalt-ampere@`) и рантайм-зависимости без бандла GPU-библиотек.

## Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/basalt-ampere` версии `0.12.0_p4`
(исходный тег апстрима-форка `v0.12.0-ampere.4`; маппинг `<base>_p<rev>` ↔
`v<base>-ampere.<rev>` документируется в эбилде) с корректным Manifest, лицензией
`MIT NVIDIA-CUDA`, `RESTRICT="bindist mirror"` и `KEYWORDS="~amd64"`, собираемый из исходников
GitHub без бинарных поставок.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/basalt-ampere`
- **THEN** Portage находит пакет `app-ai/basalt-ampere-0.12.0_p4`, скачивает исходный архив тега
  `v0.12.0-ampere.4` по SRC_URI и установка завершается без ошибок

### Requirement: Набор моделей выбирается USE-флагами
Пакет SHALL передавать включённые USE-флаги моделей (`qwen4exp`, `deepseek41`, `qwen35`,
`qwen35moe`, `hy4flash`, `inkling2`, `ernie55`, `gemma4`, `glm5next`, `mistral5`, `museglimmer`)
в `BASALT_MODELS` сборки CMake; имя каждого флага совпадает с id модели апстрима-форка.
Оверлей SHALL включать все флаги по умолчанию через `profiles/package.use`, КРОМЕ `qwen35moe`
(deprecated; преемник `qwen4exp`). Peer-флаги
(`peer-ada`, `peer-ampere`) в пакет НЕ вводятся: сборки форка идут только под sm_86.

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

### Requirement: CUDA-архитектура фиксирована sm_86
Пакет SHALL конфигурировать сборку с `-DCMAKE_CUDA_ARCHITECTURES=86` (релизная идентичность
форка; `cmake/target_arch.cmake` форка принимает 80/86/89/120/121, дефолт 120 — передача явная).
Сборка GCC ≥ 13 с host-проходом nvcc ≤ ceiling из `crt/host_config.h` установленного тулкита
(выбор последнего слота `gcc-${CHOST}` в диапазоне, override `BASALT_CUDA_HOST_GCC`).

#### Scenario: Конфигурация под Ampere
- **WHEN** пакет настраивается (`src_configure`)
- **THEN** в логе configure печатается `basalt: CUDA arch 86`, а бинарники собираются для
  compute capability 8.6 (RTX 30-series / RTX A-series; по README форка — также запуск на Ada sm_89)

### Requirement: Сборка не использует сеть
Сборка пакета MUST NOT обращаться в сеть: Python-окружение uv SHALL быть отключено
(`-DBASALT_PYTHON_ENV=OFF`), апстрим-сборка форка ничего не скачивает (ggml/llama.cpp-код
вендорен в дереве), исходный архив — единственный distfile.

#### Scenario: Сборка в сетевой песочнице Portage
- **WHEN** пакет собирается с отключённым сетевым доступом (`FEATURES=-network`)
- **THEN** конфигурация и компиляция завершаются успешно, загрузка uv не происходит

### Requirement: Дерево ставится в /opt/basalt-ampere в layout релиза
Пакет SHALL устанавливать собранное дерево в `/opt/basalt-ampere` по составу релизного архива
форка (`tools/package_release.py`), сохраняя `bin/` и `serve/`/`data/` соседями (иначе
`basalt serve` не находит сервер). Каталог `bin/` сборки SHALL не перезаписывать каталог `bin/`
исходного дерева (`-DBASALT_BIN_DIR`). GPU-библиотеки в дерево MUST NOT копироваться.

#### Scenario: Запуск сервера из установленного дерева
- **WHEN** после установки выполняется `/usr/bin/basalt-ampere serve --config <файл>`
- **THEN** бинарник находит `serve/` и `data/` как соседей своего `bin/` и запускает Python-сервер

#### Scenario: Состав устанавливаемых файлов
- **WHEN** инспектируется бинарный пакет или смёрженное дерево `/opt/basalt-ampere`
- **THEN** присутствуют `bin/` (четыре исполняемых файла), `serve/` (без `tests/`), `data/`
  (профили экспертов, draft-vocab, bench-фикстуры, `flags.toml`, без `min-driver.txt`), три
  файла `tools/`, `docs/` (без web-only подкаталогов `img/community/assets`), `pyproject.toml`,
  `uv.lock`, лицензии и README, а исходное дерево `$S` не содержит установленных артефактов сборки

### Requirement: Параллельное соседство с app-ai/basalt
Пакет SHALL устанавливаться одновременно с `app-ai/basalt` без пересечений путей и без
взаимных blocker'ов: дерево `/opt/basalt-ampere`, wrapper `/usr/bin/basalt-ampere`, юнит
`basalt-ampere@.service`, state `/var/lib/basalt-ampere` и `/etc/basalt-ampere`, хелпер и
маркер `/usr/lib/basalt-ampere/`.

#### Scenario: Совместная установка обоих пакетов
- **WHEN** на хосте установлены `app-ai/basalt` и `app-ai/basalt-ampere`
- **THEN** ни один файл не принадлежит обоим пакетам, `emerge` обоих проходит без коллизий,
  `basalt` и `basalt-ampere` — разные обёртки в `/usr/bin`, state-каталоги разделены

#### Scenario: Пользователь сервиса переиспользуется
- **WHEN** инспектируется зависимости и установка пакета
- **THEN** сервис работает под `basalt` (`acct-user/basalt` + `acct-group/basalt` в `DEPEND`
  и `RDEPEND`, новых acct-пакетов нет), а `/var/lib/basalt-ampere` принадлежит `basalt:basalt`
  (режим 0750)

### Requirement: Интерпретатор сервера — системный python
Пакет SHALL связывать `/opt/basalt-ampere/.venv/bin/python` symlink'ом на интерпретатор,
выбранный эбилдом (python-single-r1, `python3_{13..14}`; форк: `>=3.12,<3.15`), чтобы
`basalt serve` и `basalt doctor` нашли его без аргументов. Python-зависимости сервера
(`numpy`, `jinja2`, `markupsafe`, `regex`, `pyyaml`, `tqdm`, `pillow`, `pypdf`, `psutil` —
ровно набор `pyproject.toml` форка) SHALL ставиться из `::gentoo` через RDEPEND; pip/venv
при установке MUST NOT использоваться.

#### Scenario: doctor видит зависимости
- **WHEN** после установки выполняется `basalt-ampere doctor` (или `serve` с этим деревом)
- **THEN** проверка Python-пакетов проходит через symlink'нутый интерпретатор без сообщений
  об отсутствующих модулях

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

### Requirement: Рантайм без бандла GPU-библиотек
Пакет MUST NOT копировать CUDA-библиотеки в устанавливаемое дерево: cudart линкуется
статически самим апстримом, cuBLAS/cuBLASLt загружаются из системы при первом использовании.
RDEPEND SHALL включать `>=dev-util/nvidia-cuda-toolkit-13` (поставщик `libcublas.so.13`),
а `files/README.gentoo` SHALL документировать требование GPU Ampere sm_86 и драйвера ≥ R580
(`data/min-driver.txt` форка).

#### Scenario: Проверка состава на GPU-библиотеки
- **WHEN** инспектируется установленное дерево `/opt/basalt-ampere`
- **THEN** в нём отсутствуют `libcudart*`/`libcublas*`; рантайм находит cuBLAS через систему
  (loader cache / RUNPATH тулкита)
