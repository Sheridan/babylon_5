# Proposal

## Why

Апстрим выпустил Strata 0.2.37 (21.12.2026, тег `v0.2.37`): крупный релиз производительности и стабильности (внутренний движок 0.1.89, Control 0.1.89; CPU-MoE spill, KV-spill, DFlash 2; каталог Qwen4: +10 строк, в т.ч. `GSQ-RCO-Q2_K_XL` открытый для cuda/hip). Ебилды оверлея стоят на 0.2.35, спеки запинены на неё же — по практике bump'ов 0.2.28–0.2.35 семейство переводится на новый тег с сохранением предыдущей версии.

## What Changes

- Три новых lockstep-ебилда из одного тег-тарбола `v0.2.37` (один distfile `strata-0.2.37.tar.gz` на все три Manifest):
  - `app-ai/strata/strata-0.2.37.ebuild` (база: Terminal, model-tools, helpers);
  - `app-ai/strata-engine/strata-engine-0.2.37.ebuild` (основной, геометрия flash_next);
  - `app-ai/strata-engine-q4-lite/strata-engine-q4-lite-0.2.37.ebuild` (форма, `-DSTRATA_GEOMETRY=q4_lite`).
- Старые ебилды остаются: `strata-0.2.32` (monolith — граница отката перехода monolith→split) и `strata-engine{,-q4-lite}-0.2.35` («предыдущая версия» по требованию спеки).
- Механика сборки НЕ меняется — сверено пофайлово над тарболами 0.2.35/0.2.37:
  - `tools/packaging/*` (package_engine.py, stage_tuning.py, binary_deps.py, elf_check.py) байт-в-байт идентичны → `eclass/strata-engine.eclass` не правится;
  - `terminal/tools/vision/CMakeLists.txt` идентичен → vision-сборка без изменений;
  - serve CLI (`--profile`/`--host`/`--port`, `strata_cli/cli.py`) идентичен → unit переиспользуется из `files/0.2.35/strata.template.service`;
  - CLI setup.py (`--family`/`--model`/`--data-dir`/`--yes`/`--no-start`) не менялся → model-tools работают как есть;
  - литералы каталога (FAMILIES/MODELS в setup.py, SUPPORTED_SELECTIONS в models.py) не менялись;
  - цели `strata`/`strata-gguf`/`strata-dequant`/`strata-plan`, флаг `--geometry` и геометрия `q4_lite.hpp` на месте; версия движка читается динамически из `engine/CMakeLists.txt` (0.1.89), хардкода нет.
- Базовый ебилд: точечные правки версий в README.gentoo-хедоке (пути лицензий/доков) и комментариях; unit-путь остаётся `files/0.2.35/` (юнит не менялся с 0.2.35; flat-набор `files/` занимает 46659 Б из лимита pkgcheck 51200 — дублировать юнит нельзя без нужды).
- Каталог: проверено прогоном встроенного `strata-catalog`-хелпера (извлечён из эбилда 0.2.35) над деревом 0.2.37 — работает без правок, `models qwen4-35b-a3b`: 22 → 32 строки. Изменения: +8 `AD-Uncensored-*` (AtomicChat) и `GSQ-RCO-Q4_K_S-abliterated` (Abiray) — новые сборки с строками GGUF_QUANTS той же структуры; `GSQ-RCO-Q2_K_XL` больше не скрыт — апстрим расширил его `backends` с `('sycl',)` до `('cuda','hip','sycl')` (фильтр `PACKAGE_BACKENDS` хелпера универсальный, подхватывает сам).
- Локальные патчи двух багов апстрима 0.2.37 (одобрено владельцем 21.12; фиксы проверены полной сборкой — Ninja [82/82] rc 0; оба бага живы на upstream main):
  - `files/0.2.37/ngram-immintrin.patch` — новая `__AVX2__`-ветка `bf16_dequant_row` использует интринсики, а `<immintrin.h>` включается только под `__AVX__ && !__AVX2__` (не компилируется под `-march=native`); гард → `#if defined(__AVX__)`;
  - `files/0.2.37/attn-pre75-probe-args.patch` — `attn_chunk_kernel_pre75<1, 8, false, 16>` передаёт литерал `16` в `bool`-параметр шаблона (gcc 14/15/16 отказывают); канонический вид `<1, 8, false, false, 16>` (та же строка 3404 файла);
  - кладутся в ОБА engine-пакета (оба бага в общем дереве; `STRATA_ATTN_PRE75_BUILT` определён в любой CUDA-сборке), в ебилдах — `src_prepare` + `eapply`; bug-report для Niko1221/Strata готовится на ревью владельцу.
- Manifest ×3: `DIST strata-0.2.37.tar.gz` + `EBUILD`-записи (+`AUX`-записи патчей в Manifest'ы движков); distfile положить в DISTDIR (`/storage/ceph/gentoo/distfiles/`, portage:portage 0664).
- Новых USE-флагов нет: `profiles/use.local.desc` и metadata.xml не меняются. Новый cmake-опции апстрима (`STRATA_CPU_OPT_ZNVER3`, default OFF) и дефолт HIP-арчей (`gfx1100;gfx1201`, override `STRATA_HIP_ARCHS`) не трогаем — вне scope bump'а.

## Capabilities

### New Capabilities

(нет)

### Modified Capabilities

- `strata-packaging`: пины версии в требованиях «Пакет доступен из оверлея» и «Выбор движков USE-флагами с lockstep-пином» (0.2.35 → 0.2.37); требование «Оверлей хранит ebuild предыдущей версии» — сценарий «Два ebuild после bump'а» (теперь 0.2.32 + 0.2.35 + 0.2.37) и уточнение переиспользования `files/0.2.35/`.
- `strata-engine-packaging`: пины версии в требовании «Пакеты движков доступны из оверлея» (0.2.35 → 0.2.37); внутренняя версия движка в сценариях требований «Пакет движка устанавливает компонент в свой корень» и «Компонент формы собирается без программы-хоста» (0.1.85 → 0.1.89, каталог компонента `0.1.89-linux-x86_64-cuda`).

## Impact

- `app-ai/strata/strata-0.2.37.ebuild`, `app-ai/strata-engine/strata-engine-0.2.37.ebuild`, `app-ai/strata-engine-q4-lite/strata-engine-q4-lite-0.2.37.ebuild` (новые), Manifest ×3 (обновление).
- `eclass/strata-engine.eclass` — не меняется; `app-ai/strata/files/` — не меняется (юнит переиспользуется).
- DISTDIR: `strata-0.2.37.tar.gz` (~59 МБ, скачан и проверен в exploration).
- Спеки `strata-packaging`, `strata-engine-packaging` — дельты в этом change; синхронизация при архивации.
- Живой инстанс хоста (`strata@qwen4-35b-a3b-*`): merge и рестарт — только с явного согласия пользователя (практика bump'ов 0.2.28–0.2.35: пользователь мерджит и тестирует сам).
- Change `add-strata-model-calibrate` (не реализован) ссылается на `strata-0.2.28.ebuild` — устареет сильнее после этого bump'а; его реализация отдельным change'ом подстроится под 0.2.37.