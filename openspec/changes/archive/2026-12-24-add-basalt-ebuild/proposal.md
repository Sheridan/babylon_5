# Proposal

## Why

Basalt (https://github.com/jesdga95/basalt) — локальный движок инференса LLM (MIT, потомок кода Strata): C++-движок
под NVIDIA Blackwell (sm_120 x64 / sm_121 Arm64) с выгрузкой MoE-экспертов в RAM и Python-сервером
с OpenAI-/Anthropic-совместимым API. Апстрим поставляет только готовые архивы релизов и сборку «из своей папки»
(`cmake --workflow --preset release` + `uv sync`), что несовместимо с моделью Gentoo: uv-окружение с pip-пакетами,
сборка без Portage. Пользователю нужен пакет, целиком собираемый и управляемый Portage, по образцу
уже сделанных в оверлее `app-ai/maya` и `app-ai/strata`.

## What Changes

- Новый пакет `app-ai/basalt` версии 0.11.0 (тег `v0.11.0`), `KEYWORDS="~amd64"` (сборки Arm64 апстрима —
  вне области этого change). **Один ebuild, не семейство**: в отличие от strata, у basalt один бинарник
  движка, бандлится только статический cudart (cuBLAS грузится из системы в рантайме), нетвзаимоисключающих
  движков/геометрий и нет механизма регистрации компонентов — делить не на что (решение D1).
- Состав: C++-движок (`bin/basalt`, `bin/basalt-bench`, `bin/basalt-device`, `bin/basalt-vision`)
  и Python-сервер (`serve/`, `tools/`, `data/`) — ставятся одним деревом `/opt/basalt` в layout
  релизного архива апстрима (`tools/package_release.py`): бинарник `basalt serve` находит `serve/`
  как каталог-родитель своего `bin/`, поэтому разделение на пакеты сломало бы sibling-layout (D4).
- Модели: 11 архитектур компилируются в движок (`BASALT_MODELS`); каждая — USE-флаг с id апстрима
  (`qwen4exp`, `deepseek41`, `qwen35`, `qwen35moe`, `hy4flash`, `inkling2`, `ernie55`, `gemma4`,
  `glm5next`, `mistral5`, `museglimmer`), все включены по умолчанию через `profiles/package.use`;
  хост может урезать тяжёлую сборку (D2).
- Опциональные peer-ядра для не-Blackwell карт как expert-tier: `peer-ada` (sm_89), `peer-ampere`
  (sm_80/86) — дефолты апстрима (off). `ffmpeg` — только RDEPEND (видео декодируется dlopen'ом
  в рантайме, на сборку не влияет).
- Python-часть — системным python без pip/venv: RDEPEND на `dev-python/{numpy,jinja2,markupsafe,
  regex,pyyaml,tqdm,pillow,pypdf,psutil}` (все есть в `::gentoo`); `PYTHON_COMPAT=( python3_{13..14} )`
  (апстрим: ≥3.12 <3.15). Интерпретатор для `serve`/`doctor` — symlink `/opt/basalt/.venv/bin/python`
  на выбранный python (D4).
- Сборка: CMake ≥ 3.24 + Ninja, CUDA-тулкит ≥ 13 (едиственный бэкенд, CPU/HIP-сборок у апстрима нет),
  одна GPU-архитектура 120 (x64; детект карты не нужен — апстрим принимает ровно 120/121),
  `-DBASALT_PYTHON_ENV=OFF` (сборка без сети и без uv), GCC ≥ 13 с ceiling-логикой nvcc (D6, D7).
- `LICENSE="MIT NVIDIA-CUDA"`, `RESTRICT="bindist mirror"` — статический cudart вкладывает код NVIDIA
  в бинарник (прецедент `strata-engine`; `mirror` — атрибут группы лицензий NVIDIA-CUDA, по
  требованию pkgcheck).
- **Управление моделями по образцу strata/maya** (расширение scope по решению пользователя
  24.12.2026: конфиги моделей независимы, юнит — в том же change): каталог апстрима
  `docs/models/models.json` (машиночитаемый, «for programs to read») + хелпер `basalt-catalog`;
  инструменты `basalt-list-available`, `basalt-download-model`, `basalt-list-installed`,
  `basalt-models-inspect`, `basalt-rm-model`; инстанс на модель: каталог `/var/lib/basalt/<slug>/`
  (pack + свой run-конфиг `basalt-<slug>.json`), env-файл `/etc/basalt/<slug>/daemon.conf`,
  шаблонный юнит `basalt@<slug>` (sandboxing как у strata/maya), системный пользователь
  `basalt` (новые пакеты `acct-user/basalt`, `acct-group/basalt`); скачивание pack'ов с
  Hugging Face через curl с resume и `HF_TOKEN`; гейт по скомпилированным архитектурам
  (маркер `/usr/lib/basalt/built-models` пишет эбилд из USE-флагов) — отказ тратить десятки ГБ
  на модель, которую движок не загрузит (D9–D12). Merge по-прежнему ничего не включает
  и не запускает (доктрина no-auto-enable strata/maya).
- Вне области этого change: Arm64-сборки, Windows, конвертер GGUF→`.basalt`
  (`tools/convert/` — в релизе не поставляется; GLM-5.3-Flash без опубликованных pack'ов),
  бинарные ebuildы, сверка хешей скачанных pack'ов через HF API (целостность проверяет
  движок при загрузке).

## Capabilities

### New Capabilities

- `basalt-packaging`: поведение сборки и установки пакета `app-ai/basalt` — выбор моделей USE-флагами,
  офлайн-сборка без uv/pip, размещение дерева `/opt/basalt` в layout релиза, состав устанавливаемых
  файлов, рантайм-зависимости (системный cuBLAS, драйвер ≥ R580) и проверяемое поведение после установки.
- `basalt-model-management`: поведение средств управления моделями на хосте — каталог доступных
  моделей из `models.json` с отметкой скомпилированных архитектур, инстанс на модель со своим
  run-конфигом, скачивание pack'ов с resume и токеном, обзор/диагностика/удаление инстансов,
  шаблон сервиса `basalt@<slug>`.

### Modified Capabilities

_(нет — спецификации `strata-*`, `maya-*`, `gpu-unlock-packaging` не затрагиваются: basalt — отдельный
пакет с собственными путями и именами скриптов; оверлейные eclass'ы strata не переиспользуются,
ceiling-логика GCC переносится компактно в эбилд basalt)_

## Impact

- Новые деревья `app-ai/basalt/`, `acct-group/basalt/`, `acct-user/basalt/` (ebuild, `metadata.xml`,
  `files/` — скрипты, юнит, README.gentoo, Manifest).
- Правки `profiles/`: `package.use` (11 модельных флагов по умолчанию), `use.local.desc`
  (14 записей: 11 моделей + `peer-ada`, `peer-ampere`, `ffmpeg`).
- Правка `README.md` (таблица пакетов — правило проекта об отслеживании README).
- Зависимости Portage-tree: `>=dev-util/nvidia-cuda-toolkit-13` (RDEPEND — рантайм-загрузка
  `libcublas.so.13`), `sys-devel/gcc`, `dev-build/cmake`, `dev-build/ninja`,
  `dev-python/{numpy,jinja2,markupsafe,regex,pyyaml,tqdm,pillow,pypdf,psutil}`, условно
  `ffmpeg? ( media-video/ffmpeg )`.
- Хост-требования (зафиксированы в `files/README.gentoo`): GPU Blackwell sm_120, драйвер ≥ R580
  (`data/min-driver.txt`), glibc/libstdc++ свежее Ubuntu 22.04 (как у релизных архивов апстрима).