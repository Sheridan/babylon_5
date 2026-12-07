# Proposal

## Why

Project Maya (https://github.com/mw00/project-maya) — локальный LLM-стек (потомок Strata, отпочковался от него под MIT): C++ движки для огромных MoE-моделей с выгрузкой экспертных слоёв в RAM/SSD, веб-дашборд и OpenAI-/Anthropic-совместимый API на localhost. Сегодня он ставится только «из своей папки» (`git clone && ./setup.sh`), что несовместимо с моделью Gentoo: upstream сам тянет pip-пакеты, исходники llama.cpp и собирает движок при первом запуске. Пользователю нужен пакет, целиком собираемый и управляемый Portage, по образцу уже сделанного в оверлее `app-ai/strata`.

## What Changes

- Новый пакет `app-ai/maya` (ebuild + Manifest) версии 1.1.90 (тег `v1.1.90`), лицензия MIT, KEYWORDS `~amd64`; дерево программы ставится в `/opt/maya` (upstream предполагает записываемое дерево: файлы измерений пишутся в `data/`).
- Сборка C++-движков (CMake ≥ 3.24, C++20) с GPU-бэкендами через USE-флаги `cuda`/`hip` (взаимоисключающие — CMake upstream отказывает обоим сразу), обязательно `MAYA_PREFILL_MMQ=ON` при HIP; целевые CUDA-архитектуры — по видеокарте этой машины (тот же механизм pkg_pretend, что у strata); `MAYA_PORTABLE=ON` — базовый AVX2 для ggml, собственные AVX-512-ядра Maya выбираются в рантайме.
- Второй SRC_URI: checkout llama.cpp на пиннутом коммите `3cf03257…` — ggml из него собирается статически (`-DMAYA_GGML_DIR`, иначе CMake делает FetchContent-клон в обход песочницы), python-часть `gguf-py` ставится в дерево пакета.
- Опциональный флаг `vision`: кодировщик изображений `maya-vision` (mtmd из llama.cpp).
- Python-компоненты (`maya.py`, `serve/`, `tools/`) — системным python без pip/venv: RDEPEND на `dev-python/{numpy,jinja2,regex,pyyaml,tqdm,requests,pillow,psutil,jsonschema}`.
- Движки пред-собираются эбилдом, а билд-штампы Maya засеваются при установке, чтобы headless-режим `maya.py --setup --yes --no-start` не пытался ничего собирать, ставить через pip или качать.
- Средства администрирования моделей по образцу strata: `maya-list-available`, `maya-download-model`, `maya-list-installed`, `maya-models-inspect`, `maya-rm-model`; systemd-шаблон `maya@<модель>`; пользователь `maya`; инстансы в `/var/lib/maya/<модель>`, конфиги в `/etc/maya`; ничего не включается и не стартует автоматически.
- Новые оверлейные пакеты `acct-group/maya` и `acct-user/maya`, правки `profiles/`.
- Вне области этого change: бэкенды SYCL/Intel и Metal, Windows, скачивание самих моделей (десятки–сотни ГБ решаются на хосте), бинарные ebuildы.

## Capabilities

### New Capabilities

- `maya-packaging`: поведение сборки и установки пакета `app-ai/maya` — варианты сборки движков USE-флагами, пиннутая сборка ggml без сети, размещение дерева в `/opt/maya`, состав устанавливаемых файлов и проверяемое поведение после установки без исходного дерева.
- `maya-model-management`: поведение средств администрирования моделей на хосте — каталог доступных моделей, headless-скачивание модели с созданием окружения инстанса, обзор/диагностика/удаление инстансов, шаблон сервиса `maya@<модель>`.

### Modified Capabilities

_(нет — существующие спецификации `strata-*` и `opencode-packaging` не затрагиваются: maya — отдельный пакет с собственными путями и именами скриптов)_

## Impact

- Новые деревья `app-ai/maya/`, `acct-group/maya/`, `acct-user/maya/`; `profiles/` (package.use для `cuda? ( NVIDIA-CUDA )`-лицензий не требуется — лицензия описывается в эбилде; `use.local.desc` для флагов `cuda`/`hip`/`vision`).
- Зависимости Portage-tree: `dev-python/{numpy,jinja2,regex,pyyaml,tqdm,requests,pillow,psutil,jsonschema}`, `>=dev-build/cmake-3.24`, `dev-build/ninja`; условно `cuda? ( >=dev-util/nvidia-cuda-toolkit-12.8 )`, `hip? ( >=dev-util/hip-6 )`.
- `LICENSE="MIT cuda? ( NVIDIA-CUDA )"` и `RESTRICT="cuda? ( bindist mirror )"` — по той же причине, что у strata (EULA-runtimetулкита при бандлинге CUDA-библиотек в рантайме через RDEPEND-тулкит; бандлинг-механику компонентов strata maya не имеет, движки линкуются с `CUDA::cudart` динамически).
- Maya в рантайме читает/пишет своё дерево (`data/hy4-*.txt|bin`, билд-штампы) — поэтому `/opt/maya` с Writeable-for-`maya` каталогом `data/`, а не read-only `/usr/share`; ран-конфиг и состояние сервера при запуске через `--config` лежат рядом с ним (вне дерева), API-ключ инстанса — в `/etc/maya/<модель>/` (0640 root:maya).
- Каталог моделей для `maya-list-available` вычитывается из `maya.py` (вспомогательный скрипт по образцу `strata-catalog`), дублирования каталога в оверлее нет.
