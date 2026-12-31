# Proposal

## Why

Апстрим dunkman/Basalt-Ampere выпустил линейку 0.12.0 — три релиза
(`v0.12.0-ampere.1`…`v0.12.0-ampere.3`, 29–31.12.2026): крупная синхронизация
с upstream Basalt `v0.12.0` (через Basalt-Ada `v0.12.0-ada.1` →
`v0.12.0-ada.2`) плюс 17 community-PR (ускорения Qwen4 STQ/EXL3, Mistral 5
single/dual-GPU, стек DeepSeek V4.1 sm_80/2×A100, фиксы Muse Glimmer,
`return_progress` на `/v1/responses`); проверено end-to-end на RTX 3090
(sm_86). Оверлей стоит на 0.11.0_p4 (тег `v0.11.0-ampere.4`), спек запинен
на неё же. Bump 0.11.0_p4 → 0.12.0_p3 подтверждён оператором на чекпоинте
(31.12.2026); тяжёлая CUDA-сборка разрешена явно (10 моделей — см. ниже про
qwen35moe).

## Что изменилось на апстриме (диапазон v0.11.0-ampere.4...v0.12.0-ampere.3)

Источники: release notes трёх релизов (`gh release view`) и compare-журнал
(1408 коммитов — **журнал усечён**, limit API 250; полноту не гарантируем).

- **Синхронизация с upstream Basalt `v0.12.0` + Basalt-Ada
  `v0.12.0-ada.1/.2`** (`v0.12.0-ampere.1`, `.3`): LoRA/control-vector
  адаптеры (`--adapter`), новые семейства моделей **Hy4.1-flash** и DFly2.1
  (внутри существующей архитектуры `hy4flash` — новых id архитектур нет),
  `--kv-resident host/auto`, `POST /v1/trim`, `return_progress` на
  `/v1/responses`, batched direct file reads, TF32 residual accumulation и
  пр. — runtime/CLI-фичи, на эбилд не влияют.
- **Ampere-оптимизации ядер** (packaging-нейтральны): Qwen4 prefill +21% и
  decode +15–22% (`v0.12.0-ampere.2`), EXL3/STQ decode-пути ниже `sm_90`,
  batched int8 GGUF expert prefill на 1/2 картах, column-major MXFP4 `W_down`
  в peer-режиме, DeepSeek V4.1 sm_80 tensor-core stack (2×A100), фиксы
  KV-границ, grammar и LoRA; десятки фиксов sm_86/sm_80.
- **Каталог `docs/models/models.json`: 15 записей вместо 14** — новая
  `Hy4.1-flash` (архитектура `hy4flash` по строке «Architecture id» в
  `docs/models/index.md`; pack `Hy4.1-flash-NVFP4.basalt` опубликован).
  14 из 15 записей несут `packs` (без поля — GLM-5.3-Flash, как и раньше:
  hub-API-fallback хелпера нужен). **Влияет на план**: таблица ARCH хелпера
  `files/basalt-catalog` дополняется записью `"Hy4.1-flash": "hy4flash"`
  (иначе drift-check хелпера выдаст warning, а модель получит arch `?` и
  BUILT `?`); спек-сценарий «Полный список с отметкой BUILT»: 14 → 15
  записей.
- **`qwen35moe` объявлен deprecated** (`cmake/models.cmake`:
  `BASALT_DEPRECATED_MODELS qwen35moe`, `BASALT_SUCCESSOR_qwen35moe` =
  Qwen4-35B-A3B (`qwen4exp`)): дефолт `BASALT_MODELS=all` теперь исключает
  его из сборки, но явный список (путь эбилда — `-DBASALT_MODELS` из USE-флагов)
  принимает deprecated-архитектуры по-прежнему («available by explicit
  selection»). Запись каталога Qwen3.6-35B-A3B несёт поле `successor` —
  хелпер уже показывает «superseded by» (правка скрипта не нужна).
  **Решение оператора (чекпоинт 31.12.2026): следовать дефолту апстрима** —
  `profiles/package.use`: `qwen35moe` убирается из дефолтно включённого
  набора `app-ai/basalt-ampere` (дефолтная сборка — 10 моделей); флаг
  остаётся в `IUSE` для явного включения хостом. `app-ai/basalt` не
  затрагивается (его 0.11.0-базa deprecation не несёт).
