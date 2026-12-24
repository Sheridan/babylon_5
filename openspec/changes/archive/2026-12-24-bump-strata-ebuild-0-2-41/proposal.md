# Proposal

## Why

Апстрим выпустил Strata 0.2.41 (23.12.2026, тег `v0.2.41`; внутренний движок 0.1.93): с версии оверлея 0.2.37 вышло четыре релиза — 0.2.38 (Muse-Glimmer 1.5 30B, feed-движок `strata-glimmer` 0.1.90; фикс CLI-updater'а), 0.2.39 (DeepSeek-V4.1-Flash-1214, feed-движок shape `dsv41`; engine 0.1.91; апгрейды Muse-Glimmer; 150+ фиксов), 0.2.40 (hotfix: 5-shard GGUF-загрузки DeepSeek, companion-файлы, routing Apple Silicon/Intel Arc; engine 0.1.91 не менялся), 0.2.41 (Qwen4-движок 0.1.93 везде — фикс release-feed пина; ускорения Muse-Glimmer/NemoChonk/Intel Arc; редизайн Web UI; модели Kujirachan CHiPS-Abliterated; японский/китайский через OpenCC; API `POST /v1/completions` и `max_tokens`). Ебилды оверлея стоят на 0.2.37, спеки запинены на неё же — по практике bump'ов 0.2.28–0.2.37 семейство переводится на новый тег с сохранением предыдущих версий.

## What Changes

- Три новых lockstep-ебилда из одного тег-тарбола `v0.2.41` (один distfile `strata-0.2.41.tar.gz` на все три Manifest; sha256 `e586618c60db81b9c9f7a3f72c8f1eac12cde673548e8eefbcaa8524bf877353`, 61 195 176 Б — скачан и проверен в exploration):
  - `app-ai/strata/strata-0.2.41.ebuild` (база: Terminal, model-tools, helpers);
  - `app-ai/strata-engine/strata-engine-0.2.41.ebuild` (основной, геометрия flash_next);
  - `app-ai/strata-engine-q4-lite/strata-engine-q4-lite-0.2.41.ebuild` (форма, `-DSTRATA_GEOMETRY=q4_lite`).
- Старые ебилды остаются: `strata-0.2.32` (monolith — граница отката перехода monolith→split), `strata-0.2.35`, `strata-0.2.37`; у движков — 0.2.35 и 0.2.37.
- Механика сборки НЕ меняется — сверено пофайлово над тарболами 0.2.37/0.2.41:
  - `tools/packaging/package_engine.py`, `elf_check.py`, `stage_tuning.py` байт-в-байт идентичны → `eclass/strata-engine.eclass` не правится;
  - `requirements.txt` байт-в-байт идентичен, набор top-level импортов идентичен (237 шт.) → RDEPEND точен (jinja2, numpy, pillow, psutil, pyyaml, regex, requests, tqdm, zstandard; textual для monitor); новые импорты (rich, torch, transformers, safetensors…) только в tests/bench/tools — не рантайм;
  - serve CLI (`--profile`/`--host`/`--port`, `strata_cli/cli.py`) не менялся → unit переиспользуется из `files/0.2.35/strata.template.service`;
  - `terminal/tools/vision/CMakeLists.txt` — только внутренние правки (Windows delayload; `-fno-rtlib-add-rpath` для ROCm 10 Clang/HIP — помогает инварианту `$ORIGIN`), флаги, которые передаёт эбилд, не менялись;
  - `binary_deps.py` (поддержка Windows PE; одноаргументный вызов `uncovered(folder)` из eclass совместим), `lib_notices.py` (+notice llvm-openmp.txt) — внутренние изменения, интерфейс `package_engine.py` не менялся; `build_hip_linux.sh` изменён — eclass его не вызывает;
  - литералы каталога: `FAMILIES` (setup.py) и `SUPPORTED_SELECTIONS` (models.py, 22 пары) не менялись; `qwen4_family.py`/`qwen4_fit.py` на месте → catalog-хелпер работает без правок (прогон — задача 2.1);
  - геометрии: `flash_next/q4_big/q4_deep/q4_lite/q4_mid` — тот же набор, что в 0.2.37; версия движка читается динамически из `engine/CMakeLists.txt` (0.1.93), хардкода нет;
  - цели `strata`/`strata-gguf`/`strata-dequant`/`strata-plan` и `q4_lite.hpp` на месте; layout тарбола сверен (все пути эбилда присутствуют).
- Патчи 0.2.37 НЕ нужны — апстрим исправил оба бага:
  - `ngram-immintrin.patch` → в 0.2.41 `ngram.cpp`: guard теперь `#if defined(__AVX__)` (с упоминанием #10712 — наш репорт);
  - `attn-pre75-probe-args.patch` → probe `attn_chunk_kernel_pre75` теперь канонический `<1, 8, false, false, 16>`;
  → в ебилдах движков 0.2.41 `src_prepare` с `eapply` убирается целиком; `files/0.2.41/` не создаётся (flat-набор `files/` не растёт — лимит pkgcheck TotalSizeViolation не затрагивается).
- Новые семейства апстрима `GLIMMER_FAMILIES` (Muse-Glimmer 1.5 30B) и `DSV41_FAMILIES` (DeepSeek-V4.1-Flash-1214) с build-скриптами `tools/packaging/{glimmer,dsv41}/` — feed-модели: в `SUPPORTED_SELECTIONS` их нет, хост-инструменты и catalog-хелпер их не предлагают — тот же статус, что у nemochonk/hy4/inkling/ling32 (прецедент «nemochonk: separate change» в engine-register). Оверлей их не пакует; паковка — отдельный change (вне scope этого bump'а).
- Базовый ебилд: точечные правки версий в README.gentoo-хедоке (пути лицензий `strata-engine-0.2.37`→`-0.2.41`, `strata-engine-q4-lite-0.2.37`→`-0.2.41`, `strata-0.2.37`→`-0.2.41`, доки `strata-0.2.37`→`-0.2.41`) и комментарий «the 0.2.37 README text»→«0.2.41»; unit-путь остаётся `files/0.2.35/`; исторические упоминания («Since 0.2.35…», граница monolith-0.2.32) не трогаются.
- Manifest ×3: `DIST strata-0.2.41.tar.gz` + `EBUILD`-записи; distfile положить в DISTDIR (`/storage/ceph/gentoo/distfiles/`, portage:portage 0664).
- Новых USE-флагов нет: `profiles/use.local.desc` и metadata.xml не меняются.

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `strata-packaging`: пины версии в требованиях «Пакет доступен из оверлея» и «Выбор движков USE-флагами с lockstep-пином» (0.2.37 → 0.2.41); требование «Оверлей хранит ebuild предыдущей версии» — сценарий «Два ebuild после bump'а» (теперь 0.2.32 + 0.2.35 + 0.2.37 + 0.2.41; движки: 0.2.35 + 0.2.37 + 0.2.41) и сценарий «Версионно-зависимые файлы» (юнит `files/0.2.35/` переиспользуется эбилдом 0.2.41; патчи движков для 0.2.41 не нужны — апстрим-фиксы).
- `strata-engine-packaging`: пины версии в требовании «Пакеты движков доступны из оверлея» (0.2.37 → 0.2.41); внутренняя версия движка в сценариях требований «Пакет движка устанавливает компонент в свой корень» и «Компонент формы собирается без программы-хоста» (0.1.89 → 0.1.93, каталог компонента `0.1.93-linux-x86_64-cuda`).

## Impact

- `app-ai/strata/strata-0.2.41.ebuild`, `app-ai/strata-engine/strata-engine-0.2.41.ebuild`, `app-ai/strata-engine-q4-lite/strata-engine-q4-lite-0.2.41.ebuild` (новые), Manifest ×3 (обновление).
- `eclass/strata-engine.eclass` — не меняется; `app-ai/strata/files/` — не меняется (юнит переиспользуется); `files/0.2.37/` движков — не меняется (патчи остаются для эбилдов 0.2.37).
- DISTDIR: `strata-0.2.41.tar.gz` (~61 МБ, скачан и проверен в exploration).
- Спеки `strata-packaging`, `strata-engine-packaging` — дельты в этом change; синхронизация при архивации.
- Живой инстанс хоста (`strata@qwen4-35b-a3b-*`): merge и рестарт — только с явного согласия пользователя (практика bump'ов 0.2.28–0.2.37: пользователь мерджит и тестирует сам).
- Новые семейства (glimmer/dsv41) — отдельный change при желании владельца; на этот bump не влияют.