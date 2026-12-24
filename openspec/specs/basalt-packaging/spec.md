# basalt-packaging Specification

## Purpose

Определяет наблюдаемое поведение пакета `app-ai/basalt` в оверлее `babylon_5`: сборка C++-движка
и Python-сервера из исходников с выбором моделей USE-флагами, офлайн-сборка без uv/pip, размещение
дерева в `/opt/basalt` в layout релизного архива апстрима и рантайм-зависимости без бандла GPU-библиотек.

## Requirements

### Requirement: Пакет доступен из оверлея
Оверлей `babylon_5` SHALL предоставлять пакет `app-ai/basalt` версии 0.11.0 (исходный тег `v0.11.0`)
с корректным Manifest, лицензией `MIT NVIDIA-CUDA`, `RESTRICT="bindist mirror"` и `KEYWORDS="~amd64"`,
собираемый из исходников GitHub без бинарных поставок.

#### Scenario: Установка из оверлея
- **WHEN** пользователь с подключённым оверлеем `babylon_5` выполняет `emerge app-ai/basalt`
- **THEN** Portage находит пакет `app-ai/basalt-0.11.0`, скачивает исходный архив по SRC_URI
  и установка завершается без ошибок

### Requirement: Набор моделей выбирается USE-флагами
Пакет SHALL передавать включённые USE-флаги моделей (`qwen4exp`, `deepseek41`, `qwen35`, `qwen35moe`,
`hy4flash`, `inkling2`, `ernie55`, `gemma4`, `glm5next`, `mistral5`, `museglimmer`) в `BASALT_MODELS`
сборки CMake; имя каждого флага совпадает с id модели апстрима. Оверлей SHALL включать все флаги
по умолчанию через `profiles/package.use`; хост MUST иметь возможность урезать набор в своём
`package.use`. Исключённая модель не компилируется и не линкуется в движок.

#### Scenario: Дефолтная сборка
- **WHEN** пакет собирают без правок `package.use`
- **THEN** все 11 архитектур компилируются (`BASALT_MODELS=all`-эквивалент) и движок знает все модели

#### Scenario: Урезанный набор
- **WHEN** пользователь выставляет `app-ai/basalt -deepseek41` в своём `package.use`
- **THEN** сборка завершается быстрее (источники DeepSeek не компилируются), а pack архитектуры
  `deepseek41` при запуске отклоняется движком с указанием пересобрать без этого флага

### Requirement: Сборка не использует сеть
Сборка пакета MUST NOT обращаться в сеть: Python-окружение uv SHALL быть отключено
(`-DBASALT_PYTHON_ENV=OFF`), апстрим-сборка ничего не скачивает (ggml/llama.cpp-код вендорен
в дереве), исходный архив — единственный distfile.

#### Scenario: Сборка в сетевой песочнице Portage
- **WHEN** пакет собирается с отключённым сетевым доступом (`FEATURES=-network`)
- **THEN** конфигурация и компиляция завершаются успешно, загрузка uv не происходит

### Requirement: Дерево ставится в /opt/basalt в layout релиза
Пакет SHALL устанавливать собранное дерево в `/opt/basalt` по составу релизного архива апстрима
(`tools/package_release.py`), сохраняя `bin/` и `serve/`/`data/` соседями (иначе `basalt serve`
не находит сервер). Каталог `bin/` сборки SHALL не перезаписывать каталог `bin/` исходного дерева
(`-DBASALT_BIN_DIR`).

#### Scenario: Запуск сервера из установленного дерева
- **WHEN** после установки выполняется `/usr/bin/basalt serve --config <файл>`
- **THEN** бинарник находит `serve/` и `data/` как соседей своего `bin/` и запускает Python-сервер

#### Scenario: Состав устанавливаемых файлов
- **WHEN** инспектируется бинарный пакет или смёрженное дерево `/opt/basalt`
- **THEN** присутствуют `bin/` (четыре исполняемых файла), `serve/`, `data/` (профили экспертов,
  draft-vocab, bench-фикстуры, `flags.toml`), три файла `tools/`, `docs/` (без web-only
  подкаталогов), `pyproject.toml`, `uv.lock`, лицензии и README, а исходное дерево `$S`
  не содержит установленных артефактов сборки

### Requirement: Интерпретатор сервера — системный python
Пакет SHALL связывать `/opt/basalt/.venv/bin/python` symlink'ом на интерпретатор, выбранный
ebuild'ом (python-single-r1, `python3_{13..14}`), чтобы `basalt serve` и `basalt doctor` нашли
его без аргументов. Python-зависимости сервера (`numpy`, `jinja2`, `markupsafe`, `regex`, `pyyaml`,
`tqdm`, `pillow`, `pypdf`, `psutil`) SHALL ставиться из `::gentoo` через RDEPEND; pip/venv
при установке MUST NOT использоваться.

#### Scenario: doctor видит зависимости
- **WHEN** после установки выполняется `basalt doctor`
- **THEN** проверка Python-пакетов проходит через symlink'нутый интерпретатор без сообщений
  об отсутствующих модулях

### Requirement: Рантайм без бандла GPU-библиотек
Пакет MUST NOT копировать CUDA-библиотеки в устанавливаемое дерево: cudart линкуется статически
самим апстримом, cuBLAS/cuBLASLt загружаются из системы при первом использовании. RDEPEND
SHALL включать `>=dev-util/nvidia-cuda-toolkit-13` (поставщик `libcublas.so.13`), а `files/README.gentoo`
SHALL документировать требование драйвера ≥ R580 (`data/min-driver.txt` апстрима).

#### Scenario: Дерево не содержит GPU-библиотек
- **WHEN** инспектируется установленное дерево `/opt/basalt` (`find -name 'libcublas*' -o -name 'libcudart*'`)
- **THEN** каталог GPU-библиотек пуст, а `ldd` бинарников не ссылается на пути внутри дерева

### Requirement: Peer-ядра и видео — опции
Пакет SHALL отображать USE-флаги `peer-ada`/`peer-ampere` в опции CMake `PEER_ADA`/`PEER_AMPERE`
(peer-ядра expert-tier для карт Ada sm_89 и Ampere sm_80/86; дефолты апстрима — off). Флаг `ffmpeg`
SHALL влиять только на RDEPEND (`media-video/ffmpeg`): видео декодируется dlopen'ом в рантайме
и на сборку не влияет.

#### Scenario: Сборка с peer-ядрами
- **WHEN** пакет собирают с `USE=peer-ada`
- **THEN** конфигурация CMake получает `-DPEER_ADA=ON` и сборка завершается успешно

#### Scenario: Видео без флага ffmpeg
- **WHEN** пакет установлен с `USE=-ffmpeg` и в чат отправляется видео
- **THEN** сервер сообщает об отсутствующем FFmpeg (рантайм-проверка апстрима), сборка при этом
  не затронута