- **Breaking-изменений layout/артефактов НЕ найдено** (сверено по тарболу
  `v0.12.0-ampere.3`, sha256 `4b30a987fab03e2857e2928b11569a17fc47cba356c7e749712c05cfffb1e088`,
  17 155 503 Б):
  - корень распаковки `Basalt-Ampere-0.12.0-ampere.3` = `S` эбилда
    (`MY_FORK_PV="${PV/_p/-ampere.}"`: 0.12.0_p3 → тег `v0.12.0-ampere.3`);
  - все пути src_install на месте: `serve/` (с `tests/` — удаляется),
    `data/` (`min-driver.txt` = 580, не менялся; profiles, draft-vocab,
    bench, `flags.toml`), `docs/` (web-only `img/community/assets` на месте),
    `tools/{tokenizer,model_file}.py`,
    `tools/migrations/config_v1_to_v2.py`, `pyproject.toml`, `uv.lock`,
    `LICENSE`, `THIRD_PARTY_LICENSES`, `README.md`;
  - цели бинарников на месте: `basalt`, `basalt-bench`
    (`cmake/programs.cmake`), `basalt-device` (`cmake/core_libs.cmake`),
    `basalt-vision` (sidecar);
  - cmake-опции эбилда не менялись: `BASALT_PYTHON_ENV` (дефолт ON — пакет
    передаёт OFF), `BASALT_BIN_DIR` (`cmake/platform.cmake`),
    `BASALT_MODELS` (опция теперь принимает слово `all`; явный список
    валиден и проверен против `BASALT_BUILTIN_MODELS`),
    `CMAKE_CUDA_ARCHITECTURES` (`cmake/target_arch.cmake`: принимает
    80/86/89/120/121, дефолт 120 на x86-64 — передача 86 по-прежнему
    явная), `BASALT_CUDA_RUNPATH` (дефолт ON — не трогаем);
  - `BASALT_BUILTIN_MODELS` (`cmake/models.cmake`) не менялся — те же 11
    архитектур в том же порядке → `IUSE`/`BASALT_MODELS_ALL` не меняются;
  - `SKIP_DIRS` `tools/package_release.py` не менялся
    (`__pycache__, tests, img, community, assets`) — фильтрация установки
    актуальна;
  - зависимости Python (`pyproject.toml`): те же 9 пакетов (numpy, jinja2,
    markupsafe, regex, pyyaml, tqdm, pillow, pypdf, psutil — теперь с
    `==`-пинами, но `.venv` не строится, RDEPEND из `::gentoo` без пинов),
    `requires-python >=3.12,<3.15` → `PYTHON_COMPAT python3_{13..14}` в силе;
  - минимумы тулкита/компилятора: CUDA ≥ 13 (`release.yml`: 13.0.2;
    `cmake/requirements.cmake` читает `CUDA_VERSION`), GCC ≥ 13 →
    `DEPEND >=dev-util/nvidia-cuda-toolkit-13` и floor gcc-13 в
    src_configure в силе;
  - `.venv/bin/python`-логика (`src/platform/system.cpp:337`), pypdf
    (`serve/api/documents.py`), dlopen cuBLAS (`src/platform/cublas_library.cpp`)
    — на месте; ggml вендорен (`include/basalt/ggml`), сборка офлайн.
- **Релизные архивы**: sm_86 + sm_80 + windows (как с ampere.4) + SLSA
  provenance. Пакет оверлея по-прежнему строит единственный sm_86 target
  (design D4) — противоречия нет; README.gentoo обобщает формулировку.

## Зависимости (сверка с RDEPEND/DEPEND ebuild)

Новых и удалённых зависимостей нет: 9 python-пакетов сервера — `::gentoo`
(те же), `>=dev-util/nvidia-cuda-toolkit-13` — `::gentoo`,
`acct-user/basalt`/`acct-group/basalt` — оверлей (переиспользуются с
app-ai/basalt), `media-video/ffmpeg` — `::gentoo` (USE `ffmpeg`).
Гипотеза USE-флагов: новых опций сборки, требующих флага, нет
(Hy4.1/DFly2.1 — семейства внутри `hy4flash`; `--adapter`/`--kv-resident` —
runtime-фичи, не build-опции; `qwen35moe` — существующий флаг, меняется
только дефолт оверлея).

