# Proposal

## Why

Basalt-Ampere (https://github.com/dunkman/Basalt-Ampere) — независимый форк движка инференса LLM
Basalt под NVIDIA Ampere: цепочка форков `jesdga95/basalt` (Blackwell, уже упакован как
`app-ai/basalt` 0.11.0) → `KurrynDev13/Basalt-Ada` → `dunkman/Basalt-Ampere` (ветка `ampere-sm86`).
Форк добавляет в `cmake/target_arch.cmake приёмку sm_80/86/89 (не только 120/121) и нативные sm_86
ядра (FP16-MMA/`cp.async`-тракты вместо аппаратных FP8/FP4/TMA-путей Blackwell), k8v4 KV-стриминг,
MTP expert LRU-кэш, trim-команды и legacy-pack backfill. Релизы апстрима форка собираются с
`-DCMAKE_CUDA_ARCHITECTURES=86` — на Blackwell-хостах оверлея (`app-ai/basalt`) этот движок не
заменяет, а дополняет: нужен пакет для Ampere-машин (RTX 30-series / A-series) с тем же оверлеем.
По решению пользователя 24.12.2026 пакет ставится **параллельно** с `app-ai/basalt` (отдельные
пути, без blocker'ов) и переиспользует `acct-user/basalt` + `acct-group/basalt`.

## What Changes

- Новый пакет `app-ai/basalt-ampere` версии `0.10.0_p2` (исходный тег `v0.10.0-ampere.2` —
  последний стабильный релиз форка от 2026-12-23; дефис в теге недопустим в PV, маппинг
  `<base>_p<rev>` ↔ `v<base>-ampere.<rev>` задокументирован в эбилде и спеке),
  `KEYWORDS="~amd64"`. Один ebuild — по образцу `app-ai/basalt` (решение D1).
- Состав тот же, что у upstream Basalt: C++-движок (`bin/basalt`, `bin/basalt-bench`,
  `bin/basalt-device`, `bin/basalt-vision`) и Python-сервер (`serve/`, OpenAI/Anthropic API),
  те же 11 архитектур моделей (12 семейств; каталог `docs/models/models.json` — те же 14 id).
- Дерево `/opt/basalt-ampere` в layout релизного архива форка (`tools/package_release.py` —
  тот же состав, что у upstream 0.10.0): `bin/`, `serve/`, `data/`, `docs/` (без web-only
  подкаталогов), `tools/` (3 файла), `pyproject.toml`, `uv.lock`, лицензии; sibling-layout
  `bin/`+`serve/`+`data/` сохраняется (иначе `basalt serve` не находит сервер).
- Параллельное соседство с `app-ai/basalt` (решение пользователя 24.12.2026): wrapper
  `/usr/bin/basalt-ampere`, инструменты `basalt-ampere-{list-available,download-model,
  list-installed,models-inspect,rm-model}` + `/usr/lib/basalt-ampere/{basalt-catalog,
  built-models}`, юнит `basalt-ampere@.service`, state `/var/lib/basalt-ampere/<slug>` +
  `/etc/basalt-ampere/<slug>/daemon.conf`. Пересечений путей с `app-ai/basalt` нет,
  blocker'ы не вводятся; state разделён (формат pack/run-конфигов форка 0.10.0 и апстрима
  0.11.0 не сверялся — смешивание недопустимо).
- Модели: те же 11 USE-флагов с id апстрима (`qwen4exp`, `deepseek41`, `qwen35`, `qwen35moe`,
  `hy4flash`, `inkling2`, `ernie55`, `gemma4`, `glm5next`, `mistral5`, `museglimmer`), все
  включены по умолчанию через `profiles/package.use`; хост может урезать набор. Peer-флаги
  (`peer-ada`/`peer-ampere`) НЕ вводятся (решение пользователя 24.12.2026): релизы форка
  собираются только с main=sm_86. `ffmpeg` — только RDEPEND (видео декодируется dlopen'ом).
- CUDA-архитектура фиксирована: `-DCMAKE_CUDA_ARCHITECTURES=86` (релизная идентичность форка;
  `cmake/target_arch.cmake` форка принимает 80/86/89/120/121). Остальная сборка — по образцу
  `app-ai/basalt`: `-DBASALT_PYTHON_ENV=OFF` (без сети и uv), `-DBASALT_BIN_DIR`, список моделей
  из USE, GCC ≥ 13 с ceiling-логикой nvcc из `crt/host_config.h`, override `BASALT_CUDA_HOST_GCC`.
- Python-часть — системным python без pip/venv: RDEPEND на `dev-python/{numpy,jinja2,
  markupsafe,regex,pyyaml,tqdm,pillow,pypdf,psutil}` (ровно набор `pyproject.toml` форка, все в
  `::gentoo`); `PYTHON_COMPAT=( python3_{13..14} )` (форк: ≥3.12 <3.15). Интерпретатор для
  `serve`/`doctor` — symlink `/opt/basalt-ampere/.venv/bin/python`.
- Пользователь/группа сервиса — переиспользуются `acct-user/basalt` + `acct-group/basalt`
  (явное решение пользователя 24.12.2026); новых acct-пакетов нет. `/var/lib/basalt-ampere`
  создаёт пакет (`fowners basalt:basalt` — инвариант оверлея об acct-пакетах в зависимостях).
- `LICENSE="MIT NVIDIA-CUDA"`, `RESTRICT="bindist mirror"` — статический cudart вкладывает код
  NVIDIA в бинарник (как у `app-ai/basalt` и `app-ai/strata-engine`).
- Merge ничего не включает и не запускает (доктрина no-auto-enable strata/maya/basalt).
- Вне области этого change: sm_80/sm_89-варианты сборки (иные архитектуры — отдельные ebuild'ы
  при потребности), Windows/Arm64, конвертер GGUF→`.basalt`, бинарные ebuildы, сверка хешей
  pack'ов через HF API.

## Capabilities

### New Capabilities

- `basalt-ampere-packaging`: поведение пакета `app-ai/basalt-ampere` — фиксированная CUDA-архитектура
  sm_86, выбор моделей USE-флагами, офлайн-сборка без uv/pip, размещение дерева `/opt/basalt-ampere`
  в layout релиза форка, параллельное соседство с `app-ai/basalt` (пути, wrapper, юнит, state),
  управление моделями (`basalt-ampere-*` инструменты, каталог с отметкой BUILT, инстансы,
  скачивание pack'ов), рантайм-зависимости без бандла GPU-библиотек.

### Modified Capabilities

_(нет — `basalt-packaging` и `basalt-model-management` не затрагиваются: `app-ai/basalt` остаётся
нетронутым, пересечений путей и имён нет; acct-user/acct-group basalt переиспользуются как есть)_

## Impact

- Новое дерево `app-ai/basalt-ampere/` (ebuild, `metadata.xml`, `Manifest`, `files/` — скрипты
  управления моделями, шаблон юнита, README.gentoo).
- Правки `profiles/`: `package.use` (11 модельных флагов по умолчанию), `use.local.desc`
  (12 записей: 11 моделей + `ffmpeg`).
- Правка `README.md` (таблица пакетов — правило проекта об отслеживании README).
- Зависимости Portage-tree: `>=dev-util/nvidia-cuda-toolkit-13` (build + рантайм `libcublas.so.13`),
  `sys-devel/gcc`, `dev-build/cmake`, `dev-build/ninja`, `dev-python/{numpy,jinja2,markupsafe,
  regex,pyyaml,tqdm,pillow,pypdf,psutil}`, условно `ffmpeg? ( media-video/ffmpeg )`,
  `acct-user/basalt`, `acct-group/basalt` (переиспользуются).
- Хост-требования (зафиксированы в `files/README.gentoo`): GPU Ampere sm_86 (RTX 30-series /
  RTX A-series; README форка также заявляет работу на Ada sm_89), драйвер ≥ R580
  (`data/min-driver.txt` форка), CUDA ≥ 13, glibc/libstdc++ свежее Ubuntu 22.04 (как у релизных
  архивов апстрима).