## Что меняется в оверлее

- **`app-ai/basalt-ampere/basalt-ampere-0.12.0_p3.ebuild`** — копия
  `basalt-ampere-0.11.0_p4.ebuild` без правок содержимого (PV/SRC_URI/S
  производны от `MY_FORK_PV`).
- **`app-ai/basalt-ampere/basalt-ampere-0.10.0_p2.ebuild` — удаляется**:
  правило оверлея «ровно одна предыдущая версия» — рядом с 0.12.0_p3
  остаётся только 0.11.0_p4 (откат `emerge =app-ai/basalt-ampere-0.11.0_p4`).
  На bump'е 0.11.0_p4 он сохранялся как единственная предыдущая.
- **`app-ai/basalt-ampere/files/basalt-catalog`** — таблица ARCH: +1 запись
  `"Hy4.1-flash": "hy4flash"` (порядок — перед `"Hy4-flash"`, как колонки
  `docs/models/index.md`).
- **`app-ai/basalt-ampere/files/README.gentoo`** — три правки
  (инвариант «Документация согласована с комплектом и обновлением»):
  (а) скобки «upstream base 0.11.0» → 0.12.0 (абзац /var/lib и абзац
  «Serving a model»); (б) абзац «Models (USE flags)»: `qwen35moe`
  deprecated апстримом (преемник Qwen4-35B-A3B), дефолт оверлея — 10
  флагов, флаг доступен для явного включения; (в) формулировка про
  sm_80-архивы релизов обобщается (версия релиза не фиксируется).
- **`profiles/package.use`** — `app-ai/basalt-ampere`: убрать `qwen35moe`
  из дефолтного набора + комментарий (deprecated апстримом, преемник
  `qwen4exp`; флаг остаётся для явного включения). `app-ai/basalt` не
  меняется.
- **`metadata.xml` + `profiles/use.local.desc`** — описание `hy4flash`:
  «Hy4-flash и Hy4.1-flash архитектуры» (консистентно с `qwen4exp`,
  покрывающим две записи каталога); описание `qwen35moe`: отметка
  deprecated и выключенности в дефолте оверлея.
- **Manifest** — fetch DISTDIR под sudo + digest: +DIST/EBUILD `0.12.0_p3`,
  записи `0.10.0_p2` исчезают (ebuild удалён), AUX-хеши `README.gentoo` и
  `basalt-catalog` обновляются.
- **Спек-дельта `basalt-ampere-packaging`**: требование «Пакет доступен из
  оверлея» → версии 0.12.0_p3 / тег `v0.12.0-ampere.3`; требование «Набор
  моделей выбирается USE-флагами» → дефолт оверлея — все флаги кроме
  `qwen35moe` (сценарий «Дефолтная сборка»: 10 архитектур; новый сценарий
  «Явное включение deprecated-архитектуры»); требование «Управление
  моделями по образцу app-ai/basalt» → сценарий BUILT: 15 записей, скобка
  `packs` — каталог 0.12.0 (14 из 15).
- Корневой `README.md` — без версионных упоминаний пакета, не меняется.
- design.md намеренно пропущен: рутинный bump, кросс-катинговых изменений,
  новых зависимостей и миграций нет; единственная развилка (дефолт
  qwen35moe) — решение оператора, зафиксировано здесь и в дельте спек.

## Capabilities

- `basalt-ampere-packaging`: MODIFIED — «Пакет доступен из оверлея»
  (версия/тег), «Набор моделей выбирается USE-флагами» (дефолт оверлея
  минус `qwen35moe`, сценарий явного включения), «Управление моделями по
  образцу app-ai/basalt» (15 записей каталога).

Вне scope: sm_80-сборка пакета (design D4), peer-флаги (запрещены спек-ом),
правка fallback-комментариев хелперов («0.10.0-base» — историческое
обоснование, практика bump'а 0.11.0_p4).